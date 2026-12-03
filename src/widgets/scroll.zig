//! Scroll area (tier 2): a viewport that clips its content and shows the part at a vertical
//! offset. The offset is application state: an `f32`, in logical pixels from the top. Written
//! against the public API of tiers 0 and 1 (src/widgets/base.zig has the recipe).
//!
//! Runtime: `const h = scroll.open(f, th, id, &offset)`, the content, `scroll.close(f, h)`.
//! Comptime: `scroll.ct.scroll(th, .id, .offset, .{...content})`.
//!
//! How far it can scroll depends on how tall the content is, which is known once it is laid
//! out: both front ends measure last frame's viewport and content, as immediate-mode scroll
//! areas do. The runtime reads them with `Frame.lastRect` (the viewport is `id`, the content
//! `id.with(1)`); the comptime front end reads last frame's tree in `step`.

const std = @import("std");
const base = @import("base.zig");
const checkbox_zig = @import("checkbox.zig");
const label_zig = @import("label.zig");
const types = @import("../core/types.zig");
const Frame = @import("../runtime/frame.zig").Frame;
const Input = @import("../core/input.zig").Input;
const spec_zig = @import("../comptime/spec.zig");
const Spec = spec_zig.Spec;
const Style = types.Style;
const Id = types.Id;
const Rect = types.Rect;
const Theme = base.Theme;
const simd = @import("../core/simd.zig");
const keys = @import("keys.zig");
const a11y = @import("../a11y/tree.zig");
const policy = @import("../layout/scroll_policy.zig");

// ---- spec ---------------------------------------------------------------------------------

/// What last frame's layout says about a scroll area: how tall its viewport and its content
/// were. Zero before the first frame.
pub const Geometry = struct {
    view: f32 = 0,
    content: f32 = 0,

    /// From last frame's viewport and content rects.
    pub fn of(viewport: Rect, content: Rect) Geometry {
        return .{ .view = viewport.h(), .content = content.h() };
    }

    /// The largest offset: the content's overflow, 0 when it fits.
    pub fn limit(g: Geometry) f32 {
        return @max(g.content - g.view, 0);
    }
};

/// `offset` kept inside 0..`g.limit()`.
pub fn clamp(offset: f32, g: Geometry) f32 {
    return @min(@max(offset, 0), g.limit());
}

/// What `open` or `openArea` returns, for `close`: the one-axis scroll area themed by `th`
/// (`bar`, measured from last frame) or the two-axis one over a given extent (`area`).
pub const Handle = union(enum) { bar: BarHandle, area: AreaHandle };

/// A one-axis scroll area's handle: its theme, name and offset.
pub const BarHandle = struct { th: *const Theme, id: Id, offset: f32 };

/// Starts a scroll area named `id` showing its content from `offset.*` down, and opens the
/// content. `offset.*` is clamped to what last frame's layout allows. Build the content, then
/// `close` the returned handle. The two-axis form over a given extent is `openArea`.
pub fn open(f: *Frame, th: *const Theme, id: Id, offset: *f32) Handle {
    const view = f.lastRect(id);
    const g = Geometry.of(view, f.lastRect(id.with(1)));
    const it = &f.ctx.inter;
    const over = inside(view, f.in.pointer);
    offset.* = scrolled(offset.*, g, over, it.response(id.with(2)).held, it.delta[1], it.response(id).focused, f.in);
    _ = f.open(.none, areaStyle(th));
    const vp = f.open(id, viewportStyle(th, offset.*));
    f.tree().c.role[vp.ix()] = view_role;
    _ = f.interact(vp, .{ .hover = true, .click = true, .focus = true });
    _ = f.open(id.with(1), contentStyle(th));
    return .{ .bar = .{ .th = th, .id = id, .offset = offset.* } };
}

/// Ends the scroll area `open` or `openArea` started: the content, then the scroll bar or
/// bars.
pub fn close(f: *Frame, handle: Handle) void {
    switch (handle) {
        .bar => |h| closeBar(f, h.th, h.id, h.offset),
        .area => |h| closeArea(f, h),
    }
}

fn closeBar(f: *Frame, th: *const Theme, id: Id, offset: f32) void {
    f.close();
    f.close();
    const g = Geometry.of(f.lastRect(id), f.lastRect(id.with(1)));
    const bar = f.open(.none, trackStyle(th));
    f.tree().c.role[bar.ix()] = role;
    f.tree().c.value[bar.ix()] = position(offset, g);
    const thumb = f.leaf(id.with(2), thumbStyle(th, g, offset));
    _ = f.interact(thumb, .{ .hover = true, .click = true, .drag = true });
    f.close();
    f.close();
}

/// The area: fills its parent; the viewport, then (C0597) the scroll bar beside it. It
/// shrinks: a grower starts from its content's size, and the content is what overflows.
pub fn areaStyle(th: *const Theme) Style {
    _ = th;
    return .{ .dir = .x, .size = .{ .fill, .fill }, .shrink = true };
}

/// The viewport: fills the area, clips, and shifts its content up by `offset`.
pub fn viewportStyle(th: *const Theme, offset: f32) Style {
    _ = th;
    return .{ .dir = .y, .size = .{ .fill, .fill }, .clip = true, .scroll = .{ 0, offset }, .role = .group };
}

/// The content: as wide as the viewport, as tall as what it holds.
pub fn contentStyle(th: *const Theme) Style {
    _ = th;
    return .{ .dir = .y, .size = .{ .fill, .fit } };
}

/// How wide the scroll bar is, logical pixels.
pub const bar_px: f32 = 8;

/// The scroll bar's track: beside the viewport, as tall as it, rounded.
pub fn trackStyle(th: *const Theme) Style {
    return .{ .size = .{ .px(bar_px), .fill }, .fill = th.control, .radius = bar_px / 2 };
}

/// The thumb: the viewport's share of the content, at the offset's share, floating in the
/// track (whose height is the viewport's). When the content fits, it fills the track.
pub fn thumbStyle(th: *const Theme, g: Geometry, offset: f32) Style {
    const scale = g.view / @max(g.content, g.view, 1);
    return .{ .float = true, .offset = .{ 0, offset * scale }, .size = .{ .px(bar_px), .px(g.view * scale) }, .fill = th.control_hot, .radius = bar_px / 2 };
}

// ---- behaviour ----------------------------------------------------------------------------

/// How far one wheel notch or one arrow key scrolls, logical pixels.
pub const line_px: f32 = 40;

/// Whether `p` is inside `r` (half-open, as hit testing).
pub fn inside(r: Rect, p: [2]f32) bool {
    return p[0] >= r.x0 and p[0] < r.x1 and p[1] >= r.y0 and p[1] < r.y1;
}

/// The next offset, clamped to `g`. With the pointer `over` the viewport, the wheel scrolls
/// `line_px` a notch (up is back) and pixel scrolling by its pixels. While the thumb is held,
/// the pointer's movement `dy` moves it, which scrolls the content by `dy` times content over
/// view. While the viewport has focus, Down and Up scroll a line, Page Down and Page Up a
/// viewport, Home and End to the ends; repeats included.
pub fn scrolled(offset: f32, g: Geometry, over: bool, held: bool, dy: f32, focused: bool, in: *const Input) f32 {
    var v = offset;
    v -= simd.b2f(over) * (in.wheel[1] * line_px + in.scroll[1]);
    v += simd.b2f(held) * dy * g.content / @max(g.view, 1);
    const k = keys.map;
    for (in.events) |e| {
        const down = focused and (e.kind == .press or e.kind == .repeat);
        const lines = simd.b2f(e.code == k.down) - simd.b2f(e.code == k.up);
        const pages = simd.b2f(e.code == keys.page_down) - simd.b2f(e.code == keys.page_up);
        v += simd.b2f(down) * (lines * line_px + pages * g.view);
        v = simd.selF(down and e.code == k.home, 0, v);
        v = simd.selF(down and e.code == k.end, g.limit(), v);
    }
    return clamp(v, g);
}

// ---- accessibility ------------------------------------------------------------------------

/// What assistive technology sees. The viewport is a `scroll_view` holding the content, and
/// the bar a `scroll_bar` whose value is the scroll position, 0 at the top to 1 at the end
/// (`position`). `types.Role` has neither, so both front ends write those bytes; the harness
/// compares them and the value.
/// The area has no name of its own: label it with `Semantics.labelled_by` where a page
/// gives it one. No states.
pub const role: u8 = @backingInt(a11y.Role.scroll_bar);
/// The viewport's role byte.
pub const view_role: u8 = @backingInt(a11y.Role.scroll_view);

/// The viewport of the nearest scroll area at or above tree row `row`, or the root (0): the
/// scroller a sticky node (`scroll.Sticky`, `spec.sticky`) sticks in.
pub fn scrollerOf(t: *const @import("../core/tree.zig").Tree, row: u32) u32 {
    var p = row;
    while (p != 0 and t.c.role[p] != view_role) p = t.c.parent[p];
    return p;
}

/// How far through the content `offset` is, 0 to 1; 0 when the content fits.
pub fn position(offset: f32, g: Geometry) f32 {
    return base.unit(clamp(offset, g) / @max(g.limit(), 1e-6));
}

/// The scroll area as a spec node.
pub const ct = struct {
    /// Scroll area `name` at `bounds` over content of `extent`, bound to the `State` field
    /// `field`, holding `children` (any spec nodes) in its content box; `spec.styled` restyles
    /// its outer box as `openAreaFace` does. Its runtime twin is `openArea`, the children,
    /// `close`. An offset in the state that is not finite fails the frame with
    /// `error.InvalidGeometry` (`Output.failure`); its rows are then built at offset 0.
    pub fn scrollArea(comptime name: @EnumLiteral(), comptime field: @EnumLiteral(), comptime bounds: Rect, comptime extent: [2]f32, comptime appearance: Appearance, comptime behavior: Behavior, comptime children: anytype) Spec {
        const id = @tagName(name);
        comptime _ = policy.measure(bounds, extent, .{ 0, 0 }, behavior.geometry) catch @compileError("scroll area '" ++ id ++ "': invalid bounds or extent");
        const label: Spec = .{ .kind = .label, .text = "" };
        var view = spec_zig.col(.{}, .{spec_zig.col(.{}, children)});
        view.id = id ++ "_view";
        view.widget = base.FocusStop;
        var kids: []const Spec = &.{view};
        for (0..2) |a| {
            const axis = "xy"[a .. a + 1];
            kids = kids ++ &[_]Spec{
                .{ .kind = .col, .id = id ++ "_track_" ++ axis },
                .{ .kind = .col, .id = id ++ "_thumb_" ++ axis },
                .{ .kind = .col, .id = id ++ "_back_" ++ axis, .widget = base.FocusStop, .children = &.{label} },
                .{ .kind = .col, .id = id ++ "_forward_" ++ axis, .widget = base.FocusStop, .children = &.{label} },
            };
        }
        kids = kids ++ &[_]Spec{.{ .kind = .col }};
        // The view, four parts per axis, the corner: `AreaWidget.push` counts the thumbs' rows
        // from this order.
        std.debug.assert(kids.len == 1 + 2 * 4 + 1);
        var s = spec_zig.col(outer_style, kids);
        s.id = id;
        s.bind = @tagName(field);
        s.widget = AreaWidget(id, @tagName(field), bounds, extent, appearance, behavior);
        return s;
    }

    /// A scroll area whose viewport is the widget `id`, scrolled by the f32 field `offset`,
    /// holding `children` (a tuple of specs). Mistakes are compile errors: an empty
    /// `children`, or an `offset` that is not an f32 field of the state struct.
    pub fn scroll(comptime th: Theme, comptime id: @EnumLiteral(), comptime offset: @EnumLiteral(), comptime children: anytype) Spec {
        if (children.len == 0) @compileError("scroll area '" ++ @tagName(id) ++ "' holds nothing");
        var vp = spec_zig.col(viewportStyle(&th, 0), .{spec_zig.col(contentStyle(&th), children)});
        vp.id = @tagName(id);
        const thumb: Spec = .{ .kind = .col, .id = @tagName(id) ++ "_thumb" };
        const bar: Spec = .{ .kind = .col, .style = trackStyle(&th), .children = &.{thumb} };
        var s = spec_zig.row(areaStyle(&th), .{ vp, bar });
        s.widget = Scroll(@tagName(id), @tagName(offset));
        return s;
    }

    /// How the comptime front end builds and drives one scroll area. Spec row `row` is the
    /// area; in the tree (under the root) the viewport is `row + 2`, the content `row + 3`.
    fn Scroll(comptime id: [:0]const u8, comptime offset: []const u8) type {
        return struct {
            const thumb = id ++ "_thumb";

            /// Measures last frame's viewport and content, then scrolls by this frame's input
            /// (`scrolled`): the wheel over the viewport, the held thumb's movement since the
            /// pointer's last frame position (kept), and keys while the viewport has focus.
            pub fn step(ui: anytype, comptime row: u32, event: anytype, in: *const Input) void {
                _ = event;
                const E = @TypeOf(ui.*).Events;
                const g = geometry(ui, row);
                const kept = ui.keep(@This());
                const over = ui.built and inside(ui.lastRect(row + 1), in.pointer);
                const held = ui.pointer.pressed == @field(E.Widget, thumb);
                const dy = in.pointer[1] - kept[2];
                kept.* = .{ g.view, g.content, in.pointer[1], 0 };
                const field = comptime @TypeOf(ui.*).field(offset);
                const focused = ui.focus == @field(E.Widget, id);
                ui.signals.set(field, scrolled(@field(ui.signals.state, offset), g, over, held, dy, focused, in));
            }

            fn geometry(ui: anytype, comptime row: u32) Geometry {
                if (!ui.built) return .{};
                return .of(ui.lastRect(row + 1), ui.lastRect(row + 2));
            }

            pub fn push(ui: anytype, comptime n: Spec, parent: u32, next: *u32, in: *const Input) void {
                std.debug.assert(parent < ui.tables.t.len);
                const th = @TypeOf(ui.*).theme;
                const t = &ui.tables.t;
                const value: f32 = @field(ui.signals.state, offset);
                const area = t.push(parent, .none, &n.style);
                const vp = t.push(area, .hash(id), &viewportStyle(&th, value));
                t.c.role[vp] = view_role;
                const content = t.push(vp, .none, &n.children[0].children[0].style);
                next.* += 3;
                inline for (n.children[0].children[0].children) |c| ui.push(c, content, next, in);
                t.seal(content);
                t.seal(vp);
                const kept = ui.keep(@This());
                const g: Geometry = .{ .view = kept[0], .content = kept[1] };
                const bar = t.push(area, .none, &n.children[1].style);
                t.c.role[bar] = role;
                t.c.value[bar] = position(value, g);
                _ = t.push(bar, .hash(thumb), &thumbStyle(&th, g, value));
                next.* += 2;
                t.seal(bar);
                t.seal(area);
            }
        };
    }
};

// ---- two-axis scroll area (known extent: technical canvases and virtual lists) ----------------

pub const State = struct { offset: [2]f32 = @splat(0) };
pub const Appearance = struct {
    viewport: Style = .{},
    tracks: [2]Style = @splat(.{ .fill = .rgb(35, 40, 50), .radius = 4 }),
    thumbs: [2]Style = @splat(.{ .fill = .rgb(135, 148, 170), .radius = 4 }),
    hovered_thumbs: [2]Style = @splat(.{ .fill = .rgb(170, 190, 220), .radius = 4 }),
    held_thumbs: [2]Style = @splat(.{ .fill = .rgb(100, 170, 255), .radius = 4 }),
    arrows: [2]Style = @splat(.{ .fill = .rgb(70, 80, 100), .radius = 2 }),
    arrow_text: types.TextStyle = .{ .px = 10, .color = .white },
    corner: Style = .{ .fill = .rgb(35, 40, 50) },
};
pub const Behavior = struct {
    geometry: policy.Options = .{},
    overscroll: [2]policy.Overscroll = .{ .chain, .chain },
    line: f32 = 40,
    /// Supplied snap points are final offsets, so logical alignment/padding is unambiguous.
    snaps: [2][]const policy.Point = .{ &.{}, &.{} },
    snap_mode: [2]policy.Snap = .{ .none, .none },
    snap_distance: f32 = 24,
};
pub const AreaHandle = struct {
    id: Id,
    metrics: policy.Metrics,
    appearance: Appearance,
    remainder: [2]f32,
    overshoot: [2]f32,
    outer: types.Node,
    viewport: types.Node,
};

fn placed(style: Style, box: Rect, origin: [2]f32) Style {
    var out = style;
    out.float = true;
    out.offset = .{ box.x0 - origin[0], box.y0 - origin[1] };
    out.size = .{ .px(box.w()), .px(box.h()) };
    return out;
}

/// Opens a two-axis scroll area over content of `extent`, then its content box. Both axes
/// consume real wheel/pixel deltas, thumb drags and focused
/// keyboard navigation. Unconsumed delta is returned for explicit ancestor chaining.
pub fn openArea(f: *Frame, id: Id, state: *State, bounds: Rect, extent: [2]f32, appearance: Appearance, behavior: Behavior) policy.Error!Handle {
    return openAreaFace(f, id, state, bounds, extent, appearance, behavior, outer_style);
}

/// The outer box's look: a group, no fill.
pub const outer_style: Style = .{ .role = .group };

/// `openArea` with the outer box laid out by `face` instead of `outer_style`; it is still placed
/// at `bounds`.
pub fn openAreaFace(f: *Frame, id: Id, state: *State, bounds: Rect, extent: [2]f32, appearance: Appearance, behavior: Behavior, face: Style) policy.Error!Handle {
    const inter = &f.ctx.inter;
    var r: Responses = .{ .view = inter.response(id.with(1)) };
    inline for (0..2) |a| {
        r.thumbs[a] = inter.response(id.with(4 + a));
        r.tracks[a] = inter.response(id.with(6 + a));
        inline for (0..2) |e| r.arrows[a][e] = inter.response(id.with(8 + a * 2 + e));
    }
    const moved = try advance(state, bounds, extent, behavior, hitsFrom(f.prevTree(), id, r, f.in.pointer, inter.delta), f.in);
    const geometry = try policy.measure(bounds, extent, state.offset, behavior.geometry);
    state.offset = geometry.offset;
    std.debug.assert(state.offset[0] <= geometry.maximum[0]);
    std.debug.assert(state.offset[1] <= geometry.maximum[1]);
    const outer = f.open(id, placed(face, bounds, .{ 0, 0 }));
    var viewport_style = placed(appearance.viewport, geometry.viewport, .{ bounds.x0, bounds.y0 });
    viewport_style.clip = true;
    viewport_style.scroll = state.offset;
    const viewport = f.open(id.with(1), viewport_style);
    f.tree().c.role[viewport.ix()] = @backingInt(a11y.Role.scroll_view);
    _ = f.interact(viewport, .{ .hover = true, .click = true, .focus = true });
    _ = f.open(id.with(2), .{ .size = .{ .px(extent[0]), .px(extent[1]) } });
    return .{ .area = .{ .id = id, .metrics = geometry, .appearance = appearance, .remainder = moved.remainder, .overshoot = moved.overshoot, .outer = outer, .viewport = viewport } };
}

/// The responses of a scroll area's parts this frame.
pub const Responses = struct {
    view: types.Response = .{},
    thumbs: [2]types.Response = @splat(.{}),
    tracks: [2]types.Response = @splat(.{}),
    /// Per axis, the arrow at the start, then the one at the end.
    arrows: [2][2]types.Response = @splat(@splat(.{})),
};

/// What the pointer and the parts did to a scroll area this frame.
pub const Hits = struct {
    /// The pointer is over the viewport (last frame's), so the wheel scrolls it.
    over: bool = false,
    focus: bool = false,
    /// Per axis: the held thumb's movement along the axis in its own coordinates.
    drag: [2]f32 = @splat(0),
    back: [2]bool = @splat(false),
    forward: [2]bool = @splat(false),
    /// Per axis: a click on the track before the thumb (-1) or after it (1), or none (0).
    page: [2]f32 = @splat(0),
};

/// The hits of scroll area `id` from its parts' responses `r`, against last frame's tree
/// `prev` (the parts are `id.with(k)` in both front ends), the pointer and its movement
/// since last frame.
pub fn hitsFrom(prev: anytype, id: Id, r: Responses, pointer: [2]f32, delta: [2]f32) Hits {
    const geo = @import("../draw/geometry.zig");
    const view = prev.find(id.with(1));
    var h: Hits = .{ .over = view != types.none and geo.hitNode(prev, view, pointer), .focus = r.view.focused };
    inline for (0..2) |axis| {
        h.back[axis] = r.arrows[axis][0].clicked;
        h.forward[axis] = r.arrows[axis][1].clicked;
        const thumb = prev.find(id.with(@intCast(4 + axis)));
        if (thumb != types.none and (r.thumbs[axis].held or r.tracks[axis].clicked)) {
            if (geo.inverse(geo.worldAt(prev, thumb))) |m| {
                if (r.thumbs[axis].held) {
                    const local = [2]f32{ m[0] * delta[0] + m[2] * delta[1], m[1] * delta[0] + m[3] * delta[1] };
                    h.drag[axis] = local[axis];
                }
                if (r.tracks[axis].clicked) {
                    const p = geo.point(m, pointer);
                    const tr = prev.rect(thumb);
                    const mid = if (axis == 0) (tr.x0 + tr.x1) * 0.5 else (tr.y0 + tr.y1) * 0.5;
                    h.page[axis] = if (p[axis] < mid) -1 else 1;
                }
            }
        }
        std.debug.assert(@abs(h.page[axis]) <= 1); // a page back, none, or a page on
    }
    return h;
}

/// What a scroll area's step left to its ancestors.
pub const Moved = struct { remainder: [2]f32 = @splat(0), overshoot: [2]f32 = @splat(0) };

/// One frame of a scroll area at `bounds` over content of `extent`: the wheel and pixel
/// scroll while over it, thumb drags, track and arrow clicks, and while focused the arrows,
/// Page Up and Down, Home and End move `state.offset`, then overscroll and snapping apply.
/// Both front ends call it.
pub fn advance(state: *State, bounds: Rect, extent: [2]f32, behavior: Behavior, hits: Hits, in: *const Input) policy.Error!Moved {
    const geometry = try policy.measure(bounds, extent, state.offset, behavior.geometry);
    var out: Moved = .{};
    inline for (0..2) |axis| {
        const old = state.offset[axis];
        var delta: f32 = if (hits.over) -(in.wheel[axis] * behavior.line + in.scroll[axis]) else 0;
        const track_length = if (axis == 0) geometry.tracks[axis].w() else geometry.tracks[axis].h();
        const thumb_length = if (axis == 0) geometry.thumbs[axis].w() else geometry.thumbs[axis].h();
        delta += hits.drag[axis] * geometry.maximum[axis] / @max(1, track_length - thumb_length);
        if (hits.back[axis]) delta -= behavior.line;
        if (hits.forward[axis]) delta += behavior.line;
        delta += hits.page[axis] * (if (axis == 0) geometry.viewport.w() else geometry.viewport.h());
        var proposed = old + delta;
        for (in.events) |event| {
            if (!hits.focus or (event.kind != .press and event.kind != .repeat)) continue;
            const before = if (axis == 0) keys.map.left else keys.map.up;
            const after = if (axis == 0) keys.map.right else keys.map.down;
            if (event.code == before) proposed -= behavior.line;
            if (event.code == after) proposed += behavior.line;
            if (axis == 1) {
                if (event.code == keys.page_up) proposed -= geometry.viewport.h();
                if (event.code == keys.page_down) proposed += geometry.viewport.h();
                if (event.code == keys.map.home) proposed = 0;
                if (event.code == keys.map.end) proposed = geometry.maximum[axis];
            }
        }
        const consumed = try policy.consume(old, proposed - old, geometry.maximum[axis], behavior.overscroll[axis], 0.5);
        state.offset[axis] = try policy.snap(old, consumed.offset, geometry.maximum[axis], behavior.snaps[axis], behavior.snap_mode[axis], behavior.snap_distance);
        out.remainder[axis] = consumed.remaining;
        out.overshoot[axis] = consumed.overshoot;
        // `snap` keeps the offset on the content.
        std.debug.assert(state.offset[axis] >= 0);
        std.debug.assert(state.offset[axis] <= geometry.maximum[axis]);
    }
    return out;
}

/// `style` collapsed (not laid out, drawn, hit or exported) unless `shown`: a part the
/// metrics leave out still has its row, so both front ends keep one row per part.
fn part(style: Style, shown: bool) Style {
    var out = style;
    if (!shown) out.participation = .collapsed;
    return out;
}

/// The arrows' captions, per axis: start, end.
const marks = [2][2][]const u8{ .{ "<", ">" }, .{ "^", "v" } };

/// Emit scrollbar parts after content so overlay bars remain above it. Every part is an
/// ordinary styled node, collapsed while the metrics leave it out; thumb identity and input
/// behavior survive appearance changes.
fn closeArea(f: *Frame, handle: AreaHandle) void {
    f.close(); // content
    f.close(); // viewport
    const m = handle.metrics;
    const origin = [2]f32{ m.outer.x0, m.outer.y0 };
    inline for (0..2) |axis| {
        std.debug.assert(m.offset[axis] <= m.maximum[axis]); // `measure` clamped it
        const shown = m.shown[axis];
        const track = f.leaf(handle.id.with(@intCast(6 + axis)), part(placed(handle.appearance.tracks[axis], m.tracks[axis], origin), shown));
        f.tree().c.role[track.ix()] = @backingInt(a11y.Role.scroll_bar);
        _ = f.interact(track, .{ .hover = true, .click = true });
        f.tree().c.value[track.ix()] = m.offset[axis] / @max(1e-20, m.maximum[axis]);
        const id = handle.id.with(@intCast(4 + axis));
        const thumb = f.leaf(id, part(placed(areaThumbStyle(handle.appearance, axis, f.ctx.inter.response(id)), m.thumbs[axis], origin), shown));
        const input = f.interact(thumb, .{ .hover = true, .click = true, .drag = true });
        f.setCursor(.grab, input.hovered or input.held);
        const arrow_boxes = [_]Rect{ m.start_buttons[axis], m.end_buttons[axis] };
        inline for (0..2) |end| {
            const box = arrow_boxes[end];
            const arrow = f.open(handle.id.with(@intCast(8 + axis * 2 + end)), part(placed(handle.appearance.arrows[axis], box, origin), shown and box.w() > 0 and box.h() > 0));
            f.tree().c.role[arrow.ix()] = @backingInt(a11y.Role.button);
            _ = f.interact(arrow, .button);
            _ = f.text(marks[axis][end], handle.appearance.arrow_text);
            f.close();
        }
    }
    _ = f.leaf(.none, part(placed(handle.appearance.corner, m.corner, origin), m.corner.w() > 0 and m.corner.h() > 0));
    f.close();
}

/// The bars of a comptime scroll area under its outer box's row `outer`, the rows `closeArea`
/// builds in the same order: per axis the track, the thumb looking `thumbs[axis]`, the two
/// arrows with their captions; then the corner.
fn pushBars(
    tb: anytype,
    outer: u32,
    id: Id,
    m: policy.Metrics,
    appearance: Appearance,
    thumbs: [2]Style,
) void {
    const t = &tb.t;
    std.debug.assert(outer < t.len);
    const origin = [2]f32{ m.outer.x0, m.outer.y0 };
    inline for (0..2) |axis| {
        const shown = m.shown[axis];
        const track = t.push(outer, id.with(@intCast(6 + axis)), &part(placed(appearance.tracks[axis], m.tracks[axis], origin), shown));
        t.c.role[track] = @backingInt(a11y.Role.scroll_bar);
        t.c.value[track] = m.offset[axis] / @max(1e-20, m.maximum[axis]);
        _ = t.push(outer, id.with(@intCast(4 + axis)), &part(placed(thumbs[axis], m.thumbs[axis], origin), shown));
        const boxes = [_]Rect{ m.start_buttons[axis], m.end_buttons[axis] };
        inline for (0..2) |end| {
            const box = boxes[end];
            const arrow = t.push(outer, id.with(@intCast(8 + axis * 2 + end)), &part(placed(appearance.arrows[axis], box, origin), shown and box.w() > 0 and box.h() > 0));
            t.c.role[arrow] = @backingInt(a11y.Role.button);
            const label = t.push(arrow, .none, &.{ .role = .label });
            t.c.text[label] = tb.tx.push(label, tb.strings.add(marks[axis][end]), &appearance.arrow_text);
            t.seal(arrow);
        }
    }
    _ = t.push(outer, .none, &part(placed(appearance.corner, m.corner, origin), m.corner.w() > 0 and m.corner.h() > 0));
}

/// A thumb's look by its response: held, hovered, at rest.
pub fn areaThumbStyle(appearance: Appearance, comptime axis: usize, r: types.Response) Style {
    return if (r.held) appearance.held_thumbs[axis] else if (r.hovered) appearance.hovered_thumbs[axis] else appearance.thumbs[axis];
}

/// The custom widget (`Spec.widget`) of `ct.scrollArea`: its `step` gathers the parts'
/// responses and runs `advance`, as `open` does; its `push` builds the rows `open` and
/// `close` build, with the same ids.
fn AreaWidget(comptime name: [:0]const u8, comptime field: []const u8, comptime bounds: Rect, comptime extent: [2]f32, comptime appearance: Appearance, comptime behavior: Behavior) type {
    return struct {
        pub const holds_content = true;

        /// The metrics at offset 0, which `ct.scrollArea` checked at compile time.
        const at_rest = policy.measure(bounds, extent, .{ 0, 0 }, behavior.geometry) catch
            @compileError("scroll area '" ++ name ++ "': invalid bounds or extent");

        pub fn bindError(comptime S: type, comptime bound: []const u8) ?[]const u8 {
            return base.fieldError(S, "scroll area '" ++ name ++ "'", bound, State);
        }

        fn rowOf(comptime U: type, comptime part_name: []const u8) u32 {
            return @backingInt(@field(U.Events.Widget, name ++ part_name));
        }

        pub fn step(ui: anytype, comptime row: u32, event: anytype, in: *const Input) void {
            _ = row;
            const U = @TypeOf(ui.*);
            // The pointer's movement since last frame, as `Interaction.delta`.
            const kept = ui.keep(@This());
            const delta = [2]f32{ in.pointer[0] - kept[0], in.pointer[1] - kept[1] };
            kept[0] = in.pointer[0];
            kept[1] = in.pointer[1];
            var r: Responses = .{ .view = base.ctResponse(ui, comptime rowOf(U, "_view"), event, in) };
            inline for (0..2) |a| {
                const axis = "xy"[a .. a + 1];
                r.thumbs[a] = base.ctResponse(ui, comptime rowOf(U, "_thumb_" ++ axis), event, in);
                r.tracks[a] = base.ctResponse(ui, comptime rowOf(U, "_track_" ++ axis), event, in);
                r.arrows[a] = .{ base.ctResponse(ui, comptime rowOf(U, "_back_" ++ axis), event, in), base.ctResponse(ui, comptime rowOf(U, "_forward_" ++ axis), event, in) };
            }
            var st: State = @field(ui.signals.state, field);
            const hits = if (ui.built) hitsFrom(&ui.tables.t, Id.hash(name), r, in.pointer, delta) else Hits{};
            _ = advance(&st, bounds, extent, behavior, hits, in) catch |e| return ui.fail(e);
            const geometry = policy.measure(bounds, extent, st.offset, behavior.geometry) catch |e| return ui.fail(e);
            st.offset = geometry.offset;
            std.debug.assert(st.offset[0] <= geometry.maximum[0]);
            std.debug.assert(st.offset[1] <= geometry.maximum[1]);
            ui.signals.set(comptime U.field(field), st);
        }

        pub fn push(ui: anytype, comptime n: Spec, parent: u32, next: *u32, in: *const Input) void {
            const start = next.*;
            const tb = &ui.tables;
            const t = &tb.t;
            std.debug.assert(parent < t.len); // pushed this frame
            const st: State = @field(ui.signals.state, field);
            // The step left an offset the metrics accept, but the app may have set the state
            // since (a non-finite offset): that fails the frame as the step does, and the rows
            // are built at offset 0 so the tree keeps its shape.
            var offset = st.offset;
            const m = policy.measure(bounds, extent, offset, behavior.geometry) catch |e| blk: {
                ui.fail(e);
                offset = at_rest.offset;
                break :blk at_rest;
            };
            const id = Id.hash(name);
            const outer = t.push(parent, id, &placed(n.style, bounds, .{ 0, 0 }));
            var vs = placed(appearance.viewport, m.viewport, .{ bounds.x0, bounds.y0 });
            vs.clip = true;
            vs.scroll = offset;
            const view = t.push(outer, id.with(1), &vs);
            t.c.role[view] = @backingInt(a11y.Role.scroll_view);
            const content = t.push(view, id.with(2), &.{ .size = .{ .px(extent[0]), .px(extent[1]) } });
            next.* += 3;
            inline for (n.children[0].children[0].children) |c| ui.push(c, content, next, in);
            t.seal(content);
            t.seal(view);
            // Each axis's bar is 6 rows (track, thumb, two arrows and their captions) after the
            // view's subtree: the thumb is the second.
            var thumbs: [2]Style = undefined;
            inline for (0..2) |axis| {
                const thumb_row: u32 = start + comptime @as(u32, @intCast(1 + @import("../comptime/flatten.zig").count(n.children[0]) + axis * 6 + 1));
                thumbs[axis] = areaThumbStyle(appearance, axis, ui.response(thumb_row, in));
            }
            pushBars(tb, outer, id, m, appearance, thumbs);
            t.seal(outer);
            next.* = start + comptime @import("../comptime/flatten.zig").count(n);
        }
    };
}

// ---- tests --------------------------------------------------------------------------------

const testing = std.testing;

/// The example page: a 200 x 100 scroll area over a column of six labels and a checkbox, in
/// both front ends, in theme `th`.
pub fn Page(comptime th: Theme) type {
    const frame_style: Style = .{ .dir = .y, .size = .{ .px(200), .px(100) }, .fill = th.panel };
    const column: Style = .{ .dir = .y, .pad = @splat(8), .gap = 8 };
    return struct {
        pub const App = struct {
            offset: f32 = 0,
            wire: bool = false,
            pub fn build(app: *App, f: *Frame) void {
                _ = f.open(.none, frame_style);
                const handle = open(f, &th, .from("view"), &app.offset);
                _ = f.open(.none, column);
                for ([_][]const u8{ "One", "Two", "Three", "Four", "Five", "Six" }) |s| _ = label_zig.label(f, &th, s);
                _ = checkbox_zig.checkbox(f, &th, .from("wire"), &app.wire, "Wireframe");
                f.close();
                close(f, handle);
                f.close();
            }
        };
        pub const PageState = struct {
            offset: f32 = 0,
            one: []const u8 = "One",
            two: []const u8 = "Two",
            three: []const u8 = "Three",
            four: []const u8 = "Four",
            five: []const u8 = "Five",
            six: []const u8 = "Six",
            wire: bool = false,
            wire_text: []const u8 = "Wireframe",
        };
        pub const spec = spec_zig.col(frame_style, .{ct.scroll(th, .view, .offset, .{spec_zig.col(column, .{
            label_zig.ct.label(th, .one),
            label_zig.ct.label(th, .two),
            label_zig.ct.label(th, .three),
            label_zig.ct.label(th, .four),
            label_zig.ct.label(th, .five),
            label_zig.ct.label(th, .six),
            checkbox_zig.ct.checkbox(th, .wire, .wire, .wire_text),
        })})});
        pub const Ui = base.ComptimeUi(PageState, spec, th);
        pub const Run = base.Harness(App, Ui, .{ .nodes = 32, .texts = 12, .customs = 1, .strings = 256, .depth = 10 });
    };
}

/// Input for `Page(.default)` at 320 x 200, one commented line per frame.
pub const replay = @embedFile("testdata/scroll.replay");

/// The frames of `replay` kept as golden images (tools/golden/ref/widgets/scroll-<name>.png).
pub const golden_frames = .{
    .{ "rest", 0 },
    .{ "wheel", 2 },
    .{ "end", 9 },
};

const Default = Page(.default);
var harness: Default.Run = .{};

/// Tree rows: root 0, frame 1, area 2, viewport 3, content 4, column 5, labels 6..11,
/// checkbox 12..15, track 16, thumb 17.
const rows = struct {
    const area = 2;
    const viewport = 3;
    const content = 4;
    const track = 16;
    const thumb = 17;
};

test "scroll: both front ends clip the content and shift it by the clamped offset" {
    const h = &harness;
    h.init();
    const in: Input = .{ .viewport = .{ 320, 200 } };
    var out = try h.frame(&in);
    var t = out.runtime.tree;
    try testing.expectEqual(@as(u32, 18), t.len);
    const view = t.rect(rows.viewport);
    const content = t.rect(rows.content);
    try testing.expectEqual(@as(f32, 100), view.h());
    try testing.expect(content.h() > view.h());
    // Scrolled by 30: the content moves up by 30; past the end it stops at the overflow.
    h.app.offset = 30;
    h.ui.signals.state.offset = 30;
    out = try h.frame(&in);
    t = out.runtime.tree;
    try testing.expectEqual(view.y0 - 30, t.rect(rows.content).y0);
    h.app.offset = 1000;
    h.ui.signals.state.offset = 1000;
    out = try h.frame(&in);
    try testing.expectEqual(content.h() - view.h(), h.app.offset);
    try testing.expectEqual(h.app.offset, h.ui.signals.state.offset);
    try testing.expectEqual(view.y1, out.runtime.tree.rect(rows.content).y1);
    // A label scrolled out of the viewport is not drawn.
    try testing.expectEqual(@as(u32, 0), out.runtime.tree.c.visible[6]);
}

test "scroll: a bar beside the viewport; the thumb is the visible share at the offset's share" {
    const h = &harness;
    h.init();
    var in: Input = .{ .viewport = .{ 320, 200 } };
    _ = try h.frame(&in);
    var out = try h.frame(&in);
    var t = out.runtime.tree;
    const th = Theme.default;
    const view = t.rect(rows.viewport);
    const content = t.rect(rows.content);
    const track = t.rect(rows.track);
    try testing.expectEqual(view.x1, track.x0);
    try testing.expectEqual(bar_px, track.w());
    try testing.expectEqual(view.h(), track.h());
    try testing.expectEqual(th.control.bitsOf(), t.c.look[rows.track].fill);
    try testing.expectEqual(th.control_hot.bitsOf(), t.c.look[rows.thumb].fill);
    const scale = view.h() / content.h();
    try testing.expectApproxEqAbs(view.h() * scale, t.rect(rows.thumb).h(), 0.5);
    try testing.expectEqual(track.y0, t.rect(rows.thumb).y0);
    // Scrolled to the end, the thumb sits at the bottom of the track.
    h.app.offset = 1000;
    h.ui.signals.state.offset = 1000;
    out = try h.frame(&in);
    t = out.runtime.tree;
    try testing.expectApproxEqAbs(track.y1, t.rect(rows.thumb).y1, 0.5);
    // In another theme alike.
    const Light = Page(.{ .control = .rgb(200, 200, 205), .control_hot = .rgb(150, 150, 160), .panel = .rgb(240, 240, 240), .text = .rgb(20, 20, 20) });
    const S = struct {
        var light: Light.Run = .{};
    };
    S.light.init();
    _ = try S.light.frame(&in);
    in.pointer = .{ 1, 1 };
    const lo = try S.light.frame(&in);
    try testing.expectEqual(types.Color.rgb(150, 150, 160).bitsOf(), lo.runtime.tree.c.look[rows.thumb].fill);
}

test "scrolled: wheel over the viewport, thumb drag, keys while focused, clamped" {
    const g: Geometry = .{ .view = 100, .content = 300 };
    const none_in: Input = .{};
    const wheel: Input = .{ .wheel = .{ 0, -1 } };
    try testing.expectEqual(@as(f32, 40), scrolled(0, g, true, false, 0, false, &wheel));
    try testing.expectEqual(@as(f32, 0), scrolled(0, g, false, false, 0, false, &wheel));
    const pixels: Input = .{ .scroll = .{ 0, -12 } };
    try testing.expectEqual(@as(f32, 22), scrolled(10, g, true, false, 0, false, &pixels));
    try testing.expectEqual(@as(f32, 30), scrolled(0, g, false, true, 10, false, &none_in));
    try testing.expectEqual(@as(f32, 200), scrolled(0, g, false, true, 500, false, &none_in));
    const k = keys.map;
    const ev = [3]Input.Event{ .{ .kind = .press, .code = k.down }, .{ .kind = .repeat, .code = keys.page_down }, .{ .kind = .press, .code = k.up } };
    try testing.expectEqual(@as(f32, 100), scrolled(0, g, false, false, 0, true, &.{ .events = &ev }));
    try testing.expectEqual(@as(f32, 0), scrolled(0, g, false, false, 0, false, &.{ .events = &ev }));
    const he = [1]Input.Event{.{ .kind = .press, .code = k.end }};
    try testing.expectEqual(@as(f32, 200), scrolled(0, g, false, false, 0, true, &.{ .events = &he }));
    const ho = [1]Input.Event{.{ .kind = .press, .code = k.home }};
    try testing.expectEqual(@as(f32, 0), scrolled(150, g, false, false, 0, true, &.{ .events = &ho }));
}

test "scroll: wheel, thumb drag and paging keys in both front ends" {
    const h = &harness;
    h.init();
    var in: Input = .{ .viewport = .{ 320, 200 } };
    var out = try h.frame(&in);
    const view = out.runtime.tree.rect(rows.viewport);
    const content = out.runtime.tree.rect(rows.content);
    const limit = content.h() - view.h();
    // Wheel down one notch over the viewport.
    in.pointer = .{ view.x0 + 20, view.y0 + 10 };
    in.wheel = .{ 0, -1 };
    _ = try h.frame(&in);
    in.wheel = .{ 0, 0 };
    try testing.expectEqual(line_px, h.app.offset);
    try testing.expectEqual(h.app.offset, h.ui.signals.state.offset);
    // Wheel over the bar's track does nothing.
    in.pointer = .{ view.x1 + 2, view.y0 + 10 };
    in.wheel = .{ 0, -1 };
    out = try h.frame(&in);
    in.wheel = .{ 0, 0 };
    try testing.expectEqual(line_px, h.app.offset);
    // Drag the thumb down 10 px: the content moves 10 * content / view.
    const tb = out.runtime.tree.rect(rows.thumb);
    in.pointer = .{ (tb.x0 + tb.x1) * 0.5, (tb.y0 + tb.y1) * 0.5 };
    _ = try h.frame(&in);
    in.buttons.left = true;
    _ = try h.frame(&in);
    in.pointer[1] += 10;
    _ = try h.frame(&in);
    try testing.expectApproxEqAbs(line_px + 10 * content.h() / view.h(), h.app.offset, 1e-3);
    try testing.expectEqual(h.app.offset, h.ui.signals.state.offset);
    in.buttons.left = false;
    _ = try h.frame(&in);
    // Click the viewport (a label, not the checkbox), then End and Page Up.
    in.pointer = .{ view.x0 + 20, view.y0 + 5 };
    in.buttons.left = true;
    _ = try h.frame(&in);
    in.buttons.left = false;
    _ = try h.frame(&in);
    const end = [1]Input.Event{.{ .kind = .press, .code = keys.map.end }};
    in.events = &end;
    _ = try h.frame(&in);
    try testing.expectEqual(limit, h.app.offset);
    try testing.expectEqual(limit, h.ui.signals.state.offset);
    const up = [1]Input.Event{.{ .kind = .press, .code = keys.page_up }};
    in.events = &up;
    _ = try h.frame(&in);
    try testing.expectEqual(@max(limit - view.h(), 0), h.app.offset);
    try testing.expectEqual(h.app.offset, h.ui.signals.state.offset);
}

test "scroll: viewport scroll_view, bar scroll_bar valued by position, in both front ends" {
    const check = @import("check.zig");
    const h = &harness;
    h.init();
    const in: Input = .{ .viewport = .{ 320, 200 } };
    _ = try h.frame(&in);
    var out = try h.frame(&in);
    var sb: check.SemBuf = undefined;
    try testing.expectEqual(@as(f32, 0), out.runtime.tree.c.value[rows.track]);
    const limit = out.runtime.tree.rect(rows.content).h() - out.runtime.tree.rect(rows.viewport).h();
    h.app.offset = limit / 2;
    h.ui.signals.state.offset = limit / 2;
    out = try h.frame(&in);
    for ([2]*const @import("../core/tree.zig").Tree{ out.runtime.tree, out.comptime_.tree }) |t| {
        var sem = sb.init();
        a11y.names(t, &sem);
        a11y.states(t, &sem);
        try testing.expectEqual(a11y.Role.scroll_view, @as(a11y.Role, @fromBackingInt(t.c.role[rows.viewport])));
        try testing.expectEqual(a11y.Role.scroll_bar, @as(a11y.Role, @fromBackingInt(t.c.role[rows.track])));
        try testing.expectApproxEqAbs(@as(f32, 0.5), t.c.value[rows.track], 1e-5);
        try testing.expectEqual(types.none, sem.c.name[rows.viewport]);
        try testing.expectEqual(@as(u8, 0), sem.c.state[rows.track]);
        try testing.expectEqual(@as(u8, 0), t.c.role[rows.thumb]);
    }
    try testing.expectEqual(@as(f32, 0), position(5, .{ .view = 100, .content = 50 }));
}

test "scroll: the example replay gives the same frames in both front ends" {
    const Replay = @import("../core/input.zig").Replay;
    const h = &harness;
    h.init();
    var text: [16]u8 = undefined;
    var evs: [8]Input.Event = undefined;
    var contacts: [1]Input.Contact = undefined;
    const buf: Replay.Buffers = .{ .text = &text, .events = &evs, .contacts = &contacts };
    var rp: Replay = .{ .src = replay };
    var offsets: [12]f32 = undefined;
    while (try rp.next(buf)) |in| {
        const k = h.frames;
        _ = try h.frame(in);
        offsets[k] = h.app.offset;
        try testing.expectEqual(h.app.offset, h.ui.signals.state.offset);
    }
    try testing.expectEqual(@as(u32, 12), h.frames);
    const drag = 40 + 10 * 187.0 / 100.0;
    const want = [12]f32{ 0, 0, 40, 40, 40, drag, drag, drag, drag, 87, 0, 40 };
    for (want, offsets) |w, got| try testing.expectApproxEqAbs(w, got, 1e-3);
}

test "golden_frames: name frames the scroll replay has" {
    inline for (golden_frames) |g| try testing.expect(g[1] < 12);
}

test {
    std.testing.refAllDecls(@This());
    std.testing.refAllDecls(ct);
}

test "scrollerOf: a sticky header sticks at the top of its scroll area's viewport" {
    const th: Theme = .default;
    const spec = comptime spec_zig.col(.{}, .{
        spec_zig.col(.{ .size = .{ .px(160), .px(60) } }, .{
            ct.scroll(th, .list, .offset, .{
                spec_zig.col(.{}, .{
                    spec_zig.sticky(label_zig.ct.label(th, "Head"), 0),
                    label_zig.ct.label(th, "a"),
                    label_zig.ct.label(th, "b"),
                    label_zig.ct.label(th, "c"),
                    label_zig.ct.label(th, "d"),
                }),
                label_zig.ct.label(th, "e"),
                label_zig.ct.label(th, "f"),
            }),
        }),
    });
    const Ui = base.ComptimeUi(struct { offset: f32 = 0 }, spec, th);
    var ui: Ui = .{};
    var in: Input = .{ .viewport = .{ 300, 200 } };
    var out = ui.frame(&in, .{});
    // Root, col, box, area, viewport, content, section, head.
    const viewport = out.tree.rect(4);
    try testing.expectEqual(@as(u32, 4), scrollerOf(out.tree, 7));
    try testing.expectEqual(viewport.y0, out.tree.rect(7).y0);
    ui.signals.set(.offset, 20);
    out = ui.frame(&in, .{});
    // The section moved up 20; its head stays at the viewport's top.
    try testing.expect(out.tree.rect(6).y0 < viewport.y0);
    try testing.expectEqual(viewport.y0, out.tree.rect(7).y0);
}

/// The scroll area restyled as a page does from data: `openAreaFace` against `spec.styled` on
/// `ct.scrollArea`, over wheel, thumb drag, track click and keys.
const restyled = struct {
    const face: Style = .{ .role = .group, .fill = .rgb(20, 40, 60), .radius = 6 };
    const bounds: Rect = .{ .x0 = 10, .y0 = 10, .x1 = 110, .y1 = 110 };
    const extent = [2]f32{ 250, 300 };
    const App = struct {
        area: State = .{},
        pub fn build(app: *App, f: *Frame) void {
            _ = f.open(.none, .{});
            // The bounds and extent are constants `ct.scrollArea` measures at compile time.
            // tidy: allow(swallowed-error) constant, valid geometry; finite test input
            const handle = openAreaFace(f, .from("canvas"), &app.area, bounds, extent, .{}, .{}, face) catch unreachable;
            _ = f.leaf(.none, .{ .size = .{ .px(250), .px(300) }, .fill = .white });
            close(f, handle);
            f.close();
        }
    };
    const PageState = struct { area: State = .{} };
    const spec = spec_zig.col(.{}, .{spec_zig.styled(ct.scrollArea(.canvas, .area, bounds, extent, .{}, .{}, .{spec_zig.col(.{ .size = .{ .px(250), .px(300) }, .fill = .white }, .{})}), face)});
    var h: base.Harness(App, base.ComptimeUi(PageState, spec, .default), .{ .nodes = 32, .texts = 8, .customs = 1, .strings = 64, .depth = 8 }) = .{};
};

test "ct.scrollArea restyled: the same frames as openAreaFace, wheel, drag, track and keys" {
    const h = &restyled.h;
    h.init();
    var in: Input = .{ .viewport = .{ 200, 200 }, .pointer = .{ 50, 50 } };
    _ = try h.frame(&in);
    in.wheel = .{ 0, -1 };
    _ = try h.frame(&in);
    in.wheel = .{ 0, 0 };
    try testing.expect(h.app.area.offset[1] > 0);
    // Drag the vertical thumb down.
    const t = h.ctx.trees[h.ctx.cur];
    const thumb = t.rect(t.find(Id.from("canvas").with(5)));
    in.pointer = .{ (thumb.x0 + thumb.x1) / 2, (thumb.y0 + thumb.y1) / 2 };
    for ([_]f32{ 0, 0, 10, 20, 20 }, [_]bool{ false, true, true, true, false }) |dy, down| {
        in.pointer[1] += dy;
        in.buttons.left = down;
        _ = try h.frame(&in);
    }
    // A click on the horizontal track after its thumb pages right; then focus and Home.
    const track = h.ctx.trees[h.ctx.cur].rect(h.ctx.trees[h.ctx.cur].find(Id.from("canvas").with(6)));
    in.pointer = .{ track.x1 - 3, (track.y0 + track.y1) / 2 };
    for ([_]bool{ true, false }) |down| {
        in.buttons.left = down;
        _ = try h.frame(&in);
    }
    try testing.expect(h.app.area.offset[0] > 0);
    in.pointer = .{ 50, 50 };
    for ([_]bool{ true, false }) |down| {
        in.buttons.left = down;
        _ = try h.frame(&in);
    }
    const ev = [_]Input.Event{.{ .kind = .press, .code = keys.map.home }};
    in.events = &ev;
    _ = try h.frame(&in);
    try testing.expectEqual(@as(f32, 0), h.app.area.offset[1]);
    try testing.expectEqual(h.app.area, h.ui.signals.state.area);
}

test "ct.scrollArea: a non-finite offset the app set fails the frame, rows at offset 0" {
    const Ui = base.ComptimeUi(restyled.PageState, restyled.spec, .default);
    var ui: Ui = .{};
    var in: Input = .{ .viewport = .{ 200, 200 } };
    const fine = ui.frame(&in, .{});
    try testing.expectEqual(@as(?anyerror, null), fine.failure);
    const count = fine.tree.len;
    ui.signals.set(.area, .{ .offset = .{ std.math.nan(f32), 0 } });
    // The step fails first; the push measures the same offset and fails the same way.
    const out = ui.frame(&in, .{});
    try testing.expectEqual(@as(?anyerror, error.InvalidGeometry), out.failure);
    try testing.expectEqual(count, out.tree.len);
    const view = out.tree.find(Id.from("canvas").with(1));
    try testing.expectEqual(@as(f32, 0), out.tree.c.scroll[0][view]);
    try testing.expectEqual(@as(f32, 0), out.tree.c.scroll[1][view]);
    // A rebuild runs no step: only the push sees the offset.
    const again = ui.rebuild(&in, .{});
    try testing.expectEqual(@as(?anyerror, error.InvalidGeometry), again.failure);
}

test "openAreaFace: the theme's styles draw as openArea" {
    const S = struct {
        var state: [2]State = .{ .{}, .{} };
        fn build(f: *Frame, k: u1) void {
            const bounds: Rect = .{ .x0 = 10, .y0 = 10, .x1 = 110, .y1 = 110 };
            const handle = (if (k == 0) openArea(f, .from("canvas"), &state[k], bounds, .{ 250, 300 }, .{}, .{}) else openAreaFace(f, .from("canvas"), &state[k], bounds, .{ 250, 300 }, .{}, .{}, outer_style)) catch unreachable;
            _ = f.leaf(.from("content"), .{ .size = .{ .px(250), .px(300) }, .fill = .white });
            close(f, handle);
        }
    };
    try @import("base.zig").expectSameFace(.{ .nodes = 32, .texts = 4, .customs = 1, .strings = 64, .depth = 8 }, S.build, .{ 105, 50 });
    try std.testing.expectEqual(S.state[0], S.state[1]);
}

test "two-axis styled viewport consumes input and emits semantic bars through ordinary Frame" {
    const context = @import("../runtime/context.zig");
    const mem = @import("../core/mem.zig");
    const limits: context.Limits = .{ .nodes = 32, .texts = 4, .customs = 1, .strings = 64, .depth = 8 };
    var raw: [context.Context.requiredBytes(limits)]u8 align(mem.column_align) = undefined;
    var ctx = try context.Context.init(&raw, limits);
    var state: State = .{};
    var input: @import("../core/input.zig").Input = .{ .viewport = .{ 200, 200 }, .pointer = .{ 30, 30 } };
    var result: context.Output = undefined;
    for (0..2) |frame| {
        input.scroll = if (frame == 0) .{ 0, 0 } else .{ -15, -25 };
        var f = ctx.begin(&input);
        const handle = try openArea(&f, .from("canvas"), &state, .{ .x0 = 10, .y0 = 10, .x1 = 110, .y1 = 110 }, .{ 250, 300 }, .{}, .{});
        _ = f.leaf(.from("content"), .{ .size = .{ .px(250), .px(300) }, .fill = .white });
        close(&f, handle);
        result = f.end(.{});
    }
    try std.testing.expectEqual([2]f32{ 15, 25 }, state.offset);
    const content = result.tree.find(.from("content"));
    const view = result.tree.find(Id.from("canvas").with(1));
    try std.testing.expectEqual(result.tree.rect(view).x0 - 15, result.tree.rect(content).x0);
    try std.testing.expectEqual(result.tree.rect(view).y0 - 25, result.tree.rect(content).y0);
    try std.testing.expectEqual(@backingInt(a11y.Role.scroll_view), result.tree.c.role[view]);
    inline for (0..2) |axis| {
        const bar = result.tree.find(Id.from("canvas").with(@intCast(6 + axis)));
        try std.testing.expectEqual(@backingInt(a11y.Role.scroll_bar), result.tree.c.role[bar]);
        try std.testing.expect(result.tree.c.value[bar] > 0);
    }
    try std.testing.expect(result.draw.quad_len >= 5);
}
