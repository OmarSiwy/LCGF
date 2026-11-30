//! Repro of the report "text is blocky on every GPU back end, crisp in sw": one text frame drawn
//! through the path a GPU window takes (`setup.Setup` and `setup.Window`: the picture at
//! `viewport * scale`, the coverage atlas as an R8 image read as white with its byte as alpha,
//! the stock quad shader, nearest sampling) and through the software back end, at window scales
//! 1, 1.25 and 2, compared in `check`. No display: a headless swapchain on Mesa lavapipe.
//!
//! The test below draws the bundled bitmap font at its baked size (14 px, 1:1) and off it (the
//! integer 4-tap blend), both against sw; the text service's atlas goes through the same
//! `check` in src/app/gpu_text_repro.zig and src/app/gpu_x11.zig.
//! With LCGF_TEXT_REPRO_DIR set, every `check` writes `<tag>-s<scale>-gpu.png` and
//! `<tag>-s<scale>-sw.png` there.
//!
//! Contents
//!   pub const Atlas      a coverage atlas: one byte a texel
//!   pub fn check         draws a list both ways and asserts the two agree
//!   pub fn checkWithin   the same with the allowed difference given
//!   pub fn drawSw, compare, maxDiff, levels, inked, savePng   its parts, for the app's tests

const std = @import("std");
const lcgf = @import("lcgf");
const loader = @import("loader.zig");
const device_mod = @import("device.zig");
const host = @import("host.zig");
const swapchain = @import("swapchain.zig");
const setup = @import("setup.zig");
const c = loader.c;
const sw = lcgf.render_sw;
const sw_font = lcgf.render_sw_font;
const DrawList = lcgf.draw_list.DrawList;
const Quad = lcgf.draw_list.Quad;
const Glyphs = lcgf.render_iface.Glyphs;
const Context = lcgf.context.Context;
const testing = std.testing;

/// A coverage atlas: `w * h` bytes, row by row.
pub const Atlas = struct { pixels: []const u8, w: u32, h: u32 };

/// The atlases of a frame: the text's, and the canvas labels' distance atlas when it has any
/// (`Glyphs.canvas`).
pub const Atlases = struct { text: Atlas, labels: ?Atlas = null };

/// The window's setup over a headless surface, and the atlas as the GPU window holds it.
const Rig = struct {
    g: setup.Setup,
    w: setup.Window,
    atlas: device_mod.Image,
    texture: lcgf.types.Texture,
    labels: ?device_mod.Image = null,
    labels_texture: ?lcgf.types.Texture = null,

    /// Fills `r` in place (the renderer points at the setup's device).
    fn init(r: *Rig, extent: c.VkExtent2D, a: Atlases) !void {
        std.debug.assert(extent.width > 0);
        std.debug.assert(extent.height > 0);
        const extensions = &swapchain.headless_extensions;
        const rows: setup.Setup.Canvas = .{ .rows = 256, .verts = 64 };
        const canvas: setup.Setup.Canvas = if (a.labels != null) rows else .{};
        const surface = try r.g.init("text-repro", extensions, {}, headlessSurface, canvas);
        errdefer r.g.deinit();
        r.w = try .init(&r.g, surface, extent);
        errdefer r.w.deinit(&r.g);
        r.atlas = try coverageImage(&r.g, a.text);
        errdefer r.g.device.destroyImage(&r.atlas);
        r.texture = try r.g.gfx.addTexture(&r.g.device, r.atlas.view, r.g.sampler);
        r.labels = null;
        r.labels_texture = null;
        const l = a.labels orelse return;
        r.labels = try coverageImage(&r.g, l);
        errdefer r.g.device.destroyImage(&r.labels.?);
        r.labels_texture = try r.g.gfx.addTexture(&r.g.device, r.labels.?.view, r.g.sampler);
    }

    fn deinit(r: *Rig) void {
        r.w.deinit(&r.g);
        if (r.labels) |*l| r.g.device.destroyImage(l);
        r.g.device.destroyImage(&r.atlas);
        r.g.deinit();
    }

    fn headlessSurface(instance: *const loader.Instance, _: void) !c.VkSurfaceKHR {
        return swapchain.headlessSurface(instance);
    }

    /// One frame of `list` at `view` and `scale`, waited for.
    fn draw(r: *Rig, list: *const DrawList, glyphs: Glyphs, view: [2]f32, scale: f32) !void {
        const want: c.VkExtent2D = .{
            .width = @intFromFloat(@round(view[0] * scale)),
            .height = @intFromFloat(@round(view[1] * scale)),
        };
        const clear: [4]f32 = .{ 0, 0, 0, 1 };
        try r.w.draw(&r.g, list, glyphs, view, scale, clear, want);
        try r.w.frames.wait(&r.g.device);
    }

    /// The picture's pixels, RGBA, into `out`.
    fn read(r: *Rig, out: []u8) !void {
        const g = &r.g;
        var h: host.Host = .{
            .lib = g.lib,
            .instance = g.instance,
            .device = g.device,
            .once = g.once,
        };
        try h.readback(r.w.picture.handle, r.w.picture.extent, out);
        if (r.w.picture.format != c.VK_FORMAT_B8G8R8A8_UNORM) return;
        var i: usize = 0;
        while (i < out.len) : (i += 4) std.mem.swap(u8, &out[i], &out[i + 2]);
    }
};

/// The atlas as src/app/gpu_vk.zig makes it: R8, read as white with the byte as alpha.
fn coverageImage(g: *setup.Setup, a: Atlas) !device_mod.Image {
    std.debug.assert(a.pixels.len == @as(usize, a.w) * a.h);
    const d = &g.device;
    const one = c.VK_COMPONENT_SWIZZLE_ONE;
    var img = try d.createImage(.{
        .width = a.w,
        .height = a.h,
        .format = c.VK_FORMAT_R8_UNORM,
        .usage = c.VK_IMAGE_USAGE_SAMPLED_BIT | c.VK_IMAGE_USAGE_TRANSFER_DST_BIT,
        .components = .{ .r = one, .g = one, .b = one, .a = c.VK_COMPONENT_SWIZZLE_R },
    });
    errdefer d.destroyImage(&img);
    var staging = try d.createBuffer(a.pixels.len, c.VK_BUFFER_USAGE_TRANSFER_SRC_BIT, true);
    defer d.destroyBuffer(&staging);
    @memcpy(staging.mapped[0..a.pixels.len], a.pixels);
    const cmd = try g.once.begin(d);
    const region: host.Rect = .{ .w = a.w, .h = a.h };
    host.uploadRegion(d, cmd, img.handle, staging.handle, 0, c.VK_IMAGE_LAYOUT_UNDEFINED, region);
    try g.once.submit(d);
    return img;
}

/// `list` drawn by the software back end over black into `out` (RGBA), `size` pixels.
pub fn drawSw(
    list: *const DrawList,
    glyphs: Glyphs,
    a: Atlases,
    scale: f32,
    size: [2]u32,
    out: []u8,
) !void {
    std.debug.assert(out.len == @as(usize, size[0]) * size[1] * 4);
    const gpa = testing.allocator;
    const pixels = try gpa.alloc(u32, sw.Framebuffer.len(size[0], size[1]));
    defer gpa.free(pixels);
    var fb: sw.Framebuffer = .init(pixels, size[0], size[1], .rgba8);
    const image: sw.Image = .{ .alpha8 = a.text.pixels, .width = a.text.w, .height = a.text.h };
    const l = a.labels orelse a.text;
    const dist: sw.Image = .{ .alpha8 = l.pixels, .width = l.w, .height = l.h };
    const images = [_]sw.Image{ .white, image, dist };
    var s: sw.Setup = .{};
    s.gfx.images = images[0 .. @as(usize, 2) + @intFromBool(a.labels != null)];
    var g = glyphs;
    g.texture = @fromBackingInt(1);
    if (a.labels != null) g.canvas = @fromBackingInt(2);
    s.draw(&fb, list, g, .black, scale);
    for (0..size[1]) |y| for (0..size[0]) |x| {
        const p = fb.at(@intCast(x), @intCast(y));
        out[(y * size[0] + x) * 4 ..][0..4].* = .{ p.r, p.g, p.b, p.a };
    };
}

/// The largest difference of any of the red, green and blue channels of two RGBA images.
pub fn maxDiff(a: []const u8, b: []const u8) u8 {
    std.debug.assert(a.len == b.len);
    std.debug.assert(a.len % 4 == 0);
    var worst: u8 = 0;
    for (0..a.len / 4) |i| for (0..3) |k| {
        const x = a[i * 4 + k];
        const y = b[i * 4 + k];
        worst = @max(worst, @max(x, y) - @min(x, y));
    };
    return worst;
}

/// How many distinct values the red channel of RGBA image `px` takes: the coverage levels of
/// white text over black. Blocky text has few.
pub fn levels(px: []const u8) u32 {
    std.debug.assert(px.len % 4 == 0);
    var seen: [256]bool = @splat(false);
    for (0..px.len / 4) |i| seen[px[i * 4]] = true;
    var n: u32 = 0;
    for (seen) |s| n += @intFromBool(s);
    return n;
}

/// How many pixels of RGBA image `px` are not black.
pub fn inked(px: []const u8) u32 {
    std.debug.assert(px.len % 4 == 0);
    var n: u32 = 0;
    for (0..px.len / 4) |i| n += @intFromBool(px[i * 4] != 0);
    return n;
}

/// RGBA image `rgba` as `$LCGF_TEXT_REPRO_DIR/<name>.png`; nothing when the variable is unset.
pub fn savePng(name: []const u8, w: u32, h: u32, rgba: []const u8) !void {
    std.debug.assert(rgba.len == @as(usize, w) * h * 4);
    const dir = testing.environ.getPosix("LCGF_TEXT_REPRO_DIR") orelse return;
    const gpa = testing.allocator;
    var raw: std.ArrayList(u8) = .empty;
    defer raw.deinit(gpa);
    try raw.ensureTotalCapacity(gpa, (@as(usize, w) * 4 + 1) * h);
    for (0..h) |y| {
        raw.appendAssumeCapacity(0); // filter byte
        raw.appendSliceAssumeCapacity(rgba[y * w * 4 ..][0 .. w * 4]);
    }
    const bytes = try lcgf.png.encodeForTest(gpa, w, h, 8, .rgba, false, &.{}, raw.items);
    defer gpa.free(bytes);
    const cwd = std.Io.Dir.cwd();
    try cwd.createDirPath(testing.io, dir);
    var path: [256]u8 = undefined;
    const sub = try std.fmt.bufPrint(&path, "{s}/{s}.png", .{ dir, name });
    try cwd.writeFile(testing.io, .{ .sub_path = sub, .data = bytes });
}

/// Draws `list` (laid out for `view`, its `glyphs` sampling `atlas`) at window scale `scale`
/// through the GPU window's path and through sw, saves both as PNGs (see the module doc), and
/// asserts: some ink; no channel more than 2 apart (sw blends in 8 bits); the GPU image has at
/// least as many coverage levels as sw's.
pub fn check(
    tag: []const u8,
    list: *const DrawList,
    glyphs: Glyphs,
    a: Atlas,
    view: [2]f32,
    scale: f32,
) !void {
    try checkAll(tag, list, glyphs, .{ .text = a }, view, scale);
}

/// What a comparison draws and allows: the frame's size in logical pixels, the window scale and
/// the largest difference any channel may have. The bundled bitmap font's texels are integers on
/// both sides, so it asks for 0 where its quads sit on whole pixels.
pub const Shot = struct { view: [2]f32, scale: f32, limit: u8 = 2 };

/// `check` for `shot`.
pub fn checkWithin(
    tag: []const u8,
    list: *const DrawList,
    glyphs: Glyphs,
    a: Atlas,
    shot: Shot,
) !void {
    try checkAllWithin(tag, list, glyphs, .{ .text = a }, shot);
}

/// `check` of a frame that may have canvas labels too: `a.labels` is registered as the
/// canvas atlas on both sides (`Glyphs.canvas`).
pub fn checkAll(
    tag: []const u8,
    list: *const DrawList,
    glyphs: Glyphs,
    a: Atlases,
    view: [2]f32,
    scale: f32,
) !void {
    try checkAllWithin(tag, list, glyphs, a, .{ .view = view, .scale = scale });
}

/// `checkAll` for `shot`.
pub fn checkAllWithin(
    tag: []const u8,
    list: *const DrawList,
    glyphs: Glyphs,
    a: Atlases,
    shot: Shot,
) !void {
    const view = shot.view;
    const scale = shot.scale;
    std.debug.assert(scale > 0);
    const gpa = testing.allocator;
    const size: [2]u32 = .{
        @intFromFloat(@round(view[0] * scale)),
        @intFromFloat(@round(view[1] * scale)),
    };
    const bytes = @as(usize, size[0]) * size[1] * 4;
    const gpu_px = try gpa.alloc(u8, bytes);
    defer gpa.free(gpu_px);
    const sw_px = try gpa.alloc(u8, bytes);
    defer gpa.free(sw_px);
    try drawSw(list, glyphs, a, scale, size, sw_px);
    var rig: Rig = undefined;
    rig.init(.{ .width = size[0], .height = size[1] }, a) catch |e| switch (e) {
        // No usable Vulkan here: no loader, a loader with no driver (the instance fails, or the
        // headless surface extension is missing), or no device with the window's features.
        error.NoLoader,
        error.NoDevice,
        error.InitializationFailed,
        error.MissingExtension,
        error.VulkanTooOld,
        => return error.SkipZigTest,
        else => return e,
    };
    defer rig.deinit();
    var g = glyphs;
    g.texture = rig.texture;
    if (rig.labels_texture) |t| g.canvas = t;
    try rig.draw(list, g, view, scale);
    try rig.read(gpu_px);

    try compare(tag, size, scale, gpu_px, sw_px, shot.limit);
}

/// Saves two RGBA images of `size` (the GPU's and sw's) and asserts they agree: see `check`.
pub fn compare(
    tag: []const u8,
    size: [2]u32,
    scale: f32,
    gpu_px: []const u8,
    sw_px: []const u8,
    limit: u8,
) !void {
    std.debug.assert(gpu_px.len == @as(usize, size[0]) * size[1] * 4);
    std.debug.assert(sw_px.len == gpu_px.len);
    var name: [96]u8 = undefined;
    for ([_]struct { []const u8, []const u8 }{ .{ "gpu", gpu_px }, .{ "sw", sw_px } }) |one| {
        const file = try std.fmt.bufPrint(&name, "{s}-s{d}-{s}", .{ tag, scale, one[0] });
        try savePng(file, size[0], size[1], one[1]);
    }
    const diff = maxDiff(gpu_px, sw_px);
    const lv_gpu = levels(gpu_px);
    const lv_sw = levels(sw_px);
    const ink = inked(sw_px);
    errdefer std.debug.print(
        "{s} at scale {d}: max diff {d}, levels gpu {d} vs sw {d}, sw ink {d} px\n",
        .{ tag, scale, diff, lv_gpu, lv_sw, ink },
    );
    try testing.expect(ink > 100);
    try testing.expect(diff <= limit);
    try testing.expect(lv_gpu >= lv_sw);
}

const limits: lcgf.context.Limits = .{
    .nodes = 16,
    .texts = 4,
    .customs = 1,
    .strings = 256,
    .depth = 4,
};
const ctx_bytes = Context.requiredBytes(limits);
var ctx_buffer: [ctx_bytes]u8 align(lcgf.mem.column_align) = undefined;
const frame_view: [2]f32 = .{ 200, 80 };
const lines = [_][]const u8{
    "Hamburgefonts 0123",
    "The quick brown fox",
    "jumps over (the) lazy dog",
};

/// Three lines at `px`, a laid-out frame for window scale `scale`.
fn layOut(ctx: *Context, px: f32, scale: f32) *const DrawList {
    const in: lcgf.input.Input = .{ .viewport = frame_view, .scale = scale };
    var f = ctx.begin(&in);
    _ = f.open(.none, .{ .size = .{ .px(frame_view[0]), .px(frame_view[1]) }, .pad = @splat(6) });
    for (lines) |line| _ = f.text(line, .{ .px = px, .color = .white });
    f.close();
    _ = f.end(.{});
    return &ctx.draw;
}

test "text repro: the bundled bitmap font off its native size draws as sw on the GPU path" {
    var ctx = try Context.init(&ctx_buffer, limits);
    var quads: [128]Quad = undefined;
    var first: [limits.texts]u32 = undefined;
    var count: [limits.texts]u32 = undefined;
    const atlas: Atlas = .{
        .pixels = sw_font.image.alpha8,
        .w = sw_font.width,
        .h = sw_font.height,
    };
    for ([_]f32{ 13, 14, 15, 20 }) |px| for ([_]f32{ 1, 1.25, 2 }) |scale| {
        const list = layOut(&ctx, px, scale);
        const glyphs = sw_font.glyphs(list, &quads, &first, &count);
        var tag: [16]u8 = undefined;
        const name = try std.fmt.bufPrint(&tag, "bitmap{d}", .{px});
        // Whole-pixel quads and integer taps agree exactly; a scale of 1.25 puts quad edges
        // between pixels, whose partial coverage sw rounds in 8 bits and the GPU in floats.
        const limit: u8 = if (scale == 1.25) 1 else 0;
        const shot: Shot = .{ .view = frame_view, .scale = scale, .limit = limit };
        try checkWithin(name, list, glyphs, atlas, shot);
    };
}
