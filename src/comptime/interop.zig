//! Interop between the two front ends (tier 1): a runtime `Frame` inside a region of a comptime
//! UI, and a comptime UI inside a runtime `Frame`. Neither front end knows about the other. The
//! host lays out the outer UI, reads the region's rect from it, and runs the inner front end
//! over `regionInput`: the region's size as its viewport and the pointer in the region's
//! coordinates. The inner front end's root (`Context.begin`'s, or a comptime spec's) is laid out
//! at (0, 0) in its region, as the prototype's `Frame.open` / `Frame.end` lay out any root.
//!
//! The other way round, a runtime `Frame` reserves the region as a node (`Frame.custom`, so the
//! draw list keeps its place in paint order), and after `Frame.end` the comptime `Layout` runs
//! with that node's size as its viewport; `widgetRects` and `regionInput` give `Events` its
//! rects and pointer.
//!
//! Either way the two front ends paint two draw lists, and `compose` makes them one: the host's,
//! with the guest's commands in place of the region's custom command, moved to the region and
//! clipped to it. A renderer takes the result like any draw list.

const std = @import("std");
const Input = @import("../core/input.zig").Input;
const spec_zig = @import("spec.zig");
const Spec = spec_zig.Spec;
const Style = @import("../core/types.zig").Style;
const draw_list = @import("../draw/draw_list.zig");
const DrawList = draw_list.DrawList;
const damage = @import("../draw/damage.zig");
const Region = damage.Region;

/// A region: an empty column named `id` whose content another front end builds. Its rect comes
/// from the comptime layout like any node's; `id` makes it a tag of `Events(spec).Widget`, whose
/// value is its row.
pub fn region(comptime id: @EnumLiteral(), comptime style: Style) Spec {
    return canvas(id, style, 0);
}

/// A region sized by its content: on each axis whose `style` size is `fit`, it
/// takes the size its owner measured last (`setFit`). The comptime layout runs before the content
/// exists, so the owner builds the content in a viewport of its own after it, reports its size,
/// and on a change lays the page out again in the same frame (`ComptimeUi.rebuild`).
pub fn fitRegion(comptime id: @EnumLiteral(), comptime style: Style) Spec {
    var out = region(id, style);
    out.widget = FitRegion(@tagName(id));
    return out;
}

/// The `Spec.widget` of a `fitRegion` named `name`.
pub fn FitRegion(comptime name: [:0]const u8) type {
    return struct {
        /// The region's own custom command; no others.
        pub const custom_slots = 0;

        pub fn push(ui: anytype, comptime n: Spec, parent: u32, next: *u32, in: *const Input) void {
            _ = in;
            next.* += 1;
            const tb = &ui.tables;
            const kept = ui.keep(@This());
            var st = n.style;
            inline for (0..2) |a| {
                if (comptime n.style.size[a].kind == .fit) st.size[a] = .px(kept[a]);
            }
            const id = @import("../core/types.zig").Id.hash(name);
            const i = tb.t.push(parent, id, &st);
            tb.t.c.custom[i] = tb.cu.push(i, id, n.custom orelse 0);
            tb.t.seal(i);
        }
    };
}

/// Records the content size `size` of the `fitRegion` named `id` in comptime UI `ui`, for its
/// next frame. True when it changed, so the caller asks for another frame.
pub fn setFit(ui: anytype, comptime id: @EnumLiteral(), size: [2]f32) bool {
    const kept = ui.keep(FitRegion(@tagName(id)));
    const changed = kept[0] != size[0] or kept[1] != size[1];
    kept[0] = size[0];
    kept[1] = size[1];
    return changed;
}

/// A leaf whose custom command gives the host its final bounds, clip, id and opaque payload.
/// A compile error when it floats sized by a share (`.fill`): it would be empty, and its host
/// would find no region (`Style.float`).
pub fn canvas(comptime id: @EnumLiteral(), comptime style: Style, comptime data: u64) Spec {
    if (floatsByShare(style)) @compileError("region '" ++ @tagName(id) ++
        "' floats and is sized .fill: a floating node is not in its parent's flow and takes no " ++
        "share of it, so it would be empty; write .pct(1) for the parent's content box, or .px(n)");
    var out = spec_zig.col(style, .{});
    out.id = @tagName(id);
    out.custom = data;
    return out;
}

/// Whether `style` floats and is sized by a share of free space on an axis, which a floating
/// node does not take (`Style.float`).
pub fn floatsByShare(style: Style) bool {
    return style.float and (style.size[0].kind == .grow or style.size[1].kind == .grow);
}

/// Row `row`'s rect (x0, y0, x1, y1) in a comptime layout's RAM (`Columns.Dynamic`), as f32
/// whatever the coordinate type.
pub fn rectOf(ram: anytype, row: usize) [4]f32 {
    return coordinates(ram, row, "rect");
}

/// The widget rect table `Events(spec).Rects` from a comptime layout's RAM: each widget's
/// visible rect (`vis`), in the layout's own coordinates, as `Rects.fromTree` takes it from a
/// runtime tree. Judge the pointer against it through `regionInput`.
pub fn widgetRects(comptime E: type, ram: anytype) E.Rects {
    var r: E.Rects = .{};
    for (E.widget_nodes, 0..) |node, k| {
        const box = coordinates(ram, node, "vis");
        inline for (0..4) |side| r.c[side][k] = box[side];
    }
    return r;
}

/// Shared slots hold the selected alternative's geometry. An invisible descriptor
/// yields an empty box so a hidden hosted region or widget cannot claim that geometry.
fn coordinates(ram: anytype, row: usize, comptime col: []const u8) [4]f32 {
    const shared = @hasField(@TypeOf(ram.*), "geometry_slots");
    const slot = if (shared) ram.geometry_slots.by_node[row] else row;
    var box: [4]f32 = undefined;
    inline for (&box, 0..) |*x, k| x.* = toF32(@field(ram, col)[k][slot]);
    if (!shared) return box;
    // tidy: allow(fixed-vector-width) a rect's four edges, not lanes
    return @select(f32, @as(@Vector(4, bool), @splat(ram.visible[row] != 0)), @as(@Vector(4, f32), box), @as(@Vector(4, f32), @splat(0)));
}

fn toF32(x: anytype) f32 {
    return if (@TypeOf(x) == f32) x else @floatFromInt(x);
}

/// The input of a front end hosted in `rect` (x0, y0, x1, y1, in `outer`'s coordinates): the
/// rect's size as its viewport, and the pointer moved by the rect's origin. Everything else is
/// `outer`'s. A pointer outside the rect lands outside the hosted root, which clips to the
/// viewport, so nothing in the region is hit; a drag that started inside keeps its widget, as
/// in a window. `contacts` keep window coordinates (their slice is the host's).
pub fn regionInput(outer: *const Input, rect: [4]f32) Input {
    var in = outer.*;
    in.viewport = .{ rect[2] - rect[0], rect[3] - rect[1] };
    in.pointer = .{ outer.pointer[0] - rect[0], outer.pointer[1] - rect[1] };
    return in;
}

/// `clip` moved by `off` and cut to `w`, all x0, y0, x1, y1: the larger lows, the smaller highs.
/// A select, not a blend: clips may be infinite.
// tidy: allow-fn(fixed-vector-width) a clip's four edges, not lanes
fn cut(clip: [4]f32, off: @Vector(4, f32), w: [4]f32) [4]f32 {
    const moved = @as(@Vector(4, f32), clip) + off;
    const within: @Vector(4, f32) = w;
    return @select(f32, @Vector(4, bool){ true, true, false, false }, @max(moved, within), @min(moved, within));
}

/// `host` with `guest` drawn in the region `region_id`: the host's custom command whose
/// `CustomDraw.id` is `region_id` is replaced, in paint order, by all of `guest`'s commands. The
/// guest is in its region's coordinates (its root at (0, 0), as `regionInput` lays it out): its
/// rects move by the region's origin, its clips are cut to the region's rect and clip, and its
/// transforms keep their screen positions relative to the region. Its strings follow the host's
/// in `strings`, the caller's buffer, which `out.strings` then points into.
///
/// Canvas commands (`Frame.canvas`) of either side keep their batches: `out.canvases` (the
/// caller's, a row per custom row of both) gets the host's rows, then the guest's.
/// `out` is the caller's, carved for the host's rows plus the guest's. Nothing is written when
/// it, or `strings`, is too small, or when the host has no such region (error.NoRegion; also
/// the error of a region with no area, which paints no command: a floating region sized
/// `.fill` is one, see `Style.float`). Batches are not merged
/// across the seams, and `out` has no ops or depth: run `order` passes on it afterwards if the
/// renderer wants them.
///
/// `out.damage` is what changed on either side: the host's region, and the guest's moved to the
/// region and cut to it (a guest that says everything changed the whole region). A host that
/// says everything gives everything. A chain of composes, the last `out` the next host, carries
/// the union on. For it to be right both sides' lists are whole (`Context.trackDamageWhole`,
/// `ComptimeUi.recordDamage`): a culled list lacks quads inside the other side's rects. A
/// software renderer then culls `out` once (`damage.cull(out, &out.damage)`).
pub fn compose(out: *DrawList, host: *const DrawList, guest: *const DrawList, region_id: u32, strings: []u8) error{ NoRegion, NoRoom }!void {
    const at = for (0..host.cmd_len) |k| {
        const cmd = host.command(@intCast(k));
        if (cmd == .custom and host.customs[cmd.custom].id == region_id) break k;
    } else return error.NoRegion;
    const slot = host.customs[host.cmd.first[at]];
    const cmds = host.cmd_len - 1 + guest.cmd_len;
    const string_bytes = host.strings.len + guest.strings.len;
    // Canvas commands index `canvases` by their custom row, so either side's canvases need a row
    // in `out.canvases` for every custom row.
    const canvases = host.canvases.len != 0 or guest.canvases.len != 0;
    if (host.quad_len + guest.quad_len > out.quads.len or host.run_len + guest.run_len > out.runs.len or
        host.custom_len + guest.custom_len > out.customs.len or cmds > out.cmd.kind.len or string_bytes > strings.len or
        (canvases and host.custom_len + guest.custom_len > out.canvases.len))
        return error.NoRoom;

    const V4 = @Vector(4, f32); // tidy: allow(fixed-vector-width) a rect's four edges, not lanes
    const o = V4{ slot.rect[0], slot.rect[1], slot.rect[0], slot.rect[1] };
    // The guest is seen through its region: inside the region's rect and the clip it has.
    const window = cut(slot.rect, @splat(0), slot.clip);

    const hq = host.quad_len;
    const hr = host.run_len;
    const hc = host.custom_len;
    @memcpy(out.quads[0..hq], host.quads[0..hq]);
    for (guest.quads[0..guest.quad_len], out.quads[hq..][0..guest.quad_len]) |g, *q| {
        q.* = g;
        q.rect = @as(V4, g.rect) + o;
        q.clip = cut(g.clip, o, window);
        // screen = A p + t; with p moved by the origin, t' = t + o - A o.
        const m = g.xform;
        q.xform[4] = m[4] + o[0] - (m[0] * o[0] + m[2] * o[1]);
        q.xform[5] = m[5] + o[1] - (m[1] * o[0] + m[3] * o[1]);
    }
    @memcpy(out.runs[0..hr], host.runs[0..hr]);
    for (guest.runs[0..guest.run_len], out.runs[hr..][0..guest.run_len]) |g, *r| {
        r.* = g;
        r.rect = @as(V4, g.rect) + o;
        r.clip = cut(g.clip, o, window);
        r.start = g.start + @as(u32, @intCast(host.strings.len));
    }
    @memcpy(out.customs[0..hc], host.customs[0..hc]);
    for (guest.customs[0..guest.custom_len], out.customs[hc..][0..guest.custom_len]) |g, *c| {
        c.* = g;
        c.rect = @as(V4, g.rect) + o;
        c.clip = cut(g.clip, o, window);
    }
    // A side without canvases has none among its custom rows: their rows stay unread.
    if (host.canvases.len != 0) @memcpy(out.canvases[0..hc], host.canvases[0..hc]);
    const gc = guest.custom_len;
    if (guest.canvases.len != 0) @memcpy(out.canvases[hc..][0..gc], guest.canvases[0..gc]);
    @memcpy(strings[0..host.strings.len], host.strings);
    @memcpy(strings[host.strings.len..string_bytes], guest.strings);

    // Commands: the host's up to the region, the guest's (indices moved past the host's rows),
    // then the rest of the host's.
    // By `DrawList.Kind`: quads, text, custom, canvas (a custom row).
    const rebase = [4]u32{ hq, hr, hc, hc };
    inline for (.{ "kind", "first", "count", "key" }) |name| {
        const dst = @field(out.cmd, name);
        const src = @field(host.cmd, name);
        @memcpy(dst[0..at], src[0..at]);
        @memcpy(dst[at..][0..guest.cmd_len], @field(guest.cmd, name)[0..guest.cmd_len]);
        @memcpy(dst[at + guest.cmd_len .. cmds], src[at + 1 .. host.cmd_len]);
    }
    for (out.cmd.first[at..][0..guest.cmd_len], guest.cmd.kind[0..guest.cmd_len]) |*first, kind| first.* += rebase[kind];

    out.quad_len = hq + guest.quad_len;
    out.run_len = hr + guest.run_len;
    out.custom_len = hc + guest.custom_len;
    out.cmd_len = cmds;
    out.strings = strings[0..string_bytes];
    out.op_len = 0;
    out.opaque_len = 0;
    out.damage = composedDamage(&host.damage, &guest.damage, o, window);
}

/// `host` and every rect of `guest` moved by `off` and cut to `window`. An empty slot stays
/// empty when cut; one that is everything becomes `window`. `host` everything is everything:
/// its infinite slot cannot take a union (`Region.add` measures areas).
fn composedDamage(host: *const Region, guest: *const Region, off: [4]f32, window: [4]f32) Region {
    if (std.math.isInf(host.pixels())) return .everything;
    var g = host.*;
    for (0..damage.max_rects) |k| g.add(cut(guest.rect(@intCast(k)), off, window));
    std.debug.assert(g.count() <= damage.max_rects);
    return g;
}

// ---- tests -------------------------------------------------------------------------------------

const testing = std.testing;
const s = spec_zig;
const mem = @import("../core/mem.zig");
const types = @import("../core/types.zig");
const Layout = @import("layout.zig").Layout;
const Events = @import("events.zig").Events;
const context = @import("../runtime/context.zig");
const Context = context.Context;
const Mono = @import("../text/protocol.zig").Mono;
const Frame = @import("../runtime/frame.zig").Frame;

/// A comptime page: a fixed 30 px header over a region that fills the rest.
const page = s.col(.{ .size = .{ .fill, .fill } }, .{
    s.row(.{ .size = .{ .fill, .px(30) }, .fill = .rgb(40, 40, 50) }, .{}),
    region(.list, .{ .size = .{ .fill, .fill } }),
});

const list_limits: context.Limits = .{ .nodes = 16, .texts = 1, .customs = 1, .strings = 16, .anims = 1, .tweens = 1, .flips = 1, .signals = 1, .depth = 4, .timers = 1, .memos = 1 };

/// The runtime side: rows of 20 px a data-driven list builds, one per item.
fn buildList(f: *Frame, items: u32, clicked: *?u32) void {
    for (0..items) |k| {
        const node = f.leaf(.hash(std.mem.asBytes(&k)), .{ .size = .{ .fill, .px(20) } });
        if (f.interact(node, .button).clicked) clicked.* = @intCast(k);
    }
}

test "regionInput: a runtime Frame hosted in a comptime UI's region" {
    const L = Layout(page, .{});
    const list_row = @backingInt(Events(page).Widget.list);
    var scratch: L.Scratch = undefined;
    var ram: L.Cols.Dynamic = undefined;

    const S = struct {
        var buffer: [Context.requiredBytes(list_limits)]u8 align(mem.column_align) = undefined;
    };
    var ctx = try Context.init(&S.buffer, list_limits);

    var outer: Input = .{ .viewport = .{ 400, 300 } };
    var clicked: ?u32 = null;
    // A press, then a release, over item 1 (window y 30 + 25): a click is judged against the
    // last frame's rects, in the region's coordinates.
    for ([_]bool{ false, true, false }) |down| {
        outer.pointer = .{ 10, 55 };
        outer.buttons.left = down;
        L.run(&scratch, &ram, outer.viewport, .{});
        const rect = rectOf(&ram, list_row);
        try testing.expectEqual([4]f32{ 0, 30, 400, 300 }, rect);

        const in = regionInput(&outer, rect);
        var f = ctx.begin(&in);
        buildList(&f, 5, &clicked);
        const out = f.end(.{ .text = Mono{ .advance = 0.5, .line = 1.2 } });
        try testing.expect(out.status.ok());
        // The hosted root is the region's size, and its rows are laid out from (0, 0).
        try testing.expectEqual(types.Rect{ .x0 = 0, .y0 = 0, .x1 = 400, .y1 = 270 }, out.tree.rect(0));
        try testing.expectEqual(types.Rect{ .x0 = 0, .y0 = 20, .x1 = 400, .y1 = 40 }, out.tree.rect(2));
    }
    try testing.expectEqual(@as(?u32, 1), clicked);

    // The header is outside the region: a click on it reaches no item.
    clicked = null;
    for ([_]bool{ true, false }) |down| {
        outer.pointer = .{ 10, 10 };
        outer.buttons.left = down;
        const in = regionInput(&outer, rectOf(&ram, list_row));
        var f = ctx.begin(&in);
        buildList(&f, 5, &clicked);
        _ = f.end(.{ .text = Mono{ .advance = 0.5, .line = 1.2 } });
    }
    try testing.expectEqual(@as(?u32, null), clicked);
}

test "widgetRects: a comptime UI hosted in a runtime Frame's node" {
    // The comptime panel: two widget rows of fixed size in a padded row.
    const panel = comptime blk: {
        var mute: s.Spec = .{ .kind = .row, .id = "mute", .bind = "muted" };
        mute.style.size = .{ .px(20), .px(20) };
        var volume: s.Spec = .{ .kind = .row, .id = "volume", .bind = "volume" };
        volume.style.size = .{ .px(100), .px(20) };
        break :blk s.row(.{ .pad = @splat(10), .gap = 10 }, .{ mute, volume });
    };
    const L = Layout(panel, .{});
    const E = Events(panel);
    var scratch: L.Scratch = undefined;
    var ram: L.Cols.Dynamic = undefined;
    var pointer: E.Pointer = .{};

    const S = struct {
        var buffer: [Context.requiredBytes(list_limits)]u8 align(mem.column_align) = undefined;
    };
    var ctx = try Context.init(&S.buffer, list_limits);
    const panel_id: types.Id = .from("panel");

    // Window (90, 60) is over the volume widget: a click there, on release. Then a click on
    // the mute widget at (20, 60).
    const script = [_]struct { at: [2]f32, down: bool }{ .{ .at = .{ 90, 60 }, .down = true }, .{ .at = .{ 90, 60 }, .down = false }, .{ .at = .{ 20, 60 }, .down = true }, .{ .at = .{ 20, 60 }, .down = false } };
    var got: [script.len]?E.Event = undefined;
    for (script, &got) |step, *g| {
        const outer: Input = .{ .viewport = .{ 400, 300 }, .pointer = step.at, .buttons = .{ .left = step.down } };
        // The runtime page: a 40 px toolbar, then the panel's node filling the rest.
        var f = ctx.begin(&outer);
        _ = f.leaf(.from("toolbar"), .{ .size = .{ .fill, .px(40) } });
        _ = f.custom(panel_id, .{ .size = .{ .fill, .fill } }, 0);
        const out = f.end(.{ .text = Mono{ .advance = 0.5, .line = 1.2 } });
        const r = out.tree.rect(out.tree.find(panel_id));
        const rect: [4]f32 = .{ r.x0, r.y0, r.x1, r.y1 };
        try testing.expectEqual([4]f32{ 0, 40, 400, 300 }, rect);

        const in = regionInput(&outer, rect);
        L.run(&scratch, &ram, in.viewport, .{});
        const rects = widgetRects(E, &ram);
        try testing.expectEqual([4]f32{ 40, 10, 140, 30 }, [4]f32{ rects.c[0][1], rects.c[1][1], rects.c[2][1], rects.c[3][1] });
        g.* = E.pointer(&pointer, &rects, &in);
    }
    try testing.expectEqual(@as(?E.Event, null), got[0]);
    try testing.expectEqual(@as(?E.Event, .volume), got[1]);
    try testing.expectEqual(@as(?E.Event, null), got[2]);
    try testing.expectEqual(@as(?E.Event, .mute), got[3]);
}

test "regionInput: a comptime slider's drag in a hosted region" {
    const base = @import("../widgets/base.zig");
    const th = base.Theme.default;
    const slider_ct = @import("../widgets/slider.zig").ct;
    const State = struct { muted: bool = false, volume: f32 = 0.2 };
    const panel = comptime s.row(.{ .pad = @splat(10), .gap = 10 }, .{
        @import("../widgets/checkbox.zig").ct.checkbox(th, .mute, .muted, "Mute"),
        s.styled(slider_ct.slider(th, .volume, .volume, .{}), .{ .size = .{ .px(100), .px(20) } }),
    });
    const Ui = base.ComptimeUi(State, panel, th);
    const G = struct {
        var ui: Ui = .{};
    };
    const ui = &G.ui;
    const host: [4]f32 = .{ 0, 40, 400, 300 };
    var outer: Input = .{ .viewport = .{ 400, 300 } };
    // Frame 0 lays the page out; a press is judged against the last frame's rects.
    _ = ui.frame(&regionInput(&outer, host), .{});
    const volume_rect = ui.rects.c;
    const k = Ui.Events.slot(.volume);
    const c = volume_rect;
    const track: [4]f32 = .{ c[0][k], c[1][k], c[2][k], c[3][k] };
    // The track is 100 x 20 px, after the checkbox, inside the panel's padding.
    try testing.expectEqual([2]f32{ 100, 20 }, [2]f32{ track[2] - track[0], track[3] - track[1] });
    try testing.expectEqual(10, track[1]);
    // Window (x, y) is the region's (x, y - 40): half-way along the 100 px track is 0.5.
    outer.pointer = .{ track[0] + 50, host[1] + 20 };
    outer.buttons.left = true;
    _ = ui.frame(&regionInput(&outer, host), .{});
    try testing.expectEqual(0.5, ui.signals.state.volume);
    // Dragging follows the pointer, clamped to the track's ends.
    outer.pointer[0] = track[0] + 75;
    _ = ui.frame(&regionInput(&outer, host), .{});
    try testing.expectEqual(0.75, ui.signals.state.volume);
    outer.pointer[0] = track[0] + 500;
    _ = ui.frame(&regionInput(&outer, host), .{});
    try testing.expectEqual(1, ui.signals.state.volume);
    outer.buttons.left = false;
    _ = ui.frame(&regionInput(&outer, host), .{});
    try testing.expectEqual(1, ui.signals.state.volume);
}

const tree = @import("../core/tree.zig");
const layout = @import("../layout/layout.zig");
const paint = @import("../draw/paint.zig");
const Texts = @import("../core/texts.zig").Texts;
const Customs = @import("../core/customs.zig").Customs;

/// Pushes `sp` into `t` row for row, as `Tree.push` numbers a spec (flatten.zig).
// tidy: allow-fn(recursion) depth is the Spec's nesting, fixed in source
fn pushAll(t: *tree.Tree, comptime sp: Spec, parent: u32) void {
    const i = t.push(parent, if (sp.id) |name| .hash(name) else .none, &sp.style);
    inline for (sp.children) |c| pushAll(t, c, i);
    t.seal(i);
}

test "compose: the comptime panel's draw list in the runtime page's, in the region's place" {
    // The comptime side: two coloured widgets. Painted by the tier-0 passes over its rows
    // until the comptime paint (lane ct-paint) gives it a draw list of its own.
    const panel = comptime blk: {
        var mute: s.Spec = .{ .kind = .row, .id = "mute", .bind = "muted" };
        mute.style.size = .{ .px(20), .px(20) };
        mute.style.fill = .rgb(1, 1, 1);
        var volume: s.Spec = .{ .kind = .row, .id = "volume", .bind = "volume" };
        volume.style.size = .{ .px(100), .px(20) };
        volume.style.fill = .rgb(2, 2, 2);
        break :blk s.row(.{ .pad = @splat(10), .gap = 10 }, .{ mute, volume });
    };
    const G = struct {
        var buf: [1 << 16]u8 align(mem.column_align) = undefined;
        var out_buf: [1 << 16]u8 align(mem.column_align) = undefined;
        var buffer: [Context.requiredBytes(list_limits)]u8 align(mem.column_align) = undefined;
    };
    var carver: mem.Carver = .{ .buf = &G.buf };
    var gt = tree.Tree.init(&carver, 3);
    var gtx = Texts.init(&carver, 1);
    const gcu = Customs.init(&carver, 1);
    var gd = DrawList.init(&carver, 3, 1, 1);

    // The runtime side: a toolbar, the panel's region, and a status bar painted after it.
    var ctx = try Context.init(&G.buffer, list_limits);
    const outer: Input = .{ .viewport = .{ 400, 300 } };
    var f = ctx.begin(&outer);
    _ = f.leaf(.from("toolbar"), .{ .size = .{ .fill, .px(40) }, .fill = .rgb(3, 3, 3) });
    const panel_id: types.Id = .from("panel");
    _ = f.custom(panel_id, .{ .size = .{ .fill, .fill } }, 0);
    _ = f.leaf(.from("status"), .{ .size = .{ .fill, .px(20) }, .fill = .rgb(4, 4, 4) });
    const host = f.end(.{ .text = Mono{ .advance = 0.5, .line = 1.2 } }).draw;
    try testing.expectEqual(3, host.cmd_len); // toolbar, the region, status

    const r = host.customs[0].rect;
    pushAll(&gt, panel, 0);
    layout.run(&gt, &gtx, .{ r[2] - r[0], r[3] - r[1] });
    paint.emit(&gt, &gtx, &gcu, "", &gd);
    try testing.expectEqual(2, gd.quad_len);

    var out_carver: mem.Carver = .{ .buf = &G.out_buf };
    var out = DrawList.init(&out_carver, 8, 2, 2);
    var strings: [16]u8 = undefined;
    try compose(&out, host, &gd, @backingInt(panel_id), &strings);

    // Toolbar, the panel's batch where the region was, then the status bar over both.
    try testing.expectEqual(3, out.cmd_len);
    try testing.expectEqual(draw_list.Cmd{ .quads = .{ .first = 0, .count = 1, .texture = .white, .material = .solid } }, out.command(0));
    try testing.expectEqual(draw_list.Cmd{ .quads = .{ .first = 2, .count = 2, .texture = .white, .material = .solid } }, out.command(1));
    try testing.expectEqual(draw_list.Cmd{ .quads = .{ .first = 1, .count = 1, .texture = .white, .material = .solid } }, out.command(2));
    // The panel's quads moved by the region's origin (0, 40) and clipped to the region.
    try testing.expectEqual([4]f32{ 10, 50, 30, 70 }, out.quads[2].rect);
    try testing.expectEqual([4]f32{ 40, 50, 140, 70 }, out.quads[3].rect);
    try testing.expectEqual(r, out.quads[2].clip);
    try testing.expectEqual([6]f32{ 1, 0, 0, 1, 0, 0 }, out.quads[3].xform);
    try testing.expectEqual(gd.quads[0].fill, out.quads[2].fill);

    try testing.expectError(error.NoRegion, compose(&out, host, &gd, @backingInt(types.Id.from("nope")), &strings));
    var small = DrawList.init(&out_carver, 2, 1, 1);
    try testing.expectError(error.NoRoom, compose(&small, host, &gd, @backingInt(panel_id), &strings));
}

test "composedDamage: the guest's rects move into the page, cut to the region; everything" {
    const window = [4]f32{ 100, 50, 300, 250 };
    const off = [4]f32{ 100, 50, 100, 50 };
    var host: Region = .empty;
    host.add(.{ 0, 0, 40, 20 });
    var guest: Region = .empty;
    guest.add(.{ 10, 10, 30, 30 });
    guest.add(.{ 150, 150, 400, 400 }); // past the region's corner: cut to it
    const got = composedDamage(&host, &guest, off, window);
    try testing.expectEqual(3, got.count());
    try testing.expectEqual([4]f32{ 0, 0, 40, 20 }, got.rect(0));
    try testing.expectEqual([4]f32{ 110, 60, 130, 80 }, got.rect(1));
    try testing.expectEqual([4]f32{ 250, 200, 300, 250 }, got.rect(2));
    // Nothing changed on either side: nothing.
    try testing.expectEqual(0, composedDamage(&.empty, &.empty, off, window).count());
    // A guest that says everything changed its whole region, no more.
    const whole = composedDamage(&.empty, &.everything, off, window);
    try testing.expectEqual(window, whole.bounds());
    // A host that says everything gives everything, and the next compose of the chain too.
    const all = composedDamage(&.everything, &guest, off, window);
    try testing.expect(std.math.isInf(composedDamage(&all, &.empty, off, window).pixels()));
}
