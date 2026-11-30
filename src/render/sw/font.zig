//! The bundled bitmap font for the software renderer: DejaVu Sans Mono at 14 px (the examples'
//! atlas, src/example/font/, under its LICENSE.txt), repacked into `Mono`'s 16 x 16
//! byte-indexed grid, so the glyph quads `Mono.quads` makes sample it as they are. A shell
//! draws real text with it when the image is bound as its glyph texture (`lcgf_app` does this
//! for the software shells). A byte is a cell: printable ASCII, then Windows-1252's characters
//! at their bytes and the infinity sign at 0x81 (`Mono.encode` writes UTF-8 text in these
//! bytes); a control byte, or one of the few with no character, is blank, so a tab or a newline
//! in a line of text is a space. Tier 0.
//!
//! Sizes: the face was baked at `bake_px` (14 px in device pixels). There a glyph is its whole
//! cell, drawn 1:1 at a whole device pixel; at any other size it keeps `Mono`'s layout rect and
//! its coverage is blended from 2 x 2 texels of its own cell with integer weights (`mono`,
//! `Mono.fitBitmap`), the same on every back end. Layout metrics never change.
//!
//! Contents: `bake_px`, `mono`, `width`, `height`, `image`, `images`, `texture`,
//! `glyphs(d, quads, first, count) iface.Glyphs`.

const std = @import("std");
const sw = @import("sw.zig");
const iface = @import("../iface.zig");
const draw_list = @import("../../draw/draw_list.zig");
const DrawList = draw_list.DrawList;
const Quad = draw_list.Quad;
const Mono = @import("../../text/protocol.zig").Mono;
const Texture = @import("../../core/types.zig").Texture;

const cell_w = 9;
const cell_h = 18;
/// The size, in pixels, the face was baked at: drawn at it, a glyph is its cell, 1:1.
pub const bake_px = 14;
const source_columns = 16;
/// Rows of sixteen cells in the source, from the space on: bytes 32 to 255.
const source_rows = 14;
const source: *const [source_columns * cell_w * source_rows * cell_h]u8 = @embedFile("../../example/font/mono.a8");

/// `Mono` for this atlas: at `bake_px` (in device pixels) a glyph is its cell, unscaled, at a
/// whole device pixel; at any other size the 4-tap integer blend samples it (`Mono.fitBitmap`).
pub const mono: Mono = .{ .bitmap = .{ .px = bake_px, .cell = .{ cell_w, cell_h } } };

pub const width = 16 * cell_w;
pub const height = 16 * cell_h;

/// Coverage, one byte a texel (`sw.Image.alpha8`): a quarter of the bytes of RGBA.
const alpha: [width * height]u8 = blk: {
    @setEvalBranchQuota(20 * width * height);
    var out: [width * height]u8 = undefined;
    for (0..256) |b| {
        // A control byte shows the space's cell, which is blank.
        const index = (if (b >= 32) b else ' ') - 32;
        const sx = (index % source_columns) * cell_w;
        const sy = (index / source_columns) * cell_h;
        const dx = (b % 16) * cell_w;
        const dy = (b / 16) * cell_h;
        for (0..cell_h) |y| for (0..cell_w) |x| {
            out[(dy + y) * width + dx + x] = source[(sy + y) * source_columns * cell_w + sx + x];
        };
    }
    break :blk out;
};

pub const image: sw.Image = .{ .alpha8 = &alpha, .width = width, .height = height };

/// The images of a host that brings none: the white texture, then the font as `texture`.
pub const images = [_]sw.Image{ .white, image };
/// The font's texture in `images`.
pub const texture: Texture = @fromBackingInt(1);

/// The `params` of a quad whose glyph is blended, or all zero (nearest) when it is too small,
/// too large or too far out for the integer arithmetic (render/shaders/quad.wgsl
/// `glyph_axis`): y holds the texels per device pixel along x and y, each a 16-bit fraction
/// of 2^-11; z and w the quad's left and top edge in 64ths of a device pixel plus 2^20.
/// With P = 64 X + 32 - edge for device pixel X, the sampling position in 2^-17 texels is
/// P * texels_per_pixel, and the weights and taps follow from its integer and 8-bit fraction.
fn blendParams(rect: [4]f32, scale: f32, cell: [2]u16) [4]f32 {
    // Whole numbers, no floating point past the conversion: every f32 here is a multiple of
    // 2^-32 (its ulp is above that from 2^-9 up), so it converts exactly, and the products
    // are exact in 128 bits where f64 would pull the soft-float library into a small image.
    const limit = 16000;
    std.debug.assert(cell[0] > 0);
    std.debug.assert(cell[1] > 0);
    if (!(scale > 0 and scale < 1000)) return @splat(0);
    for (rect) |v| if (!(@abs(v) < limit)) return @splat(0);
    const k = fixed(scale);
    var words: [4]u32 = .{ 0, 0, 0, 0 };
    for (0..2) |a| {
        const lo = fixed(rect[a]);
        // Device pixels in 2^-64: the edge, and the size, which must be 2 to 480.
        const edge = @as(i128, lo) * k;
        const size = @as(i128, fixed(rect[a + 2]) - lo) * k;
        const reach = @as(i128, limit) << 64;
        if (!(size >= 2 << 64 and size <= 480 << 64 and @abs(edge) < reach)) return @splat(0);
        // The edge in 64ths of a pixel, rounded down; texels per pixel in 2^-11, rounded.
        const at: i64 = @intCast((edge >> 58) + (1 << 20));
        const px: i64 = @intCast(size >> 32);
        const rate: u64 = @intCast(@divFloor((@as(i64, cell[a]) << 43) + (px >> 1), px));
        if (rate >= 1 << 16) return @splat(0);
        words[1] |= @as(u32, @intCast(rate)) << @intCast(16 * a);
        words[2 + a] = @intCast(at);
    }
    return @bitCast(words);
}

/// `x` in units of 2^-32, truncated.
fn fixed(x: f32) i64 {
    return @intFromFloat(x * 4294967296.0);
}

/// The quads of `Mono.quads` that are not at the baked size (their rect is not the whole cell in
/// device pixels) get the 4-tap blend: `blendParams` into their `params`. A plain loop over the
/// glyphs `glyphs` just made; a transformed quad or one in a rounded clip is left nearest, as
/// `Mono.fitBitmap` leaves it. This module is the only place the blend's arithmetic is, so a
/// build that never uses the bundled font links none of it.
fn blendOffSize(quads: []Quad, scale: f32) void {
    std.debug.assert(scale == scale);
    for (quads) |*q| {
        const upright = std.mem.eql(f32, &q.xform, &.{ 1, 0, 0, 1, 0, 0 });
        var square = true;
        for (q.clip_radii) |r| square = square and !(r > 0);
        const wide = (q.rect[2] - q.rect[0]) * scale;
        const high = (q.rect[3] - q.rect[1]) * scale;
        const near_w = @abs(wide - cell_w) <= 1e-3 * cell_w;
        const native = near_w and @abs(high - cell_h) <= 1e-3 * cell_h;
        const cell: [2]u16 = .{ cell_w, cell_h };
        if (upright and square and !native) q.params = blendParams(q.rect, scale, cell);
    }
}

/// The glyph quads of `d`'s text runs in this font (`Mono.quads`), written into `quads`, with
/// each run's `first` and `count` (at least `d.run_len` rows each), sampling `texture`. A host
/// whose images put the font elsewhere sets the result's `texture`. Glyphs past `quads.len`
/// are dropped, as `Mono.quads` drops them.
pub fn glyphs(d: *const DrawList, quads: []Quad, first: []u32, count: []u32) iface.Glyphs {
    const n = mono.quads(d, quads, .{ .first = first, .count = count });
    blendOffSize(quads[0..n], d.scale);
    return .{ .quads = quads[0..n], .first = first, .count = count, .texture = texture };
}

test "glyphs: a quad per byte of a run, sampling the font" {
    var runs = [_]draw_list.TextRun{.{
        .rect = .{ 0, 0, 100, 20 },
        .clip = .{ 0, 0, 100, 20 },
        .start = 0,
        .bytes = 2,
        .px = 10,
        .color = 0xffffffff,
        .font = 0,
    }};
    var d: DrawList = undefined;
    d.runs = &runs;
    d.run_len = 1;
    d.scale = 1;
    d.strings = "AB";
    var quads: [4]Quad = undefined;
    var first: [1]u32 = undefined;
    var count: [1]u32 = undefined;
    const g = glyphs(&d, &quads, &first, &count);
    try std.testing.expectEqual(2, g.quads.len);
    try std.testing.expectEqual([2]u32{ 0, 2 }, g.span(0));
    try std.testing.expectEqual(image.alpha8.ptr, images[@backingInt(g.texture)].alpha8.ptr);
}

test "encode: the symbols a UI uses come out as cells with ink, none as '?'" {
    var buf: [16]u8 = undefined;
    const text = "\u{b5}\u{3a9}\u{b1}\u{b0}\u{2026}\u{2192}\u{2264}\u{2265}\u{d7}";
    const bytes = Mono.encode(text, &buf);
    try std.testing.expectEqual(9, bytes.len);
    for (bytes) |b| {
        try std.testing.expect(b != '?');
        var ink: u32 = 0;
        for (0..cell_h) |y| for (0..cell_w) |x| {
            ink += alpha[((b / 16) * cell_h + y) * width + (b % 16) * cell_w + x];
        };
        try std.testing.expect(ink > 0);
    }
}

/// `text` in white at `px` on black, run box at (10, 4), drawn by sw at `scale`; the red channel
/// of the 64 x 32 picture is the coverage.
fn drawText(text: []const u8, px: f32, scale: f32, out: *[64 * 32]u8) !void {
    var runs = [_]draw_list.TextRun{.{
        .rect = .{ 10, 4, 60, 28 },
        .clip = .{ 0, 0, 64, 32 },
        .start = 0,
        .bytes = @intCast(text.len),
        .px = px,
        .color = 0xffffffff,
        .font = 0,
    }};
    var d: DrawList = undefined;
    d.runs = &runs;
    d.run_len = 1;
    d.scale = scale;
    d.strings = text;
    var quads: [8]Quad = undefined;
    var first: [1]u32 = undefined;
    var count: [1]u32 = undefined;
    const g = glyphs(&d, &quads, &first, &count);
    var pixels: [sw.Framebuffer.len(64, 32)]u32 = undefined;
    var fb: sw.Framebuffer = .init(&pixels, 64, 32, .rgba8);
    fb.fill(fb.all(), .black);
    const s: sw.Software = .{ .quads = g.quads, .glyphs = g, .images = &images, .scale = scale };
    s.drawGlyphSpan(.{ .fb = &fb, .scissor = fb.all() }, g.span(0));
    for (0..32) |y| for (0..64) |x| {
        out[y * 64 + x] = fb.at(@intCast(x), @intCast(y)).r;
    };
    try std.testing.expect(g.quads.len == text.len);
}

test "bake size: a glyph is its cell, each texel once, at the layout position rounded" {
    var shot: [64 * 32]u8 = undefined;
    try drawText("W", bake_px, 1, &shot);
    for (0..cell_h) |y| for (0..cell_w) |x| {
        const texel = alpha[(('W' / 16) * cell_h + y) * width + ('W' % 16) * cell_w + x];
        try std.testing.expectEqual(texel, shot[(4 + y) * 64 + 10 + x]);
    };
    // Nothing outside the cell.
    var outside: u32 = 0;
    for (0..32) |y| for (0..64) |x| {
        if (y < 4 or y >= 4 + cell_h or x < 10 or x >= 10 + cell_w) outside += shot[y * 64 + x];
    };
    try std.testing.expectEqual(0, outside);
    // At window scale 2 the native size is 7 px: the same cell in device pixels, again 1:1.
    var big: [64 * 32]u8 = undefined;
    try drawText("W", bake_px / 2, 2, &big);
    for (0..cell_h) |y| for (0..cell_w) |x| {
        const texel = alpha[(('W' / 16) * cell_h + y) * width + ('W' % 16) * cell_w + x];
        try std.testing.expectEqual(texel, big[(8 + y) * 64 + 20 + x]);
    };
}

test "off the bake size: the blend is the 2 x 2 taps of the glyph's cell, not its neighbours'" {
    // A space between inked cells: blank, and no neighbour's ink leaks into it.
    var shot: [64 * 32]u8 = undefined;
    for ([_]f32{ 13, 15, 20 }) |px| {
        try drawText(" ", px, 1, &shot);
        for (shot) |c| try std.testing.expectEqual(0, c);
    }
    // 'W' at 13 px agrees with the bilinear sample of its cell in doubles to within the 8-bit
    // weights and the rounded rate: 3 levels.
    try drawText("W", 13, 1, &shot);
    const cell_x: usize = ('W' % 16) * cell_w;
    const cell_y: usize = ('W' / 16) * cell_h;
    const w: f64 = 13 * 0.6;
    const h: f64 = 13 * 1.25;
    var worst: u32 = 0;
    // The last column and row are edge pixels of the quad, partly covered: left out.
    for (4..4 + 16) |y| for (10..10 + 7) |x| {
        const u = (@as(f64, @floatFromInt(x)) + 0.5 - 10) * cell_w / w - 0.5;
        const v = (@as(f64, @floatFromInt(y)) + 0.5 - 4) * cell_h / h - 0.5;
        var sum: f64 = 0;
        for ([_]f64{ 0, 1 }) |dy| for ([_]f64{ 0, 1 }) |dx| {
            const tx: i64 = std.math.clamp(@as(i64, @intFromFloat(@floor(u) + dx)), 0, cell_w - 1);
            const ty: i64 = std.math.clamp(@as(i64, @intFromFloat(@floor(v) + dy)), 0, cell_h - 1);
            const fx = u - @floor(u);
            const fy = v - @floor(v);
            const wt = (if (dx == 0) 1 - fx else fx) * (if (dy == 0) 1 - fy else fy);
            const row: usize = cell_y + @as(usize, @intCast(ty));
            const at = row * width + cell_x + @as(usize, @intCast(tx));
            sum += wt * @as(f64, @floatFromInt(alpha[at]));
        };
        const got: f64 = @floatFromInt(shot[y * 64 + x]);
        worst = @max(worst, @as(u32, @intFromFloat(@abs(got - sum))));
    };
    try std.testing.expect(worst <= 3);
}

test "native glyphs overlap by a column: a strip draws them as one by one, in order" {
    const text = "Hamburgefonts $&xX ABLSUYZ lx Wm@ 0123";
    var runs = [_]draw_list.TextRun{.{
        .rect = .{ 3.4, 2.2, 400, 24 },
        .clip = .{ 0, 0, 400, 24 },
        .start = 0,
        .bytes = @intCast(text.len),
        .px = bake_px,
        .color = 0xc84090ff,
        .font = 0,
        .wrap = 0,
    }};
    var d: DrawList = undefined;
    d.runs = &runs;
    d.run_len = 1;
    d.scale = 1;
    d.strings = text;
    var quads: [64]Quad = undefined;
    var first: [1]u32 = undefined;
    var count: [1]u32 = undefined;
    const g = glyphs(&d, &quads, &first, &count);
    var overlaps: u32 = 0;
    for (g.quads[1..], g.quads[0 .. g.quads.len - 1]) |next, prev| {
        overlaps += @intFromBool(next.rect[0] < prev.rect[2]);
    }
    try std.testing.expect(overlaps > 5);
    var strip: [sw.Framebuffer.len(400, 24)]u32 = undefined;
    var single: [sw.Framebuffer.len(400, 24)]u32 = undefined;
    var fa: sw.Framebuffer = .init(&strip, 400, 24, .rgba8);
    var fb: sw.Framebuffer = .init(&single, 400, 24, .rgba8);
    fa.fill(fa.all(), .rgb(10, 20, 30));
    fb.fill(fb.all(), .rgb(10, 20, 30));
    const s: sw.Software = .{ .quads = g.quads, .glyphs = g, .images = &images, .scale = 1 };
    s.drawGlyphSpan(.{ .fb = &fa, .scissor = fa.all() }, g.span(0));
    const batch: draw_list.Batch = .{
        .first = 0,
        .count = @intCast(g.quads.len),
        .texture = texture,
        .material = .solid,
    };
    s.drawBatch(.{ .fb = &fb, .scissor = fb.all() }, batch);
    try std.testing.expectEqualSlices(u32, fb.pixels, fa.pixels);
}

/// The f64 arithmetic `blend` replaced: the reference its whole numbers must reproduce.
fn blendReference(rect: [4]f32, scale: f32, cell: [2]u16) [4]f32 {
    const s: f64 = scale;
    const edge = [2]f64{ @as(f64, rect[0]) * s, @as(f64, rect[1]) * s };
    const size = [2]f64{ (@as(f64, rect[2]) - rect[0]) * s, (@as(f64, rect[3]) - rect[1]) * s };
    var words: [4]u32 = .{ 0, 0, 0, 0 };
    for (0..2) |a| {
        if (!(size[a] >= 2 and size[a] <= 480 and @abs(edge[a]) < 16000)) return @splat(0);
        const rate: u32 = @intFromFloat(@round(@as(f64, @floatFromInt(cell[a])) / size[a] * 2048));
        if (rate >= 1 << 16) return @splat(0);
        const at: u32 = @intCast(@as(i64, @intFromFloat(@floor(edge[a] * 64))) + (1 << 20));
        words[1] |= rate << @intCast(16 * a);
        words[2 + a] = at;
    }
    return @bitCast(words);
}

test "Mono.blend: whole-number params equal the f64 arithmetic over sizes, scales and positions" {
    var prng: std.Random.DefaultPrng = .init(0xb1e4d);
    const rand = prng.random();
    const scales = [_]f32{ 1, 1.25, 1.5, 2, 2.5, 3, 4, 0.75 };
    var checked: u32 = 0;
    for (scales) |scale| {
        var px: f32 = 4;
        while (px <= 60) : (px += 0.25) {
            for (0..40) |_| {
                // A glyph of the font at px, at a layout position: any pen x, y and line.
                const x = rand.float(f32) * 2000;
                const y = rand.float(f32) * 1500;
                const rect = [4]f32{ x, y, x + px * 0.6, y + px * 1.25 };
                const got: [4]u32 = @bitCast(blendParams(rect, scale, .{ 9, 18 }));
                const want: [4]u32 = @bitCast(blendReference(rect, scale, .{ 9, 18 }));
                try std.testing.expectEqual(want, got);
                checked += @intFromBool(want[1] != 0);
            }
        }
    }
    try std.testing.expect(checked > 10000);
    // Positions off the screen, tiny and huge quads and a bad scale agree too.
    const odd = [_][4]f32{
        .{ -30.5, -4, -22, 10 },
        .{ 0, 0, 1, 1 },
        .{ 0, 0, 900, 40 },
        .{ 20000, 0, 20010, 10 },
    };
    for (odd) |rect| {
        for ([_]f32{ 1, 2, 0, -1, std.math.nan(f32) }) |scale| {
            const got: [4]u32 = @bitCast(blendParams(rect, scale, .{ 9, 18 }));
            const want: [4]u32 = @bitCast(blendReference(rect, scale, .{ 9, 18 }));
            try std.testing.expectEqual(want, got);
        }
    }
}
