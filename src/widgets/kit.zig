//! Kit: the runtime front end's common widgets behind one value that holds the frame and the
//! theme, each taking its options by name. Tier 2, over the widgets' own functions (it adds no
//! behaviour; `ui.button(.save, .{ .label = "Save" })` is `button.button(f, th, .from("save"),
//! "Save")`).
//!
//!     const ui = kit.on(f, &app.theme);
//!     if (ui.button(.save, .{ .label = "Save" }).clicked) save();
//!     _ = ui.slider(.gain, &app.gain, .{ .lo = 0, .hi = 4 });
//!     _ = ui.text("Gain {d:.1} dB", .{app.gain});
//!
//! An id is an enum literal (hashed while compiling, as `Id.from`), an `Id` for one made at
//! run time, or a pair of either with an index for widgets made in a loop: `.{ .row, i }` is
//! `Id.from("row").with(i)` (zgui's `pushIntId`, without an id stack to balance). Options are
//! checked while compiling: a misspelt one is a compile error that names it.

const std = @import("std");
const types = @import("../core/types.zig");
const base = @import("base.zig");
const label_zig = @import("label.zig");
const button_zig = @import("button.zig");
const checkbox_zig = @import("checkbox.zig");
const slider_zig = @import("slider.zig");
const textfield_zig = @import("textfield.zig");
const Frame = @import("../runtime/frame.zig").Frame;
const Theme = base.Theme;
const Id = types.Id;
const Node = types.Node;
const Response = types.Response;

pub const Kit = struct {
    f: *Frame,
    theme: *const Theme,

    /// Text showing `str`, copied (it may be a temporary).
    pub fn label(ui: Kit, str: []const u8) Node {
        return label_zig.label(ui.f, ui.theme, str);
    }

    /// Text of `args` formatted by `fmt` (`std.fmt`), written into the frame's strings: no
    /// buffer of the caller's.
    pub fn text(ui: Kit, comptime fmt: []const u8, args: anytype) Node {
        return ui.f.textfStyled(fmt, args, label_zig.labelText(ui.theme), label_zig.labelStyle(ui.theme));
    }

    pub const ButtonOptions = struct { label: []const u8 = "" };

    /// A button; `clicked` is set the frame it fires.
    pub fn button(ui: Kit, id: anytype, o: ButtonOptions) Response {
        return button_zig.button(ui.f, ui.theme, idOf(id), o.label);
    }

    pub const CheckboxOptions = struct { label: []const u8 = "" };

    /// A checkbox over `value` (a `*bool` or a `*Check`), toggled by a click or Space.
    pub fn checkbox(ui: Kit, id: anytype, value: anytype, o: CheckboxOptions) Response {
        return checkbox_zig.checkbox(ui.f, ui.theme, idOf(id), value, o.label);
    }

    pub const SliderOptions = struct { lo: f32 = 0, hi: f32 = 1 };

    /// A slider over `value`, from `lo` at the left end to `hi` at the right. `value` is a
    /// `*f32`, or a pointer to an integer, which moves in whole steps (zgui's `sliderInt`): a
    /// drag rounds it to the nearest integer, and on a range under 100 wide each arrow key
    /// moves it by one (Page Up and Page Down by ten) instead of a hundredth of the range.
    /// Asserts that an integer slider's ends are integers within 2^24 of zero, where `f32`
    /// holds every integer exactly, and that its integer type holds both ends.
    pub fn slider(ui: Kit, id: anytype, value: anytype, o: SliderOptions) Response {
        const T = @typeInfo(@TypeOf(value)).pointer.child;
        if (T == f32) return slider_zig.slider(ui.f, ui.theme, idOf(id), value, o.lo, o.hi);
        if (@typeInfo(T) != .int) @compileError("a slider's value is a *f32 or a pointer to an " ++
            "integer, not " ++ @typeName(@TypeOf(value)));
        const min: f32 = @floatFromInt(std.math.minInt(T));
        const max: f32 = @floatFromInt(std.math.maxInt(T));
        std.debug.assert(@min(o.lo, o.hi) >= min);
        std.debug.assert(@max(o.lo, o.hi) <= max);
        var v: f32 = @floatFromInt(value.*);
        const r = sliderWhole(ui, idOf(id), &v, o);
        value.* = @intFromFloat(v);
        return r;
    }

    /// The body of an integer `slider`, over `v` as a float holding a whole number: one copy
    /// for every integer type (a thin generic shell over it, rule C3).
    fn sliderWhole(ui: Kit, id: Id, v: *f32, o: SliderOptions) Response {
        const exact: f32 = 1 << 24;
        std.debug.assert(@abs(o.lo) <= exact);
        std.debug.assert(@abs(o.hi) <= exact);
        std.debug.assert(@round(o.lo) == o.lo);
        std.debug.assert(@round(o.hi) == o.hi);
        std.debug.assert(@round(v.*) == v.*);
        const before = v.*;
        const r = slider_zig.slider(ui.f, ui.theme, id, v, o.lo, o.hi);
        const span = @abs(o.hi - o.lo);
        // A key step is a hundredth of the range (`slider.keyed`). On a range under 100 wide
        // that is under one, so the keys' move is counted in steps and each step is one whole
        // number. A drag sets the value from the pointer, so it is only rounded.
        const counted = !r.held and span < 100 and span > 0;
        const whole = if (counted) before + @round((v.* - before) / (span / 100)) else @round(v.*);
        v.* = std.math.clamp(whole, @min(o.lo, o.hi), @max(o.lo, o.hi));
        // The slider opened its track and one thumb leaf: the track is the row before last.
        // Assistive technology reads the value from it, so it gets the whole number too.
        const t = ui.f.tree();
        const track = t.len - 2;
        std.debug.assert(t.c.id[track] == @backingInt(id));
        t.c.value[track] = v.*;
        return r;
    }

    /// Opens a group whose widgets take no input while `off` and are drawn at the theme's
    /// `disabled_opacity` (`base.disabled`; zgui's `beginDisabled`). The caller closes it with
    /// `ui.f.close()` and, for assistive technology, marks it with `base.disabledState`.
    pub fn disabled(ui: Kit, off: bool) Node {
        return base.disabled(ui.f, ui.theme, off);
    }

    pub const TextfieldOptions = struct { hint: []const u8 = "" };

    /// A one-line text field over `state` (a `*textfield.Text(cap)`), showing `hint` while
    /// empty; what the input did to the text is `state.result`.
    pub fn textfield(ui: Kit, id: anytype, state: anytype, o: TextfieldOptions) Response {
        return textfield_zig.textfield(ui.f, ui.theme, idOf(id), state, o.hint);
    }
};

/// The kit over frame `f` with theme `th`, for this frame.
pub fn on(f: *Frame, th: *const Theme) Kit {
    return .{ .f = f, .theme = th };
}

/// `id` as an `Id`: an `Id` as it is, an enum literal hashed while compiling, and a pair
/// `.{ name, index }` of either with an integer as `idOf(name).with(index)`. Asserts that the
/// index is not negative and fits in a `u32`.
pub fn idOf(id: anytype) Id {
    const T = @TypeOf(id);
    if (T == Id) return id;
    if (T == @EnumLiteral()) return comptime Id.from(@tagName(id));
    if (comptime !isIndexed(T)) @compileError("an id is an enum literal (`.save`), an `Id`, " ++
        "or one of them with an index (`.{ .row, i }`), not " ++ @typeName(T));
    const name: Id = if (@TypeOf(id[0]) == Id) id[0] else comptime Id.from(@tagName(id[0]));
    return name.with(@intCast(id[1]));
}

/// Whether `T` is a tuple of a name (an enum literal or an `Id`) and an integer index.
fn isIndexed(comptime T: type) bool {
    const info = @typeInfo(T);
    if (info != .@"struct") return false;
    const fields = info.@"struct".field_types;
    if (!info.@"struct".is_tuple or fields.len != 2) return false;
    const Name = fields[0];
    const Index = @typeInfo(fields[1]);
    return (Name == Id or Name == @EnumLiteral()) and (Index == .int or Index == .comptime_int);
}

const testing = std.testing;
const context = @import("../runtime/context.zig");
const mem = @import("../core/mem.zig");
const Input = @import("../core/input.zig").Input;

const KitApp = struct {
    theme: Theme = .default,
    gain: f32 = 1.25,
    loud: bool = false,

    fn build(app: *KitApp, f: *Frame, kit: bool) void {
        std.debug.assert(app.theme.text_px > 0);
        const th = &app.theme;
        _ = f.open(.from("panel"), .{ .pad = @splat(8), .gap = 4 });
        if (kit) {
            const ui = on(f, th);
            _ = ui.button(.save, .{ .label = "Save" });
            _ = ui.checkbox(.loud, &app.loud, .{ .label = "Loud" });
            _ = ui.slider(.gain, &app.gain, .{ .lo = 0, .hi = 4 });
            _ = ui.text("Gain {d:.1}", .{app.gain});
        } else {
            _ = button_zig.button(f, th, .from("save"), "Save");
            _ = checkbox_zig.checkbox(f, th, .from("loud"), &app.loud, "Loud");
            _ = slider_zig.slider(f, th, .from("gain"), &app.gain, 0, 4);
            var buf: [32]u8 = undefined;
            _ = label_zig.label(f, th, std.fmt.bufPrint(&buf, "Gain {d:.1}", .{app.gain}) catch unreachable);
        }
        f.close();
    }
};

const kit_limits: context.Limits = .{ .nodes = 32, .texts = 8, .customs = 1, .strings = 256, .depth = 8 };
var kit_buffers: [2][context.Context.requiredBytes(kit_limits)]u8 align(mem.column_align) = undefined;

test "kit: the same draw list as the widgets' own functions, text formatted in place" {
    var ctx: [2]context.Context = undefined;
    var apps: [2]KitApp = .{ .{}, .{} };
    var outs: [2]context.Output = undefined;
    const in: Input = .{ .viewport = .{ 400, 300 } };
    for (&ctx, &apps, &outs, &kit_buffers, 0..) |*c, *app, *out, *buf, k| {
        c.* = try context.Context.init(buf, kit_limits);
        var f = c.begin(&in);
        app.build(&f, k == 0);
        out.* = f.end(.{});
    }
    try testing.expect(base.sameDraw(outs[0].draw, outs[1].draw));
    try testing.expect(std.mem.indexOf(u8, outs[0].draw.strings, "Gain 1.2") != null or std.mem.indexOf(u8, outs[0].draw.strings, "Gain 1.3") != null);
    try testing.expectEqual(comptime Id.from("save"), idOf(.save));
}

// ---- one route per widget, and every button-like part takes the keyboard ---------------------

const route_limits: context.Limits = .{
    .nodes = 128,
    .texts = 48,
    .customs = 1,
    .strings = 2048,
    .depth = 16,
};
const RouteBuf = [context.Context.requiredBytes(route_limits)]u8;

/// Five frames of one widget `W` (its `build` returns what the test watches): rest, rest, a
/// press on it (it takes focus), the release (a click), then `events` at the fifth frame, with
/// the pointer left on the widget. Returns what the fifth frame's `build` returned.
fn atKey(comptime W: type, events: []const Input.Event) !W.Seen {
    std.debug.assert(events.len <= 4);
    const S = struct {
        var buf: RouteBuf align(mem.column_align) = undefined;
    };
    var ctx = try context.Context.init(&S.buf, route_limits);
    var w: W = .{};
    var in: Input = .{ .viewport = .{ 400, 300 } };
    var seen: W.Seen = undefined;
    for (0..5) |i| {
        in.buttons.left = i == 2;
        in.events = if (i == 4) events else &.{};
        var f = ctx.begin(&in);
        seen = w.build(&f);
        const out = f.end(.{});
        const rect = out.tree.rect(out.tree.find(.from("w")));
        in.pointer = .{ (rect.x0 + rect.x1) * 0.5, (rect.y0 + rect.y1) * 0.5 };
    }
    return seen;
}

const route_keys = @import("keys.zig");
const enter_down: Input.Event = .{ .kind = .press, .code = route_keys.enter };
const space_down: Input.Event = .{ .kind = .press, .code = route_keys.space };
const space_up: Input.Event = .{ .kind = .release, .code = route_keys.space };
const ctrl: Input.Mods = .{ .ctrl = true };
const ctrl_enter: Input.Event = .{ .kind = .press, .code = route_keys.enter, .mods = ctrl };

test idOf {
    // A name with an index is the name's id `with` the index, at compile time or at run time.
    try testing.expectEqual(Id.from("row").with(3), idOf(.{ .row, 3 }));
    var i: usize = 7;
    _ = &i;
    try testing.expectEqual(Id.from("row").with(7), idOf(.{ .row, i }));
    try testing.expectEqual(Id.from("row").with(7).with(2), idOf(.{ idOf(.{ .row, i }), 2 }));
    try testing.expect(idOf(.{ .row, 0 }) != idOf(.{ .row, 1 }));
}

test "kit: an integer slider moves in whole steps and reports the whole number" {
    const S = struct {
        const Seen = struct { value: i32, reported: f32 };
        value: i32 = 0,
        fn build(s: *@This(), f: *Frame) Seen {
            _ = on(f, &Theme.default).slider(.w, &s.value, .{ .lo = -3, .hi = 3 });
            return .{ .value = s.value, .reported = f.tree().c.value[f.tree().find(.from("w"))] };
        }
    };
    const right: Input.Event = .{ .kind = .press, .code = route_keys.right };
    const left: Input.Event = .{ .kind = .press, .code = route_keys.left };
    // The press at the middle of the track set 0; a hundredth of the range rounds back to 0,
    // so Right takes one whole step instead.
    try testing.expectEqual(S.Seen{ .value = 1, .reported = 1 }, try atKey(S, &.{right}));
    try testing.expectEqual(S.Seen{ .value = -2, .reported = -2 }, try atKey(S, &.{ left, left }));
    const end: Input.Event = .{ .kind = .press, .code = route_keys.end };
    try testing.expectEqual(S.Seen{ .value = 3, .reported = 3 }, try atKey(S, &.{ end, right }));
}

test "kit: an unsigned slider clamps at its ends" {
    const S = struct {
        const Seen = u8;
        value: u8 = 0,
        fn build(s: *@This(), f: *Frame) u8 {
            _ = on(f, &Theme.default).slider(.w, &s.value, .{ .lo = 0, .hi = 10 });
            return s.value;
        }
    };
    const home: Input.Event = .{ .kind = .press, .code = route_keys.home };
    const left: Input.Event = .{ .kind = .press, .code = route_keys.left };
    try testing.expectEqual(@as(u8, 5), try atKey(S, &.{}));
    try testing.expectEqual(@as(u8, 0), try atKey(S, &.{ home, left }));
}

test "kit: a button in a disabled group takes no click" {
    const B = struct {
        const Seen = bool;
        off: bool = true,
        fn build(b: *@This(), f: *Frame) bool {
            const ui = on(f, &Theme.default);
            _ = ui.disabled(b.off);
            const clicked = ui.button(.w, .{ .label = "Go" }).clicked;
            f.close();
            return clicked;
        }
    };
    try testing.expect(!try atKey(B, &.{enter_down}));
}

test "button: the production widget fires on Enter and Space's release only" {
    const B = struct {
        const Seen = bool;
        fn build(_: *@This(), f: *Frame) bool {
            return button_zig.button(f, &Theme.default, .from("w"), "Go").clicked;
        }
    };
    try testing.expect(try atKey(B, &.{enter_down}));
    try testing.expect(try atKey(B, &.{space_up}));
    try testing.expect(!try atKey(B, &.{space_down}));
    try testing.expect(!try atKey(B, &.{ctrl_enter}));
}

test "checkbox: the production widget toggles on Space's release while focused" {
    const C = struct {
        const Seen = bool;
        value: bool = false,
        fn build(c: *@This(), f: *Frame) bool {
            _ = checkbox_zig.checkbox(f, &Theme.default, .from("w"), &c.value, "On");
            return c.value;
        }
    };
    // The click on the way in turned it on.
    try testing.expect(try atKey(C, &.{space_down}));
    try testing.expect(!try atKey(C, &.{space_up}));
}

test "slider: the production widget takes Home while focused" {
    const S = struct {
        const Seen = f32;
        value: f32 = 0,
        fn build(s: *@This(), f: *Frame) f32 {
            _ = slider_zig.slider(f, &Theme.default, .from("w"), &s.value, 0, 4);
            return s.value;
        }
    };
    // The press at the middle of the track set 2.
    try testing.expectEqual(@as(f32, 2), try atKey(S, &.{space_up}));
    const home: Input.Event = .{ .kind = .press, .code = route_keys.home };
    try testing.expectEqual(@as(f32, 0), try atKey(S, &.{home}));
}

test "a focused popover, dialog, menu or select trigger opens on Enter, as a button fires" {
    const wkeys = @import("keys.zig");
    const popover = @import("popover.zig");
    const dialog = @import("dialog.zig");
    const menu = @import("menu.zig");
    const select = @import("select.zig");
    const S = struct {
        var buf: RouteBuf align(mem.column_align) = undefined;
        const mdef: menu.Def = .{ .items = &.{ "a", "b" } };
        const ddef: dialog.Def = .{ .buttons = &.{"ok"} };
    };
    var ctx = try context.Context.init(&S.buf, route_limits);
    const th: Theme = .default;
    var pop = false;
    var dst: dialog.DialogState = .{};
    var mst: menu.MenuState = .{};
    var sst: select.SelectState = .{};
    var plain: u32 = 0;
    var in: Input = .{ .viewport = .{ 600, 300 } };
    const tab: Input.Event = .{ .kind = .press, .code = wkeys.map.tab };
    const enter: Input.Event = .{ .kind = .press, .code = wkeys.enter };
    const esc: Input.Event = .{ .kind = .press, .code = popover.keys.escape };
    // Tab to each of the five in turn, Enter on each; an overlay it opens is probed that frame
    // and closed with Escape, since an open dialog takes the keyboard from the page.
    const Step = struct { events: []const Input.Event, probe: ?usize = null };
    const script = [_]Step{
        .{ .events = &.{} },
        .{ .events = &.{tab} },
        .{ .events = &.{enter} },
        .{ .events = &.{tab} },
        .{ .events = &.{enter}, .probe = 0 },
        .{ .events = &.{esc} },
        .{ .events = &.{tab} },
        .{ .events = &.{enter}, .probe = 1 },
        .{ .events = &.{esc} },
        .{ .events = &.{tab} },
        .{ .events = &.{enter}, .probe = 2 },
        .{ .events = &.{esc} },
        .{ .events = &.{tab} },
        .{ .events = &.{enter}, .probe = 3 },
        .{ .events = &.{esc} },
        .{ .events = &.{} },
    };
    var focus_seen: [5]bool = @splat(false);
    var opened: [4]bool = @splat(false);
    for (script) |step| {
        in.events = step.events;
        var f = ctx.begin(&in);
        _ = f.open(.from("panel"), .{ .dir = .x, .gap = 4 });
        const r0 = button_zig.button(&f, &th, .from("plain"), "Plain");
        plain += @intFromBool(r0.clicked);
        const r1 = popover.trigger(&f, &th, .from("pop"), &pop, "Pop");
        const r2 = dialog.trigger(&f, &th, .from("dlg"), "Dialog");
        const r3 = menu.trigger(&f, &th, .from("menu"), "Menu");
        const r4 = select.button(&f, &th, .from("sel"), S.mdef, &sst, &.{ "A", "B" });
        for ([_]Response{ r0, r1, r2, r3, r4 }, 0..) |r, k| {
            focus_seen[k] = focus_seen[k] or r.focused;
        }
        f.close();
        if (popover.begin(&f, &th, .from("pop"), &pop)) popover.end(&f);
        _ = dialog.show(&f, &th, .from("dlg"), S.ddef, &dst, "T", "M", &.{"OK"});
        _ = menu.show(&f, &th, .from("menu"), S.mdef, &mst, &.{ "A", "B" });
        select.list(&f, &th, .from("sel"), S.mdef, &sst, &.{ "A", "B" });
        _ = f.end(.{});
        const now = [4]bool{ pop, dst.open, mst.open, sst.menu.open };
        if (step.probe) |k| opened[k] = now[k];
    }
    // Tab reaches all five, and Enter fires the plain button.
    try testing.expectEqual([5]bool{ true, true, true, true, true }, focus_seen);
    try testing.expectEqual(@as(u32, 1), plain);
    try testing.expectEqual([4]bool{ true, true, true, true }, opened);
}

test "keys typed while a modal dialog.show is open do not reach the text field behind it" {
    const wkeys = @import("keys.zig");
    const dialog = @import("dialog.zig");
    const S = struct {
        var buf: RouteBuf align(mem.column_align) = undefined;
        const ddef: dialog.Def = .{ .buttons = &.{ "cancel", "ok" } };
    };
    var ctx = try context.Context.init(&S.buf, route_limits);
    const th: Theme = .default;
    var field: textfield_zig.Text(16) = .{};
    var dst: dialog.DialogState = .{};
    var in: Input = .{ .viewport = .{ 400, 300 } };
    const Step = struct {
        left: bool = false,
        open: bool = false,
        text: []const u8 = "",
        events: []const Input.Event = &.{},
    };
    const steps = [_]Step{
        .{}, // rest: learn the field's rect
        .{ .left = true }, // press on the field: it takes focus
        .{},
        .{ .open = true }, // the application opens the dialog
        .{ .text = "x", .events = &.{.{ .kind = .text, .at = 0, .len = 1 }} },
        .{ .events = &.{.{ .kind = .press, .code = wkeys.enter }} },
        .{}, // the dialog is closed: the field has the keyboard again
    };
    var submitted_behind = false;
    var result: u8 = 0;
    for (steps, 0..) |st, i| {
        in.buttons.left = st.left;
        in.text = st.text;
        in.events = st.events;
        if (st.open) dst = .{ .open = true };
        var f = ctx.begin(&in);
        _ = f.open(.from("page"), .{ .pad = @splat(8) });
        _ = textfield_zig.textfield(&f, &th, .from("name"), &field, "Name");
        f.close();
        const texts: []const []const u8 = &.{ "Cancel", "Delete" };
        const got = dialog.show(&f, &th, .from("dlg"), S.ddef, &dst, "Delete?", "Sure?", texts);
        if (i == 5) {
            result = got;
            submitted_behind = field.result.submitted;
        }
        const out = f.end(.{});
        if (i == 0) {
            const r = out.tree.rect(out.tree.find(.from("name")));
            in.pointer = .{ (r.x0 + r.x1) * 0.5, (r.y0 + r.y1) * 0.5 };
        }
    }
    // The dialog took Enter (its focused button, Cancel, was chosen)...
    try testing.expectEqual(@as(u8, 1), result);
    // ...and the field behind it took neither the typed text nor the same Enter.
    try testing.expectEqualStrings("", field.text());
    try testing.expect(!submitted_behind);
    try testing.expectEqual(@backingInt(Id.from("name")), ctx.inter.focus);
}

test "a focused table header sorts on Enter, as a click on it does" {
    const wkeys = @import("keys.zig");
    const table = @import("table.zig");
    const S = struct {
        var buf: RouteBuf align(mem.column_align) = undefined;
    };
    var ctx = try context.Context.init(&S.buf, route_limits);
    const th: Theme = .default;
    var st: table.State(2) = .{};
    var order: [2]u32 = undefined;
    var in: Input = .{ .viewport = .{ 400, 300 } };
    const headers = [_][]const u8{ "Name", "Size" };
    const cells = [_][]const u8{ "b", "2", "a", "1" };
    var header_focused = false;
    const tab: Input.Event = .{ .kind = .press, .code = wkeys.map.tab };
    const enter: Input.Event = .{ .kind = .press, .code = wkeys.enter };
    for ([_][]const Input.Event{ &.{}, &.{tab}, &.{enter}, &.{} }) |evs| {
        in.events = evs;
        var f = ctx.begin(&in);
        _ = table.table(&f, &th, .from("t"), 2, &headers, &cells, &st, &order);
        const head = ctx.inter.response(table.headerId(.from("t"), 0));
        header_focused = header_focused or head.focused;
        _ = f.end(.{});
    }
    try testing.expect(header_focused);
    try testing.expectEqual(@as(u32, 0), st.sort);
}
