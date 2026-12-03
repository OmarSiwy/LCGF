//! Draw list: what a renderer consumes. Flat arrays and u32 indices only; every row type that
//! crosses to the GPU is `extern` with `[4]f32` fields, because `@Vector` is not allowed in an
//! extern struct. Tier 0. Ported from prototype/ui.zig ("Draw list").
//!
//! In: the caller's buffer, carved by `DrawList.init`. Out: the rows `paint.emit` writes and a
//! renderer reads. The row sizes are pinned in `comptime` blocks beside the types: a renderer
//! declares its vertex attributes at these offsets (src/render/shaders/quad.wgsl), so a change
//! is a change to every back end. Cites nothing beyond the prototype.

const std = @import("std");
const mem = @import("../core/mem.zig");
const types = @import("../core/types.zig");
const Texture = types.Texture;
const Material = types.Material;
const Region = @import("damage.zig").Region;
const canvas = @import("canvas.zig");

/// One instance of the quad pipeline. This is the GPU vertex-buffer layout,
/// so the whole array uploads with a single copy.
pub const Quad = extern struct {
    /// x0, y0, x1, y1 in logical pixels.
    rect: [4]f32,
    /// Clipping is per instance, so a clip change never splits a batch.
    clip: [4]f32,
    /// Material uniforms.
    params: [4]f32,
    /// u0, v0, u1, v1.
    uv: [4]f32,
    /// Corner radii: top-left, top-right, bottom-right, bottom-left.
    radii: [4]f32,
    fill: u32,
    border_color: u32,
    border: f32,
    /// Multiplies the whole quad's output: the node's inherited opacity.
    opacity: f32,
    /// Layout space to screen, a, b, c, d, tx, ty: applied to the corners in the vertex shader.
    xform: [6]f32 = .{ 1, 0, 0, 1, 0, 0 },
    /// Corner radii of `clip` (top-left, top-right, bottom-right, bottom-left); 0 is square.
    clip_radii: [4]f32 = .{ 0, 0, 0, 0 },

    comptime {
        // The quad pipeline's 136-byte instance row, with no padding: the field sizes sum to it.
        std.debug.assert(@sizeOf(Quad) == 136);
        std.debug.assert(@alignOf(Quad) == 4);
        std.debug.assert(5 * 16 + 4 * 4 + 6 * 4 + 4 * 4 == @sizeOf(Quad));
    }
};

/// One text node's run, for the renderer's text pass.
pub const TextRun = extern struct {
    /// Content box of the text node.
    rect: [4]f32,
    clip: [4]f32,
    /// Byte range in `DrawList.strings`.
    start: u32,
    bytes: u32,
    px: f32,
    color: u32,
    font: u16,
    /// 0 for a run that does not wrap (`Texts.wrap`): it flows on one line, however narrow its
    /// box. 1 lets a font that draws bytes itself break lines at the box's width.
    wrap: u16 = 1,
    /// Inherited alpha, retained separately for rich spans that replace the effective color.
    opacity: f32 = 1,
    /// Layout-to-screen geometry, shared with the surrounding box.
    xform: [6]f32 = .{ 1, 0, 0, 1, 0, 0 },
    clip_radii: [4]f32 = .{ 0, 0, 0, 0 },

    comptime {
        // 96 bytes with no padding: the field sizes sum to it.
        std.debug.assert(@sizeOf(TextRun) == 96);
        std.debug.assert(@alignOf(TextRun) == 4);
        std.debug.assert(2 * 16 + 4 * 4 + 2 * 2 + 4 + 6 * 4 + 4 * 4 == @sizeOf(TextRun));
    }
};

/// A rectangle handed back to the host, which draws it with its own pipeline.
pub const CustomDraw = extern struct {
    rect: [4]f32,
    clip: [4]f32,
    /// Whatever the caller passed to `Frame.custom`.
    data: u64,
    id: u32,
    node: u32,
    /// The host applies these just as the built-in quad and text pipelines do.
    xform: [6]f32 = .{ 1, 0, 0, 1, 0, 0 },
    clip_radii: [4]f32 = .{ 0, 0, 0, 0 },
    opacity: f32 = 1,

    comptime {
        // 92 bytes of fields and 4 of tail padding (the last term): `data` aligns the row to 8.
        std.debug.assert(@sizeOf(CustomDraw) == 96);
        std.debug.assert(@alignOf(CustomDraw) == 8);
        std.debug.assert(2 * 16 + 8 + 2 * 4 + 6 * 4 + 4 * 4 + 4 + 4 == @sizeOf(CustomDraw));
    }
};

/// A canvas node's batch (`Frame.canvas`): `ranges` of `instances` under `camera`, coloured by
/// `palette` and `overrides`. Row k goes with custom draw k, which holds the node's rect, clip
/// and opacity. All of it is the caller's and must outlive the frame's drawing.
pub const CanvasDraw = struct {
    /// The front end's frame counter when the row was written: a custom row whose stamp is not
    /// this frame's is an ordinary custom draw.
    stamp: u32 = 0,
    instances: *const canvas.Instances,
    camera: canvas.Camera,
    ranges: []const canvas.Range,
    palette: *const canvas.Palette,
    overrides: []const canvas.Override = &.{},
};

/// A run of quads sharing one texture and material: one instanced draw.
pub const Batch = struct { first: u32, count: u32, texture: Texture, material: Material };

/// One step for the renderer, in paint order.
pub const Cmd = union(DrawList.Kind) {
    /// A run of `quads` sharing one texture and material.
    quads: Batch,
    /// Index into `runs`.
    text: u32,
    /// Index into `customs`: the caller draws this one itself.
    custom: u32,
    /// Index into `customs` (the node) and `canvases` (what it draws): a back end that declares
    /// `drawCanvas` draws it (src/render/iface.zig); others draw nothing for it.
    canvas: u32,
};

/// One frame's paint output. Rows are carved from the caller's buffer by `init`; `paint.emit`
/// rewrites them and the `*_len` counts every frame.
pub const DrawList = struct {
    quads: []Quad,
    quad_len: u32 = 0,
    runs: []TextRun,
    run_len: u32 = 0,
    customs: []CustomDraw,
    custom_len: u32 = 0,
    /// One row per custom row, carved by a front end that makes canvases (`Limits.canvas`),
    /// empty otherwise.
    canvases: []CanvasDraw = &.{},
    /// Device pixels per logical pixel of the frame (`Input.scale`), for a font that draws
    /// glyphs in device pixels (`protocol.Mono.fitBitmap`).
    scale: f32 = 1,
    /// Storage that `TextRun.start` indexes.
    strings: []const u8 = "",
    /// Commands are stored as columns so they can be produced without
    /// branches; `command` gives the tagged-union view.
    cmd: CmdColumns,
    cmd_len: u32 = 0,
    op: OpColumns,
    op_len: u32 = 0,
    /// What changed since the last frame (`damage.cull` sets it): a renderer that keeps last
    /// frame's pixels redraws only inside these rects and may leave the rest. `everything`
    /// unless the frame was culled.
    damage: Region = .everything,
    /// For back ends with a depth buffer, written by `order.depthOrder`: opaque quads to draw
    /// first, front to back, and the depth of everything. Empty until that pass runs.
    depth: Depth = .{ .quad = &.{}, .cmd = &.{}, .opaques = &.{} },
    opaque_len: u32 = 0,

    pub const Kind = enum(u8) { quads, text, custom, canvas };
    /// `key` is texture << 16 | material for quad batches, 0 otherwise. `first` indexes `quads`,
    /// `runs` or `customs` by kind; `count` is the batch length for quads.
    pub const CmdColumns = struct { kind: []u8, first: []u32, count: []u32, key: []u32 };
    /// Paint's intermediate stream: one op per painted quad, text run or custom draw, in paint
    /// order, before quads with equal keys merge into commands.
    pub const OpColumns = struct { kind: []u8, key: []u32, ref: []u32 };
    /// `quad[i]` is quad i's depth and `cmd[k]` that of text or custom command k, in (0, 1),
    /// smaller in front (later in paint order). `opaques` lists the quads that cover their
    /// whole rect with alpha 1, front to back.
    pub const Depth = struct { quad: []f32, cmd: []f32, opaques: []u32 };

    /// An empty list carved from `carver` for `nodes` quads, `texts` runs and `customs` custom
    /// draws, each table with one spare row (emitters write first and advance after). A counting
    /// carver (`.buf = null`) sizes the buffer. `canvases` stays empty.
    pub fn init(carver: *mem.Carver, nodes: u32, texts: u32, customs: u32) DrawList {
        // One spare row everywhere: emitters write first and advance after.
        const ops = nodes + texts + customs + 4;
        return .{
            .quads = carver.slice(Quad, nodes + 1),
            .runs = carver.slice(TextRun, texts + 1),
            .customs = carver.slice(CustomDraw, customs + 1),
            .cmd = carver.columns(CmdColumns, ops),
            .op = carver.columns(OpColumns, ops),
            .depth = .{ .quad = carver.slice(f32, nodes + 1), .cmd = carver.slice(f32, ops), .opaques = carver.slice(u32, nodes + 1) },
        };
    }

    /// Command `i` as a tagged union, for a renderer's one switch per command. Asserts that `i`
    /// is less than `cmd_len`.
    pub fn command(d: *const DrawList, i: u32) Cmd {
        std.debug.assert(i < d.cmd_len);
        const key = d.cmd.key[i];
        return switch (@as(Kind, @fromBackingInt(d.cmd.kind[i]))) {
            .quads => .{ .quads = .{
                .first = d.cmd.first[i],
                .count = d.cmd.count[i],
                .texture = @fromBackingInt(@as(u16, @truncate(key >> 16))),
                .material = @fromBackingInt(@as(u16, @truncate(key))),
            } },
            .text => .{ .text = d.cmd.first[i] },
            .custom => .{ .custom = d.cmd.first[i] },
            .canvas => .{ .canvas = d.cmd.first[i] },
        };
    }

    /// The instance data, ready for one buffer write: a view of `quads[0..quad_len]`, valid
    /// until the next paint rewrites the rows.
    pub fn quadBytes(d: *const DrawList) []const u8 {
        return std.mem.sliceAsBytes(d.quads[0..d.quad_len]);
    }
};

const testing = std.testing;

test "layout: Quad is the 136-byte instance row the quad pipeline declares" {
    // Renderers declare vertex attributes at these offsets (src/render/shaders/quad.wgsl). The
    // prototype's 80-byte row had one `radius` after the colours; per-corner `radii` replaced it,
    // and `opacity`, `xform` and `clip_radii` were added.
    try testing.expectEqual(136, @sizeOf(Quad));
    try testing.expectEqual(4, @alignOf(Quad));
    inline for (.{ "rect", "clip", "params", "uv", "radii", "fill", "border_color", "border", "opacity", "xform", "clip_radii" }, .{ 0, 16, 32, 48, 64, 80, 84, 88, 92, 96, 120 }) |name, off|
        try testing.expectEqual(off, @offsetOf(Quad, name));
}

test "layout: TextRun and CustomDraw rows" {
    try testing.expectEqual(96, @sizeOf(TextRun));
    try testing.expectEqual(4, @alignOf(TextRun));
    inline for (.{ "rect", "clip", "start", "bytes", "px", "color", "font", "opacity", "xform", "clip_radii" }, .{ 0, 16, 32, 36, 40, 44, 48, 52, 56, 80 }) |name, off|
        try testing.expectEqual(off, @offsetOf(TextRun, name));
    try testing.expectEqual(96, @sizeOf(CustomDraw));
    try testing.expectEqual(8, @alignOf(CustomDraw));
    inline for (.{ "rect", "clip", "data", "id", "node", "xform", "clip_radii", "opacity" }, .{ 0, 16, 32, 40, 44, 48, 72, 88 }) |name, off|
        try testing.expectEqual(off, @offsetOf(CustomDraw, name));
}

test "DrawList.init carves one spare row per table and sizes like a counting carver" {
    const bytes = comptime blk: {
        var counter: mem.Carver = .{ .buf = null };
        _ = DrawList.init(&counter, 10, 3, 2);
        break :blk counter.off;
    };
    var buf: [bytes]u8 align(mem.column_align) = undefined;
    var carver: mem.Carver = .{ .buf = &buf };
    var d = DrawList.init(&carver, 10, 3, 2);
    try testing.expectEqual(bytes, carver.off);
    try testing.expectEqual(11, d.quads.len);
    try testing.expectEqual(4, d.runs.len);
    try testing.expectEqual(3, d.customs.len);
    inline for (.{ d.cmd.kind, d.cmd.first, d.cmd.count, d.cmd.key, d.op.kind, d.op.key, d.op.ref }) |col|
        try testing.expectEqual(19, col.len);
    try testing.expectEqual(0, d.quad_len + d.run_len + d.custom_len + d.cmd_len);
    try testing.expectEqual(0, d.quadBytes().len);
    d.quads[1].fill = 0xdead_beef;
    d.quad_len = 2;
    const raw = d.quadBytes();
    try testing.expectEqual(2 * @sizeOf(Quad), raw.len);
    try testing.expectEqual(0xdead_beef, std.mem.bytesToValue(u32, raw[@sizeOf(Quad) + @offsetOf(Quad, "fill") ..][0..4]));
}

test "command: the columns read back as tagged unions, key split into texture and material" {
    const bytes = comptime blk: {
        var counter: mem.Carver = .{ .buf = null };
        _ = DrawList.init(&counter, 4, 1, 1);
        break :blk counter.off;
    };
    var buf: [bytes]u8 align(mem.column_align) = undefined;
    var carver: mem.Carver = .{ .buf = &buf };
    var d = DrawList.init(&carver, 4, 1, 1);
    const kinds = [_]DrawList.Kind{ .quads, .text, .custom, .quads };
    const firsts = [_]u32{ 0, 5, 6, 3 };
    const counts = [_]u32{ 3, 1, 1, 1 };
    const keys = [_]u32{ 0, 0, 0, (7 << 16) | 2 };
    for (kinds, firsts, counts, keys, 0..) |kind, first, count, key, i| {
        d.cmd.kind[i] = @backingInt(kind);
        d.cmd.first[i] = first;
        d.cmd.count[i] = count;
        d.cmd.key[i] = key;
    }
    d.cmd_len = kinds.len;
    try testing.expectEqual(Cmd{ .quads = .{ .first = 0, .count = 3, .texture = .white, .material = .solid } }, d.command(0));
    try testing.expectEqual(Cmd{ .text = 5 }, d.command(1));
    try testing.expectEqual(Cmd{ .custom = 6 }, d.command(2));
    try testing.expectEqual(Cmd{ .quads = .{ .first = 3, .count = 1, .texture = @fromBackingInt(7), .material = @fromBackingInt(2) } }, d.command(3));
}
