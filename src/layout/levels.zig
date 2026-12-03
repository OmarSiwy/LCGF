//! levels: a level-order index derived from the depth-first tree, so resolve sweeps one level
//! at a time with SIMD instead of following the parent link row by row. The tree stays in
//! depth-first order (subtree ranges [i, end[i]) need it); only the index is level-ordered, and
//! the sweep gathers from and scatters to the tree's own columns. Tier 0: the table is carved
//! from the caller's buffer like `Tree`. Same sizes and `used` as coefs.coefs + coefs.resolveK,
//! bit for bit.
//!
//!   build              forward  depth, counting sort by depth: the index, once per frame
//!   resolve(axis)      SIMD     per level: coefs.coefs and coefs.resolveK fused
//!
//! Children of one level are independent, so the loads of a vector overlap instead of waiting
//! on the parent chain (resolve is latency-bound at about 9 ns per node).
//! Within a level, ranks keep depth-first order, so the children of one parent are adjacent and
//! `used` sums them in the order resolveK does.
//!
//! Place stays depth-first (coefs.placeRows, coefs.placeK): its cursor is a running sum over
//! siblings, and a level-order place (cursors in one forward sweep, then positions per level)
//! measured 25 us against placeK's 17 us on the benchmark's shape. Numbers:
//! docs/perf/layout-latency/ in git history at 5b855b23.

const std = @import("std");
const simd = @import("../core/simd.zig");
const mem = @import("../core/mem.zig");
const types = @import("../core/types.zig");
const Tree = @import("../core/tree.zig").Tree;
const Axis = types.Axis;
const inf = types.inf;

const W = simd.lanes;
const F = simd.F;
const U = simd.U;

pub const Levels = struct {
    cap: u32,
    /// Levels in the last `build`: level d is ranks [start[d], start[d + 1]).
    count: u32 = 0,
    c: Columns,

    pub const Columns = struct {
        /// Rank -> row. Every node of depth d before any of depth d + 1, depth-first order within
        /// a level. Ranks from `len` to `len + lanes` hold row `len` (padding the tree owns), so
        /// a level's last vector may run past the level's end.
        order: []u32,
        /// Rank -> parent row of `order`. 0 for the root and the padding ranks.
        parent: []u32,
        /// Level -> first rank; `count + 1` entries.
        start: []u32,
        /// Row -> depth. Scratch of `build`.
        depth: []u32,
    };

    /// Carves every column for `cap` nodes, `@max(simd.rows(cap), cap + 2)` rows each (`build`
    /// needs `start[0 .. cap + 2]`, and `simd.rows(cap)` is `cap + 1` at one lane). With a
    /// counting carver this sizes the buffer instead.
    pub fn init(carver: *mem.Carver, cap: u32) Levels {
        return .{ .cap = cap, .c = carver.columns(Columns, @max(simd.rows(cap), cap + 2)) };
    }
};

/// Builds the level-order index of `t`. Call once per frame after the tree is built; resolve on
/// both axes shares it.
pub fn build(t: *const Tree, lv: *Levels) void {
    const n = t.len;
    std.debug.assert(n <= lv.cap);
    if (n == 0) return;
    const parent = t.c.parent;
    const depth = lv.c.depth;
    // The rank table already contains the previous row/parent pairs. Animated dimensions,
    // colors and IDs can change without changing this index. Compare every parent exactly.
    if (n >= W and lv.count > 0 and lv.c.start[lv.count] == n) {
        var difference = simd.u(0);
        var k: usize = 0;
        // Bound: `k` grows by W, clamped to n - W, so the turn at k = n - W is the last.
        while (true) {
            const rows = simd.loadU(lv.c.order, k);
            var parents: U = undefined;
            inline for (0..W) |l| parents[l] = parent[rows[l]];
            difference |= parents ^ simd.loadU(lv.c.parent, k);
            if (k + W == n) break;
            k = @min(k + W, n - W);
        }
        if (@reduce(.Or, difference) == 0) return;
    }
    const start = lv.c.start;
    // Counting sort with the counts one slot up, so the scatter's cursors end as the starts:
    // count of depth d at start[d + 2], prefix sums, then start[d + 1] advances from the first
    // rank of level d to the first of level d + 1. `init` carves at least n + 2 rows.
    @memset(start[0 .. n + 2], 0);
    depth[0] = 0;
    start[2] = 1;
    var levels: u32 = 1;
    for (1..n) |i| {
        const d = depth[parent[i]] + 1;
        depth[i] = d;
        start[d + 2] += 1;
        levels = @max(levels, d + 1);
    }
    for (2..levels + 1) |d| start[d] += start[d - 1];
    const order = lv.c.order;
    const lparent = lv.c.parent;
    for (0..n) |i| {
        const j = start[depth[i] + 1];
        start[depth[i] + 1] = j + 1;
        order[j] = @intCast(i);
        lparent[j] = parent[i];
    }
    lparent[0] = 0;
    @memset(order[n..][0..W], n);
    @memset(lparent[n..][0..W], 0);
    lv.count = levels;
}

/// Gathers `col[idx[l]]` into a vector. Rows are independent, so the loads overlap.
inline fn gather(col: []const f32, idx: U) F {
    var v: F = undefined;
    inline for (0..W) |l| v[l] = col[idx[l]];
    return v;
}

inline fn scatter(col: []f32, idx: U, v: F) void {
    inline for (0..W) |l| col[idx[l]] = v[l];
}

/// SIMD per level. Final size of every node on one axis: coefs.coefs and coefs.resolveK in one
/// sweep, the same algebra in the same order. Call after `layout.fit(t, axis)` and `build`;
/// `used` must be zero (layout.prepare clears it).
pub fn resolve(t: *Tree, lv: *const Levels, axis: Axis, viewport: f32) void {
    resolveGroups(t, lv, axis, viewport, true);
}

// Forced inline measured: out of line, resolve.x goes from 21.7 to 22.1 us (`zig build bench`,
// rows scene, ReleaseFast, x86_64_v3, minimum of 3 medians).
// tidy: allow(inline-always-large) one production caller; out of line measured slower
inline fn resolveGroups(t: *Tree, lv: *const Levels, axis: Axis, viewport: f32, comptime shortcuts: bool) void {
    const a = @backingInt(axis);
    if (t.len == 0) return;
    const c = &t.c;
    const zero = simd.f(0);
    const size = c.size[a];
    const used = c.used[a];
    size[0] = viewport;
    std.debug.assert(t.len <= lv.cap);
    const wide = t.wide;
    for (1..lv.count) |d| {
        const end = lv.c.start[d + 1];
        var j: usize = lv.c.start[d];
        // The last vector may include the next level or padding. Its extra lanes add
        // nothing to used, and any sizes in the next level are overwritten there.
        while (j < end) : (j += W) {
            const i = simd.loadU(lv.c.order, j);
            const p = simd.loadU(lv.c.parent, j);
            const in_level = simd.iota + simd.u(@intCast(j)) < simd.u(end);
            // In a tree of long runs of siblings (`Tree.wide`) most vectors are rows next to
            // each other under one parent: their columns are loaded and stored as vectors,
            // the parent is read once and its `used` summed in a register, in the same order.
            const run = wide and @reduce(.And, i == simd.u(i[0]) + simd.iota) and
                @reduce(.And, p == simd.u(p[0]));
            if (run) {
                const fl = simd.loadF(c.flow, i[0]);
                const s = sizesOf(.together, c, a, .{ i, p }, fl, shortcuts);
                simd.storeF(size, i[0], s);
                const each: [W]f32 = @select(f32, in_level, s * fl, zero);
                var sum = used[p[0]];
                inline for (0..W) |l| sum += each[l];
                used[p[0]] = sum;
            } else {
                const fl = gather(c.flow, i);
                const s = sizesOf(.apart, c, a, .{ i, p }, fl, shortcuts);
                scatter(size, i, s);
                const u = @select(f32, in_level, s * fl, zero);
                inline for (0..W) |l| used[p[l]] += u[l];
            }
        }
    }
}

/// How a vector of a level's rows lies in the columns: `together`, next to each other under
/// one parent, so a row column is one load at the first row and a parent column one value; or
/// `apart`, each lane gathered.
const Lie = enum { together, apart };

/// Final sizes on axis `a` of the rows `at[0]`, whose parents are `at[1]` and whose `flow`
/// is `fl`.
// tidy: allow-fn(inline-always-large) the level sweep's body, in its two forms
inline fn sizesOf(
    comptime lie: Lie,
    c: *const Tree.Columns,
    a: usize,
    at: [2]U,
    fl: F,
    comptime shortcuts: bool,
) F {
    std.debug.assert(a < 2);
    const together = lie == .together;
    const i = at[0];
    const p = at[1];
    const one = simd.f(1);
    const zero = simd.f(0);
    const low = rowsOf(together, c.min[a], i);
    const high = rowsOf(together, c.max[a], i);
    if (shortcuts and @reduce(.And, (low > zero) & (low == high))) return low;

    const nat = rowsOf(together, c.nat[a], i);
    const grow = rowsOf(together, c.grow[a], i);
    const pct = rowsOf(together, c.pct[a], i);
    const shrink = rowsOf(together, c.shrink, i);
    const taken = parentsOf(together, c.fit[a], p) + parentsOf(together, c.gap_total, p);
    const pad = parentsOf(together, c.pad_lo[a], p) + parentsOf(together, c.pad_hi[a], p);
    const inner = @max(parentsOf(together, c.size[a], p) - pad, zero);
    const free = @max(inner - taken, zero);

    // fit already clamped the natural size. With both parent coefficients
    // zero and no shrinking, the general expression returns it exactly.
    // Positive finite values preserve signed zero and avoid zero times infinity.
    const natural = (nat > zero) & (nat < simd.f(inf)) & (grow == zero) &
        (pct == simd.f(-1)) & (shrink == zero) & (inner < simd.f(inf)) & (free < simd.f(inf));
    if (shortcuts and @reduce(.And, natural)) return nat;

    const main = parentsOf(together, c.main[a], p);
    const grow_inv = parentsOf(together, c.grow_inv[a], p);
    const has_pct = @select(f32, pct >= zero, one, zero);
    const keep = one - has_pct;
    const across = (one - main) * @select(f32, grow > zero, one, zero);
    const k0 = nat * keep * (one - fl * across);
    const k1 = has_pct * pct + keep * fl * across;
    const k2 = keep * fl * main * grow * grow_inv;
    const room = @select(f32, shrink * fl > zero, main * (taken - nat), simd.f(-inf));
    var resolved = k0 + k1 * inner + k2 * free;
    resolved -= @max(resolved - @max(inner - room, zero), zero);
    return @min(@max(resolved, low), high);
}

/// The rows `i` of `col`: one load when they are next to each other.
inline fn rowsOf(comptime together: bool, col: []const f32, i: U) F {
    return if (together) simd.loadF(col, i[0]) else gather(col, i);
}

/// The parents `p` of `col`: one value when they are the same row.
inline fn parentsOf(comptime together: bool, col: []const f32, p: U) F {
    return if (together) simd.f(col[p[0]]) else gather(col, p);
}

const testing = std.testing;
const layout = @import("layout.zig");
const check = @import("check.zig");
const coefs = @import("coefs.zig");

test "build: every node once, level by level, depth-first within a level" {
    var raw: [256 * 1024]u8 align(mem.column_align) = undefined;
    var carver: mem.Carver = .{ .buf = &raw };
    var t = Tree.init(&carver, 16);
    var lv = Levels.init(&carver, 16);
    // root(a(b, c(d)), e(f))
    const root = t.push(0, .none, &.{});
    const a = t.push(root, .none, &.{});
    _ = t.push(a, .none, &.{});
    const cc = t.push(a, .none, &.{});
    _ = t.push(cc, .none, &.{});
    t.seal(cc);
    t.seal(a);
    const e = t.push(root, .none, &.{});
    _ = t.push(e, .none, &.{});
    t.seal(e);
    t.seal(root);
    build(&t, &lv);
    try testing.expectEqual(4, lv.count);
    try testing.expectEqualSlices(u32, &.{ 0, 1, 5, 2, 3, 6, 4 }, lv.c.order[0..7]);
    try testing.expectEqualSlices(u32, &.{ 0, 0, 0, 1, 1, 5, 3 }, lv.c.parent[0..7]);
    try testing.expectEqualSlices(u32, &.{ 0, 1, 3, 6, 7 }, lv.c.start[0..5]);

    // Build the cache even at 16 lanes, then reparent row 6 without changing the count.
    while (t.len < W) _ = t.push(root, .none, &.{});
    t.seal(root);
    build(&t, &lv);
    const old_end = lv.c.start[2];
    t.c.parent[6] = root;
    t.c.end[e] = 6;
    t.c.nkids[e] -= 1;
    t.c.nkids[root] += 1;
    build(&t, &lv);
    try testing.expectEqual(old_end + 1, lv.c.start[2]);
    try testing.expectEqualSlices(u32, &.{ 0, 1, 5, 6 }, lv.c.order[0..4]);
    try testing.expectEqualSlices(u32, &.{ 0, 0, 0, 0 }, lv.c.parent[0..4]);
}

test "resolve: coefs.resolveK's sizes and used, and so placeK's positions, bit for bit, on random trees" {
    var raw: [1024 * 1024]u8 align(mem.column_align) = undefined;
    var carver: mem.Carver = .{ .buf = &raw };
    var t = Tree.init(&carver, 1000);
    var k = coefs.Coefs.init(&carver, 1000);
    var lv = Levels.init(&carver, 1000);
    var prng: std.Random.DefaultPrng = .init(0x1e7e1);
    var want: [6][1000]f32 = undefined;
    for (0..200) |iteration| {
        check.randomTree(&t, prng.random(), 1 + prng.random().uintLessThan(u32, t.cap));
        // Exercise fixed levels, including partly filled SIMD tails, mixed with general Y sizing.
        if (iteration % 2 == 0) {
            for (0..t.len) |i| {
                const width: f32 = @floatFromInt(1 + i % 71);
                t.c.min[0][i] = width;
                t.c.max[0][i] = width;
            }
        }
        const n = t.len;
        // Reference: the depth-first passes.
        layout.prepare(&t);
        for ([2]Axis{ .x, .y }, [2]f32{ 1280, 800 }) |axis, vp| {
            layout.fit(&t, axis);
            coefs.coefs(&t, &k, axis);
            coefs.resolveK(&t, &k, axis, vp);
        }
        coefs.placeRows(&t, &k);
        coefs.placeK(&t, &k);
        for (0..2) |a| {
            @memcpy(want[a][0..n], t.c.size[a][0..n]);
            @memcpy(want[2 + a][0..n], t.c.used[a][0..n]);
            @memcpy(want[4 + a][0..n], t.c.pos[a][0..n]);
        }
        var want_cursor: [1000]f32 = undefined;
        @memcpy(want_cursor[0..n], t.c.cursor[0..n]);
        // The level-order resolve from the same inputs.
        layout.prepare(&t);
        for (0..2) |a| {
            @memset(t.c.size[a], std.math.nan(f32));
            @memset(t.c.pos[a], std.math.nan(f32));
        }
        build(&t, &lv);
        for ([2]Axis{ .x, .y }, [2]f32{ 1280, 800 }) |axis, vp| {
            layout.fit(&t, axis);
            resolve(&t, &lv, axis, vp);
        }
        coefs.placeRows(&t, &k);
        coefs.placeK(&t, &k);
        for (0..2) |a| {
            try testing.expectEqualSlices(u32, @ptrCast(want[a][0..n]), @ptrCast(t.c.size[a][0..n]));
            try testing.expectEqualSlices(u32, @ptrCast(want[2 + a][0..n]), @ptrCast(t.c.used[a][0..n]));
            try testing.expectEqualSlices(u32, @ptrCast(want[4 + a][0..n]), @ptrCast(t.c.pos[a][0..n]));
        }
        try testing.expectEqualSlices(u32, @ptrCast(want_cursor[0..n]), @ptrCast(t.c.cursor[0..n]));
    }
}

test "resolve: a tree of long runs gets layout.resolve's sizes and used, bit for bit" {
    var raw: [1024 * 1024]u8 align(mem.column_align) = undefined;
    var carver: mem.Carver = .{ .buf = &raw };
    var t = Tree.init(&carver, 1000);
    var lv = Levels.init(&carver, 1000);
    var prng: std.Random.DefaultPrng = .init(0x1e7e15);
    var want: [4][1000]f32 = undefined;
    const axes = [2]Axis{ .x, .y };
    const viewport = [2]f32{ 1280, 800 };
    for (0..200) |_| {
        check.randomRuns(&t, prng.random(), 1 + prng.random().uintLessThan(u32, t.cap));
        const n = t.len;
        // Reference: row by row.
        layout.prepare(&t);
        for (axes, viewport) |axis, vp| {
            layout.fit(&t, axis);
            layout.resolve(&t, axis, vp);
        }
        const cols = [4][]f32{ t.c.size[0], t.c.size[1], t.c.used[0], t.c.used[1] };
        for (cols, 0..) |col, k| @memcpy(want[k][0..n], col[0..n]);
        // By levels, the vectors of rows next to each other taken as such.
        layout.prepare(&t);
        for (0..2) |a| @memset(t.c.size[a], std.math.nan(f32));
        t.wide = true;
        build(&t, &lv);
        for (axes, viewport) |axis, vp| {
            layout.fit(&t, axis);
            resolve(&t, &lv, axis, vp);
        }
        for (cols, 0..) |col, k| {
            const got: []const u32 = @ptrCast(col[0..n]);
            try testing.expectEqualSlices(u32, @ptrCast(want[k][0..n]), got);
        }
    }
}

test "intrinsic and fixed rows match the general resolve, including non-finite parent geometry" {
    const n = 2 * W + 4;
    var raw: [256 * 1024]u8 align(mem.column_align) = undefined;
    var carver: mem.Carver = .{ .buf = &raw };
    var t = Tree.init(&carver, n);
    var lv = Levels.init(&carver, n);
    const root = t.push(0, .none, &.{ .dir = .x });
    for (1..n) |i| {
        const extent: f32 = @floatFromInt(1 + i % 11);
        _ = t.push(root, .none, if (i % 2 == 0)
            &.{ .size = .{ .px(extent), .fit } }
        else
            &.{ .pad = .{ extent, 0, 0, 0 } });
    }
    t.seal(root);
    build(&t, &lv);

    const Case = struct { viewport: f32, pad: f32 = 0, taken: f32 = 0 };
    for ([_]Case{
        .{ .viewport = 800 },                .{ .viewport = -0.0 },              .{ .viewport = inf },
        .{ .viewport = -inf },               .{ .viewport = std.math.nan(f32) }, .{ .viewport = 800, .pad = -inf },
        .{ .viewport = 800, .taken = -inf },
    }) |case| {
        layout.prepare(&t);
        layout.fit(&t, .x);
        t.c.nat[0][n - 1] = -0.0;
        t.c.pad_lo[0][root] = case.pad;
        t.c.fit[0][root] = case.taken;

        // Compare the same SIMD operations at this target width. Scalar min/max
        // can choose the opposite signed zero on SSE2 for this non-finite input.
        resolveGroups(&t, &lv, .x, case.viewport, false);
        const sizes = t.c.size[0][0..n].*;
        const used = t.c.used[0][0..n].*;
        @memset(t.c.used[0], 0);
        resolve(&t, &lv, .x, case.viewport);
        try testing.expectEqualSlices(u32, @ptrCast(&sizes), @ptrCast(t.c.size[0][0..n]));
        try testing.expectEqualSlices(u32, @ptrCast(&used), @ptrCast(t.c.used[0][0..n]));
    }
}

test "build on a full tree at any lane count" {
    // rows(cap) is cap + 1 at one lane (thumb and riscv32 freestanding), and build clears
    // start[0 .. n + 2].
    var raw: [64 * 1024]u8 align(mem.column_align) = undefined;
    var carver: mem.Carver = .{ .buf = &raw };
    var t = Tree.init(&carver, 15);
    var lv = Levels.init(&carver, 15);
    const root = t.push(0, .none, &.{});
    while (t.len < t.cap) _ = t.push(root, .none, &.{});
    t.seal(root);
    try testing.expect(!t.overflow);
    build(&t, &lv);
}

test "resolve: sizes equal the row-by-row resolve with paddings that are not whole pixels" {
    var raw: [1024 * 1024]u8 align(mem.column_align) = undefined;
    var carver: mem.Carver = .{ .buf = &raw };
    var t = Tree.init(&carver, 1000);
    var lv = Levels.init(&carver, 1000);
    var prng: std.Random.DefaultPrng = .init(0xa0d17);
    var want: [2][1000]f32 = undefined;
    const axes = [2]Axis{ .x, .y };
    const viewport = [2]f32{ 1280, 800 };
    var differing: u32 = 0;
    for (0..200) |_| {
        check.randomTree(&t, prng.random(), 1 + prng.random().uintLessThan(u32, t.cap));
        const n = t.len;
        // A theme's paddings scaled by 1.1: tenths of a pixel.
        for (0..n) |i| inline for (0..2) |a| {
            t.c.pad_lo[a][i] = @as(f32, @floatFromInt(prng.random().uintLessThan(u32, 60))) / 10;
            t.c.pad_hi[a][i] = @as(f32, @floatFromInt(prng.random().uintLessThan(u32, 60))) / 10;
        };
        layout.prepare(&t);
        for (axes, viewport) |axis, vp| {
            layout.fit(&t, axis);
            layout.resolve(&t, axis, vp);
        }
        for (0..2) |a| @memcpy(want[a][0..n], t.c.size[a][0..n]);
        layout.prepare(&t);
        for (0..2) |a| @memset(t.c.size[a], std.math.nan(f32));
        build(&t, &lv);
        for (axes, viewport) |axis, vp| {
            layout.fit(&t, axis);
            resolve(&t, &lv, axis, vp);
        }
        for (0..2) |a| for (want[a][0..n], t.c.size[a][0..n]) |w, g| {
            differing += @intFromBool(@as(u32, @bitCast(w)) != @as(u32, @bitCast(g)));
        };
    }
    try testing.expectEqual(@as(u32, 0), differing);
}
