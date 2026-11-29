//! Popover (tier 2): a button that opens a floating panel next to it, the WAI-ARIA APG
//! non-modal dialog pattern. Written against the public API of tiers 0 and 1, after the recipe
//! in base.zig. The panel floats (`Style.float`) under the root at an offset taken from the
//! trigger's rect of the last frame (`Frame.lastRect`), so it is drawn above the page and takes
//! no part in its flow (prototype/ui.zig, `Style.float`).
//!
//! The open panel sits on a scrim: a transparent float the size of the viewport, under the
//! panel. A press on the scrim (anywhere outside the panel) closes the popover and is not
//! passed on, as a light-dismiss popover does.
//!
//! Also here, for the other overlay widgets (tooltip, menu, dialog, ...): `Part`, `partId` and
//! `itemId` (the ids of an overlay's parts under its `Id`) and `keys`.
//!
//! Runtime: `trigger` in the page's flow, then, under the root after the page,
//! `if (begin(f, th, .from("more"), &open)) { content; end(f); }`.
//!
//! Comptime, in `base.ComptimeUi` beside any widget: `ct.button(th, .details, .open, "Details")`
//! in the flow and `ct.popover(th, .details, .open, children)` last in the root.

const std = @import("std");
const base = @import("base.zig");
const button_zig = @import("button.zig");
const label_zig = @import("label.zig");
const types = @import("../core/types.zig");
const simd = @import("../core/simd.zig");
const mem = @import("../core/mem.zig");
const Tree = @import("../core/tree.zig").Tree;
const Texts = @import("../core/texts.zig").Texts;
const Input = @import("../core/input.zig").Input;
const Frame = @import("../runtime/frame.zig").Frame;
const context = @import("../runtime/context.zig");
const spec_zig = @import("../comptime/spec.zig");
const a11y = @import("../a11y/tree.zig");
const Spec = spec_zig.Spec;
const Theme = base.Theme;
const Id = types.Id;
const Rect = types.Rect;
const Style = types.Style;
const Response = types.Response;
const none = types.none;

// ---- parts: what an overlay names under its id -----------------------------------------------

/// The parts an overlay names under its id: `id.with(@intFromEnum(part))`, and an item k
/// `id.with(item_base + k)`. Both front ends build the same ids.
pub const Part = enum(u32) { trigger = 1, scrim, panel, backdrop, list, sub, input, button, grid, prev, next, title, bar, dialog, _ };

/// Where an overlay's items start under its id, clear of every `Part`.
pub const item_base: u32 = 0x100;

/// The id of part `p` of the overlay `id`.
pub fn partId(id: Id, p: Part) Id {
    return id.with(@backingInt(p));
}

/// `base.ctResponse` with `pressed` set to `held`: `ComptimeUi` reports a press as held, and
/// the behaviour functions read `pressed` where the runtime's `Interaction` sets it.
pub fn ctPress(ui: anytype, comptime row: u32, event: anytype, in: *const Input) Response {
    var r = base.ctResponse(ui, row, event, in);
    r.pressed = r.held;
    return r;
}

/// The id of item `k` (by position) of the overlay `id`.
pub fn itemId(id: Id, k: u32) Id {
    return id.with(item_base + k);
}

/// The name of a part in the comptime form's `Events.Widget` (`Spec.id`): `name_part`. The
/// tree's id of the row is `partId` / `itemId` (`Spec.id_value`), not the hash of this.
pub fn partName(comptime name: []const u8, comptime part: []const u8) [:0]const u8 {
    return name ++ "_" ++ part;
}

// ---- look -------------------------------------------------------------------------------------

/// The scrim: a transparent float over the whole viewport.
pub fn scrimStyle(viewport: [2]f32) Style {
    return .{ .float = true, .size = .{ .px(viewport[0]), .px(viewport[1]) } };
}

/// The panel, floating `th.gap` below the trigger's rect `at` (last frame's), left edges
/// aligned: a panel-coloured column with the control outline, padded like a button.
pub fn panelStyle(th: *const Theme, at: Rect) Style {
    return .{
        .float = true,
        .offset = .{ at.x0, at.y1 + th.gap },
        .pad = @splat(th.pad),
        .gap = th.gap,
        .fill = th.panel,
        .border = 1,
        .border_color = th.control_hot,
        .radius = th.radius,
    };
}

/// `face` floating where `placed` (this file's `panelStyle`, or a menu's or a tooltip's style
/// below its anchor) puts it: the `…Face` variants of the overlays restyle the look, not the
/// placement.
pub fn anchored(face: Style, placed: Style) Style {
    var s = face;
    s.float = true;
    s.offset = placed.offset;
    return s;
}

/// The style of a row no overlay hook claims: a label as specified, a container with an id
// ---- behaviour: pure functions of the state and what happened --------------------------------

/// Scancodes of the keys the overlay widgets read, as USB HID usage ids (as `focus.Keymap`;
/// what SDL and the web's `KeyboardEvent.code` map to).
pub const keys = struct {
    pub const enter: u8 = 0x28;
    pub const escape: u8 = 0x29;
    pub const tab: u8 = 0x2b;
    pub const space: u8 = 0x2c;
    pub const f10: u8 = 0x43;
    pub const right: u8 = 0x4f;
    pub const left: u8 = 0x50;
    pub const down: u8 = 0x51;
    pub const up: u8 = 0x52;
    pub const home: u8 = 0x4a;
    pub const end: u8 = 0x4d;
    /// The context-menu ("Application") key.
    pub const menu: u8 = 0x65;
};

/// Key `code` went down (or repeated) in this frame's events.
pub fn keyPressed(in: *const Input, code: u8) bool {
    return keyCount(in, code, .{}, false) != 0;
}

/// Times key `code` went down this frame, auto-repeat included; with `exact`, only with exactly
/// `mods` held.
pub fn keyCount(in: *const Input, code: u8, mods: Input.Mods, exact: bool) u32 {
    var n: u32 = 0;
    for (in.events) |e| {
        const went = simd.orB(e.kind == .press, e.kind == .repeat);
        const same = simd.orB(!exact, @as(u8, @bitCast(e.mods)) == @as(u8, @bitCast(mods)));
        n += @intFromBool(simd.andB(went, simd.andB(e.code == code, same)));
    }
    return n;
}

/// Clicking the trigger toggles the popover.
pub const toggle = base.toggle;

/// An open popover stays open unless the pointer went down outside it (on the scrim) or
/// Escape was pressed.
pub fn dismiss(open: bool, outside: bool, escape: bool) bool {
    return simd.andB(open, !simd.orB(outside, escape));
}

/// Whether optional event or widget `w` (a `?Events.Event` or `?Events.Widget`) is the widget
/// named `name`.
pub fn isWidget(w: anytype, comptime name: []const u8) bool {
    const T = @typeInfo(@TypeOf(w)).optional.child;
    const x = w orelse return false;
    if (@typeInfo(T) == .@"union") return std.meta.activeTag(x) == @field(std.meta.Tag(T), name);
    return x == @field(T, name);
}

// ---- runtime front end ------------------------------------------------------------------------

/// The trigger: a button `id` showing `text`. A click toggles `open`.
pub fn trigger(f: *Frame, th: *const Theme, id: Id, open: *bool, text: []const u8) Response {
    const r = button_zig.button(f, th, id, text);
    open.* = toggle(open.*, r.clicked);
    return r;
}

/// Opens the scrim and the panel of popover `id` if it is open, and returns whether it did;
/// the caller then adds the content and calls `end`. Call it at the root's depth, after the
/// rest of the page, so the panel is drawn on top.
/// A press outside the panel (on the scrim, which last frame's tree has while it is open) or
/// Escape closes it first.
pub fn begin(f: *Frame, th: *const Theme, id: Id, open: *bool) bool {
    return beginFace(f, th, id, open, panelStyle(th, .{}));
}

/// `begin` with the panel laid out by `face` instead of `panelStyle`; it still floats below
/// the trigger (`anchored`).
pub fn beginFace(f: *Frame, th: *const Theme, id: Id, open: *bool, face: Style) bool {
    const scrim = partId(id, .scrim);
    // The scrim's response is asked for before it is built: if it closes the popover, the
    // scrim is not built at all, as in the comptime front end.
    open.* = dismiss(open.*, f.ctx.inter.response(scrim).pressed, keyPressed(f.in, keys.escape));
    if (!open.*) return false;
    _ = f.interact(f.open(scrim, scrimStyle(f.in.viewport)), overlay_sense);
    const p = f.open(partId(id, .panel), anchored(face, panelStyle(th, f.lastRect(id))));
    _ = f.interact(p, overlay_sense);
    f.tree().c.role[p.ix()] = @backingInt(role);
    return true;
}

/// How the scrim and the panel take the pointer: they are hit, so what is under them is not.
pub const overlay_sense: types.Sense = .{ .hover = true, .click = true };

/// Closes the panel and the scrim `begin` opened.
pub fn end(f: *Frame) void {
    f.close();
    f.close();
}

// ---- accessibility ------------------------------------------------------------------------------

/// The panel's role: a non-modal dialog (WAI-ARIA APG dialog pattern). Its value is 0.
pub const role: a11y.Role = .dialog;

/// The semantics of popover `id` the tree's columns cannot hold, written into `s` after
/// `Semantics.clear` and before `a11y.names` and `a11y.states`: the trigger is expandable, and
/// expanded while the panel is in `t` (`aria-expanded`); the panel is named by the trigger
/// (`aria-labelledby`), so the dialog reads as "Details". Works on either front end's tree.
pub fn semantics(t: *const Tree, s: *a11y.Semantics, id: Id) void {
    const trig = t.find(id);
    if (trig == none) return;
    const panel = t.find(partId(id, .panel));
    s.c.state[trig] |= a11y.State.bitsOf(.{ .expandable = true, .expanded = panel != none });
    if (panel != none) s.c.labelled_by[panel] = trig;
}

/// Room for the accessibility export of a tree of up to `cap` rows: `a11y.Semantics` and an
/// `a11y.Export` in one buffer, for a widget's tests and for applications that check one.
pub fn Semantic(comptime cap: u32) type {
    return struct {
        const Self = @This();
        buf: [bytes]u8 align(mem.column_align) = undefined,
        s: a11y.Semantics = undefined,
        out: a11y.Export = undefined,

        fn carve(carver: *mem.Carver) struct { a11y.Semantics, a11y.Export } {
            return .{ a11y.Semantics.init(carver, cap), a11y.Export.init(carver, cap) };
        }
        const bytes = blk: {
            @setEvalBranchQuota(20_000);
            var counter: mem.Carver = .{ .buf = null };
            _ = carve(&counter);
            break :blk counter.off;
        };

        /// Carves the columns and clears the inputs; write widget semantics into the result.
        pub fn begin(x: *Self) *a11y.Semantics {
            var carver: mem.Carver = .{ .buf = &x.buf };
            x.s, x.out = carve(&carver);
            x.s.clear();
            return &x.s;
        }

        /// Names, states and the flat export of `t`, whose text runs are `tx` over `strings`.
        pub fn finish(x: *Self, t: *const Tree, tx: *const Texts, strings: []const u8) *const a11y.Export {
            a11y.names(t, &x.s);
            a11y.states(t, &x.s);
            a11y.flatten(t, tx, strings, &x.s, &x.out);
            return &x.out;
        }
    };
}

/// Whether two exports say the same to assistive technology: rows, roles, states, values,
/// ranges and names (by hash, as the front ends keep their bytes in different buffers).
pub fn sameSemantics(a: *const a11y.Export, b: *const a11y.Export) bool {
    const n = a.len;
    if (n != b.len) return false;
    for (a.c.range, b.c.range) |x, y| if (!std.mem.eql(f32, x[0..n], y[0..n])) return false;
    return std.mem.eql(u8, a.c.role[0..n], b.c.role[0..n]) and std.mem.eql(u16, a.c.state[0..n], b.c.state[0..n]) and
        std.mem.eql(f32, a.c.value[0..n], b.c.value[0..n]) and std.mem.eql(u32, a.c.name_hash[0..n], b.c.name_hash[0..n]) and
        std.mem.eql(u32, a.c.parent[0..n], b.c.parent[0..n]);
}

// ---- comptime front end in base.ComptimeUi ----------------------------------------------------

pub const ct = struct {
    /// The button that opens and closes popover `name`, bound to the bool field `open`,
    /// showing `text` (a literal or a string field). Its runtime twin is `trigger`.
    pub fn button(comptime th: Theme, comptime name: @EnumLiteral(), comptime open: @EnumLiteral(), comptime text: anytype) Spec {
        var b = button_zig.ct.button(th, name, text);
        b.bind = @tagName(open);
        b.widget = Comptime(th, @tagName(name), @tagName(open)).Trigger;
        return b;
    }

    /// The scrim and the panel of popover `name` holding `children` (any spec nodes), live
    /// while `open` is true (`spec.when`); put it last in the page's root. A press outside the
    /// panel or Escape closes it. Its runtime twin is `begin` ... `end`.
    pub fn popover(comptime th: Theme, comptime name: @EnumLiteral(), comptime open: @EnumLiteral(), comptime children: anytype) Spec {
        return popoverFace(th, name, open, panelStyle(&th, .{}), children);
    }

    /// `popover` with the panel laid out by `face` instead of `panelStyle`; it still floats
    /// below the button (`anchored`). Its runtime twin is `beginFace`.
    pub fn popoverFace(comptime th: Theme, comptime name: @EnumLiteral(), comptime open: @EnumLiteral(), comptime face: Style, comptime children: anytype) Spec {
        const id = @tagName(name);
        var panel = spec_zig.col(face, children);
        panel.id = partName(id, "panel");
        panel.id_value = partId(.from(id), .panel);
        return spec_zig.when(open, .{ .kind = .col, .id = partName(id, "scrim"), .id_value = partId(.from(id), .scrim), .widget = Comptime(th, id, @tagName(open)).Layer, .children = &.{panel} });
    }
};

/// The custom widgets (`Spec.widget`) of `ct.button` and `ct.popover`: the button's `step`
/// toggles on its click and closes on a press on the scrim or Escape, as `trigger` and `begin`
/// do at run time, and keeps the button's rect for the panel's `push`.
pub fn Comptime(comptime th: Theme, comptime name: [:0]const u8, comptime open: []const u8) type {
    return struct {
        pub const Trigger = struct {
            pub const focusable = true;

            pub fn bindError(comptime State: type, comptime bound: []const u8) ?[]const u8 {
                return base.fieldError(State, "popover '" ++ name ++ "'", bound, bool);
            }

            pub fn step(ui: anytype, comptime row: u32, event: anytype, in: *const Input) void {
                const U = @TypeOf(ui.*);
                const at = ui.lastRect(row);
                ui.keep(Trigger).* = .{ at.x0, at.y0, at.x1, at.y1 };
                const scrim: U.Events.Widget = @field(U.Events.Widget, partName(name, "scrim"));
                const r = base.ctResponse(ui, row, event, in);
                const toggled = toggle(@field(ui.signals.state, open), button_zig.activated(r.clicked, r.focused, in));
                ui.signals.set(comptime U.field(open), dismiss(toggled, ui.pointer.pressed == scrim, keyPressed(in, keys.escape)));
            }

            pub fn push(ui: anytype, comptime n: Spec, parent: u32, next: *u32, in: *const Input) void {
                const t = &ui.tables.t;
                var st = n.style;
                st.fill = button_zig.buttonFill(&th, ui.response(next.*, in));
                const i = t.push(parent, .from(name), &st);
                next.* += 1;
                ui.push(comptime spec_zig.inheritText(n.children[0], n.text_style), i, next, in);
                t.seal(i);
            }
        };

        pub const Layer = struct {
            pub const holds_content = true;

            pub fn push(ui: anytype, comptime n: Spec, parent: u32, next: *u32, in: *const Input) void {
                const t = &ui.tables.t;
                const k = ui.keep(Trigger).*;
                const sc = t.push(parent, partId(.from(name), .scrim), &scrimStyle(in.viewport));
                const p = t.push(sc, partId(.from(name), .panel), &anchored(n.children[0].style, panelStyle(&th, .{ .x0 = k[0], .y0 = k[1], .x1 = k[2], .y1 = k[3] })));
                t.c.role[p] = @backingInt(role);
                next.* += 2;
                inline for (n.children[0].children) |c| ui.push(c, p, next, in);
                t.seal(p);
                t.seal(sc);
            }
        };
    };
}

// ---- example page, replay and golden frames ---------------------------------------------------

/// The example page: a toolbar with the trigger and a label, and the popover's panel with two
/// labels, in both front ends (`ct.button`, `ct.popover` in `base.ComptimeUi`), in theme `th`. The tests and the golden images
/// (tools/golden/) run it.
pub fn Example(comptime th: Theme) type {
    return struct {
        pub const toolbar_style: Style = .{ .dir = .x, .size = .{ .fill, .fit }, .pad = @splat(8), .gap = 8, .cross = .center, .fill = th.panel };

        pub const App = struct {
            open: bool = false,

            pub fn build(app: *App, f: *Frame) void {
                _ = f.open(.none, .{});
                _ = f.open(.none, toolbar_style);
                _ = trigger(f, &th, .from("details"), &app.open, "Details");
                _ = label_zig.label(f, &th, "Layer 0");
                f.close();
                if (begin(f, &th, .from("details"), &app.open)) {
                    _ = label_zig.label(f, &th, "Exposure 0.25");
                    _ = label_zig.label(f, &th, "Gamma 2.2");
                    end(f);
                }
                f.close();
            }
        };

        pub const State = struct { open: bool = false };
        pub const spec = spec_zig.col(.{}, .{
            spec_zig.row(toolbar_style, .{ ct.button(th, .details, .open, "Details"), label_zig.ct.label(th, "Layer 0") }),
            ct.popover(th, .details, .open, .{ label_zig.ct.label(th, "Exposure 0.25"), label_zig.ct.label(th, "Gamma 2.2") }),
        });
        pub const Ui = base.ComptimeUi(State, spec, th);
        pub const limits: context.Limits = .{ .nodes = 64, .texts = 16, .customs = 1, .strings = 1024, .depth = 8 };
        pub const Run = base.Harness(App, Ui, limits);
    };
}

/// Input for `Example(.default)` at 800 x 600, one commented line per frame.
pub const replay = @embedFile("testdata/popover.replay");

/// The frames of `replay` kept as golden images, by name (tools/golden/ref/widgets/<name>.png).
pub const golden_frames = .{
    .{ "popover-rest", 0 },
    .{ "popover-hover", 1 },
    .{ "popover-open", 3 },
    .{ "popover-panel", 5 },
    .{ "popover-closed", 7 },
};

/// What tools/golden/ dumps: the page's harness over `replay`.
pub const golden = struct {
    pub const Run = Example(.default).Run;
    pub const src = replay;
    pub const frames = golden_frames;
};

// ---- tests ------------------------------------------------------------------------------------

const testing = std.testing;
const Page = Example;

const Default = Page(.default);
var harness: Default.Run = .{};

test "beginFace: the theme's styles draw as begin" {
    const S = struct {
        var open: [2]bool = .{ true, true };
        fn build(f: *Frame, k: u1) void {
            const th: *const Theme = &.default;
            _ = trigger(f, th, .from("info"), &open[k], "Info");
            if (if (k == 0) begin(f, th, .from("info"), &open[k]) else beginFace(f, th, .from("info"), &open[k], panelStyle(th, .{}))) {
                _ = label_zig.label(f, th, "Details");
                end(f);
            }
        }
    };
    try base.expectSameFace(.{ .nodes = 16, .texts = 4, .customs = 1, .strings = 64, .depth = 8 }, S.build, .{ 300, 200 });
    try testing.expectEqual(S.open[0], S.open[1]);
}

test "Popover: the page agrees in both front ends, closed and open" {
    const h = &harness;
    h.init();
    var in: Input = .{ .viewport = .{ 400, 300 } };
    const closed = try h.frame(&in);
    try testing.expectEqual(@as(u32, 6), closed.runtime.tree.len);
    h.app.open = true;
    h.ui.signals.set(.open, true);
    for (0..2) |_| {
        const out = try h.frame(&in);
        try testing.expectEqual(@as(u32, 10), out.runtime.tree.len);
    }
    // The panel hangs below the trigger.
    const t = (try h.frame(&in)).runtime.tree;
    const at = t.rect(t.find(.from("details")));
    const panel = t.rect(t.find(partId(.from("details"), .panel)));
    try testing.expectEqual(at.x0, panel.x0);
    try testing.expectEqual(at.y1 + Theme.default.gap, panel.y0);
}

/// The popover restyled as a page does from data: `beginFace` against `ct.popoverFace`.
const restyled = struct {
    const th: Theme = .default;
    const E = Example(th);
    const face: Style = blk: {
        var s = panelStyle(&th, .{});
        s.pad = @splat(13);
        s.fill = .rgb(20, 40, 60);
        s.border = 3;
        break :blk s;
    };
    const App = struct {
        open: bool = false,
        pub fn build(app: *App, f: *Frame) void {
            _ = f.open(.none, .{});
            _ = f.open(.none, E.toolbar_style);
            _ = trigger(f, &th, .from("details"), &app.open, "Details");
            _ = label_zig.label(f, &th, "Layer 0");
            f.close();
            if (beginFace(f, &th, .from("details"), &app.open, face)) {
                _ = label_zig.label(f, &th, "Exposure 0.25");
                end(f);
            }
            f.close();
        }
    };
    const spec = spec_zig.col(.{}, .{
        spec_zig.row(E.toolbar_style, .{ ct.button(th, .details, .open, "Details"), label_zig.ct.label(th, "Layer 0") }),
        ct.popoverFace(th, .details, .open, face, .{label_zig.ct.label(th, "Exposure 0.25")}),
    });
    var h: base.Harness(App, base.ComptimeUi(E.State, spec, th), E.limits) = .{};
};

test "ct.popoverFace: the same frames as beginFace over the replay" {
    _ = try base.expectReplayAgrees(&restyled.h, replay);
    try testing.expectEqual(restyled.h.app.open, restyled.h.ui.signals.state.open);
}

test "panelStyle: the theme's tokens, below the trigger" {
    const th: Theme = .default;
    const s = panelStyle(&th, .{ .x0 = 10, .y0 = 20, .x1 = 60, .y1 = 40 });
    try testing.expect(s.float);
    try testing.expectEqual([2]f32{ 10, 40 + th.gap }, s.offset);
    try testing.expectEqual(th.panel, s.fill);
    try testing.expectEqual(th.control_hot, s.border_color);
    try testing.expectEqual(@as(f32, 1), s.border);
    try testing.expectEqual(th.radius, s.radius);
    try testing.expectEqual([4]f32{ th.pad, th.pad, th.pad, th.pad }, s.pad);
    // The scrim is invisible and covers the viewport.
    const sc = scrimStyle(.{ 400, 300 });
    try testing.expect(sc.float);
    try testing.expectEqual(types.Color.transparent, sc.fill);
    try testing.expectEqual([2]types.Size{ .px(400), .px(300) }, sc.size);
}

/// Other tokens, for the restyling tests.
const light: Theme = .{ .panel = .rgb(240, 240, 240), .control_hot = .rgb(180, 180, 190), .text = .rgb(20, 20, 20), .pad = 12, .gap = 10, .radius = 0 };

test "ct.button, ct.popover: the example replay in base.ComptimeUi gives the runtime popover's frames" {
    const Replay = @import("../core/input.zig").Replay;
    const h = &harness;
    h.init();
    var text: [16]u8 = undefined;
    var evs: [8]Input.Event = undefined;
    var contacts: [1]Input.Contact = undefined;
    var r: Replay = .{ .src = replay };
    var opened: u32 = 0;
    while (try r.next(.{ .text = &text, .events = &evs, .contacts = &contacts })) |in| {
        _ = try h.frame(in);
        try testing.expectEqual(h.app.open, h.ui.signals.state.open);
        opened += @intFromBool(h.app.open);
    }
    try testing.expect(opened > 0);
}

test "Popover: another theme restyles both front ends alike" {
    const th = light;
    const S = struct {
        var h: Page(light).Run = .{};
    };
    S.h.init();
    const in: Input = .{ .viewport = .{ 400, 300 } };
    _ = try S.h.frame(&in);
    S.h.app.open = true;
    S.h.ui.signals.set(.open, true);
    _ = try S.h.frame(&in);
    const out = try S.h.frame(&in);
    const t = out.runtime.tree;
    const panel = t.find(partId(.from("details"), .panel));
    try testing.expectEqual(th.panel.bitsOf(), t.c.look[panel].fill);
    try testing.expectEqual(t.rect(t.find(.from("details"))).y1 + 10, t.rect(panel).y0);
}

test "Popover: the example replay gives the same frames in both front ends" {
    const Replay = @import("../core/input.zig").Replay;
    const h = &harness;
    h.init();
    var text: [16]u8 = undefined;
    var evs: [8]Input.Event = undefined;
    var contacts: [1]Input.Contact = undefined;
    const buf: Replay.Buffers = .{ .text = &text, .events = &evs, .contacts = &contacts };
    var r: Replay = .{ .src = replay };
    var open: [12]bool = undefined;
    var rows: [12]u32 = undefined;
    var fills: [12]u32 = undefined;
    while (try r.next(buf)) |in| {
        const k = h.frames;
        const out = try h.frame(in);
        const t = out.runtime.tree;
        try testing.expectEqual(h.app.open, h.ui.signals.state.open);
        open[k] = h.app.open;
        rows[k] = t.len;
        fills[k] = t.c.look[t.find(.from("details"))].fill;
        if (k == 3) {
            // The rects the replay's comments give.
            try testing.expectEqual(Rect{ .x0 = 8, .y0 = 8, .x1 = 83, .y1 = 42 }, t.rect(t.find(.from("details"))));
            try testing.expectEqual(Rect{ .x0 = 8, .y0 = 48, .x1 = 133, .y1 = 105 }, t.rect(t.find(partId(.from("details"), .panel))));
            try testing.expectEqual(Rect{ .x0 = 0, .y0 = 0, .x1 = 800, .y1 = 600 }, t.rect(t.find(partId(.from("details"), .scrim))));
        }
    }
    try testing.expectEqual(@as(u32, 12), h.frames);
    try testing.expectEqualSlices(bool, &.{ false, false, false, true, true, true, true, false, false, false, true, false }, &open);
    try testing.expectEqualSlices(u32, &.{ 6, 6, 6, 10, 10, 10, 10, 6, 6, 6, 10, 6 }, &rows);
    const c = Theme.default.controlFills();
    // Rest, hot, held, then hot on the release frame; under the scrim it is not hot.
    try testing.expectEqualSlices(u32, &.{ c[0].bitsOf(), c[1].bitsOf(), c[3].bitsOf(), c[1].bitsOf() }, fills[0..4]);
    try testing.expectEqual(c[0].bitsOf(), fills[4]);
}

test "golden_frames: name frames the replay has" {
    inline for (golden_frames) |g| try testing.expect(g[1] < 12);
}

test "dismiss, toggle, keyPressed: the behaviour as pure functions" {
    try testing.expect(dismiss(true, false, false));
    try testing.expect(!dismiss(true, true, false));
    try testing.expect(!dismiss(true, false, true));
    try testing.expect(!dismiss(false, false, false));
    try testing.expect(toggle(false, true) and !toggle(true, true) and toggle(true, false));
    const evs = [_]Input.Event{ .{ .kind = .release, .code = keys.escape }, .{ .kind = .press, .code = keys.enter, .mods = .{ .shift = true } } };
    const in: Input = .{ .events = &evs };
    try testing.expect(!keyPressed(&in, keys.escape));
    try testing.expect(keyPressed(&in, keys.enter));
    try testing.expectEqual(@as(u32, 0), keyCount(&in, keys.enter, .{}, true));
    try testing.expectEqual(@as(u32, 1), keyCount(&in, keys.enter, .{ .shift = true }, true));
}

/// Where a step of a scripted run points: the centre of a part's rect last frame, or a point.
const Aim = union(enum) { part: Id, at: [2]f32 };
const Step = struct { aim: Aim, left: bool = false, key: ?u8 = null, open: bool };

/// Runs `script` through both front ends in theme `th`, aiming at last frame's rects, and
/// requires the open state after every step in both.
fn expectScript(comptime th: Theme, script: []const Step) !void {
    const S = struct {
        var h: Page(th).Run = .{};
    };
    const h = &S.h;
    h.init();
    var in: Input = .{ .viewport = .{ 400, 300 } };
    var ev: [1]Input.Event = undefined;
    var last = (try h.frame(&in)).runtime.tree;
    for (script) |st| {
        in.pointer = switch (st.aim) {
            .at => |p| p,
            .part => |id| blk: {
                const r = last.rect(last.find(id));
                break :blk .{ (r.x0 + r.x1) * 0.5, (r.y0 + r.y1) * 0.5 };
            },
        };
        in.buttons.left = st.left;
        in.events = &.{};
        if (st.key) |k| {
            ev[0] = .{ .kind = .press, .code = k };
            in.events = &ev;
        }
        last = (try h.frame(&in)).runtime.tree;
        try testing.expectEqual(st.open, h.app.open);
        try testing.expectEqual(st.open, h.ui.signals.state.open);
    }
}

test "Popover: click opens; a press inside keeps it; a press outside or Escape closes" {
    try expectScript(.default, &.{
        .{ .aim = .{ .part = .from("details") }, .open = false }, // hover
        .{ .aim = .{ .part = .from("details") }, .left = true, .open = false }, // hold
        .{ .aim = .{ .part = .from("details") }, .open = true }, // click: open
        .{ .aim = .{ .part = partId(.from("details"), .panel) }, .open = true },
        .{ .aim = .{ .part = partId(.from("details"), .panel) }, .left = true, .open = true }, // press inside
        .{ .aim = .{ .part = partId(.from("details"), .panel) }, .open = true },
        .{ .aim = .{ .at = .{ 380, 280 } }, .left = true, .open = false }, // press outside: closed
        .{ .aim = .{ .at = .{ 380, 280 } }, .open = false },
        .{ .aim = .{ .part = .from("details") }, .left = true, .open = false },
        .{ .aim = .{ .part = .from("details") }, .open = true }, // open again
        .{ .aim = .{ .part = .from("details") }, .left = true, .open = false }, // the trigger is under the scrim: closes
        .{ .aim = .{ .part = .from("details") }, .open = false }, // and its release is no click
        .{ .aim = .{ .part = .from("details") }, .left = true, .open = false },
        .{ .aim = .{ .part = .from("details") }, .open = true },
        .{ .aim = .{ .part = .from("details") }, .key = keys.escape, .open = false }, // Escape
        .{ .aim = .{ .part = .from("details") }, .key = keys.escape, .open = false }, // Escape when closed: nothing
    });
}

/// The export row of tree row `node`; `none` if it is not exported.
pub fn exportRow(e: *const a11y.Export, node: u32) u32 {
    for (0..e.len) |k| if (e.c.node[k] == node) return @intCast(k);
    return none;
}

var sem: [2]Semantic(64) = .{ .{}, .{} };

/// The accessibility export of the harness's last frame in each front end, with popover
/// `name`'s semantics.
fn exports(h: anytype, id: Id, pair: anytype) [2]*const a11y.Export {
    const rt = pair.runtime;
    const cp = pair.comptime_;
    semantics(rt.tree, sem[0].begin(), id);
    semantics(cp.tree, sem[1].begin(), id);
    return .{
        sem[0].finish(rt.tree, rt.texts, h.ctx.strings[h.ctx.cur].buf),
        sem[1].finish(cp.tree, &h.ui.tables.tx, h.ui.tables.strings.buf),
    };
}

test "Popover: the panel is a dialog named by its trigger, which is expanded while it is open" {
    const h = &harness;
    h.init();
    const in: Input = .{ .viewport = .{ 400, 300 } };
    var pair = try h.frame(&in);
    var e = exports(h, .from("details"), pair);
    try testing.expect(sameSemantics(e[0], e[1]));
    var trig = exportRow(e[0], pair.runtime.tree.find(.from("details")));
    const trig_closed = e[0].c.state[trig];
    try testing.expectEqual(@backingInt(a11y.Role.button), e[0].c.role[trig]);
    try testing.expectEqual(a11y.State.bitsOf(.{ .expandable = true }), trig_closed);
    h.app.open = true;
    h.ui.signals.set(.open, true);
    _ = try h.frame(&in);
    pair = try h.frame(&in);
    e = exports(h, .from("details"), pair);
    try testing.expect(sameSemantics(e[0], e[1]));
    trig = exportRow(e[0], pair.runtime.tree.find(.from("details")));
    const dialog = exportRow(e[0], pair.runtime.tree.find(partId(.from("details"), .panel)));
    try testing.expectEqual(@backingInt(a11y.Role.dialog), e[0].c.role[dialog]);
    try testing.expectEqual(a11y.State.bitsOf(.{ .expandable = true, .expanded = true }), e[0].c.state[trig]);
    try testing.expectEqual(std.hash.Fnv1a_32.hash("Details"), e[0].c.name_hash[dialog]);
    try testing.expectEqual(@as(f32, 0), e[0].c.value[dialog]);
    // Its two labels are its children; the scrim (no role) is not exported.
    try testing.expectEqual(@as(u32, 2), e[0].c.kids[dialog]);
    try testing.expectEqual(e[0].c.parent[dialog + 1], dialog);
}

test "Popover: the parts' ids are distinct and the items clear of them" {
    const id: Id = .from("details");
    try testing.expect(partId(id, .scrim) != partId(id, .panel));
    try testing.expect(partId(id, .panel) != id);
    try testing.expect(itemId(id, 0) != partId(id, .dialog));
    try testing.expect(itemId(id, 1) != itemId(id, 0));
}

test {
    std.testing.refAllDecls(@This());
}
