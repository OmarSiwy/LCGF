//! Layout animation (tier 0): a node whose laid-out position changes between frames slides there
//! on a spring instead of jumping. The springs live in `Anims`, keyed by the node's id; the start
//! of a slide is where the node was shown last frame (its rect in the previous tree, as
//! `Frame.lastRect` reads it). `apply` runs between `layout.place` and `layout.finalize` and
//! moves each registered subtree by (shown - laid out), so finalize derives rects, clips and
//! visibility from the shown position and hit testing matches what is drawn.

const mem = @import("../core/mem.zig");
const simd = @import("../core/simd.zig");
const types = @import("../core/types.zig");
const Tree = @import("../core/tree.zig").Tree;
const anims = @import("anims.zig");
const Anims = anims.Anims;
const Spring = anims.Spring;
const Id = types.Id;
const none = types.none;

/// The nodes asked to animate their layout this frame. Emptied by the frame's `begin`.
pub const Flips = struct {
    len: u32 = 0,
    cap: u32,
    c: Columns,
    overflow: bool = false,
    /// The `node` column of the previous frame's registrations, `last_len` of them: rows of
    /// the previous tree, which `Frame.reuse` checks a subtree against (`remember`).
    last: []u32,
    last_len: u32 = 0,

    pub const Columns = struct {
        node: []u32,
        id: []u32,
        stiffness: []f32,
        damping: []f32,
        /// Shown minus laid-out position, written by `apply`.
        delta: [2][]f32,
        /// How far `apply` moves the node's own rows: `delta` less its nearest registered
        /// ancestor's, which already moves them.
        shift: [2][]f32,
    };

    pub fn init(carver: *mem.Carver, cap: u32) Flips {
        return .{
            .cap = cap,
            .c = carver.columns(Columns, simd.rows(cap)),
            .last = carver.slice(u32, simd.rows(cap)),
        };
    }

    /// Checked registration. A failed row stays at its settled layout without replacing an
    /// already registered subtree. Its ID must be stable across frames.
    pub fn reserve(fl: *Flips, node: u32, id: Id, spring: Spring) error{NoSpace}!void {
        if (fl.len == fl.cap) {
            fl.overflow = true;
            return error.NoSpace;
        }
        const k = fl.len;
        fl.c.node[k] = node;
        fl.c.id[k] = @backingInt(id);
        fl.c.stiffness[k] = spring.stiffness;
        fl.c.damping[k] = spring.damping;
        fl.len = k + 1;
    }

    /// Keeps this frame's registered rows as the previous frame's, before `begin` empties the
    /// table.
    pub fn remember(fl: *Flips) void {
        @memcpy(fl.last[0..fl.len], fl.c.node[0..fl.len]);
        fl.last_len = fl.len;
    }

    /// SIMD. Whether any row of the previous frame's registrations is in [a, a + count).
    pub fn lastIn(fl: *const Flips, a: u32, count: u32) bool {
        var any: simd.B = @splat(false);
        var i: usize = 0;
        while (i < simd.padded(fl.last_len)) : (i += simd.lanes) {
            const live = simd.iota + simd.u(@intCast(i)) < simd.u(fl.last_len);
            any |= live & ((simd.loadU(fl.last, i) -% simd.u(a)) < simd.u(count));
        }
        return @reduce(.Or, any);
    }

    /// Compatibility operation; failed registration is ignored and observable in overflow.
    pub fn add(fl: *Flips, node: u32, id: Id, spring: Spring) void {
        fl.reserve(node, id, spring) catch {};
    }
};

/// Moves every registered subtree of `t` (positions laid out by `place`) to where its springs
/// show it, and points the springs at the new layout. A node new to the springs starts at its
/// rect in `prev` if it was there, else at its laid-out position (no slide on first
/// appearance). Returns how far any node is from its layout, for `Context.motion`. Two springs
/// per node, ids `id.with(0)` (x) and `id.with(1)` (y); size changes are not animated.
pub fn apply(t: *Tree, prev: *const Tree, fl: *Flips, an: *Anims, frame: u32) f32 {
    const pos = t.c.pos;
    const end = t.c.end;
    const c = &fl.c;
    var moving: f32 = 0;
    // Every offset first, from the unshifted layout: a registered node inside another must
    // not read its parent's shift as its own layout.
    for (0..fl.len) |k| {
        const n = c.node[k];
        const id: Id = @fromBackingInt(c.id[k]);
        const was = prev.find(id);
        const row = @min(was, prev.cap - 1);
        const known = [2]u32{
            simd.find(an.c.id, an.len, @backingInt(id.with(0))),
            simd.find(an.c.id, an.len, @backingInt(id.with(1))),
        };
        // Reserve both axes atomically. A half-registered layout transition would spend
        // capacity on an invisible row and move only one axis; exhaustion instead settles
        // the complete node and never changes another control's spring.
        const needed: u32 = @as(u32, @intFromBool(known[0] == none)) + @as(u32, @intFromBool(known[1] == none));
        if (needed > an.cap - an.len) {
            an.overflow = true;
            c.delta[0][k] = 0;
            c.delta[1][k] = 0;
            continue;
        }
        inline for (0..2) |a| {
            const target = pos[a][n];
            const key = id.with(a);
            // Room was checked above, and `known` is still current: placing axis 0 does not
            // add axis 1's id.
            const i = an.place(@backingInt(key), target, known[a]);
            // A spring new this frame for a node shown last frame starts at the shown rect.
            // Select the row to write, not the value (a value select re-branches on Zig 0.18;
            // docs/CHECKS.md): otherwise the rect goes to the spare row no pass reads.
            const restart = simd.andB(known[a] == none, was != none);
            an.c.x[simd.selU(restart, i, @intCast(an.c.x.len - 1))] = prev.c.rect[a][row];
            an.c.target[i] = target;
            an.c.stiffness[i] = c.stiffness[k];
            an.c.damping[i] = c.damping[k];
            an.c.seen[i] = frame;
            c.delta[a][k] = an.c.x[i] - target;
            moving = @max(moving, @abs(c.delta[a][k]));
        }
    }
    // A registered node's delta is from absolute positions, so it already holds its registered
    // ancestor's slide, which the shift below applies to its rows too: take the nearest
    // registered ancestor's delta off (the sum down a chain is then each node's own delta).
    for (0..fl.len) |j| {
        const n = c.node[j];
        // The nearest registered ancestor: the largest (node, row) among those around `n`, kept
        // as that key plus one, so 0 means none. Max and masks only: a select of an index or a
        // loaded delta became a branch.
        var near: u64 = 0;
        for (0..fl.len) |k| {
            const inside = simd.andB(c.node[k] < n, n < end[c.node[k]]);
            const key = ((@as(u64, c.node[k]) << 32) | k) + 1;
            near = @max(near, key & (0 -% @as(u64, @intFromBool(inside))));
        }
        const best: u32 = @min(@as(u32, @truncate(near -% 1)), fl.len - 1);
        // 1.0 when an ancestor was found, else 0.0, as a bit pattern.
        const keep: f32 = @bitCast(@as(u32, 0x3f800000) & (0 -% @as(u32, @intCast(@min(near, 1)))));
        inline for (0..2) |a| c.shift[a][j] = c.delta[a][j] - c.delta[a][best] * keep;
    }
    for (0..fl.len) |k| {
        const n = c.node[k];
        inline for (0..2) |a| {
            const d = c.shift[a][k];
            for (pos[a][n..end[n]]) |*v| v.* += d;
        }
    }
    return moving;
}

test "apply: a node that animates its layout inside another that does moves once" {
    const std = @import("std");
    const Context = @import("../runtime/context.zig").Context;
    const Input = @import("../core/input.zig").Input;
    const limits: @import("../runtime/context.zig").Limits = .{
        .nodes = 16,
        .texts = 1,
        .customs = 1,
        .strings = 16,
        .depth = 6,
    };
    const S = struct {
        var buffer: [Context.requiredBytes(limits)]u8 align(mem.column_align) = undefined;
    };
    var ctx = try Context.init(&S.buffer, limits);
    const in: Input = .{ .viewport = .{ 200, 400 }, .dt = 1.0 / 60.0 };
    for ([_]f32{ 10, 10, 50, 50, 50 }) |top| {
        var f = ctx.begin(&in);
        _ = f.leaf(.none, .{ .size = .{ .fill, .px(top) } });
        const card = f.open(.from("card"), .{ .size = .{ .px(100), .px(60) }, .pad = @splat(5) });
        f.animateLayout(card, .{});
        const item = f.leaf(.from("item"), .{ .size = .{ .px(20), .px(20) } });
        f.animateLayout(item, .{});
        f.close();
        const out = f.end(.{});
        // The item is 5 px (the padding) below the card's top in every frame of the slide.
        const gap = out.tree.rect(item.ix()).y0 - out.tree.rect(card.ix()).y0;
        try std.testing.expectEqual(@as(f32, 5), gap);
    }
}
