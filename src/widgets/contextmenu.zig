//! Context menu (tier 2): a menu that opens where the secondary button is pressed on a target,
//! the WAI-ARIA APG menu pattern opened from a context. Written against the public API of tiers
//! 0 and 1, after the recipe in base.zig, from menu.zig's parts (`menu.Def`, `menu.MenuState`,
//! `menu.advance`, the list and item looks): only how it opens and where its list sits differ.
//! The list floats under the root on a scrim, its corner at the point it was opened from
//! (`Input.Buttons.right`, prototype/ui.zig).
//!
//! Runtime: build the target (any widget with an id), then `show(...)` under the root after the
//! page.
//!
//! Comptime, in `base.ComptimeUi` beside any widget: `ct.contextmenu(th, .ctx, .canvas, .ctx,
//! def, texts)` last in the root.

const std = @import("std");
const base = @import("base.zig");
const button_zig = @import("button.zig");
const label_zig = @import("label.zig");
const popover = @import("popover.zig");
const menu = @import("menu.zig");
const types = @import("../core/types.zig");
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
const partName = popover.partName;

// ---- spec: what the context menu takes and keeps ---------------------------------------------

/// A context menu's state, owned by the application.
pub const ContextState = struct {
    /// The menu, as menu.zig keeps it.
    menu: menu.MenuState = .{},
    /// Where the list's corner sits: the point the menu was opened from.
    at: [2]f32 = .{ 0, 0 },
    /// The secondary button was down last frame, so a press is seen once.
    right: bool = false,

    /// Whether the menu is shown: what `spec.when` over this field selects by
    /// (`ct.contextmenu`).
    pub fn visible(s: ContextState) bool {
        return s.menu.open;
    }
};

// ---- look -------------------------------------------------------------------------------------

/// The list, its top-left corner at `at`: menu.zig's list (panel fill, control outline, half a
/// gap of padding), placed at a point instead of below a button.
pub fn listStyle(th: *const Theme, at: [2]f32) Style {
    var s = menu.listStyle(th, .{});
    s.offset = at;
    return s;
}

// ---- behaviour: a pure function of the state and what happened --------------------------------

/// One frame of a context menu. A press of the secondary button on the target (its rect last
/// frame) opens the menu with its corner at the pointer, also when it is already open; one
/// anywhere else closes it. The context-menu key, or Shift+F10 (the APG's keys for it), opens a
/// closed menu at the target's top-left corner, when `target_focused` (the target has the
/// keyboard: the key opens the menu of one target, not of every one on the page). While it
/// is open it follows `menu.advance` (a primary press outside it closes it, keys move, choose
/// and close).
pub fn advance(
    comptime def: menu.Def,
    st: ContextState,
    target: Rect,
    target_focused: bool,
    hits: menu.Hits,
    in: *const Input,
) ContextState {
    var s = st;
    s.right = in.buttons.right;
    s.menu.chosen = 0;
    const p = in.pointer;
    if (in.buttons.right and !st.right) {
        const on = p[0] >= target.x0 and p[0] < target.x1 and p[1] >= target.y0 and p[1] < target.y1;
        s.menu = if (on) .{ .open = true } else .{};
        s.at = if (on) p else s.at;
        return s;
    }
    if (!s.menu.open) {
        const k = popover.keys;
        const key = popover.keyCount(in, k.menu, .{}, false) + popover.keyCount(in, k.f10, .{ .shift = true }, true);
        if (key != 0 and target_focused) {
            s.menu = .{ .open = true };
            s.at = .{ target.x0, target.y0 };
        }
        return s;
    }
    std.debug.assert(s.menu.open); // `menu.advance` steps the menu this one opened
    s.menu = menu.advance(def, s.menu, hits, in.events);
    return s;
}

// ---- accessibility ------------------------------------------------------------------------------

/// The semantics of context menu `id` of widget `target` the tree's columns cannot hold,
/// written into `s` after `Semantics.clear` and before `a11y.names` and `a11y.states`. The
/// roles are in the columns: the lists are `menu`, the items `menu_item` (named by their text,
/// value 0). Here: the list is named by the target (`aria-labelledby`), the submenu's item is
/// expandable and names the submenu, and the highlighted item is `selected` (`menu.semantics`).
pub fn semantics(
    t: *const Tree,
    s: *a11y.Semantics,
    id: Id,
    target: Id,
    comptime def: menu.Def,
    st: ContextState,
) void {
    menu.semantics(t, s, id, def, st.menu);
    const list = t.find(popover.partId(id, .panel));
    const on = t.find(target);
    if (list != types.none and on != types.none) s.c.labelled_by[list] = on;
}

// ---- runtime front end ------------------------------------------------------------------------

/// Builds context menu `id` of widget `target` (items `def`, labels `texts` in menu.zig's
/// one sequence) if it is open. Call it at the root's depth, after the rest of the page, so it
/// is drawn on top. Returns the item chosen this frame plus one, or 0. Item k is
/// `menu.seqId(id, def.items.len, k)`.
// tidy: allow(too-many-parameters) the overlays' runtime entry: frame, theme, ids, state
pub fn show(
    f: *Frame,
    th: *const Theme,
    id: Id,
    target: Id,
    comptime def: menu.Def,
    st: *ContextState,
    texts: []const []const u8,
) u8 {
    return showFace(
        f,
        th,
        id,
        target,
        def,
        st,
        texts,
        menu.listStyle(th, .{}),
        label_zig.labelText(th),
    );
}

/// `show` with the list and the submenu laid out by `face` instead of `menu.listStyle` and the
/// items' text drawn in `text`; they still sit where `listStyle` and `menu.subStyle` put them
/// (`popover.anchored`), and the items' fill still follows the highlight.
// tidy: allow(too-many-parameters) `show`'s arguments, then the face and the text style
pub fn showFace(
    f: *Frame,
    th: *const Theme,
    id: Id,
    target: Id,
    comptime def: menu.Def,
    st: *ContextState,
    texts: []const []const u8,
    face: Style,
    text: types.TextStyle,
) u8 {
    std.debug.assert(texts.len == def.count());
    // Every response is asked for before anything is built, so the rows show the frame's
    // final state, as in the comptime front end.
    const inter = &f.ctx.inter;
    var hits: menu.Hits = .{ .outside = inter.response(popover.partId(id, .scrim)).pressed };
    inline for (0..comptime def.count()) |k| hits.add(
        k,
        inter.response(menu.seqId(id, def.items.len, k)),
    );
    const focused = inter.focus == @backingInt(target);
    st.* = advance(def, st.*, f.lastRect(target), focused, hits, f.in);
    if (!st.menu.open) return st.menu.chosen;
    _ = f.interact(
        f.open(popover.partId(id, .scrim), popover.scrimStyle(f.in.viewport)),
        popover.overlay_sense,
    );
    const list = f.open(popover.partId(id, .panel), popover.anchored(face, listStyle(th, st.at)));
    _ = f.interact(list, popover.overlay_sense);
    role(f, list, .menu);
    inline for (0..def.items.len) |k| buildItem(f, th, id, def, st.menu, k, texts[k], text);
    f.close();
    if (def.sub_at) |at| if (st.menu.sub) {
        const sub = f.open(
            popover.partId(id, .sub),
            popover.anchored(face, menu.subStyle(th, f.lastRect(popover.itemId(id, at)))),
        );
        _ = f.interact(sub, popover.overlay_sense);
        role(f, sub, .menu);
        inline for (def.items.len..comptime def.count()) |k| buildItem(
            f,
            th,
            id,
            def,
            st.menu,
            k,
            texts[k],
            text,
        );
        f.close();
    };
    f.close();
    return st.menu.chosen;
}

fn role(f: *Frame, n: types.Node, r: a11y.Role) void {
    f.tree().c.role[n.ix()] = @backingInt(r);
}

// tidy: allow(too-many-parameters) one item row: its place, its text and its look
fn buildItem(
    f: *Frame,
    th: *const Theme,
    id: Id,
    comptime def: menu.Def,
    ms: menu.MenuState,
    comptime k: u8,
    str: []const u8,
    text: types.TextStyle,
) void {
    const row = f.open(
        menu.seqId(id, def.items.len, k),
        menu.itemStyle(th, menu.highlighted(def, ms, k)),
    );
    _ = f.interact(row, popover.overlay_sense);
    role(f, row, .menu_item);
    _ = f.textStyled(str, text, label_zig.labelStyle(th));
    f.close();
}

// ---- comptime front end in base.ComptimeUi ----------------------------------------------------

pub const ct = struct {
    /// Context menu `name` of the widget `target` (elsewhere on the page, with an id), bound to
    /// the `ContextState` field `field`, with items `def` captioned by `texts` (one per item of
    /// the one sequence). Put it last in the page's root; it is live while open
    /// (`ContextState.visible`). A submenu is live while the bool field `<field>_sub` is true,
    /// which the widget's `step` keeps. Its runtime twin is `show`.
    pub fn contextmenu(
        comptime th: Theme,
        comptime name: @EnumLiteral(),
        comptime target: @EnumLiteral(),
        comptime field: @EnumLiteral(),
        comptime def: menu.Def,
        comptime texts: []const []const u8,
    ) Spec {
        std.debug.assert(def.items.len > 0);
        const id = @tagName(name);
        const W = Comptime(th, id, @tagName(target), @tagName(field), def);
        if (texts.len != def.count()) {
            @compileError("context menu '" ++ id ++ "': one text per item");
        }
        const mid: Id = .from(id);
        const face = menu.listStyle(&th, .{});
        comptime var rows: []const Spec = &.{};
        inline for (def.items, texts[0..def.items.len], 0..) |item, caption, k| {
            rows = rows ++ .{itemSpec(id, item, caption, popover.itemId(mid, k))};
        }
        const panel: Spec = .{
            .kind = .col,
            .id = partName(id, "panel"),
            .id_value = popover.partId(mid, .panel),
            .style = face,
            .children = rows,
        };
        const scrim = partName(id, "scrim");
        const scrim_id = popover.partId(mid, .scrim);
        if (def.sub.len == 0) return spec_zig.when(
            field,
            .{
                .kind = .col,
                .id = scrim,
                .id_value = scrim_id,
                .bind = @tagName(field),
                .widget = W,
                .children = &.{panel},
            },
        );
        comptime var subs: []const Spec = &.{};
        inline for (def.sub, texts[def.items.len..], 0..) |item, caption, j| {
            subs = subs ++ .{itemSpec(
                id,
                item,
                caption,
                popover.itemId(popover.partId(mid, .sub), j),
            )};
        }
        var sub: Spec = .{
            .kind = .col,
            .id = partName(id, "sub"),
            .id_value = popover.partId(mid, .sub),
            .style = face,
            .children = subs,
        };
        sub.region = .{ .kind = .when, .bind = W.sub_field };
        return spec_zig.when(
            field,
            .{
                .kind = .col,
                .id = scrim,
                .id_value = scrim_id,
                .bind = @tagName(field),
                .widget = W,
                .children = &.{ panel, sub },
            },
        );
    }

    /// An item row: named `name_item`, tree id `item_id`, holding a label with `caption`.
    fn itemSpec(
        comptime name: []const u8,
        comptime item: [:0]const u8,
        comptime caption: []const u8,
        comptime item_id: Id,
    ) Spec {
        return .{
            .kind = .row,
            .id = partName(name, item),
            .id_value = item_id,
            .children = &.{.{ .kind = .label, .text = caption }},
        };
    }
};

/// The row of the widget named `w` in comptime front end `U`.
fn widgetRow(comptime U: type, comptime w: []const u8) u32 {
    return @backingInt(@field(U.Events.Widget, w));
}

/// The custom widget (`Spec.widget`) of `ct.contextmenu`: its `step` runs while the menu is
/// hidden too (`steps_hidden`), reading the target's rect, the scrim's and the items' responses
/// and the keys through `advance`, as `show` does at run time; its `push` builds the scrim, the
/// list and the submenu.
// tidy: allow-fn(function-too-long) one namespace: the widget's step and push share its parameters
// tidy: allow-fn(large-generic-function) as above: splitting would repeat the comptime parameters
pub fn Comptime(
    comptime th: Theme,
    comptime name: [:0]const u8,
    comptime target: []const u8,
    comptime field: []const u8,
    comptime def: menu.Def,
) type {
    if (def.items.len == 0 or def.count() >= menu.no_item) {
        @compileError("context menu '" ++ name ++ "': 1 to 254 items");
    }
    if ((def.sub_at == null) != (def.sub.len == 0)) {
        @compileError("context menu '" ++ name ++ "': a submenu needs both sub_at and sub items");
    }
    return struct {
        /// The bool state field a submenu's rows are live by.
        pub const sub_field = field ++ "_sub";
        pub const steps_hidden = true;

        pub fn bindError(comptime State: type, comptime bound: []const u8) ?[]const u8 {
            if (comptime def.sub.len != 0 and !(@hasField(State, sub_field) and @FieldType(
                State,
                sub_field,
            ) == bool))
                return "context menu '" ++ name ++ "': a submenu needs bool '" ++ sub_field ++ "'";
            return base.fieldError(State, "context menu '" ++ name ++ "'", bound, ContextState);
        }

        pub fn step(ui: anytype, comptime row: u32, event: anytype, in: *const Input) void {
            _ = row;
            std.debug.assert(in.viewport[0] >= 0);
            const U = @TypeOf(ui.*);
            const scrim = @field(U.Events.Widget, partName(name, "scrim"));
            var hits: menu.Hits = .{ .outside = ui.pointer.pressed == scrim };
            inline for (0..comptime def.count()) |k| {
                hits.add(
                    k,
                    base.ctResponse(
                        ui,
                        comptime widgetRow(U, partName(name, def.name(k))),
                        event,
                        in,
                    ),
                );
            }
            const at = ui.lastRect(comptime widgetRow(U, target));
            // ponytail: the target counts as focused, so one page holds one context menu opened
            // by the key; the runtime form tests the focus.
            const next = advance(def, @field(ui.signals.state, field), at, true, hits, in);
            ui.signals.set(comptime U.field(field), next);
            if (comptime def.sub.len != 0) ui.signals.set(
                comptime U.field(sub_field),
                next.menu.open and next.menu.sub,
            );
            if (comptime def.sub.len != 0) {
                // The submenu's opener as last frame laid it out, for `push`.
                const o = ui.lastRect(comptime widgetRow(
                    U,
                    partName(name, def.items[def.sub_at.?]),
                ));
                ui.keep(@This()).* = .{ o.x0, o.y0, o.x1, o.y1 };
            }
        }

        pub fn push(ui: anytype, comptime n: Spec, parent: u32, next: *u32, in: *const Input) void {
            std.debug.assert(n.children.len >= 1);
            const t = &ui.tables.t;
            const cs: ContextState = @field(ui.signals.state, field);
            const mid: Id = .from(name);
            const sc = t.push(
                parent,
                popover.partId(mid, .scrim),
                &popover.scrimStyle(in.viewport),
            );
            const panel = comptime n.children[0];
            const l = t.push(
                sc,
                popover.partId(mid, .panel),
                &popover.anchored(panel.style, listStyle(&th, cs.at)),
            );
            t.c.role[l] = @backingInt(a11y.Role.menu);
            inline for (panel.children, 0..) |spec_row, k| item(
                ui,
                l,
                spec_row,
                popover.itemId(mid, k),
                menu.highlighted(def, cs.menu, k),
            );
            t.seal(l);
            if (comptime def.sub.len != 0) if (cs.menu.sub) {
                const sub = comptime n.children[1];
                const o = ui.keep(@This()).*;
                const opener: Rect = .{ .x0 = o[0], .y0 = o[1], .x1 = o[2], .y1 = o[3] };
                const sid = popover.partId(mid, .sub);
                const s = t.push(sc, sid, &popover.anchored(sub.style, menu.subStyle(&th, opener)));
                t.c.role[s] = @backingInt(a11y.Role.menu);
                inline for (sub.children, 0..) |spec_row, j| item(
                    ui,
                    s,
                    spec_row,
                    popover.itemId(sid, j),
                    menu.highlighted(def, cs.menu, def.items.len + j),
                );
                t.seal(s);
            };
            t.seal(sc);
            next.* += comptime @import("../comptime/flatten.zig").count(n);
        }

        /// One item row `item_id` under `parent`, its label showing `spec_row`'s caption.
        fn item(ui: anytype, parent: u32, comptime spec_row: Spec, item_id: Id, active: bool) void {
            const tb = &ui.tables;
            const r = tb.t.push(parent, item_id, &menu.itemStyle(&th, active));
            tb.t.c.role[r] = @backingInt(a11y.Role.menu_item);
            const label = tb.t.push(r, .none, &.{ .role = .label });
            tb.t.c.text[label] = tb.tx.push(
                label,
                tb.strings.add(spec_row.children[0].text.?),
                &label_zig.labelText(&th),
            );
            tb.t.seal(label);
            tb.t.seal(r);
        }
    };
}

// ---- example page, replay and golden frames ---------------------------------------------------

/// The example's menu: Cut, Copy, Paste and Arrange (a submenu: To front, To back).
pub const edit_menu: menu.Def = .{ .items = &.{ "cut", "copy", "paste", "arrange" }, .sub_at = 3, .sub = &.{ "front", "back" } };
pub const edit_texts = [_][]const u8{ "Cut", "Copy", "Paste", "Arrange", "To front", "To back" };

/// The example page: a caption, the canvas the menu belongs to, and the menu, in both front
/// ends (`ct.contextmenu` in `base.ComptimeUi`), in theme `th`. The tests and the golden
/// images (tools/golden/) run it.
pub fn Example(comptime th: Theme) type {
    return struct {
        const canvas_style: Style = .{ .dir = .x, .size = .{ .px(300), .px(160) }, .pad = @splat(th.pad), .radius = th.radius };
        // The scrim floats at its parent's content origin, so the page that holds it is not
        // padded: the content's padding is in a column of its own.
        const page_style: Style = .{ .size = .{ .fill, .fill } };
        const content_style: Style = .{ .pad = @splat(8), .gap = 8 };

        pub const App = struct {
            ctx: ContextState = .{},
            chosen: u8 = 0,

            pub fn build(app: *App, f: *Frame) void {
                std.debug.assert(app.chosen <= edit_menu.count());
                _ = f.open(.none, page_style);
                _ = f.open(.none, content_style);
                _ = label_zig.label(f, &th, "Right-click the canvas");
                const c = f.open(.from("canvas"), canvas_style);
                f.setFill(c, button_zig.buttonFill(&th, f.interact(c, .button)));
                _ = label_zig.label(f, &th, "Canvas");
                f.close();
                f.close();
                app.chosen = show(
                    f,
                    &th,
                    .from("ctx"),
                    .from("canvas"),
                    edit_menu,
                    &app.ctx,
                    &edit_texts,
                );
                f.close();
            }
        };

        pub const State = struct { ctx: ContextState = .{}, ctx_sub: bool = false };
        pub const spec = blk: {
            var canvas = spec_zig.row(canvas_style, .{label_zig.ct.label(th, "Canvas")});
            canvas.id = "canvas";
            break :blk spec_zig.col(page_style, .{
                spec_zig.col(
                    content_style,
                    .{ label_zig.ct.label(th, "Right-click the canvas"), canvas },
                ),
                ct.contextmenu(th, .ctx, .canvas, .ctx, edit_menu, &edit_texts),
            });
        };
        pub const Ui = base.ComptimeUi(State, spec, th);
        pub const limits: context.Limits = .{ .nodes = 64, .texts = 16, .customs = 1, .strings = 1024, .depth = 8 };
        pub const Run = base.Harness(App, Ui, limits);
    };
}

/// Input for `Example(.default)` at 800 x 600, one commented line per frame.
pub const replay = @embedFile("testdata/contextmenu.replay");

/// The frames of `replay` kept as golden images, by name (tools/golden/ref/widgets/<name>.png).
pub const golden_frames = .{
    .{ "contextmenu-open", 1 },
    .{ "contextmenu-keyed", 5 },
    .{ "contextmenu-sub", 7 },
    .{ "contextmenu-key", 12 },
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

/// The ids the example's tests name: the menu, its list and submenu, and its items by name.
const ctx: Id = .from("ctx");
const ctx_panel = popover.partId(ctx, .panel);
const ctx_sub = popover.partId(ctx, .sub);
fn itemOf(comptime name: []const u8) Id {
    inline for (0..comptime edit_menu.count()) |k| {
        const at: u8 = k;
        if (comptime std.mem.eql(u8, edit_menu.name(at), name)) {
            return menu.seqId(ctx, edit_menu.items.len, at);
        }
    }
    @compileError("no item " ++ name);
}

/// Sets the context menu's state in both front ends of `h` and builds two frames (the second
/// sees the first's rects); returns the second's tree.
fn setState(h: anytype, st: ContextState) !*const Tree {
    const in: Input = .{ .viewport = .{ 400, 300 } };
    h.app.ctx = st;
    h.ui.signals.set(.ctx, st);
    _ = try h.frame(&in);
    return (try h.frame(&in)).runtime.tree;
}

test "ContextMenu: the page agrees in both front ends, closed, open and with the submenu" {
    const h = &harness;
    h.init();
    var t = try setState(h, .{});
    try testing.expectEqual(@as(u32, 6), t.len);
    t = try setState(h, .{ .menu = .{ .open = true }, .at = .{ 120, 90 } });
    try testing.expectEqual(@as(u32, 6 + 2 + 8), t.len);
    const list = t.rect(t.find(ctx_panel));
    try testing.expectEqual([2]f32{ 120, 90 }, [2]f32{ list.x0, list.y0 });
    t = try setState(h, .{ .menu = .{ .open = true, .sub = true }, .at = .{ 120, 90 } });
    try testing.expectEqual(@as(u32, 6 + 2 + 8 + 1 + 4), t.len);
}

test "listStyle: menu.zig's list at a point" {
    const th: Theme = .default;
    const s = listStyle(&th, .{ 5, 7 });
    var want = menu.listStyle(&th, .{});
    want.offset = .{ 5, 7 };
    try testing.expectEqual(want, s);
    try testing.expectEqual(th.panel, s.fill);
}

const light: Theme = .{ .panel = .rgb(240, 240, 240), .control_hot = .rgb(180, 180, 190), .text = .rgb(20, 20, 20), .pad = 12, .gap = 10, .radius = 0 };

test "ContextMenu: another theme restyles both front ends alike" {
    const S = struct {
        var h: Page(light).Run = .{};
    };
    S.h.init();
    const t = try setState(&S.h, .{ .menu = .{ .open = true, .active = 1 }, .at = .{ 50, 60 } });
    try testing.expectEqual(light.panel.bitsOf(), t.c.look[t.find(ctx_panel)].fill);
    try testing.expectEqual(light.control_hot.bitsOf(), t.c.look[t.find(itemOf("copy"))].fill);
}

test "ContextMenu: the example replay gives the same frames in both front ends" {
    const Replay = @import("../core/input.zig").Replay;
    const h = &harness;
    h.init();
    var text: [16]u8 = undefined;
    var evs: [8]Input.Event = undefined;
    var contacts: [1]Input.Contact = undefined;
    const buf: Replay.Buffers = .{ .text = &text, .events = &evs, .contacts = &contacts };
    var r: Replay = .{ .src = replay };
    var st: [14]ContextState = undefined;
    while (try r.next(buf)) |in| {
        const k = h.frames;
        const out = try h.frame(in);
        const t = out.runtime.tree;
        try testing.expectEqual(h.app.ctx, h.ui.signals.state.ctx);
        st[k] = h.app.ctx;
        if (k == 7) {
            // The rects the replay's comments give.
            const want = [_]struct { Id, Rect }{
                .{ .from("canvas"), .{ .x0 = 8, .y0 = 34, .x1 = 308, .y1 = 194 } },
                .{ ctx_panel, .{ .x0 = 150, .y0 = 100, .x1 = 231, .y1 = 224 } },
                .{ itemOf("copy"), .{ .x0 = 153, .y0 = 133, .x1 = 228, .y1 = 162 } },
                .{ ctx_sub, .{ .x0 = 231, .y0 = 189, .x1 = 320, .y1 = 254 } },
                .{ itemOf("back"), .{ .x0 = 234, .y0 = 222, .x1 = 317, .y1 = 251 } },
            };
            for (want) |w| try testing.expectEqual(w[1], t.rect(t.find(w[0])));
        }
    }
    try testing.expectEqual(@as(u32, 14), h.frames);
    try testing.expect(!st[0].menu.open and st[1].menu.open);
    try testing.expectEqual([2]f32{ 150, 100 }, st[1].at);
    try testing.expectEqual(@as(u8, 1), st[3].menu.active);
    try testing.expectEqual(@as(u8, 3), st[5].menu.active);
    try testing.expect(st[6].menu.sub and st[7].menu.sub_active == 1);
    try testing.expect(!st[9].menu.open and st[9].menu.chosen == 6);
    try testing.expect(st[12].menu.open);
    try testing.expectEqual([2]f32{ 8, 34 }, st[12].at);
    try testing.expect(!st[13].menu.open);
}

test "advance: the menu key opens the menu of the focused target only" {
    const k = popover.keys;
    const a: Rect = .{ .x0 = 0, .y0 = 0, .x1 = 50, .y1 = 50 };
    const b: Rect = .{ .x0 = 100, .y0 = 0, .x1 = 150, .y1 = 50 };
    const in: Input = .{ .events = &.{.{ .kind = .press, .code = k.menu }} };
    // Failed before: `advance` took no focus, so both menus of a page opened at once.
    const sa = advance(edit_menu, .{}, a, false, .{}, &in);
    const sb = advance(edit_menu, .{}, b, true, .{}, &in);
    try testing.expect(!sa.menu.open);
    try testing.expect(sb.menu.open);
    try testing.expectEqual([2]f32{ 100, 0 }, sb.at);
}

test "golden_frames: name frames the replay has" {
    inline for (golden_frames) |g| try testing.expect(g[1] < 14);
}

test "advance: the secondary button and the menu key open it; it then works as a menu" {
    const target: Rect = .{ .x0 = 10, .y0 = 20, .x1 = 110, .y1 = 120 };
    const k = popover.keys;
    var in: Input = .{ .pointer = .{ 50, 60 }, .buttons = .{ .right = true } };
    var s = advance(edit_menu, .{}, target, true, .{}, &in);
    try testing.expect(s.menu.open and s.right);
    try testing.expectEqual([2]f32{ 50, 60 }, s.at);
    // Held: not a new press.
    in.pointer = .{ 70, 80 };
    s = advance(edit_menu, s, target, true, .{}, &in);
    try testing.expectEqual([2]f32{ 50, 60 }, s.at);
    in.buttons.right = false;
    s = advance(edit_menu, s, target, true, .{}, &in);
    // Pressed again elsewhere on the target: opens there; off the target: closes.
    in.buttons.right = true;
    s = advance(edit_menu, s, target, true, .{}, &in);
    try testing.expect(s.menu.open);
    try testing.expectEqual([2]f32{ 70, 80 }, s.at);
    in.buttons.right = false;
    s = advance(edit_menu, s, target, true, .{}, &in);
    in = .{ .pointer = .{ 300, 300 }, .buttons = .{ .right = true } };
    s = advance(edit_menu, s, target, true, .{}, &in);
    try testing.expect(!s.menu.open);
    // The menu key and Shift+F10 open at the target's corner; F10 alone does not.
    const ev = struct {
        fn of(code: u8, mods: Input.Mods) [1]Input.Event {
            return .{.{ .kind = .press, .code = code, .mods = mods }};
        }
    }.of;
    var e = ev(k.f10, .{});
    in = .{ .events = &e };
    try testing.expect(!advance(edit_menu, .{}, target, true, .{}, &in).menu.open);
    e = ev(k.f10, .{ .shift = true });
    s = advance(edit_menu, .{}, target, true, .{}, &in);
    try testing.expect(s.menu.open);
    try testing.expectEqual([2]f32{ 10, 20 }, s.at);
    e = ev(k.menu, .{});
    try testing.expect(advance(edit_menu, .{}, target, true, .{}, &in).menu.open);
    // Open, it is a menu: Down, Enter chooses Copy.
    e = ev(k.down, .{});
    s = advance(edit_menu, s, target, true, .{}, &in);
    e = ev(k.enter, .{});
    s = advance(edit_menu, s, target, true, .{}, &in);
    try testing.expectEqual(@as(u8, 2), s.menu.chosen);
    try testing.expect(!s.menu.open);
}

const Aim = union(enum) { part: Id, at: [2]f32 };
const Step = struct { aim: Aim, left: bool = false, right: bool = false, key: ?u8 = null };

/// Runs `script` through both front ends, aiming at last frame's rects, with the context
/// menu's state equal in both after every step; returns the state after each step.
fn runScript(comptime n: usize, script: [n]Step) ![n]ContextState {
    const h = &harness;
    h.init();
    var in: Input = .{ .viewport = .{ 400, 300 } };
    var ev: [1]Input.Event = undefined;
    var last = (try h.frame(&in)).runtime.tree;
    var out: [n]ContextState = undefined;
    for (script, &out) |st, *o| {
        in.pointer = switch (st.aim) {
            .at => |p| p,
            .part => |id| blk: {
                const r = last.rect(last.find(id));
                break :blk .{ (r.x0 + r.x1) * 0.5, (r.y0 + r.y1) * 0.5 };
            },
        };
        in.buttons = .{ .left = st.left, .right = st.right };
        in.events = &.{};
        if (st.key) |k| {
            ev[0] = .{ .kind = .press, .code = k };
            in.events = &ev;
        }
        last = (try h.frame(&in)).runtime.tree;
        try testing.expectEqual(h.app.ctx, h.ui.signals.state.ctx);
        try testing.expectEqual(h.app.chosen, h.app.ctx.menu.chosen);
        o.* = h.app.ctx;
    }
    return out;
}

test "ContextMenu: secondary click, pointer and keys in both front ends" {
    const k = popover.keys;
    const s = try runScript(11, .{
        .{ .aim = .{ .at = .{ 100, 80 } }, .right = true }, // on the canvas: open at the pointer
        .{ .aim = .{ .at = .{ 100, 80 } } },
        .{ .aim = .{ .part = itemOf("paste") } }, // highlight Paste
        .{ .aim = .{ .part = itemOf("paste") }, .left = true },
        .{ .aim = .{ .part = itemOf("paste") } }, // chosen: 3
        .{ .aim = .{ .at = .{ 100, 80 } }, .left = true }, // press the canvas: it takes the keys
        .{ .aim = .{ .at = .{ 390, 290 } }, .key = k.menu }, // the menu key: open at the canvas
        .{ .aim = .{ .at = .{ 390, 290 } }, .key = k.up }, // wraps to Arrange
        .{ .aim = .{ .at = .{ 390, 290 } }, .key = k.right }, // its submenu
        .{ .aim = .{ .at = .{ 390, 290 } }, .left = true }, // press outside: closed
        .{ .aim = .{ .at = .{ 390, 290 } }, .right = true }, // secondary press off the canvas: stays closed
    });
    try testing.expect(s[0].menu.open);
    try testing.expectEqual([2]f32{ 100, 80 }, s[0].at);
    try testing.expectEqual(@as(u8, 2), s[2].menu.active);
    try testing.expectEqual(@as(u8, 3), s[4].menu.chosen);
    try testing.expect(s[6].menu.open);
    try testing.expectEqual(@as(u8, 3), s[7].menu.active);
    try testing.expect(s[8].menu.sub);
    try testing.expect(!s[9].menu.open and !s[10].menu.open);
}

var sem: [2]popover.Semantic(64) = .{ .{}, .{} };

test "ContextMenu: a menu named by its target, of menu items; the same in both front ends" {
    const h = &harness;
    h.init();
    const t = try setState(h, .{ .menu = .{ .open = true, .sub = true, .active = 3 }, .at = .{ 100, 80 } });
    const cp = &h.ui.tables.t;
    semantics(t, sem[0].begin(), ctx, .from("canvas"), edit_menu, h.app.ctx);
    semantics(cp, sem[1].begin(), ctx, .from("canvas"), edit_menu, h.ui.signals.state.ctx);
    const e = sem[0].finish(t, &h.ctx.texts[h.ctx.cur], h.ctx.strings[h.ctx.cur].buf);
    try testing.expect(popover.sameSemantics(e, sem[1].finish(cp, &h.ui.tables.tx, h.ui.tables.strings.buf)));
    const row = struct {
        fn of(x: *const a11y.Export, tr: *const Tree, id: Id) u32 {
            return popover.exportRow(x, tr.find(id));
        }
    }.of;
    const H = std.hash.Fnv1a_32;
    try testing.expectEqual(@backingInt(a11y.Role.menu), e.c.role[row(e, t, ctx_panel)]);
    try testing.expectEqual(H.hash("Canvas"), e.c.name_hash[row(e, t, ctx_panel)]);
    try testing.expectEqual(@backingInt(a11y.Role.menu_item), e.c.role[row(e, t, itemOf("cut"))]);
    try testing.expectEqual(H.hash("Cut"), e.c.name_hash[row(e, t, itemOf("cut"))]);
    try testing.expectEqual(
        a11y.State.bitsOf(.{ .expandable = true, .expanded = true, .selected = true }),
        e.c.state[row(e, t, itemOf("arrange"))],
    );
    try testing.expectEqual(H.hash("Arrange"), e.c.name_hash[row(e, t, ctx_sub)]);
    try testing.expectEqual(@as(u32, 4), e.c.kids[row(e, t, ctx_panel)]);
}

test "ct.contextmenu: the state field must be a ContextState, a submenu needs its bool" {
    const W = Comptime(.default, "ctx", "canvas", "ctx", edit_menu);
    try testing.expectEqual(null, comptime W.bindError(Default.State, "ctx"));
    try testing.expect(comptime W.bindError(
        struct { ctx: menu.MenuState, ctx_sub: bool },
        "ctx",
    ) != null);
    try testing.expect(comptime W.bindError(struct { ctx: ContextState }, "ctx") != null);
}

test "showFace: the theme's styles draw as show" {
    const S = struct {
        var st: [2]ContextState = .{
            .{ .menu = .{ .open = true } },
            .{ .menu = .{ .open = true } },
        };
        fn build(f: *Frame, k: u1) void {
            const th: *const Theme = &.default;
            _ = f.open(.none, .{});
            const target = f.open(.from("t"), .{ .size = .{ .px(50), .px(50) } });
            f.setFill(target, th.panel);
            f.close();
            if (k == 0) {
                _ = show(f, th, .from("m"), .from("t"), edit_menu, &st[k], &edit_texts);
            } else {
                _ = showFace(
                    f,
                    th,
                    .from("m"),
                    .from("t"),
                    edit_menu,
                    &st[k],
                    &edit_texts,
                    menu.listStyle(th, .{}),
                    label_zig.labelText(th),
                );
            }
            f.close();
        }
    };
    try base.expectSameFace(
        .{ .nodes = 32, .texts = 8, .customs = 1, .strings = 256, .depth = 8 },
        S.build,
        .{ 10, 10 },
    );
}

test {
    std.testing.refAllDecls(@This());
}
