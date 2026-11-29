//! Repro of "text is blocky on every GPU back end": lcgf_app's text service (src/app/text.zig),
//! which rasterises at `px * scale`, drawn through the GPU window's path on Mesa lavapipe and
//! through sw, at window scales 1, 1.25 and 2, by the comparison of src/render/vk/text_repro.zig.
//! No display and no fontconfig: the service reads the repository's test face. It runs where
//! gpu_x11.zig does (Linux, `-Drender=vk`). LCGF_TEXT_REPRO_DIR: where the PNGs go.

const std = @import("std");
const lcgf = @import("lcgf");
const vk = @import("vk");
const text = @import("text.zig");
const Context = lcgf.context.Context;
const Text = text.Text;
const testing = std.testing;

const limits: lcgf.context.Limits = .{ .nodes = 16, .texts = 4, .customs = 1, .strings = 512 };
var ctx_buffer: [Context.requiredBytes(limits)]u8 align(lcgf.mem.column_align) = undefined;
var service: [Text.requiredBytes(text.test_options)]u8 align(lcgf.mem.column_align) = undefined;
const view: [2]f32 = .{ 200, 80 };
const lines = [_][]const u8{
    "A paragraph in a proportional face:",
    "loops, dots and wraps to the box at any scale.",
};

/// The lines at `px`, laid out through the service's stack font.
fn layOut(ctx: *Context, t: *Text, px: f32, scale: f32) lcgf.context.Output {
    const in: lcgf.input.Input = .{ .viewport = view, .scale = scale };
    var f = ctx.begin(&in);
    _ = f.open(.none, .{ .size = .{ .px(view[0]), .px(view[1]) }, .pad = @splat(6) });
    for (lines) |line| _ = f.text(line, .{ .px = px, .color = .white });
    f.close();
    return f.end(.{ .text = t.stack.font(t.ascent) });
}

test "text repro: the text service's atlas draws as sw through the GPU window's path" {
    var ctx = try Context.init(&ctx_buffer, limits);
    var t = try Text.init(&service, text.test_options, &text.test_files);
    for ([_]f32{ 13, 15 }) |px| for ([_]f32{ 1, 1.25, 2 }) |scale| {
        const out = layOut(&ctx, &t, px, scale);
        try testing.expect(!t.stack.overflow);
        const frame = t.glyphs(out.draw, out.texts, scale);
        try testing.expect(!t.overflow);
        const a = frame.atlas;
        const n = @as(usize, a.w) * a.h;
        const atlas: vk.text_repro.Atlas = .{ .pixels = a.pixels[0..n], .w = a.w, .h = a.h };
        var tag: [16]u8 = undefined;
        const name = try std.fmt.bufPrint(&tag, "service{d}", .{px});
        try vk.text_repro.check(name, out.draw, frame.glyphs, atlas, view, scale);
    };
}

/// A word at fractional logical positions, 13 px, as a UI that lays out in floats draws it.
fn layOutAt(ctx: *Context, t: *Text, scale: f32) lcgf.context.Output {
    const in: lcgf.input.Input = .{ .viewport = view, .scale = scale };
    var f = ctx.begin(&in);
    _ = f.open(.none, .{ .size = .{ .px(view[0]), .px(view[1]) } });
    const style: lcgf.types.Style = .{ .float = true, .offset = .{ 10.5, 8.25 } };
    _ = f.textStyled("Hamburgefonts", .{ .px = 13, .color = .white }, style);
    const style2: lcgf.types.Style = .{ .float = true, .offset = .{ 33.75, 30.5 } };
    _ = f.textStyled("at any scale", .{ .px = 13, .color = .white }, style2);
    f.close();
    return f.end(.{ .text = t.stack.font(t.ascent) });
}

test "text repro: service text at a fractional origin draws as sw through the GPU window's path" {
    var ctx = try Context.init(&ctx_buffer, limits);
    var t = try Text.init(&service, text.test_options, &text.test_files);
    for ([_]f32{ 1, 1.25, 2 }) |scale| {
        const out = layOutAt(&ctx, &t, scale);
        const frame = t.glyphs(out.draw, out.texts, scale);
        const a = frame.atlas;
        const n = @as(usize, a.w) * a.h;
        const atlas: vk.text_repro.Atlas = .{ .pixels = a.pixels[0..n], .w = a.w, .h = a.h };
        try vk.text_repro.check("fractional", out.draw, frame.glyphs, atlas, view, scale);
    }
}

const Shapes = lcgf.canvas.Instances;
const label_options: text.labels.Options = .{
    .atlas = .{ 256, 128 },
    .images = 64,
    .label_glyphs = 32,
};
const label_bytes = text.labels.Labels.requiredBytes(label_options);
var label_buffer: [label_bytes]u8 align(lcgf.mem.column_align) = undefined;
const shape_bytes = Shapes.requiredBytes(64, 1, 1, .{});
var shape_buffer: [shape_bytes]u8 align(lcgf.mem.column_align) = undefined;
var canvas_rows: [2 * limits.customs]lcgf.draw_list.CanvasDraw = undefined;
const label_view: [2]f32 = .{ 320, 120 };
const per_px = 100;
const palette: lcgf.canvas.Palette = .{ .layers = &.{.of(.{ .stroke = .white })} };

/// A canvas node over the window drawing `shapes` under `zoom` (world units are a hundredth of
/// a logical pixel at zoom 1; the labels' em is 13 px), laid out for window scale `scale`.
fn layOutLabels(
    ctx: *Context,
    t: *Text,
    shapes: *const Shapes,
    ranges: []const lcgf.canvas.Range,
    at: [2]f32,
) lcgf.context.Output {
    const zoom, const scale = at;
    const in: lcgf.input.Input = .{ .viewport = label_view, .scale = scale };
    var f = ctx.begin(&in);
    _ = f.open(.none, .{ .size = .{ .fill, .fill }, .fill = .black });
    const o: lcgf.frame.CanvasOptions = .{
        .camera = .{ .scale = zoom / per_px, .offset = .{ 4, 4 + 13 * zoom } },
        .palette = &palette,
        .ranges = ranges,
    };
    _ = f.canvas(.from("labels"), .{ .size = .{ .fill, .fill } }, shapes, o);
    f.close();
    return f.end(.{ .text = t.stack.font(t.ascent) });
}

test "text repro: canvas labels draw as sw through the GPU window's path at camera zooms" {
    var ctx = try Context.init(&ctx_buffer, limits);
    ctx.enableCanvas(&canvas_rows);
    var t = try Text.init(&service, text.test_options, &text.test_files);
    var carver: lcgf.mem.Carver = .{ .buf = &shape_buffer };
    var shapes = Shapes.init(&carver, 64, 1, 1, .{});
    var labels = text.labels.Labels.init(&label_buffer, label_options);
    const words = [_][]const u8{ "R1 10k Vout", "GND" };
    for (words, 0..) |w, k| {
        const o: text.labels.Label = .{ .origin = .{ 0, @intCast(k * 2000) }, .px = 13 * per_px };
        _ = try labels.label(&t, &shapes, w, o);
    }
    const l = &labels.atlas;
    const ln = @as(usize, l.w) * l.h;
    const dist: vk.text_repro.Atlas = .{ .pixels = l.pixels[0..ln], .w = l.w, .h = l.h };
    // Window scale 1 at zooms 1, 2 and 3.5, then window scale 2 at zoom 2.
    const ranges = [1]lcgf.canvas.Range{shapes.since(0)};
    for ([_][2]f32{ .{ 1, 1 }, .{ 2, 1 }, .{ 3.5, 1 }, .{ 2, 2 } }) |c| {
        const zoom, const scale = c;
        const out = layOutLabels(&ctx, &t, &shapes, &ranges, c);
        const frame = t.glyphs(out.draw, out.texts, scale);
        const a = frame.atlas;
        const n = @as(usize, a.w) * a.h;
        const atlas: vk.text_repro.Atlas = .{ .pixels = a.pixels[0..n], .w = a.w, .h = a.h };
        var tag: [24]u8 = undefined;
        const name = try std.fmt.bufPrint(&tag, "labels-z{d}", .{zoom});
        const both: vk.text_repro.Atlases = .{ .text = atlas, .labels = dist };
        try vk.text_repro.checkAll(name, out.draw, frame.glyphs, both, label_view, scale);
    }
}
