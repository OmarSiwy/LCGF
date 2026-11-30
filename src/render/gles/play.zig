//! Draws every render conformance scene (src/render/conformance.zig) with the GL ES back end
//! and writes each as a PNG, for comparison with the golden images (ci/jobs/gles.sh):
//!
//!     gles-play OUT [es3|es2]      ->  OUT/<scene>.png (es3: and OUT/canvas.png)
//!
//! es3 (default) is the instanced renderer on a GL ES 3 context, es2 the path without instancing
//! (es2.zig) on a GL ES 2 context.
//!
//! The host side mirrors src/render/conformance/render.py, which drew the goldens: an RGBA8
//! target cleared to black, nearest sampling, scale 1, the same stand-in glyph atlas. Custom
//! commands are drawn between the UI's draws: on GL ES 3 through lcgf_render.gpu
//! (src/render/gpu/gradient.zig, the same code every back end runs), on GL ES 2, which has no
//! uniform buffers, by the host's own program (custom.zig).
const std = @import("std");
const lcgf = @import("lcgf");
const gles = @import("gles.zig");
const gl = gles.gl;
const host = gles.host;
const conformance = lcgf.render_conformance;
const iface = lcgf.render_iface;
const gpu = gles.gpu;
const Gradient = lcgf.gpu_gradient.Gradient(gpu, @import("gpu_shaders").gradient);

var st: conformance.Storage = .{};
var canvas: conformance.CanvasStorage = undefined;

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const gpa = init.arena.allocator();
    var args = try init.minimal.args.iterateAllocator(gpa);
    _ = args.next();
    const out_path = args.next() orelse return error.MissingOutputDir;
    const es2 = std.mem.eql(u8, args.next() orelse "es3", "es2");
    const cwd = std.Io.Dir.cwd();
    try cwd.createDirPath(io, out_path);
    var out = try cwd.openDir(io, out_path, .{});
    defer out.close(io);

    var h: host.Host = undefined;
    try h.init(.{ .major = if (es2) 2 else 3 });
    defer h.deinit();
    std.debug.print("gles-play: {s}, {s}\n", .{ h.gl.glGetString(gl.RENDERER).?, h.gl.glGetString(gl.VERSION).? });
    const atlas = h.texture(64, 64, &standInAtlas());
    defer h.deleteTexture(atlas);
    if (es2) {
        var gradient = try gles.custom.Gradient.init(&h.gl);
        defer gradient.deinit();
        const scratch = try gpa.alignedAlloc(u8, .of(lcgf.draw_list.Quad), gles.es2.scratchBytes(.{}));
        var gfx = try gles.es2.Renderer.init(&h.gl, .{}, scratch);
        defer gfx.deinit();
        try drawScenes(io, gpa, out, &h, &gfx, &gradient, gfx.addTexture(atlas, 64, 64));
        const font = h.texture(font_w, font_h, &fontRgba());
        defer h.deleteTexture(font);
        try drawBitmap(gpa, &h, &gfx, gfx.addTexture(font, font_w, font_h));
    } else {
        const dev: gpu.Device = .wrap(&h.gl, &h.gl3, if (h.gl31) |*f| f else null);
        var arena: gpu.Arena = try .init(dev, .{ .bytes = 0 });
        defer arena.deinit();
        var gradient: Gradient = try .init(dev, &arena, .{ .format = .rgba8_unorm });
        defer gradient.deinit(dev);
        var gfx = try gles.Renderer.init(&h.gl, &h.gl3, .{});
        defer gfx.deinit();
        try drawScenes(io, gpa, out, &h, &gfx, &gradient, gfx.addTexture(atlas));
        try drawCanvas(io, gpa, out, &h, atlas);
        const font = h.texture(font_w, font_h, &fontRgba());
        defer h.deleteTexture(font);
        try drawBitmap(gpa, &h, &gfx, gfx.addTexture(font));
    }
}

/// The canvas scene (golden tools/golden/ref/draw/canvas.png), by a renderer with the canvas
/// pipeline.
fn drawCanvas(io: std.Io, gpa: std.mem.Allocator, out: std.Io.Dir, h: *host.Host, atlas: gl.Uint) !void {
    const sc = conformance.canvas_scene;
    canvas.load();
    var gfx = try gles.CanvasRenderer.init(&h.gl, &h.gl3, .{ .canvas_rows = sc.rows, .canvas_verts = sc.verts });
    defer gfx.deinit();
    const handle = gfx.addTexture(atlas);
    const w: u32 = @intFromFloat(sc.viewport[0]);
    const ht: u32 = @intFromFloat(sc.viewport[1]);
    var target = try host.Target.init(h, w, ht);
    defer target.deinit(h);
    gfx.prepare({}, &canvas.draw, .{ .texture = handle }, sc.viewport, 1);
    target.begin(h, .{ 13.0 / 255.0, 13.0 / 255.0, 15.0 / 255.0, 1 });
    iface.render(&gfx, {}, &canvas.draw);
    const px = try gpa.alloc(u8, @as(usize, w) * ht * 4);
    h.readback(w, ht, px);
    try h.check();
    try out.writeFile(io, .{ .sub_path = "canvas.png", .data = try png(gpa, w, ht, px) });
}

/// The custom command's draw on either path: the projection's on GL ES 3, the hand-written
/// program on GL ES 2.
fn drawCustom(h: *host.Host, gfx: anytype, gradient: anytype, k: lcgf.draw_list.CustomDraw) void {
    if (@TypeOf(gradient) == *Gradient) {
        const w = gfx.extent[0];
        const ht = gfx.extent[1];
        const dev: gpu.Device = .wrap(&h.gl, &h.gl3, null);
        var pass: gpu.RenderPass = .wrap(dev, {}, w, ht);
        gradient.draw(&pass, gpu.scissor(k.rect, k.clip, gfx.scale, w, ht), w, ht);
    } else gradient.draw(gfx.customScissor(k), gfx.extent);
}

fn drawScenes(io: std.Io, gpa: std.mem.Allocator, out: std.Io.Dir, h: *host.Host, gfx: anytype, gradient: anytype, atlas: lcgf.types.Texture) !void {
    for (&conformance.scenes) |*s| {
        st.load(s);
        const w: u32 = @intFromFloat(s.viewport[0]);
        const ht: u32 = @intFromFloat(s.viewport[1]);
        var target = try host.Target.init(h, w, ht);
        defer target.deinit(h);
        var glyphs = st.glyphs();
        glyphs.texture = atlas;
        gfx.prepare({}, &st.draw, glyphs, s.viewport, 1);
        if (@TypeOf(gradient) == *Gradient) {
            // The frame's upload phase: the gradient's target size.
            var up: gpu.Upload = .begin(.wrap(&h.gl, &h.gl3, null), {});
            gradient.upload(&up, gfx.extent[0], gfx.extent[1]);
            _ = up.finish();
        }
        target.begin(h, .{ 0, 0, 0, 1 });
        // The host's loop: UI draws up to each custom command, the custom draw there.
        var i = iface.drawUntilCustom(gfx, {}, &st.draw, 0);
        while (i < st.draw.cmd_len) : (i = iface.drawUntilCustom(gfx, {}, &st.draw, i + 1)) {
            drawCustom(h, gfx, gradient, st.draw.customs[st.draw.command(i).custom]);
        }
        const px = try gpa.alloc(u8, @as(usize, w) * ht * 4);
        h.readback(w, ht, px);
        try h.check();
        var name: [64]u8 = undefined;
        try out.writeFile(io, .{ .sub_path = try std.fmt.bufPrint(&name, "{s}.png", .{s.name}), .data = try png(gpa, w, ht, px) });
    }
}

const font_w = lcgf.render_sw_font.width;
const font_h = lcgf.render_sw_font.height;

/// The bundled bitmap font as the GPU windows hold it: white, its coverage in alpha.
fn fontRgba() [font_w * font_h * 4]u8 {
    var px: [font_w * font_h * 4]u8 = undefined;
    for (lcgf.render_sw_font.image.alpha8, 0..) |c, i| px[i * 4 ..][0..4].* = .{ 255, 255, 255, c };
    return px;
}

const DrawList = lcgf.draw_list.DrawList;
const bitmap_text = "Hamburgefonts 0123 WM@ gjpqy";
const bitmap_view = [2]u32{ 192, 40 };
const bitmap_sizes = [_]f32{ 13, 14, 15 };

/// The bundled bitmap font drawn by `gfx` (the integer glyph blend of quad.wgsl on GL ES 3, of
/// quad.frag on GL ES 2) and by sw, at its baked size and off it: the pictures may differ by a
/// level at a quad's partly covered edge pixels and nowhere else.
fn drawBitmap(gpa: std.mem.Allocator, h: *host.Host, gfx: anytype, tex: lcgf.types.Texture) !void {
    std.debug.assert(bitmap_text.len <= 64);
    const w, const ht = bitmap_view;
    const got = try gpa.alloc(u8, @as(usize, w) * ht * 4);
    defer gpa.free(got);
    const pixels = try gpa.alloc(u32, lcgf.render_sw.Framebuffer.len(w, ht));
    defer gpa.free(pixels);
    var worst: [bitmap_sizes.len]u8 = undefined;
    for (bitmap_sizes, &worst) |px, *diff| {
        var buf: [1 << 14]u8 align(lcgf.mem.column_align) = undefined;
        var quads: [64]lcgf.draw_list.Quad = undefined;
        var first: [1]u32 = undefined;
        var count: [1]u32 = undefined;
        const d = bitmapList(&buf, px);
        const glyphs = lcgf.render_sw_font.glyphs(d, &quads, &first, &count);
        try renderBitmap(h, gfx, d, glyphs, tex, got);
        diff.* = compareWithSw(d, glyphs, pixels, got);
    }
    const note = "gles-play: bitmap font {any} px, largest differences from sw {any} levels\n";
    std.debug.print(note, .{ bitmap_sizes, worst });
    for (worst) |diff| if (diff > 2) return error.BitmapFontDiffers;
}

/// One text run of `bitmap_text` at `px` in a draw list carved from `buf`.
fn bitmapList(buf: []align(lcgf.mem.column_align) u8, px: f32) *const DrawList {
    std.debug.assert(px > 0);
    var carver: lcgf.mem.Carver = .{ .buf = buf };
    const d: *DrawList = @ptrCast(@alignCast(carver.slice(DrawList, 1).ptr));
    d.* = DrawList.init(&carver, 1, 1, 1);
    d.runs[0] = .{
        .rect = .{ 6.3, 5.4, 190, 30 },
        .clip = .{ 0, 0, bitmap_view[0], bitmap_view[1] },
        .start = 0,
        .bytes = bitmap_text.len,
        .px = px,
        .color = 0xffffffff,
        .font = 0,
        .wrap = 0,
    };
    d.run_len = 1;
    d.strings = bitmap_text;
    d.cmd.kind[0] = @backingInt(DrawList.Kind.text);
    d.cmd.first[0] = 0;
    d.cmd.count[0] = 1;
    d.cmd_len = 1;
    return d;
}

/// `d` drawn by `gfx` over black, its RGBA rows into `got`.
fn renderBitmap(
    h: *host.Host,
    gfx: anytype,
    d: *const DrawList,
    g: iface.Glyphs,
    tex: lcgf.types.Texture,
    got: []u8,
) !void {
    const w, const ht = bitmap_view;
    var target = try host.Target.init(h, w, ht);
    defer target.deinit(h);
    var on_gpu = g;
    on_gpu.texture = tex;
    gfx.prepare({}, d, on_gpu, .{ @floatFromInt(w), @floatFromInt(ht) }, 1);
    target.begin(h, .{ 0, 0, 0, 1 });
    iface.render(gfx, {}, d);
    h.readback(w, ht, got);
    try h.check();
}

/// The largest channel difference between `got` and the same list drawn by sw (`pixels` is its
/// scratch); 255 for a picture with no ink, which would agree with anything blank.
fn compareWithSw(d: *const DrawList, glyphs: iface.Glyphs, pixels: []u32, got: []const u8) u8 {
    const sw = lcgf.render_sw;
    const w, const ht = bitmap_view;
    var fb: sw.Framebuffer = .init(pixels, w, ht, .rgba8);
    fb.fill(fb.all(), .black);
    const images = &lcgf.render_sw_font.images;
    const s: sw.Software = .{
        .quads = glyphs.quads,
        .glyphs = glyphs,
        .images = images,
        .scale = 1,
    };
    s.drawGlyphSpan(.{ .fb = &fb, .scissor = fb.all() }, glyphs.span(0));
    std.debug.assert(d.run_len == 1);
    var worst: u8 = 0;
    var ink: u32 = 0;
    for (0..ht) |y| for (0..w) |x| {
        const c = fb.at(@intCast(x), @intCast(y));
        const g = got[(y * w + x) * 4 ..][0..4];
        ink += c.r;
        worst = @max(worst, @max(c.r, g[0]) - @min(c.r, g[0]));
    };
    return if (ink == 0) 255 else worst;
}

/// render.py's stand-in glyph atlas: 16x16 cells of 4x4 texels, every printable byte a 2x3
/// block of opaque white.
fn standInAtlas() [64 * 64 * 4]u8 {
    var px: [64 * 64 * 4]u8 = @splat(0);
    for (33..127) |byte| {
        const cx = byte & 15;
        const cy = byte >> 4;
        for (1..4) |y| for (1..3) |x| {
            const o = ((cy * 4 + y) * 64 + cx * 4 + x) * 4;
            px[o..][0..4].* = @splat(0xff);
        };
    }
    return px;
}

/// RGBA rows as a PNG (filter byte 0 before each row).
fn png(gpa: std.mem.Allocator, w: u32, h: u32, rgba: []const u8) ![]const u8 {
    var raw: std.ArrayList(u8) = .empty;
    for (0..h) |y| {
        try raw.append(gpa, 0);
        try raw.appendSlice(gpa, rgba[y * w * 4 ..][0 .. w * 4]);
    }
    return lcgf.png.encodeForTest(gpa, w, h, 8, .rgba, false, &.{}, raw.items);
}
