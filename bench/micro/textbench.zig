//! Text pass micro benchmark: the per-byte, per-glyph and per-pixel loops of src/text/ that
//! `zig build bench` only sees inside whole frames. `zig build text-bench`, ReleaseFast, Linux.
//!
//! Workloads (each the minimum of `runs` timed repetitions, one thread):
//! - `lines`, `words`, `scripts`: `LineBreaks`, `Words` and `Scripts` over 4,480 bytes of
//!   mixed text (Latin, CJK, Arabic, emoji with ZWJ and skin tones, digits and brackets),
//!   ns per byte.
//! - `shape`: `Shaper.shape` with every feature over 128 short Latin runs in testdata/shape.ttf
//!   (ligatures, kerning, combining marks), ns per glyph.
//! - `raster`: `fill` and `coverage` of the letters and digits of the layout face (testdata/layout.ttf) at 16 and 40 px, ns per pixel.
//! - `sdf`: `sdf.fill` (spread 4) of the same glyphs at 24 px, ns per pixel.
//!
//! Every input passes through `hide` and every result through `keep`, so the optimizer can
//! neither fold the work nor drop it. The image workloads print a digest of their output
//! (taken outside the timed runs), so a change that moves a pixel shows. Timings compare on one machine only; pin it, e.g.
//!
//!     zig build text-bench -Dcpu=x86_64_v3 -- [--runs N]
const std = @import("std");
const lcgf = @import("lcgf");
const linux = std.os.linux;

const line = lcgf.unicode_line;
const word = lcgf.unicode_word;
const script = lcgf.unicode_script;
const shaping = lcgf.shape;
const raster = lcgf.raster;
const sdf = lcgf.raster_sdf;
const opentype = lcgf.opentype;

const paragraph =
    "The quick brown fox (jumps) over 12,345.67 lazy dogs; \"quoted\" text-wrap, e.g. naïve café. " ++
    "日本語のテキストは、単語の間に空白がありません。「括弧」も使います。 " ++
    "中文文本也没有空格，标点符号：逗号、句号。 " ++
    "النص العربي يكتب من اليمين إلى اليسار (مع أقواس) ١٢٣. " ++
    "Emoji 👍🏽 👨‍👩‍👧 🇩🇪🇫🇷 ✨ and 한국어 문장도 있습니다. ";
const text: []const u8 = blk: {
    var t: []const u8 = "";
    for (0..10) |_| t = t ++ paragraph;
    break :blk t;
};

const latin = [_][]const u8{
    "office affine fluff", "AVTavo Type", "e\u{301}a\u{300}o\u{323} stack", "Ta\u{301}ffi wave",
    "Properties panel",    "Value 10k",   "Simulation run",                 "Open file",
};

fn hide(comptime T: type, v: T) T {
    var x = v;
    std.mem.doNotOptimizeAway(&x);
    return x;
}

fn keep(v: anytype) void {
    std.mem.doNotOptimizeAway(v);
}

fn now() u64 {
    var ts: linux.timespec = undefined;
    _ = linux.clock_gettime(.MONOTONIC, &ts);
    return @as(u64, @intCast(ts.sec)) * 1_000_000_000 + @as(u64, @intCast(ts.nsec));
}

fn lines(t: []const u8) void {
    var it: line.LineBreaks = .{ .text = hide([]const u8, t) };
    var sum: usize = 0;
    while (it.next()) |o| sum +%= o.pos + @intFromBool(o.mandatory);
    keep(sum);
}

fn words(t: []const u8) void {
    var it: word.Words = .{ .text = hide([]const u8, t) };
    var sum: usize = 0;
    while (it.next()) |e| sum +%= e;
    keep(sum);
}

fn scripts(t: []const u8) void {
    var it: script.Scripts = .{ .text = hide([]const u8, t) };
    var sum: usize = 0;
    while (it.next()) |r| sum +%= r.end + @backingInt(r.script);
    keep(sum);
}

var run_cols: shaping.TestRun = .{};

fn shapeAll(s: *const shaping.Shaper) usize {
    var run = run_cols.run();
    var glyphs: usize = 0;
    for (0..16) |_| for (latin) |l| {
        s.shape(hide([]const u8, l), &run, .{}) catch unreachable;
        glyphs += run.len;
        keep(run.advance[0]);
        keep(run.x_offset[run.len - 1]);
    };
    return glyphs;
}

var outline_cols: raster.TestOutline = .{};
var acc: [96 * 96]f32 align(64) = undefined;
var img: [96 * 96]u8 align(64) = undefined;
var seg_x0: [2048]f32 = undefined;
var seg_y0: [2048]f32 = undefined;
var seg_x1: [2048]f32 = undefined;
var seg_y1: [2048]f32 = undefined;

const Glyph = struct { x: [256]f32, y: [256]f32, on: [256]bool, ends: [32]u32, points: u32, contours: u32 };
var glyph_set: [62]Glyph = undefined;
var glyph_count: usize = 0;

fn loadGlyphs(face: opentype.Face) void {
    const chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789";
    for (chars) |c| {
        var o = outline_cols.outline();
        o.points = 0;
        o.contours = 0;
        face.outline(face.cmap.glyph(c), &o) catch continue;
        if (o.points == 0) continue;
        const g = &glyph_set[glyph_count];
        g.* = .{ .x = outline_cols.x, .y = outline_cols.y, .on = outline_cols.on, .ends = outline_cols.ends, .points = o.points, .contours = o.contours };
        glyph_count += 1;
    }
}

fn outlineOf(g: *Glyph) opentype.Outline {
    return .{ .x = &g.x, .y = &g.y, .on = &g.on, .ends = &g.ends, .points = g.points, .contours = g.contours };
}

fn rasterAll(em: f32, px: f32, digest: ?*std.hash.Wyhash) usize {
    var pixels: usize = 0;
    const scale = hide(f32, px / em);
    for (glyph_set[0..glyph_count]) |*g| {
        const o = outlineOf(g);
        const b = raster.box(&o, scale, 0.25);
        raster.fill(&o, scale, 0.25, b, &acc);
        const n = @as(usize, b.w) * b.h;
        raster.coverage(&acc, &img, n);
        keep(&img);
        if (digest) |h| h.update(img[0..n]);
        pixels += n;
    }
    return pixels;
}

fn sdfAll(em: f32, px: f32, digest: ?*std.hash.Wyhash) usize {
    var pixels: usize = 0;
    const scale = hide(f32, px / em);
    var segs: raster.Segments = .{ .x0 = &seg_x0, .y0 = &seg_y0, .x1 = &seg_x1, .y1 = &seg_y1 };
    for (glyph_set[0..glyph_count]) |*g| {
        const o = outlineOf(g);
        const b = sdf.box(&o, scale, 0, 4);
        sdf.fill(&o, scale, 0, 4, b, &segs, &acc, &img) catch unreachable;
        keep(&img);
        if (digest) |h| h.update(img[0 .. @as(usize, b.w) * b.h]);
        pixels += @as(usize, b.w) * b.h;
    }
    return pixels;
}

fn report(o: *std.Io.Writer, name: []const u8, best_ns: u64, units: usize, unit: []const u8) !void {
    const per = @as(f64, @floatFromInt(best_ns)) / @as(f64, @floatFromInt(units));
    try o.print("{s:<8} {d:>10.0} ns  {d:>8} {s:<6} {d:>8.3} ns/{s}\n", .{ name, @as(f64, @floatFromInt(best_ns)), units, unit, per, unit });
}

pub fn main(init: std.process.Init) !void {
    var runs: u32 = 400;
    var args = try init.minimal.args.iterateAllocator(init.arena.allocator());
    _ = args.next();
    while (args.next()) |a| {
        if (std.mem.eql(u8, a, "--runs")) runs = try std.fmt.parseInt(u32, args.next().?, 10);
    }
    var out_buf: [4096]u8 = undefined;
    var w = std.Io.File.stdout().writerStreaming(init.io, &out_buf);
    const o = &w.interface;
    try o.print("text-bench, {d} runs, minimum per workload\n", .{runs});

    inline for (.{ .{ "lines", lines }, .{ "words", words }, .{ "scripts", scripts } }) |wl| {
        var best: u64 = std.math.maxInt(u64);
        for (0..runs) |_| {
            const t0 = now();
            wl[1](text);
            best = @min(best, now() - t0);
        }
        try report(o, wl[0], best, text.len, "byte");
    }

    const shape_face = try opentype.Face.parse(shaping.test_font, 0);
    const shaper: shaping.Shaper = .init(shape_face);
    {
        var best: u64 = std.math.maxInt(u64);
        var glyphs: usize = 0;
        for (0..runs) |_| {
            const t0 = now();
            glyphs = shapeAll(&shaper);
            best = @min(best, now() - t0);
        }
        try report(o, "shape", best, glyphs, "glyph");
    }

    const face = try opentype.Face.parse(lcgf.text_layout_tests.golden.font, 0);
    loadGlyphs(face);
    try o.print("raster set: {d} glyphs\n", .{glyph_count});
    const em: f32 = @floatFromInt(face.units_per_em);
    inline for (.{ .{ "raster16", 16 }, .{ "raster40", 40 } }) |wl| {
        var best: u64 = std.math.maxInt(u64);
        var pixels: usize = 0;
        for (0..runs) |_| {
            const t0 = now();
            pixels = rasterAll(em, wl[1], null);
            best = @min(best, now() - t0);
        }
        try report(o, wl[0], best, pixels, "pixel");
        var h: std.hash.Wyhash = .init(0);
        _ = rasterAll(em, wl[1], &h);
        try o.print("         image digest {x:0>16}\n", .{h.final()});
    }
    {
        var best: u64 = std.math.maxInt(u64);
        var pixels: usize = 0;
        for (0..@max(runs / 8, 1)) |_| {
            const t0 = now();
            pixels = sdfAll(em, 24, null);
            best = @min(best, now() - t0);
        }
        try report(o, "sdf24", best, pixels, "pixel");
        var h: std.hash.Wyhash = .init(0);
        _ = sdfAll(em, 24, &h);
        try o.print("         image digest {x:0>16}\n", .{h.final()});
    }
    try o.flush();
}
