//! Toast (tier 2): a short message that appears at the bottom of the window for a few seconds,
//! the WAI-ARIA APG alert pattern (a live region that does not take focus). Written against the
//! public API of tiers 0 and 1, after the recipe in base.zig. The toast sits in a layer that
//! floats over the whole viewport (`Style.float`) and puts it at the bottom centre, so its
//! place needs no size known in advance.
//!
//! Its state is a `ToastState`, owned by the application: shown or not, and the seconds left.
//! Time is the frames' `dt`, so the state steps the same in both front ends; the fading out is
//! the toast's opacity, a function of the seconds left (no spring: prototype/ui.zig's
//! `Frame.animate` belongs to the animation lane).
//!
//! Runtime: build the page, then `show(...)` under the root after it.
//!
//! Comptime, in `base.ComptimeUi` beside any widget: `ct.toast(th, .saved, .toast, .save,
//! "Saved")` last in the root.

const std = @import("std");
const base = @import("base.zig");
const button_zig = @import("button.zig");
const label_zig = @import("label.zig");
const popover = @import("popover.zig");
const types = @import("../core/types.zig");
const simd = @import("../core/simd.zig");
const Input = @import("../core/input.zig").Input;
const Tree = @import("../core/tree.zig").Tree;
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

// ---- spec: what the toast takes and keeps ----------------------------------------------------

/// A toast's state, owned by the application.
pub const ToastState = struct {
    shown: bool = false,
    /// Seconds before it goes.
    left: f32 = 0,

    /// Whether the toast is shown: what `spec.when` over this field selects by (`ct.toast`).
    pub fn visible(s: ToastState) bool {
        return s.shown;
    }
};

/// Seconds a toast stays, not counting the time the pointer rests on it.
pub const duration: f32 = 3;

// ---- look -------------------------------------------------------------------------------------

/// The layer: over the whole viewport, the toast at its bottom centre, twice a button's
/// padding from the edge.
pub fn layerStyle(th: *const Theme, viewport: [2]f32) Style {
    return .{ .float = true, .size = .{ .px(viewport[0]), .px(viewport[1]) }, .pad = @splat(th.pad * 2), .main = .end, .cross = .center };
}

/// Seconds over which a toast fades out at the end of its time.
pub const fade: f32 = 0.3;

/// The toast: a control-coloured plate with the control outline, padded like a wide button,
/// fading out over its last `fade` seconds.
pub fn toastStyle(th: *const Theme, t: ToastState) Style {
    return .{
        .dir = .x,
        .pad = .{ th.pad * 2, th.pad, th.pad * 2, th.pad },
        .cross = .center,
        .fill = th.control,
        .border = 1,
        .border_color = th.control_hot,
        .radius = th.radius,
        .opacity = base.unit(t.left / fade),
    };
}

// ---- behaviour: a pure function of the state and what happened --------------------------------

/// One frame of a toast: `trigger` shows it for `duration` seconds (again from the start if it
/// is shown); time runs by `dt` except while the pointer rests on it (`hovered`), so a reader
/// keeps it; it goes when its time is up. It never takes focus (APG alert).
pub fn advance(t: ToastState, trigger: bool, hovered: bool, dt: f32) ToastState {
    if (trigger) return .{ .shown = true, .left = duration };
    const left = @max(t.left - simd.selF(simd.andB(t.shown, !hovered), dt, 0), 0);
    return .{ .shown = simd.andB(t.shown, left > 0), .left = left };
}

// ---- accessibility ------------------------------------------------------------------------------

/// The toast's role: an alert, which assistive technology announces when it appears without
/// moving focus (APG alert). Its value is 0; it is in the tree only while shown.
pub const role: a11y.Role = .alert;

/// The semantics of toast `id` the tree's columns cannot hold, written into `s` after
/// `Semantics.clear` and before `a11y.names`: the alert is named by its message, its only
/// child (alert does not take its name from content). Works on either front end's tree.
pub fn semantics(t: *const Tree, s: *a11y.Semantics, id: Id) void {
    const k = t.find(id);
    if (k != types.none) s.c.labelled_by[k] = k + 1;
}

// ---- runtime front end ------------------------------------------------------------------------

/// Builds the layer of toast `id` and, while it is shown, the toast showing `text`. Call it
/// at the root's depth, after the rest of the page, so it is drawn on top. `trigger` is the
/// click that shows it (`advance`).
pub fn show(
    f: *Frame,
    th: *const Theme,
    id: Id,
    t: *ToastState,
    trigger: bool,
    text: []const u8,
) void {
    showFace(f, th, id, t, trigger, text, toastStyle(th, t.*), label_zig.labelText(th));
}

/// `show` with the toast laid out by `face` instead of `toastStyle` (it still fades out over
/// its last `fade` seconds) and its text drawn in `ts`.
// tidy: allow(too-many-parameters) `show`'s arguments, then the face and the text style
pub fn showFace(
    f: *Frame,
    th: *const Theme,
    id: Id,
    t: *ToastState,
    trigger: bool,
    text: []const u8,
    face: Style,
    ts: types.TextStyle,
) void {
    t.* = advance(t.*, trigger, f.ctx.inter.response(id).hovered, f.in.dt);
    _ = f.open(.none, layerStyle(th, f.in.viewport));
    if (t.shown) {
        // Frames keep coming (30 Hz steps the fade) until it hides: an idle host would not.
        _ = f.timer(id.with(0x7469), 1.0 / 30.0, .repeat);
        var plate = face;
        plate.opacity = toastStyle(th, t.*).opacity;
        const n = f.open(id, plate);
        _ = f.interact(n, .{ .hover = true });
        f.tree().c.role[n.ix()] = @backingInt(role);
        _ = f.textStyled(text, ts, label_zig.labelStyle(th));
        f.close();
    }
    f.close();
}

// ---- comptime front end in base.ComptimeUi ----------------------------------------------------

pub const ct = struct {
    /// Toast `name`, bound to the `ToastState` field `field`, shown for `text` when the widget
    /// `trigger` (elsewhere on the page) is clicked. Put it last in the page's root so it is
    /// drawn above the rest. `spec.styled` and `spec.textStyled` do not reach it; its runtime
    /// twin is `show`.
    pub fn toast(
        comptime th: Theme,
        comptime name: @EnumLiteral(),
        comptime field: @EnumLiteral(),
        comptime trigger: @EnumLiteral(),
        comptime text: []const u8,
    ) Spec {
        const plate: Spec = .{
            .kind = .row,
            .id = @tagName(name),
            .children = &.{.{ .kind = .label }},
        };
        const W = Comptime(th, @tagName(name), @tagName(field), @tagName(trigger), text);
        // The plate is a region of its own: its rows are live only while the toast is shown.
        return .{
            .kind = .col,
            .bind = @tagName(field),
            .widget = W,
            .children = &.{spec_zig.when(field, plate)},
        };
    }
};

/// The custom widget (`Spec.widget`) of `ct.toast`: its `step` takes the trigger's click and
/// the toast's hover through `advance`, as `show` does at run time; its `push` builds the layer
/// and, while it is shown, the toast.
pub fn Comptime(
    comptime th: Theme,
    comptime name: [:0]const u8,
    comptime field: []const u8,
    comptime trigger: []const u8,
    comptime text: []const u8,
) type {
    return struct {
        pub fn bindError(comptime State: type, comptime bound: []const u8) ?[]const u8 {
            return base.fieldError(State, "toast '" ++ name ++ "'", bound, ToastState);
        }

        pub fn step(ui: anytype, comptime row: u32, event: anytype, in: *const Input) void {
            _ = row;
            std.debug.assert(in.dt >= 0);
            const U = @TypeOf(ui.*);
            const trig = base.ctResponse(
                ui,
                comptime @backingInt(@field(U.Events.Widget, trigger)),
                event,
                in,
            );
            const hovered = ui.response(
                comptime @backingInt(@field(U.Events.Widget, name)),
                in,
            ).hovered;
            const clicked = button_zig.activated(trig.clicked, trig.focused, in);
            ui.signals.set(
                comptime U.field(field),
                advance(@field(ui.signals.state, field), clicked, hovered, in.dt),
            );
        }

        pub fn push(ui: anytype, comptime n: Spec, parent: u32, next: *u32, in: *const Input) void {
            const tb = &ui.tables;
            const ts: ToastState = @field(ui.signals.state, field);
            const layer = tb.t.push(parent, .none, &layerStyle(&th, in.viewport));
            if (ts.shown) {
                const plate = tb.t.push(layer, .from(name), &toastStyle(&th, ts));
                tb.t.c.role[plate] = @backingInt(role);
                const l = tb.t.push(plate, .none, &.{ .role = .label });
                const style = label_zig.labelText(&th);
                tb.t.c.text[l] = tb.tx.push(l, tb.strings.add(text), &style);
                tb.t.seal(l);
                tb.t.seal(plate);
            }
            tb.t.seal(layer);
            next.* += comptime @import("../comptime/flatten.zig").count(n);
        }
    };
}

// ---- example page, replay and golden frames ---------------------------------------------------

/// The example page: a toolbar with a Save button and a label, and the toast Save shows, in
/// both front ends (`ct.toast` in `base.ComptimeUi`), in theme `th`. The tests and the golden
/// images (tools/golden/) run it.
pub fn Example(comptime th: Theme) type {
    return struct {
        const toolbar_style: Style = .{ .dir = .x, .size = .{ .fill, .fit }, .pad = @splat(8), .gap = 8, .cross = .center, .fill = th.panel };
        const page_style: Style = .{ .size = .{ .fill, .fill } };

        pub const App = struct {
            toast: ToastState = .{},

            pub fn build(app: *App, f: *Frame) void {
                _ = f.open(.none, page_style);
                _ = f.open(.none, toolbar_style);
                const save = button_zig.button(f, &th, .from("save"), "Save");
                _ = label_zig.label(f, &th, "Scene 1");
                f.close();
                show(f, &th, .from("saved"), &app.toast, save.clicked, "Scene saved");
                f.close();
            }
        };

        pub const State = struct { toast: ToastState = .{} };
        pub const spec = spec_zig.col(page_style, .{
            spec_zig.row(
                toolbar_style,
                .{ button_zig.ct.button(th, .save, "Save"), label_zig.ct.label(th, "Scene 1") },
            ),
            ct.toast(th, .saved, .toast, .save, "Scene saved"),
        });
        pub const Ui = base.ComptimeUi(State, spec, th);
        pub const limits: context.Limits = .{ .nodes = 64, .texts = 16, .customs = 1, .strings = 1024, .depth = 8 };
        pub const Run = base.Harness(App, Ui, limits);
    };
}

/// Input for `Example(.default)` at 800 x 600, one commented line per frame.
pub const replay = @embedFile("testdata/toast.replay");

/// The frames of `replay` kept as golden images, by name (tools/golden/ref/widgets/<name>.png).
pub const golden_frames = .{
    .{ "toast-shown", 2 },
    .{ "toast-hover", 4 },
    .{ "toast-fading", 10 },
    .{ "toast-gone", 11 },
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

/// Sets the toast's state in both front ends of `h` and builds a frame; returns its tree.
fn setState(h: anytype, st: ToastState) !*const Tree {
    const in: Input = .{ .viewport = .{ 400, 300 }, .dt = 0 };
    h.app.toast = st;
    h.ui.signals.set(.toast, st);
    return (try h.frame(&in)).runtime.tree;
}

test "Toast: the page agrees in both front ends, hidden and shown" {
    const h = &harness;
    h.init();
    var t = try setState(h, .{});
    try testing.expectEqual(@as(u32, 7), t.len);
    t = try setState(h, .{ .shown = true, .left = duration });
    try testing.expectEqual(@as(u32, 9), t.len);
    // At the bottom centre of the viewport.
    const r = t.rect(t.find(.from("saved")));
    try testing.expectEqual(@as(f32, 300 - 2 * Theme.default.pad), r.y1);
    try testing.expectApproxEqAbs(@as(f32, 200), (r.x0 + r.x1) * 0.5, 1);
}

test "show: a shown toast keeps the host building frames until it hides" {
    const mem = @import("../core/mem.zig");
    const limits: context.Limits = .{
        .nodes = 32,
        .texts = 8,
        .customs = 1,
        .strings = 256,
        .depth = 8,
    };
    const S = struct {
        var buf: [context.Context.requiredBytes(limits)]u8 align(mem.column_align) = undefined;
    };
    var ctx = try context.Context.init(&S.buf, limits);
    const th: Theme = .default;
    var t: ToastState = .{};
    var in: Input = .{ .viewport = .{ 400, 300 } };
    var wake: f32 = 0;
    for (0..4) |i| {
        in.time = @as(f64, @floatFromInt(i)) / 60.0;
        if (i > 0 and !ctx.needsFrame(&in)) continue;
        var f = ctx.begin(&in);
        show(&f, &th, .from("saved"), &t, i == 0, "Saved");
        wake = f.end(.{}).wake;
    }
    // Failed before: wake was inf and needsFrame false, so an idle host never hid the toast.
    try testing.expect(t.shown);
    try testing.expect(std.math.isFinite(wake) and wake <= duration);
    // Hidden: no timer is asked for, so the host may sleep.
    t = .{};
    var f = ctx.begin(&in);
    show(&f, &th, .from("saved"), &t, false, "Saved");
    try testing.expect(!std.math.isFinite(f.end(.{}).wake));
}

test "layerStyle, toastStyle: the theme's tokens and the fade" {
    const th: Theme = .default;
    const s = toastStyle(&th, .{ .shown = true, .left = 2 });
    try testing.expectEqual(th.control, s.fill);
    try testing.expectEqual(th.control_hot, s.border_color);
    try testing.expectEqual(@as(f32, 1), s.opacity);
    try testing.expectApproxEqAbs(@as(f32, 0.5), toastStyle(&th, .{ .shown = true, .left = 0.15 }).opacity, 1e-6);
    try testing.expectEqual(@as(f32, 0), toastStyle(&th, .{}).opacity);
    const l = layerStyle(&th, .{ 400, 300 });
    try testing.expect(l.float);
    try testing.expectEqual(types.Align.end, l.main);
    try testing.expectEqual(types.Align.center, l.cross);
}

const light: Theme = .{ .control = .rgb(200, 200, 205), .control_hot = .rgb(180, 180, 190), .text = .rgb(20, 20, 20), .pad = 12, .gap = 10, .radius = 0 };

test "Toast: another theme restyles both front ends alike" {
    const S = struct {
        var h: Page(light).Run = .{};
    };
    S.h.init();
    _ = try setState(&S.h, .{});
    const t = try setState(&S.h, .{ .shown = true, .left = 0.1 });
    const k = t.find(.from("saved"));
    try testing.expectEqual(light.control.bitsOf(), t.c.look[k].fill);
    try testing.expectEqual(@as(f32, 300 - 24), t.rect(k).y1);
}

test "Toast: the example replay gives the same frames in both front ends" {
    const Replay = @import("../core/input.zig").Replay;
    const h = &harness;
    h.init();
    var text: [16]u8 = undefined;
    var evs: [8]Input.Event = undefined;
    var contacts: [1]Input.Contact = undefined;
    const buf: Replay.Buffers = .{ .text = &text, .events = &evs, .contacts = &contacts };
    var r: Replay = .{ .src = replay };
    var left: [12]f32 = undefined;
    var shown: [12]bool = undefined;
    var opacity: [12]u8 = undefined;
    while (try r.next(buf)) |in| {
        const k = h.frames;
        const out = try h.frame(in);
        const t = out.runtime.tree;
        try testing.expectEqual(h.app.toast, h.ui.signals.state.toast);
        left[k] = h.app.toast.left;
        shown[k] = h.app.toast.shown;
        const row = t.find(.from("saved"));
        opacity[k] = if (row == types.none) 0 else @intFromFloat(@round(toastStyle(&Theme.default, h.app.toast).opacity * 100));
        if (k == 2) {
            // The rects the replay's comments give.
            try testing.expectEqual(Rect{ .x0 = 8, .y0 = 8, .x1 = 58, .y1 = 42 }, t.rect(t.find(.from("save"))));
            try testing.expectEqual(Rect{ .x0 = 338, .y0 = 551, .x1 = 462, .y1 = 584 }, t.rect(row));
        }
    }
    try testing.expectEqual(@as(u32, 12), h.frames);
    try testing.expectEqualSlices(bool, &.{ false, false, true, true, true, true, true, true, true, true, true, false }, &shown);
    try testing.expectEqualSlices(f32, &.{ 3, 2.5, 2.5, 2.5, 2, 1.5, 1, 0.5 }, left[2..10]);
    try testing.expectApproxEqAbs(@as(f32, 0.1), left[10], 1e-6);
    try testing.expectEqual(@as(u8, 33), opacity[10]);
    try testing.expectEqual(@as(u8, 100), opacity[9]);
}

test "golden_frames: name frames the replay has" {
    inline for (golden_frames) |g| try testing.expect(g[1] < 12);
}

test "advance: shows on the trigger, counts down, pauses on hover, goes" {
    var t = advance(.{}, false, false, 1);
    try testing.expectEqual(ToastState{}, t);
    t = advance(t, true, false, 1);
    try testing.expectEqual(ToastState{ .shown = true, .left = duration }, t);
    t = advance(t, false, false, 1);
    try testing.expectEqual(@as(f32, 2), t.left);
    t = advance(t, false, true, 1);
    try testing.expectEqual(@as(f32, 2), t.left); // paused
    t = advance(t, true, false, 1);
    try testing.expectEqual(duration, t.left); // shown again: from the start
    t = advance(advance(advance(t, false, false, 1), false, false, 1), false, false, 1);
    try testing.expectEqual(ToastState{}, t); // time up
}

/// Steps through both front ends, clicking Save or resting on the toast, `dt` per frame; the
/// toast's state after each step, equal in both.
fn runScript(
    comptime n: usize,
    script: [n]struct { save: bool = false, on_toast: bool = false },
    dt: f32,
) ![n]ToastState {
    const h = &harness;
    h.init();
    var in: Input = .{ .viewport = .{ 400, 300 }, .dt = dt };
    var last = (try h.frame(&in)).runtime.tree;
    var out: [n]ToastState = undefined;
    var k: usize = 0;
    while (k < n) : (k += 1) {
        const st = script[k];
        const target: []const u8 = if (st.on_toast) "saved" else "save";
        const r = last.rect(last.find(.hash(target)));
        in.pointer = if (st.save or st.on_toast) .{ (r.x0 + r.x1) * 0.5, (r.y0 + r.y1) * 0.5 } else .{ 390, 10 };
        // A click is a press frame and a release frame; the release is the step.
        if (st.save) {
            in.buttons.left = true;
            _ = try h.frame(&in);
            in.buttons.left = false;
        }
        last = (try h.frame(&in)).runtime.tree;
        try testing.expectEqual(h.app.toast, h.ui.signals.state.toast);
        out[k] = h.app.toast;
    }
    return out;
}

test "Toast: Save shows it; it pauses under the pointer and goes after its time" {
    const s = try runScript(9, .{
        .{ .save = true }, // shown (the press frame ran 0.5 s before, while it was hidden)
        .{},
        .{ .on_toast = true }, // paused
        .{ .on_toast = true },
        .{},
        .{},
        .{},
        .{},
        .{},
    }, 0.5);
    try testing.expect(s[0].shown);
    try testing.expectEqual(@as(f32, 3), s[0].left);
    try testing.expectEqual(@as(f32, 2.5), s[1].left);
    try testing.expectEqual(@as(f32, 2.5), s[3].left);
    try testing.expectEqual(@as(f32, 1), s[6].left);
    try testing.expectEqual(@as(f32, 0.5), s[7].left);
    try testing.expectEqual(ToastState{}, s[8]);
}

var sem: [2]popover.Semantic(64) = .{ .{}, .{} };

test "Toast: an alert named by its message; the same in both front ends" {
    const h = &harness;
    h.init();
    const t = try setState(h, .{ .shown = true, .left = duration });
    const cp = &h.ui.tables.t;
    semantics(t, sem[0].begin(), .from("saved"));
    semantics(cp, sem[1].begin(), .from("saved"));
    const e = sem[0].finish(t, &h.ctx.texts[h.ctx.cur], h.ctx.strings[h.ctx.cur].buf);
    try testing.expect(popover.sameSemantics(e, sem[1].finish(cp, &h.ui.tables.tx, h.ui.tables.strings.buf)));
    const k = popover.exportRow(e, t.find(.from("saved")));
    try testing.expectEqual(@backingInt(a11y.Role.alert), e.c.role[k]);
    try testing.expectEqual(std.hash.Fnv1a_32.hash("Scene saved"), e.c.name_hash[k]);
    try testing.expectEqual(@as(f32, 0), e.c.value[k]);
    try testing.expectEqual(@as(u8, 0), e.c.state[k]);
    // Hidden, it is not in the tree at all.
    const gone = try setState(h, .{});
    try testing.expectEqual(types.none, gone.find(.from("saved")));
}

test "showFace: the theme's styles draw as show" {
    const S = struct {
        var st: [2]ToastState = .{ .{ .shown = true, .left = 2 }, .{ .shown = true, .left = 2 } };
        fn build(f: *Frame, k: u1) void {
            const th: *const Theme = &.default;
            _ = f.open(.none, .{});
            if (k == 0) show(f, th, .from("t"), &st[k], false, "Saved") else showFace(
                f,
                th,
                .from("t"),
                &st[k],
                false,
                "Saved",
                toastStyle(th, st[k]),
                label_zig.labelText(th),
            );
            f.close();
        }
    };
    try base.expectSameFace(
        .{ .nodes = 16, .texts = 4, .customs = 1, .strings = 64, .depth = 8 },
        S.build,
        .{ 10, 10 },
    );
}

test {
    std.testing.refAllDecls(@This());
}
