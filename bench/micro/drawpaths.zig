//! Vector-path benchmark for src/draw: SVG markup scanned for gradients
//! (`svg.collectGradients`: the tag, attribute and style-declaration cursors), SVG path data
//! parsed into a `Path` (`svg.pathData`), a
//! `Path` built verb by verb (`Path.lineTo`, `Path.cubicTo`), and a varying-width stroke
//! (`vector.variableStroke`). Inputs and outputs pass through `hide`, so the optimizer sees
//! neither. Prints the minimum over the runs, in ns per byte, verb or point. Build ReleaseFast
//! at a named CPU; it has no build step, so give it the generated `lcgf` modules by hand:
//!
//!     zig run -OReleaseFast -mcpu=x86_64_v3 --dep lcgf -Mroot=bench/micro/drawpaths.zig \
//!         -OReleaseFast --dep build_options --dep unicode_tables -Mlcgf=src/lcgf.zig \
//!         -Mbuild_options=<.zig-cache options.zig> -Municode_tables=<.zig-cache unicode_tables.zig>
//!
//! Timings compare on one machine only.
const std = @import("std");
const lcgf = @import("lcgf");
const linux = std.os.linux;
const paths = lcgf.paths;
const svg = lcgf.svg;
const vector = lcgf.vector;

const runs = 200;
const segments = 20_000;
const stroke_points = 4_096;

var text_buf: [segments * 64]u8 = undefined;
const shapes = 4_000;
var doc_buf: [shapes * 128 + 64 * 400]u8 = undefined;
var gradient_rows: [64]svg.Gradient = undefined;
var gradient_stops: [256]lcgf.brushes.Stop = undefined;
var stack: [8]svg.Frame = undefined;
var verb_buf: [segments * 2 + 8]paths.Verb = undefined;
var x_buf: [segments * 6 + 8]f32 = undefined;
var y_buf: [segments * 6 + 8]f32 = undefined;
var line_x: [stroke_points + 64]f32 = undefined;
var line_y: [stroke_points + 64]f32 = undefined;
var line_end: [1]u32 = undefined;
var line_closed: [1]bool = undefined;
var widths: [stroke_points]f32 = undefined;
var out_x: [1 << 20]f32 = undefined;
var out_y: [1 << 20]f32 = undefined;
var out_end: [2 * stroke_points]u32 = undefined;
var out_closed: [2 * stroke_points]bool = undefined;

fn hide(comptime T: type, v: T) T {
    var x = v;
    std.mem.doNotOptimizeAway(&x);
    return x;
}

fn now() u64 {
    var ts: linux.timespec = undefined;
    _ = linux.clock_gettime(.MONOTONIC, &ts);
    return @as(u64, @intCast(ts.sec)) * 1_000_000_000 + @as(u64, @intCast(ts.nsec));
}

/// "M0 0" then `segments` commands, alternating absolute lines and relative cubics, with
/// decimals and signs as an exported icon has them.
fn pathText() ![]const u8 {
    var w: std.Io.Writer = .fixed(&text_buf);
    try w.writeAll("M0 0");
    for (0..segments) |i| {
        const a: f32 = @floatFromInt(i % 977);
        if (i % 2 == 0) {
            try w.print("L{d:.3} {d:.2}", .{ a * 0.731, a * 1.37 - 300 });
        } else {
            try w.print("c{d:.2},-{d:.1} {d:.3} {d:.2} -{d:.1},{d:.2}", .{ a * 0.1, a * 0.2, a * 0.05, a * 0.3, a * 0.01, a * 0.4 });
        }
    }
    return w.buffered();
}

/// An `svg` of 64 linear gradients of four styled stops, then a group of `shapes` styled paths.
fn document() ![]const u8 {
    var w: std.Io.Writer = .fixed(&doc_buf);
    try w.writeAll("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"100\" height=\"100\">");
    for (0..64) |g| {
        try w.print("<linearGradient id=\"g{d}\" x1=\"0\" y1=\"0\" x2=\"1\" y2=\"1\">", .{g});
        for (0..4) |k| try w.print("<stop offset=\"{d}\" style=\"stop-color: #12{x:0>2}56; stop-opacity: 0.5\"/>", .{ k * 25, g });
        try w.writeAll("</linearGradient>");
    }
    try w.writeAll("<g fill=\"#336699\">");
    for (0..shapes) |i| try w.print("<path d=\"M0 0L1 1\" fill=\"url(#g{d})\" stroke=\"red\" style=\"opacity: 0.5; stroke-width: 2\"/>", .{i % 64});
    try w.writeAll("</g></svg>");
    return w.buffered();
}

pub fn main() !void {
    const doc = try document();
    var scan: u64 = std.math.maxInt(u64);
    for (0..runs) |_| {
        const t0 = now();
        const got = try svg.collectGradients(hide([]const u8, doc), &gradient_rows, &gradient_stops, &stack, .{ 0, 0, 0, 1 });
        scan = @min(scan, now() - t0);
        std.debug.assert(got.len == gradient_rows.len);
        std.mem.doNotOptimizeAway(got.ptr);
    }

    const text = try pathText();
    var p: paths.Path = .init(&verb_buf, &x_buf, &y_buf);

    var parse: u64 = std.math.maxInt(u64);
    for (0..runs) |_| {
        const t0 = now();
        try svg.pathData(hide([]const u8, text), hide(*paths.Path, &p));
        parse = @min(parse, now() - t0);
        std.mem.doNotOptimizeAway(&p);
    }

    var build: u64 = std.math.maxInt(u64);
    for (0..runs) |_| {
        const t0 = now();
        const q = hide(*paths.Path, &p);
        q.clear();
        q.moveTo(0, 0);
        for (0..segments) |i| {
            const a = hide(f32, @floatFromInt(i));
            if (i % 2 == 0) q.lineTo(a, a + 1) else q.cubicTo(a, 1, a + 2, 3, a + 4, 5);
        }
        build = @min(build, now() - t0);
        std.mem.doNotOptimizeAway(&p);
    }

    for (0..stroke_points) |i| {
        const a: f32 = @floatFromInt(i);
        line_x[i] = a * 3;
        line_y[i] = @sin(a * 0.1) * 40;
        widths[i] = 1 + @mod(a, 7);
    }
    line_end[0] = stroke_points;
    line_closed[0] = false;
    const line: paths.Polyline = .{ .x = &line_x, .y = &line_y, .end = &line_end, .closed = &line_closed, .points = stroke_points, .contours = 1 };
    var out: paths.Polyline = .{ .x = &out_x, .y = &out_y, .end = &out_end, .closed = &out_closed };
    var stroke: u64 = std.math.maxInt(u64);
    for (0..runs) |_| {
        const t0 = now();
        try vector.variableStroke(hide(*const paths.Polyline, &line), hide([]const f32, &widths), hide(f32, 0.25), hide(*paths.Polyline, &out));
        stroke = @min(stroke, now() - t0);
        std.debug.assert(out.points > 0);
        std.mem.doNotOptimizeAway(&out);
    }

    std.debug.print("gradients  {d} bytes  {d:.3} ns/byte\n", .{ doc.len, ns(scan, doc.len) });
    std.debug.print("pathData   {d} bytes  {d:.3} ns/byte\n", .{ text.len, ns(parse, text.len) });
    std.debug.print("Path build {d} verbs  {d:.3} ns/verb\n", .{ segments + 1, ns(build, segments + 1) });
    std.debug.print("varStroke  {d} points {d:.3} ns/point ({d} out)\n", .{ stroke_points, ns(stroke, stroke_points), out.points });
}

fn ns(total: u64, n: usize) f64 {
    return @as(f64, @floatFromInt(total)) / @as(f64, @floatFromInt(n));
}
