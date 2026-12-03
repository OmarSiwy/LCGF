//! List box (tier 2): a column of options, one of them selected, in both front ends. Follows the
//! five-commit recipe of widgets/base.zig and is written against the public API of tiers 0 and 1
//! only.
//!
//! State lives in the application: the options (strings) and the selected row (`u32`, `none` for
//! no selection). Every option row has the same height (`rowHeight`), so the row under the
//! pointer is index arithmetic on the list's last rect, not a hit test per row.
//!
//! In the comptime front end `ct.list` builds itself through `Spec.widget` in
//! `base.ComptimeUi`. This file also carries the small helpers its sibling widgets (vlist,
//! table, tree, progress, spinner, colorpicker) use there: `ctResponse` (hover, hold and focus
//! as `Frame.interact` reports them), `ctClicked`, `ctRect`, `widgetRow` and `pushLabel`.

const std = @import("std");
const types = @import("../core/types.zig");
const mem = @import("../core/mem.zig");
const simd = @import("../core/simd.zig");
const Tree = @import("../core/tree.zig").Tree;
const Input = @import("../core/input.zig").Input;
const Frame = @import("../runtime/frame.zig").Frame;
const context = @import("../runtime/context.zig");
const spec_zig = @import("../comptime/spec.zig");
const events = @import("../comptime/events.zig");
const signals = @import("../comptime/signals.zig");
const flatten = @import("../comptime/flatten.zig");
const a11y = @import("../a11y/tree.zig");
const Keymap = @import("../interact/focus.zig").Keymap;
const base = @import("base.zig");
const label_zig = @import("label.zig");
const Spec = spec_zig.Spec;
const Theme = base.Theme;
const Id = types.Id;
const Color = types.Color;
const Style = types.Style;
const Response = types.Response;
const none = types.none;

// ---- spec ------------------------------------------------------------------------------------

/// The keys a list answers to. USB HID usage ids, as `focus.Keymap`; a host with other codes
/// passes its own to `keys`.
pub const default_keys: Keymap = .{};

/// Why `State` cannot back a comptime list bound to `selected` with option fields `items`, or
/// null when it can. `validate` turns the answer into a compile error; tests read it directly.
pub fn check(comptime State: type, comptime selected: []const u8, comptime items: []const []const u8) ?[]const u8 {
    if (selectionError(State, selected, items.len)) |msg| return msg;
    for (items) |f| if (optionError(State, f)) |msg| return msg;
    return null;
}

fn selectionError(comptime State: type, comptime selected: []const u8, count: usize) ?[]const u8 {
    if (!@hasField(State, selected)) return "list: state has no field '" ++ selected ++ "' for the selection";
    if (@FieldType(State, selected) != u32) return "list: selection field '" ++ selected ++ "' must be a u32 (a row, or none)";
    if (count == 0) return "list: a list needs at least one option";
    return null;
}

fn optionError(comptime State: type, comptime f: []const u8) ?[]const u8 {
    if (!@hasField(State, f)) return "list: state has no field '" ++ f ++ "' for an option";
    if (@FieldType(State, f) != []const u8) return "list: option field '" ++ f ++ "' must be a []const u8";
    return null;
}

/// `check` as a compile error.
pub fn validate(comptime State: type, comptime selected: []const u8, comptime items: []const []const u8) void {
    if (comptime check(State, selected, items)) |msg| @compileError(msg);
}

// ---- look: one function per part, called by both front ends -------------------------------

/// Height of every option row: one line of text and the theme's padding above and below.
pub fn rowHeight(th: *const Theme) f32 {
    return th.text_px + 2 * th.pad;
}

/// Inset of the option rows inside the list's border.
pub fn inset(th: *const Theme) f32 {
    _ = th;
    return 2;
}

pub fn listStyle(th: *const Theme) Style {
    return .{
        .dir = .y,
        .min = .{ 120, 0 },
        .pad = @splat(inset(th)),
        .radius = th.radius,
        .fill = th.control_held,
        .border = 1,
        .border_color = th.control_hot,
        .role = .group,
    };
}

/// The list's outline by focus: at rest, focused.
pub fn listBorder(th: *const Theme, focused: bool) Color {
    const t: base.OnOff = .{ th.control_hot, th.accent };
    return t[@intFromBool(focused)];
}

pub fn optionStyle(th: *const Theme) Style {
    return .{
        .dir = .x,
        .size = .{ .fill, .px(rowHeight(th)) },
        .pad = .{ th.pad, 0, th.pad, 0 },
        .cross = .center,
        .radius = th.radius,
    };
}

/// An option's fill by state, indexed by `hot | selected << 1`: rest, under the pointer,
/// selected, selected and under the pointer.
pub fn optionFills(th: *const Theme) base.StateColors {
    return .{ .transparent, th.control, th.accent, th.accent };
}

pub fn optionFill(th: *const Theme, hot: bool, selected: bool) Color {
    return optionFills(th)[@as(u2, @intFromBool(hot)) | (@as(u2, @intFromBool(selected)) << 1)];
}

/// The option row at height `y`, for rows of height `pitch` the first of which starts at
/// `top` (the list's top edge plus its top padding): clamped into the `count` rows, so the
/// border and padding pick the nearest row; `none` for no rows.
pub fn rowAt(top: f32, pitch: f32, y: f32, count: u32) u32 {
    const k = @floor((y - top) / pitch);
    const hi: f32 = @floatFromInt(count -| 1);
    return simd.selU(count == 0, none, @intFromFloat(std.math.clamp(k, 0, hi)));
}

// ---- behaviour: pure functions of the value and what happened -------------------------------

/// The selection after one navigation key (WAI-ARIA listbox: selection follows focus). Down
/// and Up move by one and stop at the ends, Home and End jump there; from no selection, Down and
/// Home select the first row and Up and End the last. Other keys leave it.
pub fn step(sel: u32, count: u32, code: u8, km: *const Keymap) u32 {
    if (count == 0) return none;
    const last = count - 1;
    const has = sel != none;
    if (code == km.down) return if (has) @min(sel + 1, last) else 0;
    if (code == km.up) return if (has) sel -| 1 else last;
    if (code == km.home) return 0;
    if (code == km.end) return last;
    return sel;
}

/// Type-ahead: the next option after `sel`, wrapping, whose text starts with `ch` (ASCII case
/// ignored); `sel` when none does.
pub fn typeAhead(items: []const []const u8, sel: u32, ch: u8) u32 {
    const n: u32 = @intCast(items.len);
    const want = std.ascii.toLower(ch);
    // From no selection the search starts at the first row.
    const from = if (sel == none) n - 1 else sel;
    for (1..n + 1) |d| {
        const k: u32 = @intCast((from + d) % n);
        const s = items[k];
        if (s.len > 0 and std.ascii.toLower(s[0]) == want) return k;
    }
    return sel;
}

/// The selection after this frame's key events, in order: navigation keys (press and repeat)
/// and the first byte of each piece of typed text.
// ponytail: one character per search; APG's multi-character prefix with a timeout needs the
// last keystroke's time kept in the application, add it when a list is long enough to want it.
pub fn keys(sel: u32, items: []const []const u8, in: *const Input, km: *const Keymap) u32 {
    var s = sel;
    const n: u32 = @intCast(items.len);
    for (in.events) |e| switch (e.kind) {
        .press, .repeat => s = step(s, n, e.code, km),
        .text => if (e.len > 0 and n > 0) {
            s = typeAhead(items, s, in.text[e.at]);
        },
        .release => {},
    };
    return s;
}

/// What a click does: selects the row under the pointer.
pub fn click(sel: u32, clicked: bool, row: u32) u32 {
    return if (clicked) row else sel;
}

// ---- accessibility ---------------------------------------------------------------------------

/// The `value` column of a list: the selected row, -1 for none.
pub fn selectedValue(sel: u32) f32 {
    return @as(f32, @floatFromInt(sel +% 1)) - 1;
}

/// Roles of the list's rows, written to the tree's `role` column (they are past `types.Role`):
/// the list a list box, each option row an option.
pub fn setRoles(t: *Tree, box: u32, first_option: u32, count: u32) void {
    t.c.role[box] = @backingInt(a11y.Role.listbox);
    // Each option is a row and its label: two tree rows.
    for (0..count) |k| t.c.role[first_option + 2 * k] = @backingInt(a11y.Role.option);
}

/// The `selected` state of the selected option, for the accessibility bridge. Rows as
/// `setRoles` took them; run before `a11y.states`.
pub fn setStates(s: *a11y.Semantics, first_option: u32, count: u32, sel: u32) void {
    if (sel >= count) return;
    s.c.state[first_option + 2 * sel] |= a11y.State.bitsOf(.{ .selected = true });
}

// ---- runtime front end ----------------------------------------------------------------------

/// A list of `items` with `selected.*` the selected row. Clicking a row selects it; while the
/// list has focus (a press on it gives it), the arrow keys, Home, End and type-ahead move the
/// selection.
pub fn list(f: *Frame, th: *const Theme, id: Id, items: []const []const u8, selected: *u32) Response {
    return listFace(f, th, id, items, selected, listStyle(th), label_zig.labelText(th));
}

/// `list` with its box laid out by `face` instead of `listStyle(th)` and its options' text
/// drawn in `text`; focus still sets the border (`listBorder`) and the state the options' fill.
pub fn listFace(f: *Frame, th: *const Theme, id: Id, items: []const []const u8, selected: *u32, face: Style, text: types.TextStyle) Response {
    const n: u32 = @intCast(items.len);
    const box = f.open(id, face);
    const r = f.interact(box, .button);
    // ponytail: the rows are `optionStyle(th)`'s, so their pitch is the theme's, not `text`'s.
    const top = f.lastRect(id).y0 + face.pad[1];
    const under = rowAt(top, rowHeight(th), f.in.pointer[1], n);
    selected.* = click(selected.*, r.clicked, under);
    if (r.focused) selected.* = keys(selected.*, items, f.in, &default_keys);
    const t = f.tree();
    t.c.look[box.ix()].border_color = listBorder(th, r.focused).bitsOf();
    const first = t.len;
    for (items, 0..) |s, k| {
        const row = f.open(.none, optionStyle(th));
        f.setFill(row, optionFill(th, r.hovered and under == k, selected.* == k));
        _ = f.text(s, text);
        f.close();
    }
    f.close();
    std.debug.assert(t.len >= first + n); // a row per item at least
    t.c.value[box.ix()] = selectedValue(selected.*);
    setRoles(t, box.ix(), first, n);
    return r;
}

// ---- comptime front end ---------------------------------------------------------------------

pub const ct = struct {
    /// A list named `id` selecting into the u32 field `selected`, one option per literal or
    /// bound caption in `items`: `ct.list(th, .fruit, .selected, .{ "Apple", .pear })`.
    /// It builds itself in `base.ComptimeUi` (`Spec.widget`).
    pub fn list(comptime th: Theme, comptime id: @EnumLiteral(), comptime selected: @EnumLiteral(), comptime items: anytype) Spec {
        var opts: [items.len]Spec = undefined;
        for (&opts, items) |*o, item| o.* = spec_zig.row(optionStyle(&th), .{label_zig.ct.label(th, item)});
        var s = spec_zig.col(listStyle(&th), opts);
        s.id = @tagName(id);
        s.bind = @tagName(selected);
        s.widget = ListWidget(@tagName(selected), s.children);
        return s;
    }
};

/// The option fields of a fully bound list node. For a mixed list inspect each label’s `bind` or `text`.
pub fn itemFields(comptime n: Spec) [n.children.len][]const u8 {
    var out: [n.children.len][]const u8 = undefined;
    for (&out, n.children) |*o, c| o.* = c.children[0].bind.?;
    return out;
}

/// A list in `base.ComptimeUi`, for a list bound to `selected` with option fields `fields`:
/// `step` applies the click and keys to the selection, `push` builds the rows `list` builds.
fn ListWidget(comptime selected: []const u8, comptime options: []const Spec) type {
    return struct {
        pub fn step(ui: anytype, comptime row: u32, event: anytype, in: *const Input) void {
            const Ui = @TypeOf(ui.*);
            const State = @TypeOf(ui.signals.state);
            if (comptime selectionError(State, selected, options.len)) |msg| @compileError(msg);
            var items: [options.len][]const u8 = undefined;
            inline for (&items, options) |*str, option| {
                const caption = comptime option.children[0];
                if (comptime caption.bind) |f| if (comptime optionError(State, f)) |msg| @compileError(msg);
                str.* = spec_zig.labelBytes(caption, &ui.signals.state);
            }
            var sel: u32 = @field(ui.signals.state, selected);
            const top = ctRect(ui, row).y0 + inset(&Ui.theme);
            const at = rowAt(top, rowHeight(&Ui.theme), in.pointer[1], options.len);
            sel = click(sel, ctClicked(ui, row, event), at);
            if (ctResponse(ui, row, in).focused) sel = keys(sel, &items, in, &default_keys);
            ui.signals.set(comptime Ui.field(selected), sel);
        }

        pub fn push(ui: anytype, comptime n: Spec, parent: u32, next: *u32, in: *const Input) void {
            std.debug.assert(parent < ui.tables.t.len);
            const th = &@TypeOf(ui.*).theme;
            const row = comptime widgetRow(@TypeOf(ui.*), n.id.?);
            const tb = &ui.tables;
            const state = &ui.signals.state;
            next.* += 1;
            const r = ctResponse(ui, row, in);
            const count: u32 = n.children.len;
            const sel: u32 = @field(state, selected);
            const top = ctRect(ui, row).y0 + n.style.pad[1];
            const under = rowAt(top, rowHeight(th), in.pointer[1], count);
            const box = tb.t.push(parent, .hash(n.id.?), &n.style);
            tb.t.c.look[box].border_color = listBorder(th, r.focused).bitsOf();
            const first = tb.t.len;
            inline for (n.children, 0..) |o, j| {
                var s = o.style;
                s.fill = optionFill(th, r.hovered and under == j, sel == j);
                const i = tb.t.push(box, .none, &s);
                next.* += 1;
                ui.push(comptime spec_zig.inheritText(o.children[0], n.text_style), i, next, in);
                tb.t.seal(i);
            }
            tb.t.seal(box);
            tb.t.c.value[box] = selectedValue(sel);
            setRoles(&tb.t, box, first, count);
        }
    };
}

// ---- comptime helpers: shared by this file's sibling widgets ---------------------------------

/// Hover, held and focus of the widget at spec row `row` of a `base.ComptimeUi` page, as
/// `Frame.interact` returns them (`ComptimeUi.response` plus its `focus`).
pub fn ctResponse(ui: anytype, comptime row: u32, in: *const Input) Response {
    const E = @TypeOf(ui.*).Events;
    var r = ui.response(row, in);
    r.focused = ui.focus == @as(E.Widget, @fromBackingInt(@as(E.Index, row)));
    return r;
}

/// Whether this frame's event is a click on the widget at spec row `row`.
pub fn ctClicked(ui: anytype, comptime row: u32, event: anytype) bool {
    const E = @TypeOf(ui.*).Events;
    const w: E.Widget = @fromBackingInt(@as(E.Index, row));
    return if (event) |e| e == w else false;
}

/// Last frame's rect of the widget at spec row `row`.
pub fn ctRect(ui: anytype, comptime row: u32) types.Rect {
    const E = @TypeOf(ui.*).Events;
    const k = comptime E.slot(@fromBackingInt(@as(E.Index, row)));
    const c = &ui.rects.c;
    return .{ .x0 = c[0][k], .y0 = c[1][k], .x1 = c[2][k], .y1 = c[3][k] };
}

/// The spec row of the widget named `id` on page `Ui`: its `Widget` tag's value.
pub fn widgetRow(comptime Ui: type, comptime id: []const u8) u32 {
    return @backingInt(@field(Ui.Events.Widget, id));
}

/// A text leaf as `label_zig.label` makes it: `style` (a label's), the string, its text style `ts`
/// (`label_zig.labelText` for the theme's).
pub fn pushLabel(tb: anytype, parent: u32, style: *const Style, str: []const u8, ts: *const types.TextStyle) void {
    const i = tb.t.push(parent, .none, style);
    const span = tb.strings.add(str);
    tb.t.c.text[i] = tb.tx.push(i, span, ts);
}

/// Spec nodes in `n`'s subtree that show text.
// Recursion depth: bounded by the spec's nesting depth; runs at compile time, one
// call per level of `n.children`, so a run-time stack never holds it.
// tidy: allow(recursion) comptime walk, one call per spec nesting level
pub fn labelCount(comptime n: Spec) u32 {
    var k: u32 = @intFromBool(n.kind == .label);
    for (n.children) |c| k += labelCount(c);
    return k;
}

/// The spec node at depth-first row `row` of `n`.
pub fn nodeAt(comptime n: Spec, comptime row: comptime_int) Spec {
    comptime {
        var i = 0;
        return nodeWalk(n, row, &i).?;
    }
}

// Recursion depth: bounded by the spec's nesting depth; runs at compile time, one
// call per level of `n.children`, so a run-time stack never holds it.
// tidy: allow(recursion) comptime walk, one call per spec nesting level
fn nodeWalk(comptime n: Spec, comptime row: comptime_int, comptime next: *comptime_int) ?Spec {
    if (next.* == row) return n;
    next.* += 1;
    for (n.children) |c| if (nodeWalk(c, row, next)) |r| return r;
    return null;
}

// ---- example page -----------------------------------------------------------------------------

/// The example page: a caption and a list of five fruits on a panel, in both front ends, in
/// theme `th`. Its tests and golden images (tools/golden/) run it.
pub fn Example(comptime th: Theme) type {
    return struct {
        const panel: Style = .{ .dir = .y, .size = .{ .fill, .fill }, .pad = @splat(16), .gap = 8, .fill = th.panel };
        const fruits = [_][]const u8{ "Apple", "Banana", "Cherry", "Damson", "Elder" };

        /// Runtime front end: the application owns the options and the selection.
        pub const App = struct {
            selected: u32 = none,
            clicked: bool = false,

            pub fn build(app: *App, f: *Frame) void {
                _ = f.open(.none, panel);
                _ = label_zig.label(f, &th, "Fruit");
                app.clicked = list(f, &th, .from("fruit"), &fruits, &app.selected).clicked;
                f.close();
            }
        };

        /// Comptime front end: the same page as a spec over a state struct.
        pub const State = struct {
            title: []const u8 = "Fruit",
            selected: u32 = none,
            apple: []const u8 = fruits[0],
            banana: []const u8 = fruits[1],
            cherry: []const u8 = fruits[2],
            damson: []const u8 = fruits[3],
            elder: []const u8 = fruits[4],
        };
        pub const spec = spec_zig.col(panel, .{
            label_zig.ct.label(th, .title),
            ct.list(th, .fruit, .selected, .{ .apple, .banana, .cherry, .damson, .elder }),
        });
        pub const Ui = base.ComptimeUi(State, spec, th);
        pub const limits: context.Limits = .{ .nodes = 32, .texts = 16, .customs = 1, .strings = 1024, .depth = 8 };
        pub const Run = base.Harness(App, Ui, limits);
    };
}

/// The example page in the default theme, its replay and the frames kept as golden images
/// (tools/golden/ref/widgets/list-<name>.png), as tools/golden/widgets.zig takes a page.
pub const Page = struct {
    pub const Run = Example(.default).Run;
    pub const replay = @embedFile("testdata/list.replay");
    pub const golden_frames = .{
        .{ "rest", 0 },
        .{ "hover", 1 },
        .{ "selected", 3 },
        .{ "keys", 5 },
    };
};

// ---- tests ----------------------------------------------------------------------------------

const testing = std.testing;
const theme: Theme = .default;
const Replay = @import("../core/input.zig").Replay;

var harness: Example(theme).Run = .{};

test "listFace: the theme's styles draw as list" {
    const S = struct {
        const items = [_][]const u8{ "Apple", "Pear", "Plum" };
        var sel: [2]u32 = .{ 0, 0 };
        fn build(f: *Frame, k: u1) void {
            const th = &theme;
            _ = if (k == 0) list(f, th, .from("fruit"), &items, &sel[k]) else listFace(f, th, .from("fruit"), &items, &sel[k], listStyle(th), label_zig.labelText(th));
        }
    };
    try base.expectSameFace(.{ .nodes = 16, .texts = 4, .customs = 1, .strings = 64, .depth = 8 }, S.build, .{ 20, 30 });
    try testing.expectEqual(S.sel[0], S.sel[1]);
}

/// A face and a text style unlike the theme's, as a page sets them from data.
const restyled = struct {
    const face: Style = blk: {
        var s = listStyle(&theme);
        s.pad = @splat(7);
        s.fill = .rgb(20, 40, 60);
        s.radius = 9;
        s.border = 2;
        break :blk s;
    };
    const text: types.TextStyle = .{ .px = 17, .color = .rgb(250, 220, 120) };
    const E = Example(theme);
    const App = struct {
        selected: u32 = none,
        pub fn build(app: *App, f: *Frame) void {
            _ = f.open(.none, E.panel);
            _ = label_zig.label(f, &theme, "Fruit");
            _ = listFace(f, &theme, .from("fruit"), &E.fruits, &app.selected, face, text);
            f.close();
        }
    };
    const spec = spec_zig.col(E.panel, .{
        label_zig.ct.label(theme, .title),
        spec_zig.styled(spec_zig.textStyled(ct.list(theme, .fruit, .selected, .{ .apple, .banana, .cherry, .damson, .elder }), text), face),
    });
    var h: base.Harness(App, base.ComptimeUi(E.State, spec, theme), E.limits) = .{};
};

test "ct.list restyled: the same frames as listFace over the replay" {
    try testing.expectEqual(12, try base.expectReplayAgrees(&restyled.h, Page.replay));
    try testing.expectEqual(restyled.h.app.selected, restyled.h.ui.signals.state.selected);
    try testing.expect(restyled.h.app.selected != none);
}

test "list: the replay gives the same frames in both front ends" {
    const h = &harness;
    h.init();
    var text: [64]u8 = undefined;
    var evs: [16]Input.Event = undefined;
    var contacts: [1]Input.Contact = undefined;
    const buf: Replay.Buffers = .{ .text = &text, .events = &evs, .contacts = &contacts };
    var replay: Replay = .{ .src = Page.replay };
    var sel: [12]u32 = undefined;
    var hot: [12]u32 = undefined;
    while (try replay.next(buf)) |in| {
        const k = h.frames;
        const out = try h.frame(in);
        try testing.expectEqual(h.app.selected, h.ui.signals.state.selected);
        try testing.expectEqual(h.app.clicked, if (out.comptime_.event) |e| e == .fruit else false);
        sel[k] = h.app.selected;
        // Which option shows the hover fill.
        const t = out.runtime.tree;
        const box = t.find(.from("fruit"));
        hot[k] = none;
        for (0..5) |j| {
            if (t.c.look[box + 1 + 2 * j].fill == theme.control.bitsOf()) hot[k] = @intCast(j);
        }
        try testing.expectEqual(selectedValue(h.app.selected), t.c.value[box]);
    }
    try testing.expectEqual(@as(u32, 12), h.frames);
    try testing.expectEqualSlices(u32, &.{ none, none, none, 1, 2, 4, 1, 0, 0, 0, 0, 0 }, &sel);
    try testing.expectEqualSlices(u32, &.{ none, 1, 1, none, 1, 1, none, 1, 1, none, none, none }, &hot);
}

test "list: roles, value and the selected state for accessibility" {
    const h = &harness;
    h.init();
    var in: Input = .{ .viewport = .{ 320, 240 } };
    _ = try h.frame(&in);
    h.app.selected = 2;
    h.ui.signals.state.selected = 2;
    const out = try h.frame(&in);
    const t = out.runtime.tree;
    const box = t.find(.from("fruit"));
    try testing.expectEqual(@backingInt(a11y.Role.listbox), t.c.role[box]);
    for (0..5) |j| try testing.expectEqual(@backingInt(a11y.Role.option), t.c.role[box + 1 + 2 * j]);
    try testing.expectEqual(@as(f32, 2), t.c.value[box]);
    try testing.expectEqual(@as(f32, -1), selectedValue(none));

    // The bridge's view: the list box named by nothing, the options by their text, one selected.
    var sbuf: [8192]u8 align(mem.column_align) = undefined;
    var carver: mem.Carver = .{ .buf = &sbuf };
    var sem = a11y.Semantics.init(&carver, t.cap);
    sem.clear();
    setStates(&sem, box + 1, 5, 2);
    a11y.names(t, &sem);
    a11y.states(t, &sem);
    const selected_bit = a11y.State.bitsOf(.{ .selected = true });
    for (0..5) |j| try testing.expectEqual(j == 2, sem.c.state[box + 1 + 2 * j] & selected_bit != 0);
    // An option takes its name from its content: its label's text run ("Cherry").
    try testing.expectEqual(t.c.text[box + 2 + 2 * 2], sem.c.name[box + 1 + 2 * 2]);
    try testing.expect(sem.c.name[box + 1 + 2 * 2] != none);
}

test "check: what a comptime list's state must have" {
    const Good = struct { sel: u32 = none, a: []const u8 = "A", b: []const u8 = "B" };
    const Bad = struct { sel: i32 = 0, a: u8 = 0 };
    try testing.expectEqual(null, comptime check(Good, "sel", &.{ "a", "b" }));
    try testing.expectEqualStrings("list: state has no field 'x' for the selection", comptime check(Good, "x", &.{"a"}).?);
    try testing.expectEqualStrings("list: selection field 'sel' must be a u32 (a row, or none)", comptime check(Bad, "sel", &.{"a"}).?);
    try testing.expectEqualStrings("list: a list needs at least one option", comptime check(Good, "sel", &.{}).?);
    try testing.expectEqualStrings("list: state has no field 'c' for an option", comptime check(Good, "sel", &.{ "a", "c" }).?);
    const Bad2 = struct { sel: u32 = 0, a: u8 = 0 };
    try testing.expectEqualStrings("list: option field 'a' must be a []const u8", comptime check(Bad2, "sel", &.{"a"}).?);
}

test "ct.list: one widget, a column of option rows each holding a label" {
    const spec = comptime spec_zig.col(.{}, .{
        label_zig.ct.label(theme, .title),
        ct.list(theme, .fruit, .selected, .{ .apple, .banana, .cherry, .damson, .elder }),
    });
    const E = events.Events(spec);
    try testing.expectEqual(1, E.widget_count);
    try testing.expectEqual(@as(usize, 2), @backingInt(E.Widget.fruit));
    const n = comptime nodeAt(spec, 2);
    try testing.expectEqual(5, n.children.len);
    try testing.expectEqualStrings("selected", n.bind.?);
    try testing.expectEqualStrings("cherry", (comptime itemFields(n))[2]);
    try testing.expectEqual(rowHeight(&theme), n.children[0].style.size[1].v);
    // 1 column + 1 caption + 1 list + 5 x (row + label).
    try testing.expectEqual(13, flatten.count(spec));
}

test "list: both front ends agree at rest and under the pointer" {
    const h = &harness;
    h.init();
    var in: Input = .{ .viewport = .{ 320, 240 } };
    var out = try h.frame(&in);
    var t = out.runtime.tree;
    const box = t.find(.from("fruit"));
    const r = t.rect(box);
    // Over the third option: it, and only it, takes the hover fill.
    in.pointer = .{ r.x0 + 10, r.y0 + inset(&theme) + rowHeight(&theme) * 2.5 };
    out = try h.frame(&in);
    t = out.runtime.tree;
    for (0..5) |j| {
        const want = optionFill(&theme, j == 2, false);
        try testing.expectEqual(want.bitsOf(), t.c.look[box + 1 + 2 * j].fill);
    }
    try testing.expectEqual(theme.control_hot.bitsOf(), t.c.look[box].border_color);
    // Rows are one option height each, stacked inside the border.
    try testing.expectApproxEqAbs(rowHeight(&theme), t.rect(box + 1).h(), 0.5);
    try testing.expectApproxEqAbs(5 * rowHeight(&theme) + 2 * inset(&theme), r.h(), 1);
}

test "step, typeAhead, rowAt, click: the behaviour as pure functions" {
    const km = default_keys;
    try testing.expectEqual(@as(u32, 0), step(none, 3, km.down, &km));
    try testing.expectEqual(@as(u32, 2), step(none, 3, km.up, &km));
    try testing.expectEqual(@as(u32, 2), step(2, 3, km.down, &km));
    try testing.expectEqual(@as(u32, 0), step(0, 3, km.up, &km));
    try testing.expectEqual(@as(u32, 1), step(0, 3, km.down, &km));
    try testing.expectEqual(@as(u32, 0), step(2, 3, km.home, &km));
    try testing.expectEqual(@as(u32, 2), step(0, 3, km.end, &km));
    try testing.expectEqual(@as(u32, 1), step(1, 3, km.tab, &km));
    try testing.expectEqual(none, step(1, 0, km.down, &km));
    const items = [_][]const u8{ "beta", "Alpha", "bravo", "" };
    try testing.expectEqual(@as(u32, 0), typeAhead(&items, none, 'B'));
    try testing.expectEqual(@as(u32, 2), typeAhead(&items, 0, 'b'));
    try testing.expectEqual(@as(u32, 0), typeAhead(&items, 2, 'b'));
    try testing.expectEqual(@as(u32, 1), typeAhead(&items, 2, 'a'));
    try testing.expectEqual(@as(u32, 2), typeAhead(&items, 2, 'z'));
    const h = rowHeight(&theme);
    try testing.expectEqual(@as(u32, 0), rowAt(12, h, 0, 4));
    try testing.expectEqual(@as(u32, 1), rowAt(12, h, 12 + h * 1.5, 4));
    try testing.expectEqual(@as(u32, 3), rowAt(12, h, 1000, 4));
    try testing.expectEqual(none, rowAt(12, h, 20, 0));
    try testing.expectEqual(@as(u32, 5), click(5, false, 1));
    try testing.expectEqual(@as(u32, 1), click(5, true, 1));
}

test "listFace: a padded face selects the row the pointer is on" {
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
    var face = listStyle(&theme);
    face.pad = @splat(20);
    const items = [_][]const u8{ "one", "two", "three" };
    var sel: u32 = none;
    var in: Input = .{ .viewport = .{ 400, 300 } };
    for ([_]bool{ false, false, true, false }, 0..) |left, i| {
        in.buttons.left = left;
        var f = ctx.begin(&in);
        _ = listFace(&f, &theme, .from("l"), &items, &sel, face, label_zig.labelText(&theme));
        const out = f.end(.{});
        if (i == 0) {
            // The first option row, two pixels above its bottom edge: still on "one".
            const row0 = out.tree.rect(out.tree.find(.from("l")) + 1);
            in.pointer = .{ (row0.x0 + row0.x1) * 0.5, row0.y1 - 2 };
        }
    }
    // Failed before: `rowAt` took the theme's 2 px inset, not the face's padding, and chose row 1.
    try testing.expectEqual(@as(u32, 0), sel);
}

test "list: a click on a list with no items selects nothing" {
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
    var sel: u32 = none;
    var in: Input = .{ .viewport = .{ 400, 300 } };
    for ([_]bool{ false, false, true, false }, 0..) |left, i| {
        in.buttons.left = left;
        var f = ctx.begin(&in);
        _ = list(&f, &theme, .from("l"), &.{}, &sel);
        const out = f.end(.{});
        if (i == 0) {
            const box = out.tree.rect(out.tree.find(.from("l")));
            in.pointer = .{ (box.x0 + box.x1) * 0.5, (box.y0 + box.y1) * 0.5 };
        }
    }
    // Failed before: `rowAt` with no rows was 0, so the click selected row 0.
    try testing.expectEqual(none, sel);
}

test "look: fills by table index from hover and selection; outline by focus" {
    const f = optionFills(&theme);
    try testing.expectEqual(f[0], optionFill(&theme, false, false));
    try testing.expectEqual(theme.control, optionFill(&theme, true, false));
    try testing.expectEqual(theme.accent, optionFill(&theme, false, true));
    try testing.expectEqual(theme.accent, optionFill(&theme, true, true));
    try testing.expectEqual(theme.control_hot, listBorder(&theme, false));
    try testing.expectEqual(theme.accent, listBorder(&theme, true));
}

test "list: another theme restyles both front ends alike" {
    const other = comptime Theme{ .text = .rgb(20, 20, 20), .text_px = 18, .panel = .rgb(240, 240, 240), .control = .rgb(200, 200, 205), .control_hot = .rgb(180, 180, 190), .control_held = .rgb(160, 160, 170), .accent = .rgb(0, 120, 60), .radius = 0, .pad = 4, .gap = 10 };
    const S = struct {
        var h: Example(other).Run = .{};
    };
    S.h.init();
    var in: Input = .{ .viewport = .{ 320, 240 } };
    _ = try S.h.frame(&in);
    // Click the fourth option, aimed with the other theme's row height.
    const t = S.h.ctx.trees[S.h.ctx.cur];
    const r = t.rect(t.find(.from("fruit")));
    in.pointer = .{ r.x0 + 10, r.y0 + inset(&other) + rowHeight(&other) * 3.5 };
    in.buttons.left = true;
    _ = try S.h.frame(&in);
    in.buttons.left = false;
    _ = try S.h.frame(&in);
    try testing.expectEqual(@as(u32, 3), S.h.app.selected);
    try testing.expectEqual(@as(u32, 3), S.h.ui.signals.state.selected);
}

test {
    std.testing.refAllDecls(@This());
    std.testing.refAllDecls(ct);
}

test "a widget list selects across literal and bound option captions" {
    const chip = @import("chip.zig");
    const State = struct { second: []const u8 = "Banana", selected: u32 = none };
    const page = comptime spec_zig.col(.{}, .{
        ct.list(theme, .fruit, .selected, .{ "Apple", .second }),
        chip.ct.chip(theme, .fruit_chip, "Fruit", "×"),
    });
    var ui: base.ComptimeUi(State, page, theme) = .{};
    const rest = ui.frame(&.{ .viewport = .{ 200, 100 } }, .{});
    try testing.expectEqualStrings("AppleBananaFruit×", rest.draw.strings);
    ui.focus = .fruit;
    _ = ui.frame(&.{
        .viewport = .{ 200, 100 },
        .text = "b",
        .events = &.{.{ .kind = .text, .len = 1 }},
    }, .{});
    try testing.expectEqual(@as(u32, 1), ui.signals.state.selected);
}
