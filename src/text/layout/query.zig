//! Position queries on a laid-out paragraph: index to position (where the caret for a byte
//! offset is drawn) and position to index (which offset a click hits). Tier 0.
//!
//! Both read the columns `lines.place` wrote; nothing is reshaped and nothing is stored. A
//! caret stops at grapheme boundaries (src/text/unicode/grapheme.zig). A cluster covering
//! several graphemes (a ligature such as ffi) shares its advance equally among them, the rule
//! of src/text/shape/cluster.zig, which this applies per line in pixels and with justification.
//!
//! Lines own the offsets from their `start` up to the next line's start. A line ending in a
//! space or newline does not offer its end as a stop (that offset is the next line's start),
//! so a click right of a line lands before its trailing space or newline; a line broken inside
//! a word, and the last line, do. Text hidden by an ellipsis maps to the end of the last line.

const std = @import("std");
const lines_ = @import("lines.zig");
const Graphemes = @import("../unicode/grapheme.zig").Graphemes;

const Rect = @import("../../core/types.zig").Rect;
const Lines = lines_.Lines;
const Glyphs = lines_.Glyphs;

/// A caret stop: a byte offset and the caret's x, px from the paragraph's left edge.
pub const Stop = struct { offset: u32, x: f32 };

/// The caret stops of line `k` in text order (left to right unless `lines.reorder` moved
/// glyphs): the grapheme boundaries of its text, each at the leading edge of the cluster it
/// starts (its left edge, the right edge of a right-to-left one), or a share of the cluster it
/// falls inside; the line's end at the trailing edge of its last cluster. Shaping may give a
/// combining mark its own cluster; the boundary walk skips it, as src/text/shape/cluster.zig
/// does. An iterator over the columns: no scratch.
pub const Stops = struct {
    l: *const Lines,
    g: *const Glyphs,
    text: []const u8,
    k: u32,
    /// Graphemes of the line's text from its start.
    it: Graphemes,
    base: u32,
    /// Byte offset where the line's text ends.
    stop: u32,
    /// Next glyph after the open cluster.
    i: u32,
    /// The open cluster (`cs == ce` when none is left): text range, left edge, width, and 1.0
    /// when it is right to left.
    cs: u32 = 0,
    ce: u32 = 0,
    cx: f32,
    cw: f32 = 0,
    rtl: f32 = 0,
    /// The trailing edge of the last cluster closed.
    tail: f32,
    started: bool = false,
    /// The line's end is still to come.
    final: bool,

    pub fn init(l: *const Lines, g: *const Glyphs, text: []const u8, k: u32) Stops {
        const stop = byteAt(g, text, l.end[k]);
        const base = l.start[k];
        var s: Stops = .{
            .l = l,
            .g = g,
            .text = text,
            .k = k,
            .it = .{ .text = text[base..stop] },
            .base = base,
            .stop = stop,
            .i = l.first[k],
            .cx = l.x[k],
            .tail = l.x[k],
            .final = k + 1 == l.len or l.end[k] == l.ink[k],
        };
        s.open();
        return s;
    }

    /// Opens the cluster at glyph `i`, or none past the line's end.
    fn open(s: *Stops) void {
        const g = s.g;
        const end = s.l.end[s.k];
        s.cw = 0;
        if (s.i >= end) {
            s.cs = s.stop;
            s.ce = s.stop;
            return;
        }
        s.cs = g.cluster[s.i];
        s.rtl = @floatFromInt(g.level[s.i] & 1);
        const extra = s.l.extra[s.k];
        var left = std.math.inf(f32);
        while (s.i < end and g.cluster[s.i] == s.cs) : (s.i += 1) {
            left = @min(left, g.x[s.i]);
            s.cw += g.advance[s.i] + extra * @as(f32, @floatFromInt(@intFromBool(lines_.isSpace(s.text, g.cluster[s.i]))));
        }
        s.cx = s.l.x[s.k] + left;
        s.ce = byteAt(g, s.text, s.i);
    }

    pub fn next(s: *Stops) ?Stop {
        if (!s.started) {
            s.started = true;
            return .{ .offset = s.base, .x = s.cx + s.cw * s.rtl };
        }
        const b = if (s.it.next()) |e| s.base + @as(u32, @intCast(e)) else s.stop;
        // Move past the clusters that end at or before this boundary.
        while (s.cs < s.ce and s.ce <= b) {
            s.tail = s.cx + s.cw * (1 - s.rtl);
            s.open();
        }
        if (b >= s.stop) {
            if (!s.final) return null;
            s.final = false;
            return .{ .offset = s.stop, .x = s.tail };
        }
        if (b == s.cs) return .{ .offset = b, .x = s.cx + s.cw * s.rtl };
        // Inside a cluster of several graphemes: an equal share of its width per grapheme,
        // from its leading edge.
        const before = graphemes(s.text[s.cs..b]);
        const all = graphemes(s.text[s.cs..s.ce]);
        return .{ .offset = b, .x = s.cx + s.cw * (s.rtl + (1 - 2 * s.rtl) * before / all) };
    }
};

fn graphemes(text: []const u8) f32 {
    var it: Graphemes = .{ .text = text };
    var n: f32 = 0;
    while (it.next()) |_| n += 1;
    return @max(n, 1);
}

/// The byte offset where glyph `i` starts: its cluster, or the end of the text past the last.
fn byteAt(g: *const Glyphs, text: []const u8, i: u32) u32 {
    return if (i < g.len) g.cluster[i] else @intCast(text.len);
}

/// Where the caret goes: x, and the line's top, baseline and height (px from the paragraph's
/// top left), and the line.
pub const Caret = struct { x: f32, top: f32, baseline: f32, height: f32, line: u32 };

/// The caret for byte offset `index`: on the last line starting at or before it, at the last
/// stop at or before it (an offset inside a grapheme snaps back to its start).
pub fn caret(l: *const Lines, g: *const Glyphs, text: []const u8, index: u32) Caret {
    std.debug.assert(l.len > 0);
    var n: u32 = 0;
    for (l.start[0..l.len]) |st| n += @intFromBool(st <= index);
    const k = @max(n, 1) - 1;
    var s: Stops = .init(l, g, text, k);
    var x = l.x[k];
    while (s.next()) |stop| {
        if (stop.offset > index) break;
        x = stop.x;
    }
    return .{ .x = x, .top = l.top[k], .baseline = l.baseline[k], .height = l.height[k], .line = k };
}

/// The byte offset a click at (`x`, `y`) hits, px from the paragraph's top left: on the line
/// whose band holds `y` (the first above the paragraph, the last below it), the stop nearest
/// to `x`, the earlier on a tie.
pub fn hit(l: *const Lines, g: *const Glyphs, text: []const u8, x: f32, y: f32) u32 {
    std.debug.assert(l.len > 0);
    var n: u32 = 0;
    for (l.top[0..l.len]) |t| n += @intFromBool(t <= y);
    const k = @max(n, 1) - 1;
    var s: Stops = .init(l, g, text, k);
    var best: u32 = l.start[k];
    var dist = std.math.inf(f32);
    while (s.next()) |stop| {
        const d = @abs(stop.x - x);
        best = if (d < dist) stop.offset else best;
        dist = @min(d, dist);
    }
    return best;
}

/// The text from byte `from` to `to` (grapheme boundaries) as rectangles to highlight, px from
/// the paragraph's top left: one per run of selected glyphs at one bidi level on each line, so
/// a selection across a change of direction covers on screen only what it selects. Clusters
/// of several graphemes are shared as the caret shares them. Fills `out` from row 0 and
/// returns the number written, at most `out.len`.
pub fn selection(l: *const Lines, g: *const Glyphs, text: []const u8, from: u32, to: u32, out: []Rect) u32 {
    var n: u32 = 0;
    for (0..l.len) |k| {
        var open = false; // out[n] is this line's run being extended
        var level: u8 = 0;
        var i = l.first[k];
        while (i < l.end[k]) {
            // The cluster at i: its glyphs, text range, left edge and width.
            const cs = g.cluster[i];
            const rtl: f32 = @floatFromInt(g.level[i] & 1);
            var left = std.math.inf(f32);
            var w: f32 = 0;
            const lv = g.level[i];
            while (i < l.end[k] and g.cluster[i] == cs) : (i += 1) {
                left = @min(left, g.x[i]);
                w += g.advance[i] + l.extra[k] * @as(f32, @floatFromInt(@intFromBool(lines_.isSpace(text, g.cluster[i]))));
            }
            const ce = byteAt(g, text, i);
            const a = @max(cs, from);
            const b = @min(ce, to);
            if (a >= b) continue;
            // The selected share of the cluster, from its leading edge.
            const all = graphemes(text[cs..ce]);
            const f0 = if (a == cs) 0 else graphemes(text[cs..a]) / all;
            const f1 = if (b == ce) 1 else graphemes(text[cs..b]) / all;
            const x0 = l.x[k] + left + w * (rtl + (1 - 2 * rtl) * f0);
            const x1 = l.x[k] + left + w * (rtl + (1 - 2 * rtl) * f1);
            if (open and lv == level) {
                out[n - 1].x0 = @min(out[n - 1].x0, @min(x0, x1));
                out[n - 1].x1 = @max(out[n - 1].x1, @max(x0, x1));
                continue;
            }
            if (n == out.len) return n;
            out[n] = .{ .x0 = @min(x0, x1), .y0 = l.top[k], .x1 = @max(x0, x1), .y1 = l.top[k] + l.height[k] };
            n += 1;
            open = true;
            level = lv;
        }
    }
    return n;
}

// ---------------------------------------------------------------------------------------------

const testing = std.testing;
const golden = @import("golden.zig");

test "caret and hit on fixed glyphs: lines own their offsets, hanging spaces are not stops" {
    var t: golden.Para = .{};
    const text = "ab cd\nef";
    t.fixed(text, 10);
    try lines_.breakLines(&t.g, text, 25, &t.l);
    // "ab " | "cd\n" | "ef"
    try testing.expectEqual(3, t.l.len);
    lines_.place(&t.l, &t.g, text, &.{.{ .ascent = 8, .descent = 2 }}, .{ .width = 25 });
    const want_x = [_]f32{ 0, 10, 20, 0, 10, 20, 0, 10, 20 };
    const want_line = [_]u32{ 0, 0, 0, 1, 1, 1, 2, 2, 2 };
    for (0..text.len + 1) |i| {
        const c = caret(&t.l, &t.g, text, @intCast(i));
        try testing.expectEqual(want_x[i], c.x);
        try testing.expectEqual(want_line[i], c.line);
        try testing.expectEqual(@as(f32, @floatFromInt(want_line[i] * 10)), c.top);
    }
    // Every stop is hit at its own x; right of "ab " lands before the space, right of "cd\n"
    // before the newline, right of the last line at the end.
    try testing.expectEqual(1, hit(&t.l, &t.g, text, 9, 5));
    try testing.expectEqual(2, hit(&t.l, &t.g, text, 100, 5));
    try testing.expectEqual(5, hit(&t.l, &t.g, text, 100, 15));
    try testing.expectEqual(8, hit(&t.l, &t.g, text, 100, 25));
    try testing.expectEqual(0, hit(&t.l, &t.g, text, -5, -5));
    try testing.expectEqual(6, hit(&t.l, &t.g, text, 4, 1000));
    // A tie goes to the earlier stop.
    try testing.expectEqual(6, hit(&t.l, &t.g, text, 5, 25));
}

test "caret inside a ligature takes an equal share; hit inverts caret at every stop" {
    const shapers = [_]@import("../shape/shape.zig").Shaper{.init(try @import("../font/opentype.zig").Face.parse(golden.font, 0))};
    var t: golden.Para = .{};
    t.bind();
    const text = "office";
    _ = try t.s.push(0, 0, 20, 0);
    try t.shaped(&shapers, text);
    // o, ffi (one glyph, cluster 1), c, e.
    try testing.expectEqual(4, t.g.len);
    try testing.expectEqualSlices(u32, &.{ 0, 1, 4, 5 }, t.g.cluster[0..4]);
    try lines_.breakLines(&t.g, text, 1000, &t.l);
    lines_.place(&t.l, &t.g, text, &.{lines_.Metrics.of(&shapers[0].face, 20)}, .{});
    const ffi = t.g.advance[1];
    const o = t.g.advance[0];
    try testing.expectApproxEqAbs(o + ffi / 3, caret(&t.l, &t.g, text, 2).x, 1e-4);
    try testing.expectApproxEqAbs(o + 2 * ffi / 3, caret(&t.l, &t.g, text, 3).x, 1e-4);
    for (0..text.len + 1) |i| {
        const c = caret(&t.l, &t.g, text, @intCast(i));
        try testing.expectEqual(@as(u32, @intCast(i)), hit(&t.l, &t.g, text, c.x, c.top + 1));
    }
}

test "golden: carets at every offset match the reference" {
    try golden.expectScene(.carets);
}

test "selection: one rectangle per direction run on each line" {
    const mem = @import("../../core/mem.zig");
    var raw: [8192]u8 align(mem.column_align) = undefined;
    var carver: mem.Carver = .{ .buf = &raw };
    const bs = carver.columns(lines_.BidiScratch, 32);
    const m: lines_.Metrics = .{ .ascent = 8, .descent = 2 };
    var t: golden.Para = .{};
    // "ab אבג" shows as "ab גבא". Selecting "b אב" covers "b " on the left and "בא" on the
    // right, not the gimel between them.
    const text = "ab \u{5D0}\u{5D1}\u{5D2}";
    t.fixed(text, 10);
    try lines_.breakLines(&t.g, text, 1000, &t.l);
    lines_.place(&t.l, &t.g, text, &.{m}, .{});
    try lines_.reorder(&t.l, &t.g, text, .{}, bs);
    var out: [4]Rect = undefined;
    try testing.expectEqual(2, selection(&t.l, &t.g, text, 1, 7, &out));
    try testing.expectEqual(Rect{ .x0 = 10, .y0 = 0, .x1 = 30, .y1 = 10 }, out[0]);
    try testing.expectEqual(Rect{ .x0 = 40, .y0 = 0, .x1 = 60, .y1 = 10 }, out[1]);
    // Over two lines, "ab " | "cd": a rectangle on each. Nothing selected: none. Too few rows:
    // the first ones.
    t.fixed("ab cd", 10);
    try lines_.breakLines(&t.g, "ab cd", 25, &t.l);
    lines_.place(&t.l, &t.g, "ab cd", &.{m}, .{});
    try testing.expectEqual(2, selection(&t.l, &t.g, "ab cd", 1, 4, &out));
    try testing.expectEqual(Rect{ .x0 = 10, .y0 = 0, .x1 = 30, .y1 = 10 }, out[0]);
    try testing.expectEqual(Rect{ .x0 = 0, .y0 = 10, .x1 = 10, .y1 = 20 }, out[1]);
    try testing.expectEqual(0, selection(&t.l, &t.g, "ab cd", 2, 2, &out));
    try testing.expectEqual(1, selection(&t.l, &t.g, "ab cd", 1, 4, out[0..1]));
}

test "selection: part of a ligature is its share of the glyph" {
    const shapers = [_]@import("../shape/shape.zig").Shaper{.init(try @import("../font/opentype.zig").Face.parse(golden.font, 0))};
    var t: golden.Para = .{};
    t.bind();
    const text = "office";
    _ = try t.s.push(0, 0, 20, 0);
    try t.shaped(&shapers, text);
    try lines_.breakLines(&t.g, text, 1000, &t.l);
    lines_.place(&t.l, &t.g, text, &.{lines_.Metrics.of(&shapers[0].face, 20)}, .{});
    var out: [2]Rect = undefined;
    try testing.expectEqual(1, selection(&t.l, &t.g, text, 2, 5, &out));
    try testing.expectApproxEqAbs(caret(&t.l, &t.g, text, 2).x, out[0].x0, 1e-4);
    try testing.expectApproxEqAbs(caret(&t.l, &t.g, text, 5).x, out[0].x1, 1e-4);
}

test "fuzz: hostile bytes through break, ellipsize, place, reorder and the queries" {
    const mem = @import("../../core/mem.zig");
    var raw: [32 * 1024]u8 align(mem.column_align) = undefined;
    var carver: mem.Carver = .{ .buf = &raw };
    const s = carver.columns(lines_.BidiScratch, 64);
    var prng = std.Random.DefaultPrng.init(1);
    const r = prng.random();
    var t: golden.Para = .{};
    const pool = [_][]const u8{
        "a",            "b",        " ",        "\n",       "\r",        "\r\n",     "\t",
        "\x00",         "\xff",     "\xc3",     "\xe2\x82", "\x80",      "\xc0\x80", "\xed\xa0\x80",
        "\xf4\x90\x80", "\u{301}",  "\u{5d0}",  "\u{627}",  "\u{1F1E6}", "\u{200d}", "\u{1F468}",
        "\u{2028}",     "\u{202e}", "\u{0915}", "\u{094d}", "\u{a0}",    "\u{ad}",   "\u{feff}",
    };
    const widths = [_]f32{ 0, -5, 15, 35, 1000, std.math.inf(f32), std.math.nan(f32) };
    var rects: [8]Rect = undefined;
    for (0..30_000) |round| {
        var bytes: [40]u8 = undefined;
        var n: usize = 0;
        for (0..r.uintLessThan(u32, 14)) |_| {
            const piece = pool[r.uintLessThan(usize, pool.len)];
            if (n + piece.len > 28) break;
            @memcpy(bytes[n..][0..piece.len], piece);
            n += piece.len;
        }
        const text = bytes[0..n];
        errdefer std.debug.print("query fuzz: round {d}, text {x}\n", .{ round, text });
        t.fixed(text, 10);
        lines_.graphemeClusters(&t.g, text);
        const width = widths[r.uintLessThan(usize, widths.len)];
        const flow: lines_.Flow = .{
            .wrap = r.enumValue(lines_.Flow.Wrap),
            .tab_width = if (r.boolean()) 0 else 25,
        };
        if (r.boolean()) lines_.spacing(&t.g, text, if (r.boolean()) -30 else 2, 3);
        lines_.breakFlow(&t.g, text, width, &t.l, flow) catch continue;
        try testing.expect(t.l.len >= 1);
        if (r.boolean()) lines_.ellipsize(&t.l, &t.g, text, width, r.uintLessThan(u32, 4), 12);
        for (0..t.l.len) |k| {
            try testing.expect(t.l.first[k] <= t.l.ink[k]);
            try testing.expect(t.l.ink[k] <= t.l.end[k]);
            try testing.expect(t.l.end[k] <= t.g.len);
            try testing.expect(t.l.start[k] <= text.len);
        }
        const a: lines_.Align = .{
            .width = width,
            .factor = if (r.boolean()) 0 else 0.5,
            .justify = r.boolean(),
            .direction = r.enumValue(@import("../unicode/bidi.zig").Direction),
        };
        lines_.place(&t.l, &t.g, text, &.{.{ .ascent = 8, .descent = 2 }}, a);
        if (r.boolean()) lines_.reorder(&t.l, &t.g, text, a, s) catch continue;
        for (0..text.len + 3) |i| {
            const c = caret(&t.l, &t.g, text, @intCast(i));
            try testing.expect(c.line < t.l.len);
            try testing.expect(!std.math.isNan(c.x));
        }
        for ([_]f32{ -3, 4, 16, 500 }) |x| for ([_]f32{ -1, 5, 15, 900 }) |y| {
            const h = hit(&t.l, &t.g, text, x, y);
            try testing.expect(h <= text.len);
            // A stop is a grapheme boundary of the text.
            var it: Graphemes = .{ .text = text };
            var boundary = h == 0;
            while (it.next()) |e| boundary = boundary or e == h;
            try testing.expect(boundary);
        };
        const from = r.uintAtMost(u32, @intCast(text.len + 1));
        const to = r.uintAtMost(u32, @intCast(text.len + 1));
        const count = selection(&t.l, &t.g, text, from, to, &rects);
        try testing.expect(count <= rects.len);
        for (rects[0..count]) |q| try testing.expect(q.x0 <= q.x1);
    }
}
