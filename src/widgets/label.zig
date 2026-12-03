//! Label: static text in the theme's size and colour. It shows a string and takes no input.
//! Tier 2, written against the public API of tiers 0 and 1 (the recipe in base.zig).
//!
//! Input: none. A label has no id and senses nothing, so hit testing passes through it to
//! what is under it, Tab never stops on it, and in the comptime front end it is no `Widget`.
//!
//! State: the string, owned by the application. The runtime front end takes it as `str`; the
//! comptime front end binds a `[]const u8` field of the state struct, checked while compiling.

const std = @import("std");
const base = @import("base.zig");
const checkbox_zig = @import("checkbox.zig");
const types = @import("../core/types.zig");
const spec_zig = @import("../comptime/spec.zig");
const Frame = @import("../runtime/frame.zig").Frame;
const Spec = spec_zig.Spec;
const Theme = base.Theme;
const Node = types.Node;
const Style = types.Style;
const TextStyle = types.TextStyle;
const Input = @import("../core/input.zig").Input;

// ---- spec -----------------------------------------------------------------------------------

/// The type a comptime label's bound field must have.
pub const Bind = []const u8;

/// Why `State`'s field `name` cannot be shown by a label, or null when it can. `ComptimeUi`
/// turns a non-null result into a compile error.
pub fn bindError(comptime State: type, comptime name: []const u8) ?[]const u8 {
    return base.fieldError(State, "label", name, Bind);
}

// ---- look -----------------------------------------------------------------------------------

/// The text: the theme's size and colour.
pub fn labelText(th: *const Theme) TextStyle {
    return .{ .px = th.text_px, .color = th.text };
}

/// The leaf around the text: sized to it (the default `fit`), no fill, static text to
/// assistive technology.
pub fn labelStyle(th: *const Theme) Style {
    _ = th;
    return .{ .role = .label };
}

// ---- runtime front end ----------------------------------------------------------------------

/// A text leaf showing `str`. The bytes are copied, so `str` may be a temporary. Its row is
/// `labelStyle(th)`, which `Frame.text` pushes from a prebuilt template: no `Style` is
/// converted per label (about twice as cheap as `textStyled` with the same style). Returns the
/// leaf's node, a row of this frame's tree only. Bytes past the frame's string capacity are
/// cut and set `Output.status.strings`; it never fails.
pub fn label(f: *Frame, th: *const Theme, str: []const u8) Node {
    return f.text(str, labelText(th));
}

// ---- comptime front end ---------------------------------------------------------------------

pub const ct = struct {
    /// A literal string or a bound string field: `ct.label(th, "Title")` or `ct.label(th, .title)`.
    pub fn label(comptime th: Theme, comptime text: anytype) Spec {
        var node = spec_zig.label(text);
        node.style = labelStyle(&th);
        return node;
    }
};

// ---- example page -------------------------------------------------------------------------

/// The label's example page: three labels in a column on a panel, in both front ends. Its
/// replay (testdata/label.replay) and golden images (tools/golden/ref/widgets/label-*.png)
/// show that input leaves it as it is.
pub const Page = struct {
    const th = Theme.default;
    const panel: Style = .{ .dir = .y, .size = .{ .fill, .fill }, .pad = @splat(12), .gap = 6, .fill = th.panel };

    pub const App = struct {
        pub fn build(_: *App, f: *Frame) void {
            _ = f.open(.from("panel"), panel);
            _ = label(f, &th, "Labels");
            _ = label(f, &th, "Layer 0");
            _ = label(f, &th, "Exposure 25%");
            f.close();
        }
    };
    pub const State = struct {
        title: []const u8 = "Labels",
        layer: []const u8 = "Layer 0",
        exposure: []const u8 = "Exposure 25%",
    };
    pub const spec = spec_zig.col(panel, .{ ct.label(th, .title), ct.label(th, .layer), ct.label(th, .exposure) });
    pub const Ui = base.ComptimeUi(State, spec, th);
    pub const Run = base.Harness(App, Ui, .{ .nodes = 16, .texts = 4, .customs = 1, .strings = 256, .depth = 8 });
    pub const replay = @embedFile("testdata/label.replay");
    /// Frames kept as golden images, by name: tools/golden/ref/widgets/label-<name>.png.
    pub const golden_frames = .{ .{ "rest", 0 }, .{ "pressed", 2 } };
};

// ---- tests ----------------------------------------------------------------------------------

const testing = std.testing;

test "bindError: a label binds a []const u8 field, by name" {
    const State = struct { title: []const u8 = "", count: u32 = 0, on: bool = false };
    try testing.expectEqual(null, comptime bindError(State, "title"));
    try testing.expectEqualStrings("label 'count' needs a []const u8 field, not u32", comptime bindError(State, "count").?);
    try testing.expectEqualStrings("label 'on' needs a []const u8 field, not bool", comptime bindError(State, "on").?);
    try testing.expectEqualStrings("label 'nope': the state has no such field", comptime bindError(State, "nope").?);
}

test "ct.label: a text node bound to its field, no id, so it is no widget" {
    const s = comptime ct.label(.default, .title);
    try testing.expectEqual(spec_zig.Kind.label, s.kind);
    try testing.expectEqual(null, s.id);
    try testing.expectEqualStrings("title", s.bind.?);
    try testing.expectEqual(types.Role.label, s.style.role);
}

/// Two labels on a column, in both front ends: the tests' page until the example page (C0510).
fn Pair(comptime th: Theme) type {
    return struct {
        const col: Style = .{ .dir = .y, .pad = @splat(8), .gap = 4 };
        pub const App = struct {
            pub fn build(_: *App, f: *Frame) void {
                _ = f.open(.from("col"), col);
                _ = label(f, &th, "Title");
                _ = label(f, &th, "Layer 0");
                f.close();
            }
        };
        pub const State = struct { title: []const u8 = "Title", layer: []const u8 = "Layer 0" };
        pub const Ui = base.ComptimeUi(State, spec_zig.col(col, .{ ct.label(th, .title), ct.label(th, .layer) }), th);
        pub const Run = base.Harness(App, Ui, .{ .nodes = 16, .texts = 4, .customs = 1, .strings = 256, .depth = 8 });
    };
}

var pair_default: Pair(.default).Run = .{};

test "label look: sized to its measured text, one run in the theme's size and colour, in both front ends" {
    const h = &pair_default;
    h.init();
    const in: Input = .{ .viewport = .{ 200, 100 } };
    const out = try h.frame(&in);
    const t = out.runtime.tree;
    const tx = out.runtime.texts;
    const th = Theme.default;
    try testing.expectEqual(@as(u32, 2), out.runtime.draw.run_len);
    // Rows: root, column, two labels.
    for ([2]u32{ 2, 3 }, [2]f32{ 5, 7 }) |row, bytes| {
        const k = t.c.text[row];
        try testing.expectEqual(th.text_px, tx.c.px[k]);
        try testing.expectEqual(th.text.bitsOf(), tx.c.color[k]);
        const r = t.rect(row);
        try testing.expectApproxEqAbs(bytes * th.text_px * 0.6, r.w(), 0.5);
        try testing.expectApproxEqAbs(th.text_px * 1.25, r.h(), 0.5);
    }
    // No fill: a label paints its text and nothing else.
    try testing.expectEqual(@as(u32, 0), t.c.look[2].fill);
}

test "label look: other theme tokens restyle both front ends alike" {
    const S = struct {
        var h: Pair(.{ .text = .rgb(10, 20, 30), .text_px = 20 }).Run = .{};
    };
    S.h.init();
    const in: Input = .{ .viewport = .{ 200, 100 } };
    const out = try S.h.frame(&in);
    try testing.expectEqual(@as(f32, 20), out.runtime.texts.c.px[0]);
    try testing.expectApproxEqAbs(@as(f32, 5 * 20 * 0.6), out.runtime.tree.rect(2).w(), 0.5);
}

/// A label between two checkboxes, in both front ends.
const Between = struct {
    const th = Theme.default;
    const row: Style = .{ .dir = .x, .gap = 8, .cross = .center };
    pub const App = struct {
        a: bool = false,
        b: bool = false,
        pub fn build(app: *App, f: *Frame) void {
            _ = f.open(.from("row"), row);
            _ = checkbox_zig.checkbox(f, &th, .from("a"), &app.a, "A");
            _ = label(f, &th, "between");
            _ = checkbox_zig.checkbox(f, &th, .from("b"), &app.b, "B");
            f.close();
        }
    };
    pub const State = struct { a: bool = false, a_text: []const u8 = "A", text: []const u8 = "between", b: bool = false, b_text: []const u8 = "B" };
    pub const Ui = base.ComptimeUi(State, spec_zig.row(row, .{ checkbox_zig.ct.checkbox(th, .a, .a, .a_text), ct.label(th, .text), checkbox_zig.ct.checkbox(th, .b, .b, .b_text) }), th);
    pub const Run = base.Harness(App, Ui, .{ .nodes = 16, .texts = 4, .customs = 1, .strings = 256, .depth = 8 });
};

var between: Between.Run = .{};

test "label input: hit testing passes through it, Tab skips it, and a click on it changes nothing" {
    const hit = @import("../interact/hit.zig");
    const focus = @import("../interact/focus.zig");
    const h = &between;
    h.init();
    var in: Input = .{ .viewport = .{ 300, 60 } };
    var out = try h.frame(&in);
    const t = out.runtime.tree;
    // Rows: root, row, checkbox a (row, box, dash, caption: 2 to 5), the label (6), checkbox b.
    const text_row: u32 = 6;
    try testing.expectEqual(@as(u32, 0), t.c.sense[text_row]);
    const r = t.rect(text_row);
    const mid = [2]f32{ (r.x0 + r.x1) * 0.5, (r.y0 + r.y1) * 0.5 };
    try testing.expectEqual(types.none, hit.at(t, mid[0], mid[1], .any));
    try testing.expectEqual(null, Between.Ui.Events.at(&h.ui.rects, mid[0], mid[1]));
    // Tab order: a then b (the comptime order needs `W.focusable`, not landed yet).
    const stop: u8 = @bitCast(types.Sense{ .focus = true });
    const a = t.find(.from("a"));
    const b = t.find(.from("b"));
    try testing.expectEqual(a, focus.seek(t, t.c.sense, stop, 0, t.len, types.none, false));
    try testing.expectEqual(b, focus.seek(t, t.c.sense, stop, 0, t.len, a, false));
    try testing.expectEqual(2, Between.Ui.Events.widget_count);
    // Press and release on the label: nothing toggles, nothing takes focus or reports a click.
    in.pointer = mid;
    _ = try h.frame(&in);
    in.buttons.left = true;
    _ = try h.frame(&in);
    in.buttons.left = false;
    out = try h.frame(&in);
    try testing.expect(!h.app.a and !h.app.b);
    try testing.expect(!h.ui.signals.state.a and !h.ui.signals.state.b);
    try testing.expectEqual(null, out.comptime_.event);
    try testing.expectEqual(@as(u32, 0), h.ctx.inter.focus);
    try testing.expectEqual(@as(u32, 0), h.ctx.inter.clicked);
}

var label_semantics: base.Semantic(16) = .{};

test "label a11y: role label, named by its own text, no value, no states, in both front ends" {
    const a11y = @import("../a11y/tree.zig");
    const h = &pair_default;
    h.init();
    const in: Input = .{ .viewport = .{ 200, 100 } };
    _ = try h.frame(&in);
    const x = &label_semantics;
    try x.run(h);
    for ([2]u32{ 2, 3 }, [2][]const u8{ "Title", "Layer 0" }) |node, want| {
        const r = x.row(node).?;
        try testing.expectEqual(@backingInt(a11y.Role.label), x.out[0].c.role[r]);
        try testing.expectEqualStrings(want, x.name(0, r));
        try testing.expectEqualStrings(want, x.name(1, r));
        try testing.expectEqual(@as(f32, 0), x.out[0].c.value[r]);
        try testing.expectEqual(@as(u8, 0), x.out[0].c.state[r]);
    }
    // The column is presentational: the labels hang off the root.
    try testing.expectEqual(null, x.row(1));
    try testing.expectEqual(@as(u32, 3), x.out[0].len);
}

var page: Page.Run = .{};

test "Page: the label replay draws frame 0 in every frame, in both front ends" {
    const Replay = @import("../core/input.zig").Replay;
    const DrawList = @import("../draw/draw_list.zig").DrawList;
    const h = &page;
    h.init();
    var text: [16]u8 = undefined;
    var evs: [8]Input.Event = undefined;
    var contacts: [1]Input.Contact = undefined;
    const buf: Replay.Buffers = .{ .text = &text, .events = &evs, .contacts = &contacts };
    var replay: Replay = .{ .src = Page.replay };
    // Frame 0's draw list, copied: quads and runs as bytes.
    var quads: [256]u8 = undefined;
    var quad_len: usize = 0;
    var first: ?DrawList = null;
    while (try replay.next(buf)) |in| {
        const out = try h.frame(in);
        const d = out.runtime.draw;
        if (first) |f0| {
            try testing.expectEqual(f0.quad_len, d.quad_len);
            try testing.expectEqual(f0.run_len, d.run_len);
            try testing.expectEqualSlices(u8, quads[0..quad_len], d.quadBytes());
        } else {
            first = d.*;
            quad_len = d.quadBytes().len;
            @memcpy(quads[0..quad_len], d.quadBytes());
        }
        try testing.expectEqual(null, out.comptime_.event);
        try testing.expectEqual(@as(u32, 0), h.ctx.inter.focus);
    }
    try testing.expectEqual(@as(u32, 5), h.frames);
    // The first label sits where the replay's comment says.
    const r = page.ctx.trees[page.ctx.cur].rect(2);
    try testing.expectEqual(types.Rect{ .x0 = 12, .y0 = 12, .x1 = 62, .y1 = 30 }, r);
    inline for (Page.golden_frames) |g| try testing.expect(g[1] < 5);
}

test {
    testing.refAllDecls(@This());
    testing.refAllDecls(ct);
}

test "literal and bound captions share rendering and only the bound label needs a signal" {
    const th: Theme = .default;
    const button = @import("button.zig");
    const spec = comptime spec_zig.col(.{}, .{ ct.label(th, "Title"), ct.label(th, .message), button.ct.button(th, .save, "Save") });
    const State = struct { message: []const u8 = "Message" };
    const Ui = base.ComptimeUi(State, spec, th);
    const App = struct {
        pub fn build(_: *@This(), f: *Frame) void {
            _ = f.open(.none, spec.style);
            _ = label(f, &th, "Title");
            _ = label(f, &th, "Message");
            _ = button.button(f, &th, .from("save"), "Save");
            f.close();
        }
    };
    var h: base.Harness(App, Ui, .{ .nodes = 16, .texts = 4, .strings = 256, .depth = 8 }) = undefined;
    h.init();
    _ = try h.frame(&.{ .viewport = .{ 200, 100 } });
    try testing.expectEqualStrings("TitleMessageSave", h.ui.tables.d.strings);
    try testing.expectEqual(@as(Ui.Signals.Mask, 0b00101), Ui.Signals.dirty_masks[0]);
    comptime @import("../comptime/validate.zig").check(State, spec, .{});
}

test "a literal label draws its resolved text style with empty state" {
    const th: Theme = .default;
    const spec = comptime blk: {
        var n = ct.label(th, "Heading");
        n.text_style = .{ .px = 21, .color = .rgb(10, 30, 90) };
        break :blk n;
    };
    const App = struct {
        pub fn build(_: *@This(), f: *Frame) void {
            _ = f.textStyled("Heading", spec.text_style.?, spec.style);
        }
    };
    var h: base.Harness(App, base.ComptimeUi(struct {}, spec, th), .{ .nodes = 8, .texts = 2 }) = undefined;
    h.init();
    _ = try h.frame(&.{ .viewport = .{ 200, 100 } });
}

test "long UTF-8 literal button text retains its style and leaves space for bindings" {
    const th: Theme = .default;
    const body = comptime blk: {
        const units: [800][2]u8 = @splat("Ω".*);
        break :blk @as([1600]u8, @bitCast(units));
    };
    const spec = comptime blk: {
        var button = @import("button.zig").ct.button(th, .save, &body);
        var caption = button.children[0];
        caption.text_style = .{ .px = 18, .color = .rgb(20, 40, 60) };
        const children = [1]spec_zig.Spec{caption};
        button.children = &children;
        break :blk spec_zig.col(.{}, .{ button, ct.label(th, .detail) });
    };
    const State = struct { detail: []const u8 = "extra" };
    var ui: base.ComptimeUi(State, spec, th) = .{};
    const out = ui.frame(&.{ .viewport = .{ 300, 150 } }, .{});
    try testing.expectEqualStrings(body ++ "extra", out.draw.strings);
    try testing.expectEqual(@as(f32, 18), out.draw.runs[0].px);
    try testing.expect(!ui.tables.strings.overflow);
}

test "label: Frame.text draws and lays out as textStyled with labelStyle" {
    const context = @import("../runtime/context.zig");
    const mem = @import("../core/mem.zig");
    const limits: context.Limits = .{ .nodes = 8, .texts = 4, .customs = 1, .strings = 64 };
    const S = struct {
        var a: [context.Context.requiredBytes(limits)]u8 align(mem.column_align) = undefined;
        var b: [context.Context.requiredBytes(limits)]u8 align(mem.column_align) = undefined;
    };
    var ca = try context.Context.init(&S.a, limits);
    var cb = try context.Context.init(&S.b, limits);
    const th: Theme = .{};
    const in: Input = .{ .viewport = .{ 200, 100 } };
    var fa = ca.begin(&in);
    const na = label(&fa, &th, "Fruit").ix();
    const oa = fa.end(.{});
    var fb = cb.begin(&in);
    const nb = fb.textStyled("Fruit", labelText(&th), labelStyle(&th)).ix();
    const ob = fb.end(.{});
    try std.testing.expect(base.sameDraw(oa.draw, ob.draw));
    try std.testing.expectEqual(oa.tree.rect(na), ob.tree.rect(nb));
    try std.testing.expectEqual(oa.tree.c.role[na], ob.tree.c.role[nb]);
}
