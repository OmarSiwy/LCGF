//! spanned: the text leaves of a frame drawn in several styles (`Frame.textSpans`). Tier 1.
//!
//! A paragraph with bold, italic and code in it is one text leaf and a list of
//! `protocol.Span`s: from byte `start` of its text on, another `TextStyle` (size, colour,
//! font). The core lays such runs out as `protocol.Styled` rows: `MonoParagraphs` for the
//! bundled font, `stack.styledFont` for a shaper. A frame collects them here, in rows the
//! host carved once (`init`) and handed to the context (`Context.enableSpans`); the host ends
//! the frame with `styled`. A frame past `rows` draws the rest in their base style.

const std = @import("std");
const mem = @import("../core/mem.zig");
const protocol = @import("../text/protocol.zig");
const Paragraph = @import("../text/layout/stack.zig").Paragraph;
const Texts = @import("../core/texts.zig").Texts;

pub const Spanned = struct {
    /// Per styled leaf: its row of `Texts`, its row of `table` and `spans` (itself).
    rows: []u32,
    /// Last frame's `rows` and how many it held: `Frame.reuse` copies no subtree holding one
    /// (`Context.begin` swaps the two).
    prev_rows: []u32,
    prev_len: u32 = 0,
    styles: []u16,
    table: []Paragraph,
    spans: [][]const protocol.Span,
    len: u32 = 0,
    /// A leaf with spans did not fit: drawn in its base style.
    overflow: bool = false,

    pub fn requiredBytes(n: u32) usize {
        var counter: mem.Carver = .{ .buf = null };
        _ = init(&counter, n);
        return counter.off;
    }

    pub fn init(carver: *mem.Carver, n: u32) Spanned {
        std.debug.assert(n > 0);
        std.debug.assert(n <= std.math.maxInt(u16));
        return .{
            .rows = carver.slice(u32, n),
            .prev_rows = carver.slice(u32, n),
            .styles = carver.slice(u16, n),
            .table = carver.slice(Paragraph, n),
            .spans = carver.slice([]const protocol.Span, n),
        };
    }

    /// Starts a frame: this frame's rows become last frame's, and none are collected yet.
    pub fn begin(s: *Spanned) void {
        std.mem.swap([]u32, &s.rows, &s.prev_rows);
        s.prev_len = s.len;
        s.len = 0;
        s.overflow = false;
    }

    /// XORs into `hash`, at the node of each styled leaf, a hash of that leaf's spans: a
    /// span's size, colour, font and decoration are paint inputs of its run that the run's own
    /// hash does not see. `hash` has a row per node; a frame without styled leaves loops 0 times.
    pub fn fold(s: *const Spanned, tx: *const Texts, hash: []u32) void {
        std.debug.assert(s.len <= s.rows.len);
        for (s.rows[0..s.len], s.spans[0..s.len], 0..) |row, spans, at| {
            var h = std.hash.Wyhash.init(3);
            // The leaf's paragraph style too: spacing and alignment move glyphs in the same box.
            hashValue(&h, s.table[s.styles[at]]);
            for (spans) |sp| {
                const inputs = spanInputs(sp);
                h.update(std.mem.asBytes(&inputs));
            }
            hash[tx.c.node[row]] ^= @truncate(h.final());
        }
    }

    /// Text row `row` takes `spans` over its base style; false when there is no room or `row`
    /// does not come after the last.
    pub fn add(s: *Spanned, row: u32, spans: []const protocol.Span) bool {
        // Past `Limits.texts` every leaf has the last row: the later ones are drawn plain.
        if (s.len > 0 and row <= s.rows[s.len - 1]) {
            s.overflow = true;
            return false;
        }
        if (s.len == s.rows.len) {
            s.overflow = true;
            return false;
        }
        const i = s.len;
        s.rows[i] = row;
        s.styles[i] = @intCast(i);
        s.table[i] = .{};
        s.spans[i] = spans;
        s.len += 1;
        return true;
    }

    /// The frame's styled runs, every one with the paragraph `p` (the host's default).
    pub fn styled(s: *Spanned, p: Paragraph) protocol.Styled {
        std.debug.assert(s.len <= s.rows.len);
        @memset(s.table[0..s.len], p);
        return .{
            .rows = s.rows[0..s.len],
            .styles = s.styles[0..s.len],
            .table = s.table[0..s.len],
            .spans = s.spans[0..s.len],
        };
    }

    /// The bundled font over the frame's styled runs (pass it to `Frame.end` as `text`).
    pub fn mono(s: *Spanned) protocol.MonoParagraphs {
        const st = s.styled(.{});
        return .{ .rows = st.rows, .styles = st.styles, .table = st.table, .spans = st.spans };
    }
};

/// Feeds every field of `v` to `h`, padding and unions' unused arms left out: a type with
/// floats, optionals and enums (a `Paragraph`) is not plain bytes.
// tidy: allow-fn(recursion) comptime recursion over a type's fields: it ends at the leaves
// tidy: allow-fn(missing-assertion) the else arm is a compile error for any type it cannot hash
fn hashValue(h: *std.hash.Wyhash, v: anytype) void {
    const T = @TypeOf(v);
    switch (@typeInfo(T)) {
        .void => {},
        .bool => h.update(&.{@intFromBool(v)}),
        .int => h.update(std.mem.asBytes(&v)),
        .float => hashValue(h, @as(@Int(.unsigned, @bitSizeOf(T)), @bitCast(v))),
        .@"enum" => hashValue(h, @backingInt(v)),
        .optional => {
            hashValue(h, v != null);
            if (v) |x| hashValue(h, x);
        },
        .@"struct" => |info| inline for (info.field_names) |name| hashValue(h, @field(v, name)),
        .@"union" => {
            hashValue(h, std.meta.activeTag(v));
            switch (v) {
                inline else => |x| hashValue(h, x),
            }
        },
        else => @compileError("hashValue: unsupported " ++ @typeName(T)),
    }
}

/// A span as plain bytes: `Span` has padding and optionals, which a byte hash cannot read.
const SpanInputs = extern struct {
    start: u32,
    px: f32,
    color: u32,
    font: u32,
    /// wrap, the decoration's three lines and skip_ink, its pattern, and which optionals are set.
    flags: u32,
    deco_color: u32,
    thickness: f32,
    offsets: [3]f32,
};

fn spanInputs(sp: protocol.Span) SpanInputs {
    const d = sp.decoration;
    const bits = [_]bool{
        sp.style.wrap,
        d.underline,
        d.overline,
        d.strike,
        d.skip_ink,
        d.color != null,
        d.thickness != null,
        d.underline_offset != null,
        d.overline_offset != null,
        d.strike_offset != null,
    };
    var flags: u32 = @as(u32, @backingInt(d.pattern)) << bits.len;
    inline for (bits, 0..) |on, k| flags |= @as(u32, @intFromBool(on)) << k;
    std.debug.assert(flags >> 16 == 0);
    return .{
        .start = sp.start,
        .px = sp.style.px,
        .color = sp.style.color.bitsOf(),
        .font = @backingInt(sp.style.font),
        .flags = flags,
        .deco_color = d.color orelse 0,
        .thickness = d.thickness orelse 0,
        .offsets = .{
            d.underline_offset orelse 0,
            d.overline_offset orelse 0,
            d.strike_offset orelse 0,
        },
    };
}

test "add: rows in order, one table row each; past the rows, the base style" {
    var buf: [Spanned.requiredBytes(2)]u8 align(mem.column_align) = undefined;
    var carver: mem.Carver = .{ .buf = &buf };
    var s = Spanned.init(&carver, 2);
    const bold = [_]protocol.Span{.{ .start = 2, .style = .{ .px = 20 } }};
    try std.testing.expect(s.add(1, &bold));
    try std.testing.expect(s.add(4, &.{}));
    try std.testing.expect(!s.add(5, &bold));
    try std.testing.expect(s.overflow);
    const st = s.styled(.{});
    try std.testing.expectEqualSlices(u32, &.{ 1, 4 }, st.rows);
    try std.testing.expectEqualSlices(u16, &.{ 0, 1 }, st.styles);
    try std.testing.expectEqual(@as(usize, 1), st.spans[0].len);
}
