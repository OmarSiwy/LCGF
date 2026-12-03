//! Combo box (tier 2): a one-line text box with a list of options below it, the WAI-ARIA APG
//! editable combobox with list autocomplete. Written against the public API of tiers 0 and 1,
//! after the recipe in base.zig and from select.zig's parts: the list is a menu's list
//! (`menu.Def` holds the options, `menu.Menu`'s layer is the scrim and list spec), floating
//! under the root below the box (`Style.float`, `Style.offset`, prototype/ui.zig). What differs
//! from a select: the box holds text the user types, through src/text/edit/, and the list shows
//! only the options that start with it.
//!
//! Runtime: `input(...)` in the page's flow, then `list(...)` under the root after the page.
//!
//! Comptime, in `base.ComptimeUi` beside any other widget: `ct.input(th, .fruit, .fruit, opts)`
//! in the flow and `ct.list(th, .fruit, .fruit, opts)` last in the root, the options given by
//! their captions (`Options`). The box shows the state's text.

const std = @import("std");
const base = @import("base.zig");
const button_zig = @import("button.zig");
const label_zig = @import("label.zig");
const popover = @import("popover.zig");
const menu = @import("menu.zig");
const types = @import("../core/types.zig");
const Input = @import("../core/input.zig").Input;
const Keyboard = @import("../interact/keyboard.zig").Keyboard;
const Editor = @import("../text/edit/edit.zig").Editor;
const Tree = @import("../core/tree.zig").Tree;
const Frame = @import("../runtime/frame.zig").Frame;
const context = @import("../runtime/context.zig");
const spec_zig = @import("../comptime/spec.zig");
const a11y = @import("../a11y/tree.zig");
const Spec = spec_zig.Spec;
const Theme = base.Theme;
const Rect = types.Rect;
const Style = types.Style;
const Response = types.Response;
const Id = types.Id;
const partName = popover.partName;
const no_item = menu.no_item;

// ---- spec: what the combo box takes and keeps -------------------------------------------------

/// Bytes the box holds.
pub const capacity = 24;

/// A combo box's state, owned by the application: plain data, copied by value, so both front
/// ends keep their own and the tests compare them.
pub const ComboState = struct {
    /// The box's text is `buf[0..len]`: the value.
    buf: [capacity]u8 = @splat(0),
    len: u8 = 0,
    /// The editor's caret and the other end of its selection, byte offsets into the text.
    caret: u8 = 0,
    anchor: u8 = 0,
    /// The option last chosen, by position, or `menu.no_item`; editing the text clears it.
    selected: u8 = no_item,
    /// The list is shown.
    open: bool = false,
    /// The highlighted option, by position, or `menu.no_item`.
    active: u8 = no_item,
    /// The option last under the pointer, or `menu.no_item` (as `menu.MenuState.hover`).
    hover: u8 = no_item,
    /// The box has the keyboard: a press on it gives it, a press elsewhere takes it.
    focused: bool = false,
    /// The left button was down last frame, so a press is told from a hold.
    down: bool = false,

    /// Whether the list is shown: what `spec.when` over this field selects by (`ct.list`).
    pub fn visible(st: ComboState) bool {
        return st.open;
    }

    /// The box's text.
    pub fn text(st: *const ComboState) []const u8 {
        return st.buf[0..st.len];
    }

    /// Replaces the text with `s` (cut to `capacity` bytes), the caret at its end.
    pub fn setText(st: *ComboState, s: []const u8) void {
        const n: u8 = @intCast(@min(s.len, capacity));
        @memcpy(st.buf[0..n], s[0..n]);
        @memset(st.buf[n..], 0);
        st.len = n;
        st.caret = n;
        st.anchor = n;
    }
};

/// The options of a combo box, by their captions, in order (at most 64: the filter is one bit
/// per option).
pub const Options = struct { texts: []const []const u8 };

// ---- look -------------------------------------------------------------------------------------

/// The box: a theme button filled by its response, at least 160 wide, its text at the start,
/// outlined in the accent colour while it has the keyboard (`focusBorders`).
pub fn inputStyle(th: *const Theme, focused: bool, r: Response) Style {
    return inputFaced(th, inputBase(th), focused, r);
}

/// The box's layout before its response and focus colour its fill and outline: a theme
/// button, at least 160 wide, its text at the start, outlined.
pub fn inputBase(th: *const Theme) Style {
    var s = button_zig.buttonStyle(th);
    s.min = .{ 160, 0 };
    s.main = .start;
    s.border = 1;
    return s;
}

/// `face` with the box's fill and outline following `r` and `focused`.
pub fn inputFaced(th: *const Theme, face: Style, focused: bool, r: Response) Style {
    var s = face;
    s.fill = button_zig.buttonFill(th, r);
    s.border_color = focusBorders(th)[@intFromBool(focused)];
    return s;
}

/// The box's outline, indexed by focus: the hot control colour, then the accent.
pub fn focusBorders(th: *const Theme) base.OnOff {
    return .{ th.control_hot, th.accent };
}

/// The list: menu.zig's list below the box's rect `at` (last frame's), at least as wide as the
/// box.
pub fn listStyle(th: *const Theme, at: Rect) Style {
    var s = menu.listStyle(th, at);
    s.min = .{ at.w(), 0 };
    return s;
}

/// An option row: menu.zig's item, filled from `optionFills` by highlight and choice.
pub fn optionStyle(th: *const Theme, active: bool, selected: bool) Style {
    return optionFaced(th, menu.itemStyle(th, false), active, selected);
}

// tidy: allow(bool-parameters) `optionStyle`'s highlight and choice, with a face
/// An option row laid out by `face`, its fill by highlight and choice (`optionFills`, the
/// face's own fill for none).
pub fn optionFaced(th: *const Theme, face: Style, active: bool, selected: bool) Style {
    var s = face;
    var fills = optionFills(th);
    fills[0] = face.fill;
    s.fill = fills[(@as(u2, @intFromBool(active)) << 1) | @intFromBool(selected)];
    return s;
}

/// An option's fill, indexed by `active << 1 | selected`: none, the control colour for the
/// chosen one, the hot control colour for the highlighted one, chosen or not.
pub fn optionFills(th: *const Theme) base.StateColors {
    return .{ .transparent, th.control, th.control_hot, th.control_hot };
}

// ---- behaviour: a pure function of the state and what happened --------------------------------

/// What the pointer did to a combo box this frame, from its parts' responses and last frame's
/// rects.
pub const Hits = struct {
    /// The box was clicked.
    toggle: bool = false,
    /// The pointer went down on the scrim, outside the list.
    outside: bool = false,
    /// The option clicked, or `menu.no_item`.
    clicked: u8 = no_item,
    /// The option under the pointer, or `menu.no_item`.
    hovered: u8 = no_item,
    /// The left button is down.
    down: bool = false,
    /// The pointer is over the box or the shown list.
    inside: bool = false,

    /// Notes option `k`'s response.
    pub fn add(h: *Hits, k: u8, r: Response) void {
        if (r.clicked) h.clicked = k;
        if (r.hovered) h.hovered = k;
    }
};

/// Whether `p` is inside `r` (an empty rect holds nothing).
pub fn within(r: Rect, p: [2]f32) bool {
    return p[0] >= r.x0 and p[0] < r.x1 and p[1] >= r.y0 and p[1] < r.y1;
}

/// The options shown for `typed`: those whose text starts with it, ASCII case folded, one bit
/// per option (all of them for no text).
pub fn filter(texts: []const []const u8, typed: []const u8) u64 {
    var m: u64 = 0;
    for (texts, 0..) |t, k| m |= @as(u64, @intFromBool(std.ascii.startsWithIgnoreCase(t, typed))) << @intCast(k);
    return m;
}

/// The next shown option after `from` (before it when `back`), wrapping, among `n`; from
/// `menu.no_item` the first (last) shown one; `menu.no_item` when none is shown.
pub fn nextShown(shown: u64, n: u8, from: u8, back: bool) u8 {
    if (shown == 0) return no_item;
    const step: u8 = if (back) n - 1 else 1;
    std.debug.assert(n > 0);
    std.debug.assert(n <= 64);
    var k: u8 = if (from != no_item) from else if (back) 0 else n - 1;
    // Bounded by `n` steps: `shown` is nonzero and holds only bits below `n` (a filter of the
    // `n` options), so one lap of the wrap meets a set bit.
    while (true) {
        k = (k + step) % n;
        if ((shown >> @intCast(k)) & 1 != 0) return k;
    }
}

/// The id the box's editor reads its keys as (a `Keyboard` aimed at it while focused).
const edit_id = types.Id.from("combobox");

/// Applies this frame's keys to the box's text through src/text/edit/ (one line), all but the
/// list's keys (Up, Down, Enter, Escape), which `advance` reads. True when the text changed.
fn edit(s: *ComboState, in: *const Input) bool {
    const k = popover.keys;
    var taken: u64 = 0;
    for (in.events[0..@min(in.events.len, 64)], 0..) |e, i| {
        const list_key = e.code == k.up or e.code == k.down or e.code == k.enter or e.code == k.escape;
        taken |= @as(u64, @intFromBool(e.kind != .text and list_key)) << @intCast(i);
    }
    const kb: Keyboard = .{ .in = in, .target = @backingInt(edit_id), .taken = taken };
    var ed: Editor = .{ .b = .{ .buf = &s.buf, .gap = s.len }, .caret = s.caret, .anchor = s.anchor, .mode = .{ .single_line = true } };
    const r = ed.update(&kb, edit_id, .{});
    // The gap to the end, the rest zeroed: equal texts are equal states.
    s.len = @intCast(ed.text().len);
    @memset(s.buf[s.len..], 0);
    s.caret = @intCast(ed.caret);
    s.anchor = @intCast(ed.anchor);
    return r.changed;
}

/// Choosing option `k`: its text becomes the box's, it becomes the selection, the list closes.
fn choose(s: *ComboState, texts: []const []const u8, k: u8) void {
    s.setText(texts[k]);
    s.selected = k;
    s.open = false;
}

/// One frame of a combo box (APG editable combobox with list autocomplete, manual selection).
/// A press on the box or the list gives it the keyboard, a press elsewhere takes it. The box's
/// click toggles the list (opening on the chosen option if it is shown), a press outside
/// closes it, the pointer reaching a shown option highlights it, a click chooses it. While
/// focused, typing edits the text (src/text/edit/: Left, Right, Home, End, Backspace, Delete,
/// select-all, ...), which clears the choice, opens the list and filters it to the options
/// starting with the text; then, in order, Down and Up open the list or move the highlight
/// among the shown options, wrapping, Enter chooses the highlighted option (its text becomes
/// the box's), Escape closes the list, or with the list closed clears the text. Within one
/// frame the text edits come before the list's keys.
pub fn advance(texts: []const []const u8, st: ComboState, hits: Hits, in: *const Input) ComboState {
    const n: u8 = @intCast(texts.len);
    var s = st;
    const press = hits.down and !st.down;
    s.down = hits.down;
    if (press) s.focused = hits.inside;
    if (hits.outside) s.open = false;
    if (hits.toggle) {
        s.open = !st.open;
        const shown = filter(texts, s.text());
        const on_choice = st.selected != no_item and (shown >> @intCast(st.selected)) & 1 != 0;
        s.active = if (on_choice) st.selected else no_item;
        s.hover = no_item;
    }
    if (s.open and hits.hovered != s.hover) {
        if (hits.hovered != no_item) s.active = hits.hovered;
        s.hover = hits.hovered;
    }
    if (s.open and hits.clicked != no_item) choose(&s, texts, hits.clicked);
    if (s.focused) {
        if (edit(&s, in)) {
            s.selected = no_item;
            s.open = true;
            s.active = no_item;
        }
        const shown = filter(texts, s.text());
        const k = popover.keys;
        for (in.events) |e| {
            if (e.kind != .press and e.kind != .repeat) continue;
            switch (e.code) {
                k.down, k.up => {
                    s.active = if (s.open) nextShown(shown, n, s.active, e.code == k.up) else nextShown(shown, n, no_item, e.code == k.up);
                    s.open = true;
                },
                k.enter => if (s.open and s.active != no_item) choose(&s, texts, s.active),
                k.escape => if (s.open) {
                    s.open = false;
                } else {
                    s.setText("");
                    s.selected = no_item;
                },
                else => {},
            }
        }
    }
    if (!s.open) {
        s.active = no_item;
        s.hover = no_item;
    }
    // A closed list highlights nothing: the next open starts from the selection.
    std.debug.assert(s.open or s.active == no_item);
    std.debug.assert(s.open or s.hover == no_item);
    return s;
}

// ---- accessibility ------------------------------------------------------------------------------

/// The box's style with the value column set: the chosen option's position, -1 for none (the
/// text itself is the box's content, its label).
pub fn valued(s: Style, st: ComboState) Style {
    var out = s;
    out.value = if (st.selected == no_item) -1 else @floatFromInt(st.selected);
    return out;
}

/// The semantics of combo box `id` (`n` options) the tree's columns cannot hold, written into
/// `s` after `Semantics.clear` and before `a11y.names` and `a11y.states`. The columns hold the roles
/// (the box `combobox`, valued by `valued`; the list `listbox`; the shown options `option`,
/// named by their text). Here: the combobox is named by the row `label` (its caption,
/// `aria-labelledby`; `none` for none), is expandable and expanded while the list is shown
/// (`aria-expanded`), and names the list; the highlighted option is `selected`, as the APG
/// combobox marks the option the arrows reach (`aria-selected`). Works on either front end's
/// tree.
pub fn semantics(
    t: *const Tree,
    s: *a11y.Semantics,
    id: Id,
    n: usize,
    st: ComboState,
    label: u32,
) void {
    const b = t.find(id);
    if (b == types.none) return;
    const l = t.find(popover.partId(id, .panel));
    s.c.state[b] |= a11y.State.bitsOf(.{ .expandable = true, .expanded = l != types.none });
    if (label != types.none) s.c.labelled_by[b] = label;
    if (l == types.none) return;
    s.c.labelled_by[l] = if (label != types.none) label else b;
    for (0..n) |k| {
        const row = t.find(popover.itemId(id, @intCast(k)));
        if (row != types.none and st.active == k) s.c.state[row] |= a11y.State.bitsOf(.{ .selected = true });
    }
}

fn role(f: *Frame, n: types.Node, r: a11y.Role) void {
    f.tree().c.role[n.ix()] = @backingInt(r);
}

// ---- runtime front end ------------------------------------------------------------------------

/// The box of combo box `id` (options labelled `texts`), in the page's flow, showing its text.
pub fn input(
    f: *Frame,
    th: *const Theme,
    id: Id,
    st: *ComboState,
    texts: []const []const u8,
) Response {
    return inputFace(f, th, id, st, texts, inputBase(th));
}

/// `input` with the box laid out by `face` instead of `inputBase`; its fill and outline still
/// follow hover, press and focus (`inputFaced`).
pub fn inputFace(
    f: *Frame,
    th: *const Theme,
    id: Id,
    st: *ComboState,
    texts: []const []const u8,
    face: Style,
) Response {
    std.debug.assert(texts.len <= 64);
    // Every response is asked for before anything is built, so the rows show the frame's
    // final state, as in the comptime front end.
    const inter = &f.ctx.inter;
    const r = inter.response(id);
    const p = f.in.pointer;
    var hits: Hits = .{
        .toggle = r.clicked,
        .outside = inter.response(popover.partId(id, .scrim)).pressed,
        .down = f.in.buttons.left,
        .inside = within(f.lastRect(id), p) or within(f.lastRect(popover.partId(id, .panel)), p),
    };
    for (0..texts.len) |k| hits.add(@intCast(k), inter.response(popover.itemId(id, @intCast(k))));
    st.* = advance(texts, st.*, hits, f.in);
    // Focus moved to another widget (Tab): the box no longer takes text. A press on the list
    // or on nothing leaves focus at 0 and `advance` decides.
    if (inter.focus != 0 and inter.focus != @backingInt(id)) st.focused = false;
    const b = f.open(id, valued(inputFaced(th, face, st.focused, r), st.*));
    _ = f.interact(b, .button);
    role(f, b, .combobox);
    _ = label_zig.label(f, th, st.text());
    f.close();
    return r;
}

/// The list of combo box `id`, if it is open. Call it at the root's depth, after the rest of
/// the page, so it is drawn on top.
pub fn list(
    f: *Frame,
    th: *const Theme,
    id: Id,
    st: *const ComboState,
    texts: []const []const u8,
) void {
    listFace(f, th, id, st, texts, menu.itemStyle(th, false), label_zig.labelText(th));
}

// tidy: allow(too-many-parameters) `list`'s, with the face and the text style
/// `list` with every option row laid out by `face` (`optionFaced`) and its text in `text`, as
/// `ct.list` is restyled.
pub fn listFace(
    f: *Frame,
    th: *const Theme,
    id: Id,
    st: *const ComboState,
    texts: []const []const u8,
    face: Style,
    text: types.TextStyle,
) void {
    std.debug.assert(texts.len <= 64);
    if (!st.open) return;
    _ = f.interact(
        f.open(popover.partId(id, .scrim), popover.scrimStyle(f.in.viewport)),
        popover.overlay_sense,
    );
    const l = f.open(popover.partId(id, .panel), listStyle(th, f.lastRect(id)));
    _ = f.interact(l, popover.overlay_sense);
    role(f, l, .listbox);
    const shown = filter(texts, st.text());
    for (texts, 0..) |str, k| {
        if ((shown >> @intCast(k)) & 1 != 0) {
            const row = f.open(
                popover.itemId(id, @intCast(k)),
                optionFaced(th, face, st.active == k, st.selected == k),
            );
            _ = f.interact(row, popover.overlay_sense);
            role(f, row, .option);
            _ = f.text(str, text);
            f.close();
        }
    }
    f.close();
    f.close();
}

// ---- comptime front end in base.ComptimeUi ----------------------------------------------------

/// The box and the list of combo box `name` bound to the `ComboState` field `field`, for
/// `base.ComptimeUi`; their runtime twins are `input` and `list`.
pub const ct = struct {
    /// The box of combo box `name`, showing the state's text; `opts.texts` are the options.
    pub fn input(
        comptime th: Theme,
        comptime name: @EnumLiteral(),
        comptime field: @EnumLiteral(),
        comptime opts: Options,
    ) Spec {
        const W = Comptime(th, @tagName(name), @tagName(field), opts);
        return .{
            .kind = .row,
            .style = inputBase(&th),
            .id = @tagName(name),
            .bind = @tagName(field),
            .widget = W.Box,
            .children = &.{.{ .kind = .label }},
        };
    }

    /// The scrim and the list of combo box `name`, live while it is open (`spec.when`); put it
    /// last in the page's root. The same arguments as its `input`.
    pub fn list(
        comptime th: Theme,
        comptime name: @EnumLiteral(),
        comptime field: @EnumLiteral(),
        comptime opts: Options,
    ) Spec {
        const id = @tagName(name);
        std.debug.assert(opts.texts.len > 0);
        comptime var rows: []const Spec = &.{};
        inline for (opts.texts, 0..) |_, k| {
            rows = rows ++ .{Spec{
                .kind = .row,
                .id_value = popover.itemId(.from(id), k),
                .children = &.{.{ .kind = .label }},
            }};
        }
        const panel: Spec = .{
            .kind = .col,
            .id = partName(id, "panel"),
            .id_value = popover.partId(.from(id), .panel),
            .children = rows,
        };
        const W = Comptime(th, id, @tagName(field), opts);
        return spec_zig.when(
            field,
            .{
                .kind = .col,
                .id = partName(id, "scrim"),
                .id_value = popover.partId(.from(id), .scrim),
                .widget = W.List,
                .children = &.{panel},
            },
        );
    }
};

fn widgetRow(comptime Ui: type, comptime name: []const u8) u32 {
    return @backingInt(@field(Ui.Events.Widget, name));
}

// tidy: allow-fn(function-too-long) a widget type: its box and list are one namespace
// tidy: allow-fn(large-generic-function) one instance per combo box, as select's `Comptime`
/// The custom widgets (`Spec.widget`) of `ct.input` and `ct.list`: the box's `step` reads its
/// own, the scrim's and the options' hits and the keys through `advance`, as `input` does at
/// run time, and keeps the box's rect for the list's `push`.
pub fn Comptime(
    comptime th: Theme,
    comptime name: [:0]const u8,
    comptime field: []const u8,
    comptime opts: Options,
) type {
    if (opts.texts.len == 0) @compileError("combobox '" ++ name ++ "': no options");
    if (opts.texts.len > 64) @compileError("combobox '" ++ name ++ "': more than 64 options");
    return struct {
        pub const Box = struct {
            pub const focusable = true;

            pub fn bindError(comptime State: type, comptime bound: []const u8) ?[]const u8 {
                return base.fieldError(State, "combobox '" ++ name ++ "'", bound, ComboState);
            }

            pub fn step(ui: anytype, comptime row: u32, event: anytype, in: *const Input) void {
                std.debug.assert(opts.texts.len <= 64);
                const U = @TypeOf(ui.*);
                const at = ui.lastRect(row);
                ui.keep(Box).* = .{ at.x0, at.y0, at.x1, at.y1 };
                const st: ComboState = @field(ui.signals.state, field);
                const r = base.ctResponse(ui, row, event, in);
                const scrim: U.Events.Widget = @field(U.Events.Widget, partName(name, "scrim"));
                const panel = ui.lastRect(comptime widgetRow(U, partName(name, "panel")));
                var hits: Hits = .{
                    .toggle = r.clicked,
                    .outside = ui.pointer.pressed == scrim,
                    .down = in.buttons.left,
                    .inside = within(at, in.pointer) or within(panel, in.pointer),
                };
                optionHits(ui, st, in, &hits);
                var next = advance(opts.texts, st, hits, in);
                // Focus moved to another widget (Tab): the box no longer takes text.
                // The list's own widgets (scrim, panel) take `ui.focus` on a press, but are no
                // focus stop: only a focusable widget other than the box counts.
                if (ui.focus) |w| inline for (U.Events.focus_order) |stop| {
                    if (stop == w and !r.focused) next.focused = false;
                };
                ui.signals.set(comptime U.field(field), next);
            }

            /// Notes the option under the pointer and the one clicked, from last frame's shown
            /// rows (hidden options have none, so the rows' places are looked up by id).
            // ponytail: a click is a release over the option the pointer is on, as the left
            // button was down; a press that began elsewhere counts too.
            fn optionHits(ui: anytype, st: ComboState, in: *const Input, hits: *Hits) void {
                if (!ui.built) return;
                const t = &ui.tables.t;
                for (0..opts.texts.len) |k| {
                    const row = t.find(popover.itemId(.from(name), @intCast(k)));
                    if (row == types.none or !within(t.rect(row), in.pointer)) continue;
                    hits.hovered = @intCast(k);
                    if (st.down and !in.buttons.left) hits.clicked = @intCast(k);
                }
            }

            pub fn push(
                ui: anytype,
                comptime n: Spec,
                parent: u32,
                next: *u32,
                in: *const Input,
            ) void {
                const tb = &ui.tables;
                const st: ComboState = @field(ui.signals.state, field);
                const r = ui.response(next.*, in);
                const b = tb.t.push(
                    parent,
                    .from(name),
                    &valued(inputFaced(&th, n.style, st.focused, r), st),
                );
                tb.t.c.role[b] = @backingInt(a11y.Role.combobox);
                pushText(tb, b, st.text(), label_zig.labelText(&th));
                tb.t.seal(b);
                next.* += comptime @import("../comptime/flatten.zig").count(n);
            }
        };

        pub const List = struct {
            pub fn push(
                ui: anytype,
                comptime n: Spec,
                parent: u32,
                next: *u32,
                in: *const Input,
            ) void {
                std.debug.assert(opts.texts.len > 0);
                const tb = &ui.tables;
                const t = &tb.t;
                const st: ComboState = @field(ui.signals.state, field);
                const k4 = ui.keep(Box).*;
                const id: Id = .from(name);
                const sc = t.push(
                    parent,
                    popover.partId(id, .scrim),
                    &popover.scrimStyle(in.viewport),
                );
                const l = t.push(
                    sc,
                    popover.partId(id, .panel),
                    &listStyle(&th, .{ .x0 = k4[0], .y0 = k4[1], .x1 = k4[2], .y1 = k4[3] }),
                );
                t.c.role[l] = @backingInt(a11y.Role.listbox);
                const shown = filter(opts.texts, st.text());
                inline for (opts.texts, 0..) |str, k| {
                    if ((shown >> k) & 1 != 0) {
                        const o = t.push(
                            l,
                            popover.itemId(id, k),
                            &optionStyle(&th, st.active == k, st.selected == k),
                        );
                        t.c.role[o] = @backingInt(a11y.Role.option);
                        pushText(tb, o, str, label_zig.labelText(&th));
                        t.seal(o);
                    }
                }
                t.seal(l);
                t.seal(sc);
                next.* += comptime @import("../comptime/flatten.zig").count(n);
            }
        };
    };
}

/// A text leaf as `Frame.text` makes it, under tree row `parent` of the tables `tb`.
fn pushText(tb: anytype, parent: u32, str: []const u8, ts: types.TextStyle) void {
    const i = tb.t.push(parent, .none, &.{ .role = .label });
    tb.t.c.text[i] = tb.tx.push(i, tb.strings.add(str), &ts);
    tb.t.seal(i);
}

// ---- example page, replay and golden frames ---------------------------------------------------

/// The example's options.
pub const fruit_texts = [_][]const u8{ "Apple", "Apricot", "Banana", "Cherry" };
pub const fruit_options: Options = .{ .texts = &fruit_texts };

/// The example page: a toolbar with a caption and the combo box, and the combo box's list, in
/// both front ends (`ct.input`, `ct.list` in `base.ComptimeUi`), in theme `th`. The tests and
/// the golden images (tools/golden/) run it.
pub fn Example(comptime th: Theme) type {
    return struct {
        const toolbar_style: Style = .{ .dir = .x, .size = .{ .fill, .fit }, .pad = @splat(8), .gap = 8, .cross = .center, .fill = th.panel };
        const page_style: Style = .{ .size = .{ .fill, .fill } };

        pub const App = struct {
            fruit: ComboState = .{},

            pub fn build(app: *App, f: *Frame) void {
                _ = f.open(.none, page_style);
                _ = f.open(.none, toolbar_style);
                _ = label_zig.label(f, &th, "Fruit");
                _ = input(f, &th, .from("fruit"), &app.fruit, &fruit_texts);
                f.close();
                list(f, &th, .from("fruit"), &app.fruit, &fruit_texts);
                f.close();
            }
        };

        pub const State = struct { fruit: ComboState = .{} };
        pub const spec = spec_zig.col(page_style, .{
            spec_zig.row(
                toolbar_style,
                .{ label_zig.ct.label(th, "Fruit"), ct.input(th, .fruit, .fruit, fruit_options) },
            ),
            ct.list(th, .fruit, .fruit, fruit_options),
        });
        pub const Ui = base.ComptimeUi(State, spec, th);
        pub const limits: context.Limits = .{ .nodes = 64, .texts = 16, .customs = 1, .strings = 1024, .depth = 8 };
        pub const Run = base.Harness(App, Ui, limits);
    };
}

/// Input for `Example(.default)` at 800 x 600, one commented line per frame.
pub const replay = @embedFile("testdata/combobox.replay");

/// The frames of `replay` kept as golden images, by name (tools/golden/ref/widgets/<name>.png).
pub const golden_frames = .{
    .{ "combobox-open", 2 },
    .{ "combobox-filtered", 3 },
    .{ "combobox-keyed", 5 },
    .{ "combobox-chosen", 6 },
    .{ "combobox-hover", 9 },
};

/// What tools/golden/ dumps: the page's harness over `replay`.
pub const golden = struct {
    pub const Run = Example(.default).Run;
    pub const src = replay;
    pub const frames = golden_frames;
};

// ---- tests ------------------------------------------------------------------------------------

const testing = std.testing;
const fruit_id: Id = .from("fruit");
const Page = Example;

const Default = Page(.default);
var harness: Default.Run = .{};

/// Sets the combo box's state in both front ends of `h` and builds two frames (the second sees
/// the first's rects); returns the second's tree.
fn setState(h: anytype, st: ComboState) !*const Tree {
    const in: Input = .{ .viewport = .{ 400, 300 } };
    h.app.fruit = st;
    h.ui.signals.set(.fruit, st);
    _ = try h.frame(&in);
    return (try h.frame(&in)).runtime.tree;
}

fn withText(s: []const u8) ComboState {
    var st: ComboState = .{};
    st.setText(s);
    return st;
}

test "Combobox: the page agrees in both front ends, closed and open" {
    const h = &harness;
    h.init();
    var t = try setState(h, withText("Banana"));
    try testing.expectEqual(@as(u32, 6), t.len);
    var st = withText("Ap");
    st.open = true;
    t = try setState(h, st);
    try testing.expectEqual(@as(u32, 6 + 2 + 2 * 2), t.len); // Apple, Apricot
    const at = t.rect(t.find(fruit_id));
    try testing.expectEqual(at.x0, t.rect(t.find(popover.partId(fruit_id, .panel))).x0);
}

test "inputStyle, listStyle, optionStyle: the theme's tokens" {
    const th: Theme = .default;
    try testing.expectEqual(th.control_hot, inputStyle(&th, false, .{ .hovered = true }).fill);
    try testing.expectEqual([2]f32{ 160, 0 }, inputStyle(&th, false, .{}).min);
    try testing.expectEqual(th.control_hot, inputStyle(&th, false, .{}).border_color);
    try testing.expectEqual(th.accent, inputStyle(&th, true, .{}).border_color);
    const l = listStyle(&th, .{ .x0 = 10, .y0 = 0, .x1 = 190, .y1 = 30 });
    try testing.expectEqual([2]f32{ 180, 0 }, l.min);
    try testing.expectEqual(th.panel, l.fill);
    try testing.expectEqual(types.Color.transparent, optionStyle(&th, false, false).fill);
    try testing.expectEqual(th.control, optionStyle(&th, false, true).fill);
    try testing.expectEqual(th.control_hot, optionStyle(&th, true, false).fill);
    try testing.expectEqual(th.control_hot, optionStyle(&th, true, true).fill);
}

const light: Theme = .{ .panel = .rgb(240, 240, 240), .control = .rgb(200, 200, 205), .control_hot = .rgb(180, 180, 190), .text = .rgb(20, 20, 20), .accent = .rgb(0, 90, 200), .pad = 12, .gap = 10, .radius = 0 };

test "Combobox: another theme restyles both front ends alike" {
    const S = struct {
        var h: Page(light).Run = .{};
    };
    S.h.init();
    var st = withText("Ap");
    st.open = true;
    st.focused = true;
    st.selected = 1;
    st.active = 0;
    const t = try setState(&S.h, st);
    try testing.expectEqual(
        light.control.bitsOf(),
        t.c.look[t.find(popover.itemId(fruit_id, 1))].fill,
    );
    try testing.expectEqual(
        light.control_hot.bitsOf(),
        t.c.look[t.find(popover.itemId(fruit_id, 0))].fill,
    );
    try testing.expectEqual(light.accent.bitsOf(), t.c.look[t.find(fruit_id)].border_color);
    // The list is at least as wide as the box.
    try testing.expect(t.rect(t.find(popover.partId(
        fruit_id,
        .panel,
    ))).w() >= t.rect(t.find(fruit_id)).w());
}

test "Combobox: the example replay gives the same frames in both front ends" {
    const Replay = @import("../core/input.zig").Replay;
    const h = &harness;
    h.init();
    var text: [16]u8 = undefined;
    var evs: [8]Input.Event = undefined;
    var contacts: [1]Input.Contact = undefined;
    const buf: Replay.Buffers = .{ .text = &text, .events = &evs, .contacts = &contacts };
    var r: Replay = .{ .src = replay };
    var st: [14]ComboState = undefined;
    var shown: [14]u32 = undefined;
    while (try r.next(buf)) |in| {
        const k = h.frames;
        const out = try h.frame(in);
        const t = out.runtime.tree;
        try testing.expectEqual(h.app.fruit, h.ui.signals.state.fruit);
        st[k] = h.app.fruit;
        shown[k] = t.len;
        if (k == 2) {
            // The rects the replay's comments give.
            const want = [_]struct { Id, Rect }{
                .{ fruit_id, .{ .x0 = 58, .y0 = 8, .x1 = 218, .y1 = 42 } },
                .{
                    popover.partId(fruit_id, .panel),
                    .{ .x0 = 58, .y0 = 48, .x1 = 218, .y1 = 172 },
                },
                .{ popover.itemId(fruit_id, 1), .{ .x0 = 61, .y0 = 81, .x1 = 215, .y1 = 110 } },
            };
            for (want) |w| try testing.expectEqual(w[1], t.rect(t.find(w[0])));
        }
    }
    try testing.expectEqual(@as(u32, 14), h.frames);
    const focused = [_]bool{ false, true, true, true, true, true, true, true, true, true, true, true, false, false };
    const open = [_]bool{ false, false, true, true, true, true, false, false, true, true, true, false, false, false };
    const texts = [_][]const u8{ "", "", "", "ap", "ap", "ap", "Apricot", "", "b", "b", "b", "Banana", "Banana", "Banana" };
    const active = [_]u8{ no_item, no_item, no_item, no_item, 0, 1, no_item, no_item, no_item, 2, 2, no_item, no_item, no_item };
    for (st, focused, open, texts, active) |s, f, o, x, a| {
        try testing.expectEqual(f, s.focused);
        try testing.expectEqual(o, s.open);
        try testing.expectEqualStrings(x, s.text());
        try testing.expectEqual(a, s.active);
    }
    // Rows: the page's 6, then the scrim and list and two rows per shown option.
    const rows = [_]u32{ 6, 6, 6 + 2 + 8, 6 + 2 + 4, 6 + 2 + 4, 6 + 2 + 4, 6, 6, 6 + 2 + 2, 6 + 2 + 2, 6 + 2 + 2, 6, 6, 6 };
    try testing.expectEqualSlices(u32, &rows, &shown);
    try testing.expectEqual(@as(u8, 1), st[6].selected);
    try testing.expectEqual(@as(u8, 2), st[11].selected);
}

test "golden_frames: name frames the replay has" {
    inline for (golden_frames) |g| try testing.expect(g[1] < 14);
}

test "filter, nextShown: options starting with the text; moves among them, wrapping" {
    try testing.expectEqual(@as(u64, 0b1111), filter(&fruit_texts, ""));
    try testing.expectEqual(@as(u64, 0b0011), filter(&fruit_texts, "aP"));
    try testing.expectEqual(@as(u64, 0b0010), filter(&fruit_texts, "apr"));
    try testing.expectEqual(@as(u64, 0), filter(&fruit_texts, "kiwi"));
    try testing.expectEqual(@as(u8, 2), nextShown(0b1100, 4, no_item, false));
    try testing.expectEqual(@as(u8, 3), nextShown(0b1100, 4, 2, false));
    try testing.expectEqual(@as(u8, 2), nextShown(0b1100, 4, 3, false));
    try testing.expectEqual(@as(u8, 3), nextShown(0b1100, 4, no_item, true));
    try testing.expectEqual(@as(u8, 3), nextShown(0b1100, 4, 2, true));
    try testing.expectEqual(no_item, nextShown(0, 4, no_item, false));
}

/// `advance` over the frames of replay `src` (focused, no pointer), from `st`.
fn typeIn(st: ComboState, src: []const u8) !ComboState {
    const Replay = @import("../core/input.zig").Replay;
    var text: [32]u8 = undefined;
    var evs: [8]Input.Event = undefined;
    var contacts: [1]Input.Contact = undefined;
    var r: Replay = .{ .src = src };
    var s = st;
    while (try r.next(.{ .text = &text, .events = &evs, .contacts = &contacts })) |in| s = advance(&fruit_texts, s, .{}, in);
    return s;
}

test "advance: typing filters and opens; arrows move among the shown options; Enter chooses" {
    const focused: ComboState = .{ .focused = true };
    var s = try typeIn(focused, "frame\ntext ap\n");
    try testing.expectEqualStrings("ap", s.text());
    try testing.expect(s.open and s.active == no_item);
    s = try typeIn(s, "frame\npress 81\nframe\npress 81\nframe\npress 81\n"); // Apple, Apricot, Apple
    try testing.expectEqual(@as(u8, 0), s.active);
    s = try typeIn(s, "frame\npress 82\npress 40\n"); // Up wraps to Apricot; Enter
    try testing.expectEqualStrings("Apricot", s.text());
    try testing.expect(!s.open and s.selected == 1 and s.caret == 7);
    s = try typeIn(s, "frame\npress 42\n"); // Backspace: edited, the choice cleared
    try testing.expectEqualStrings("Aprico", s.text());
    try testing.expect(s.open and s.selected == no_item);
    s = try typeIn(s, "frame\npress 41\nframe\npress 41\n"); // Escape closes, then clears
    try testing.expectEqualStrings("", s.text());
    try testing.expect(!s.open);
    s = try typeIn(s, "frame\npress 82\n"); // Up opens on the last option
    try testing.expect(s.open and s.active == 3);
    // Unfocused, keys do nothing.
    s = try typeIn(.{}, "frame\ntext b\npress 81\n");
    try testing.expect(s.len == 0 and !s.open);
}

test "advance: a press on the box focuses, elsewhere unfocuses; a click on an option chooses" {
    var s = advance(&fruit_texts, .{}, .{ .down = true, .inside = true }, &.{});
    try testing.expect(s.focused);
    s = advance(&fruit_texts, s, .{ .toggle = true }, &.{});
    try testing.expect(s.open and !s.down);
    s = advance(&fruit_texts, s, .{ .hovered = 2 }, &.{});
    try testing.expectEqual(@as(u8, 2), s.active);
    s = advance(&fruit_texts, s, .{ .hovered = 2, .clicked = 2 }, &.{});
    try testing.expectEqualStrings("Banana", s.text());
    try testing.expect(!s.open and s.selected == 2 and s.focused);
    s = advance(&fruit_texts, s, .{ .toggle = true }, &.{});
    try testing.expectEqual(@as(u8, 2), s.active); // reopens on the choice
    s = advance(&fruit_texts, s, .{ .down = true, .outside = true }, &.{});
    try testing.expect(!s.open and !s.focused);
}

const Aim = union(enum) { part: Id, at: [2]f32 };
const Step = struct { aim: Aim, left: bool = false, key: ?u8 = null, text: []const u8 = "" };

/// Runs `script` through both front ends, aiming at last frame's rects, with the combo box's
/// state and the box's text equal in both after every step; returns the state after each.
fn runScript(comptime n: usize, script: [n]Step) ![n]ComboState {
    const h = &harness;
    h.init();
    var in: Input = .{ .viewport = .{ 400, 300 } };
    var ev: [2]Input.Event = undefined;
    var last = (try h.frame(&in)).runtime.tree;
    var out: [n]ComboState = undefined;
    for (script, &out) |st, *o| {
        in.pointer = switch (st.aim) {
            .at => |p| p,
            .part => |id| blk: {
                const r = last.rect(last.find(id));
                break :blk .{ (r.x0 + r.x1) * 0.5, (r.y0 + r.y1) * 0.5 };
            },
        };
        in.buttons.left = st.left;
        in.text = st.text;
        var k: usize = 0;
        if (st.text.len != 0) {
            ev[k] = .{ .kind = .text, .len = @intCast(st.text.len) };
            k += 1;
        }
        if (st.key) |code| {
            ev[k] = .{ .kind = .press, .code = code };
            k += 1;
        }
        in.events = ev[0..k];
        last = (try h.frame(&in)).runtime.tree;
        try testing.expectEqual(h.app.fruit, h.ui.signals.state.fruit);
        o.* = h.app.fruit;
    }
    return out;
}

test "Combobox: focus, typing, arrows, Enter, clicks and Escape in both front ends" {
    const k = popover.keys;
    const s = try runScript(12, .{
        .{ .aim = .{ .part = fruit_id }, .left = true }, // focus
        .{ .aim = .{ .part = fruit_id } }, // click: the list opens, all shown
        .{ .aim = .{ .part = fruit_id }, .text = "a" }, // Apple, Apricot
        .{ .aim = .{ .part = fruit_id }, .text = "pr" }, // Apricot
        .{ .aim = .{ .part = fruit_id }, .key = k.down },
        .{ .aim = .{ .part = fruit_id }, .key = k.enter }, // chosen
        .{ .aim = .{ .part = fruit_id }, .key = k.escape }, // cleared
        .{ .aim = .{ .part = fruit_id }, .key = k.down }, // opens on Apple
        .{ .aim = .{ .part = popover.itemId(fruit_id, 3) } }, // the pointer reaches Cherry
        .{ .aim = .{ .part = popover.itemId(fruit_id, 3) }, .left = true },
        .{ .aim = .{ .part = popover.itemId(fruit_id, 3) } }, // chosen by click
        .{ .aim = .{ .at = .{ 390, 290 } }, .left = true }, // press elsewhere: unfocused
    });
    try testing.expect(s[0].focused and !s[0].open);
    try testing.expect(s[1].open);
    try testing.expectEqualStrings("a", s[2].text());
    try testing.expectEqual(no_item, s[3].active);
    try testing.expectEqual(@as(u8, 1), s[4].active);
    try testing.expect(!s[5].open and s[5].selected == 1);
    try testing.expectEqualStrings("Apricot", s[5].text());
    try testing.expectEqual(@as(u8, 0), s[6].len);
    try testing.expect(s[7].open and s[7].active == 0);
    try testing.expectEqual(@as(u8, 3), s[8].active);
    try testing.expectEqualStrings("Cherry", s[10].text());
    try testing.expect(!s[10].open and s[10].selected == 3 and s[10].focused);
    try testing.expect(!s[11].focused);
}

var sem: [2]popover.Semantic(64) = .{ .{}, .{} };

test "Combobox: a combobox named by its caption, valued by its choice, with a listbox of shown options" {
    const h = &harness;
    h.init();
    var st = withText("Ap");
    st.open = true;
    st.active = 1;
    st.selected = 0;
    const t = try setState(h, st);
    const cp = &h.ui.tables.t;
    // The caption is the row before the box.
    const caption = t.find(fruit_id) - 1;
    semantics(t, sem[0].begin(), fruit_id, fruit_texts.len, h.app.fruit, caption);
    semantics(cp, sem[1].begin(), fruit_id, fruit_texts.len, h.ui.signals.state.fruit, caption);
    const e = sem[0].finish(t, &h.ctx.texts[h.ctx.cur], h.ctx.strings[h.ctx.cur].buf);
    try testing.expect(popover.sameSemantics(e, sem[1].finish(cp, &h.ui.tables.tx, h.ui.tables.strings.buf)));
    const row = struct {
        fn of(x: *const a11y.Export, tr: *const Tree, id: Id) u32 {
            return popover.exportRow(x, tr.find(id));
        }
    }.of;
    const H = std.hash.Fnv1a_32;
    const b = row(e, t, fruit_id);
    try testing.expectEqual(@backingInt(a11y.Role.combobox), e.c.role[b]);
    try testing.expectEqual(H.hash("Fruit"), e.c.name_hash[b]);
    try testing.expectEqual(@as(f32, 0), e.c.value[b]);
    try testing.expectEqual(a11y.State.bitsOf(.{ .expandable = true, .expanded = true }), e.c.state[b]);
    try testing.expectEqual(
        @backingInt(a11y.Role.listbox),
        e.c.role[row(e, t, popover.partId(fruit_id, .panel))],
    );
    try testing.expectEqual(
        H.hash("Fruit"),
        e.c.name_hash[row(e, t, popover.partId(fruit_id, .panel))],
    );
    try testing.expectEqual(
        @backingInt(a11y.Role.option),
        e.c.role[row(e, t, popover.itemId(fruit_id, 1))],
    );
    try testing.expectEqual(
        H.hash("Apricot"),
        e.c.name_hash[row(e, t, popover.itemId(fruit_id, 1))],
    );
    try testing.expectEqual(
        a11y.State.bitsOf(.{ .selected = true }),
        e.c.state[row(e, t, popover.itemId(fruit_id, 1))],
    );
    try testing.expectEqual(@as(u8, 0), e.c.state[row(e, t, popover.itemId(fruit_id, 0))]);
    // Filtered out: not in the tree, not exported.
    try testing.expectEqual(types.none, t.find(popover.itemId(fruit_id, 2)));
    // Closed, no choice: collapsed, value -1.
    const t2 = try setState(h, withText("Kiwi"));
    semantics(t2, sem[0].begin(), fruit_id, fruit_texts.len, h.app.fruit, caption);
    const e2 = sem[0].finish(t2, &h.ctx.texts[h.ctx.cur], h.ctx.strings[h.ctx.cur].buf);
    const b2 = row(e2, t2, fruit_id);
    try testing.expectEqual(@as(f32, -1), e2.c.value[b2]);
    try testing.expectEqual(a11y.State.bitsOf(.{ .expandable = true }), e2.c.state[b2]);
}

test "ComboState.setText: cut to the capacity, the caret at the end" {
    var st = withText("Cherry");
    try testing.expectEqualStrings("Cherry", st.text());
    try testing.expectEqual(@as(u8, 6), st.caret);
    const long: [40]u8 = @splat('x');
    st.setText(&long);
    try testing.expectEqual(@as(u8, capacity), st.len);
    try testing.expectEqual(st.len, st.anchor);
}

test "input: text typed after Tab leaves the box goes to the focused field only" {
    const wkeys = @import("keys.zig");
    const textfield = @import("textfield.zig");
    const mem = @import("../core/mem.zig");
    const limits: context.Limits = .{
        .nodes = 128,
        .texts = 48,
        .customs = 1,
        .strings = 2048,
        .depth = 16,
    };
    const S = struct {
        var buf: [context.Context.requiredBytes(limits)]u8 align(mem.column_align) = undefined;
    };
    var ctx = try context.Context.init(&S.buf, limits);
    const th: Theme = .default;
    var cst: ComboState = .{};
    var field: textfield.Text(16) = .{};
    var in: Input = .{ .viewport = .{ 400, 300 } };
    const texts = [_][]const u8{ "Apple", "Banana" };
    const Frame1 = struct {
        left: bool = false,
        text: []const u8 = "",
        events: []const Input.Event = &.{},
    };
    const steps = [_]Frame1{
        .{}, // rest: learn the box's rect
        .{ .left = true }, // press on the box: it takes the keyboard
        .{}, // release: the list opens
        .{ .events = &.{.{ .kind = .press, .code = popover.keys.escape }} }, // the list closes
        .{ .events = &.{.{ .kind = .press, .code = wkeys.map.tab }} }, // focus moves to the field
        .{ .text = "q", .events = &.{.{ .kind = .text, .at = 0, .len = 1 }} },
    };
    for (steps, 0..) |st, i| {
        in.buttons.left = st.left;
        in.text = st.text;
        in.events = st.events;
        var f = ctx.begin(&in);
        _ = f.open(.from("page"), .{ .pad = @splat(8), .gap = 8 });
        _ = input(&f, &th, fruit_id, &cst, &texts);
        _ = textfield.textfield(&f, &th, .from("name"), &field, "Name");
        f.close();
        list(&f, &th, fruit_id, &cst, &texts);
        const out = f.end(.{});
        if (i == 0) {
            const b = out.tree.rect(out.tree.find(fruit_id));
            in.pointer = .{ (b.x0 + b.x1) * 0.5, (b.y0 + b.y1) * 0.5 };
        }
    }
    try testing.expectEqualStrings("q", field.text());
    // Failed before: the box, no longer focused, took the same "q" (and opened its list).
    try testing.expectEqualStrings("", cst.text());
}

test "inputFace, listFace: the theme's styles draw as input and list" {
    const S = struct {
        var st: [2]ComboState = .{ openWith("Ap"), openWith("Ap") };
        fn openWith(str: []const u8) ComboState {
            var c = withText(str);
            c.open = true;
            return c;
        }
        fn build(f: *Frame, k: u1) void {
            const th: *const Theme = &.default;
            if (k == 0) {
                _ = input(f, th, fruit_id, &st[k], &fruit_texts);
                list(f, th, fruit_id, &st[k], &fruit_texts);
            } else {
                _ = inputFace(f, th, fruit_id, &st[k], &fruit_texts, inputBase(th));
                listFace(
                    f,
                    th,
                    fruit_id,
                    &st[k],
                    &fruit_texts,
                    menu.itemStyle(th, false),
                    label_zig.labelText(th),
                );
            }
        }
    };
    try base.expectSameFace(
        .{ .nodes = 32, .texts = 8, .customs = 1, .strings = 256, .depth = 8 },
        S.build,
        .{ 300, 200 },
    );
    try testing.expectEqual(S.st[0], S.st[1]);
}

test "ComboState.visible: the list is shown while open" {
    try testing.expect(!withText("x").visible());
    var st = withText("x");
    st.open = true;
    try testing.expect(st.visible());
}

test {
    std.testing.refAllDecls(@This());
}
