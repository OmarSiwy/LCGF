//! Consumer regressions: both front ends use the same recipes while actual input changes
//! state. These compare existing production DrawLists and semantic role/value columns.

const std = @import("std");
const types = @import("../core/types.zig");
const Input = @import("../core/input.zig").Input;
const Frame = @import("../runtime/frame.zig").Frame;
const style = @import("../style/style.zig");
const model = @import("recipe.zig");
const controls = @import("recipe_controls.zig");
const ct = @import("recipe_comptime.zig");
const base = @import("../widgets/base.zig");
const spec = @import("../comptime/spec.zig");
const textfield_zig = @import("../widgets/textfield.zig");
const checkbox_zig = @import("../widgets/checkbox.zig");
const keys = @import("../widgets/keys.zig");

const panel: types.Style = .{ .dir = .y, .gap = 8, .size = .{ .fill, .fit }, .pad = @splat(12) };
const button_rules = model.button_rules ++ [_]style.Rule{
    .{ .part = style.Parts.root, .require = .{ .busy = true }, .declarations = &.{style.set(.participation, .hidden)} },
    .{ .part = style.Parts.root, .require = .{ .selected = true }, .declarations = &.{style.set(.cursor, .crosshair)} },
};
const button_recipe: model.Recipe = .{ .parts = model.button.parts, .rules = &button_rules };
const State = struct {
    save: []const u8 = "Save",
    check_text: []const u8 = "Enabled",
    switch_text: []const u8 = "Preview",
    hint: []const u8 = "Name",
    checked: checkbox_zig.Check = .mixed,
    switched: bool = false,
    volume: f32 = 0.25,
    field: textfield_zig.Text(64) = .{},
    button_state: style.States = .{},
    control_state: style.States = .{},
    environment: model.Environment = .{},
    activated: bool = false,

    pub fn build(app: *@This(), f: *Frame) void {
        _ = f.open(.none, panel);
        app.activated = (controls.button(f, .from("save"), app.save, .{ .recipe = button_recipe, .states = app.button_state, .environment = app.environment }) catch unreachable).clicked;
        const options: controls.Options = .{ .states = app.control_state, .environment = app.environment };
        _ = controls.checkbox(f, .from("check"), &app.checked, app.check_text, options) catch unreachable;
        _ = controls.switchControl(f, .from("switch"), &app.switched, app.switch_text, options) catch unreachable;
        _ = controls.slider(f, .from("slider"), &app.volume, 0, 1, options) catch unreachable;
        _ = controls.textfield(f, .from("field"), &app.field, app.hint, options) catch unreachable;
        f.close();
    }
};

const button_config: ct.Config = .{ .recipe = button_recipe, .states_field = "button_state", .environment_field = "environment" };
const control_config: ct.Config = .{ .states_field = "control_state", .environment_field = "environment" };
const page = spec.col(panel, .{
    ct.button(.save, .save, button_config),
    ct.checkbox(.check, .checked, .check_text, control_config),
    ct.switchControl(.@"switch", .switched, .switch_text, control_config),
    ct.slider(.slider, .volume, .{}, control_config),
    ct.textfield(.field, .field, .hint, control_config),
});
const Ui = base.ComptimeUi(State, page, .default);
const Run = base.Harness(State, Ui, .{ .nodes = 64, .texts = 16, .customs = 1, .strings = 2048, .depth = 12, .anims = 1, .tweens = 1, .flips = 1, .signals = 1, .timers = 1 });

fn aim(output: Run.Pair, id: types.Id) [2]f32 {
    const rect = output.runtime.tree.rect(output.runtime.tree.find(id));
    return .{ (rect.x0 + rect.x1) / 2, (rect.y0 + rect.y1) / 2 };
}

test "recipe controls: runtime/comptime draw and behavior parity through click, drag, text and theme changes" {
    @setEvalBranchQuota(200_000);
    const Saved = struct {
        var run: Run = .{};
    };
    const run = &Saved.run;
    run.init();
    var input: Input = .{ .viewport = .{ 320, 400 } };
    var output = try run.frame(&input);
    inline for (.{ "save", "check", "switch", "slider", "field" }) |name| {
        input.pointer = aim(output, .from(name));
        input.buttons.left = true;
        output = try run.frame(&input);
        input.buttons.left = false;
        output = try run.frame(&input);
        try std.testing.expectEqual(run.app.checked, run.ui.signals.state.checked);
        try std.testing.expectEqual(run.app.switched, run.ui.signals.state.switched);
        try std.testing.expectEqual(run.app.volume, run.ui.signals.state.volume);
        try std.testing.expectEqual(@as(?anyerror, null), output.comptime_.failure);
    }
    try std.testing.expectEqual(Ui.Events.Widget.field, run.ui.focus.?);
    try std.testing.expectEqual(@backingInt(types.Id.from("field")), run.ctx.inter.focus);
    input.text = "Hello";
    input.events = &.{.{ .kind = .text, .at = 0, .len = 5 }};
    output = try run.frame(&input);
    try std.testing.expectEqualStrings(run.app.field.text(), run.ui.signals.state.field.text());
    try std.testing.expectEqualStrings("Hello", run.app.field.text());
    input.text = "";
    input.events = &.{};
    run.app.environment = .{ .text_scale = 2, .high_contrast = true, .reduced_transparency = true };
    run.ui.signals.set(.environment, run.app.environment);
    output = try run.frame(&input);
    try std.testing.expectEqual(@as(f32, 28), output.runtime.texts.c.px[0]);
    try std.testing.expectEqual(@as(?anyerror, null), output.comptime_.failure);
}

test "forced color selection uses HighlightText in both front ends without duplicate semantics" {
    @setEvalBranchQuota(200_000);
    const Saved = struct {
        var run: Run = .{};
    };
    const run = &Saved.run;
    run.init();
    run.app.field = textfield_zig.Text(64).init("office");
    run.app.field.editor().anchor = 1;
    run.app.field.editor().caret = 4;
    run.app.environment = .{ .dark = false, .forced_colors = true };
    run.ui.signals.set(.field, run.app.field);
    run.ui.signals.set(.environment, run.app.environment);
    const input: Input = .{ .viewport = .{ 320, 400 } };
    const output = try run.frame(&input);
    const colors = style.system_colors.highContrast(false);
    var found = false;
    for (output.runtime.draw.runs[0..output.runtime.draw.run_len]) |text_run| {
        if (text_run.color == colors.get(.highlight_text).bitsOf()) found = true;
    }
    try std.testing.expect(found);
    const field_row = output.runtime.tree.find(.from("field"));
    var text_nodes: usize = 0;
    var semantic_nodes: usize = 0;
    for (field_row + 1..output.runtime.tree.c.end[field_row]) |row| {
        if (output.runtime.tree.c.text[row] != types.none) {
            text_nodes += 1;
            semantic_nodes += @intFromBool(output.runtime.tree.participation(@intCast(row)).semantics);
        }
    }
    try std.testing.expect(text_nodes >= 3);
    try std.testing.expectEqual(@as(usize, 1), semantic_nodes);
    try std.testing.expect(output.runtime.status.ok());
}

test "recipe disabled state cancels capture, skips Tab and cannot be defeated by a visual override" {
    @setEvalBranchQuota(200_000);
    const Saved = struct {
        var run: Run = .{};
    };
    const run = &Saved.run;
    run.init();
    var input: Input = .{ .viewport = .{ 320, 400 } };
    var output = try run.frame(&input);
    input.pointer = aim(output, .from("save"));
    input.buttons.left = true;
    output = try run.frame(&input);
    run.app.button_state.disabled = true;
    run.ui.signals.set(.button_state, run.app.button_state);
    output = try run.frame(&input);
    try std.testing.expectEqual(@as(?Ui.Events.Event, null), output.comptime_.event);
    run.app.button_state.disabled = false;
    run.ui.signals.set(.button_state, run.app.button_state);
    _ = try run.frame(&input);
    input.buttons.left = false;
    output = try run.frame(&input);
    try std.testing.expect(!run.app.activated);
    try std.testing.expectEqual(@as(?Ui.Events.Event, null), output.comptime_.event);
    run.app.button_state.disabled = true;
    run.ui.signals.set(.button_state, run.app.button_state);
    _ = try run.frame(&input);
    input.events = &.{.{ .kind = .press, .code = (@import("../interact/focus.zig").Keymap{}).tab }};
    output = try run.frame(&input);
    try std.testing.expectEqual(Ui.Events.Widget.check, run.ui.focus.?);
    try std.testing.expectEqual(@backingInt(types.Id.from("check")), run.ctx.inter.focus);
}

test "recipe read-only checkbox remains focusable and its pointer event is explicitly suppressed" {
    @setEvalBranchQuota(200_000);
    const Saved = struct {
        var run: Run = .{};
    };
    const run = &Saved.run;
    run.init();
    run.app.control_state.read_only = true;
    run.ui.signals.set(.control_state, run.app.control_state);
    var input: Input = .{ .viewport = .{ 320, 400 } };
    var output = try run.frame(&input);
    input.pointer = aim(output, .from("check"));
    input.buttons.left = true;
    output = try run.frame(&input);
    input.buttons.left = false;
    output = try run.frame(&input);
    try std.testing.expectEqual(checkbox_zig.Check.mixed, run.app.checked);
    try std.testing.expectEqual(run.app.checked, run.ui.signals.state.checked);
    try std.testing.expectEqual(Ui.Events.Widget.check, run.ui.focus.?);
    try std.testing.expectEqual(@as(?Ui.Events.Event, null), output.comptime_.event);
    input.events = &.{.{ .kind = .release, .code = keys.space }};
    output = try run.frame(&input);
    try std.testing.expectEqual(@as(?Ui.Events.Event, null), output.comptime_.event);
    try std.testing.expectEqual(checkbox_zig.Check.mixed, run.app.checked);
}

test "recipe participation cancels release actions and explicit cursor wins in both front ends" {
    @setEvalBranchQuota(200_000);
    const Saved = struct {
        var run: Run = .{};
    };
    const run = &Saved.run;
    run.init();
    run.app.button_state.selected = true;
    run.ui.signals.set(.button_state, run.app.button_state);
    var input: Input = .{ .viewport = .{ 320, 400 } };
    var output = try run.frame(&input);
    input.pointer = aim(output, .from("save"));
    output = try run.frame(&input);
    try std.testing.expectEqual(types.Cursor.crosshair, output.runtime.platform.cursor);
    try std.testing.expectEqual(types.Cursor.crosshair, output.comptime_.cursor);
    input.buttons.left = true;
    _ = try run.frame(&input);
    run.app.button_state.busy = true;
    run.ui.signals.set(.button_state, run.app.button_state);
    input.buttons.left = false;
    output = try run.frame(&input);
    try std.testing.expect(!run.app.activated);
    try std.testing.expectEqual(@as(?Ui.Events.Event, null), output.comptime_.event);
    try std.testing.expectEqual(types.Cursor.arrow, output.comptime_.cursor);
}

test "a runtime token error in a comptime recipe is returned as frame data" {
    const ErrorCase = struct {
        const declarations = [_]style.Declaration{style.token(.fill, .from("not-defined"))};
        const rules = [_]style.Rule{.{ .declarations = &declarations }};
        const State_ = struct {
            text: []const u8 = "Try",
            recipe: model.Recipe = .{ .parts = model.button.parts, .rules = &rules },
        };
    };
    const ErrorUi = base.ComptimeUi(ErrorCase.State_, ct.button(.try_it, .text, .{ .recipe_field = "recipe" }), .default);
    var ui: ErrorUi = .{};
    const output = ui.frame(&.{ .viewport = .{ 320, 100 } }, .{});
    try std.testing.expectEqual(@as(?anyerror, error.MissingToken), output.failure);
    ui.signals.set(.recipe, model.button);
    try std.testing.expectEqual(@as(?anyerror, null), ui.frame(&.{}, .{}).failure);
}

test "a literal caption or placeholder draws as a bound one, and a hover rule changes the face in both front ends" {
    @setEvalBranchQuota(200_000);
    const Literal = struct {
        const hot: types.Color = .rgb(200, 10, 10);
        const rules = model.button_rules ++ [_]style.Rule{.{ .part = style.Parts.root, .require = .{ .hovered = true }, .declarations = &.{style.set(.fill, hot)} }};
        const recipe: model.Recipe = .{ .parts = model.button.parts, .rules = &rules };
        const App = struct {
            pub fn build(_: *@This(), f: *Frame) void {
                _ = f.open(.none, panel);
                _ = controls.button(f, .from("go"), "Go", .{ .recipe = recipe }) catch unreachable;
                _ = controls.checkbox(f, .from("on"), &on, "On", .{}) catch unreachable;
                _ = controls.textfield(f, .from("name"), &name, "Hint", .{}) catch unreachable;
                f.close();
            }
            var on = false;
            var name: textfield_zig.Text(16) = .{};
        };
        const State_ = struct { on: bool = false, name: textfield_zig.Text(16) = .{} };
        const LUi = base.ComptimeUi(State_, spec.col(panel, .{ ct.button(.go, "Go", .{ .recipe = recipe }), ct.checkbox(.on, .on, "On", .{}), ct.textfield(.name, .name, "Hint", .{}) }), .default);
        const LRun = base.Harness(App, LUi, .{ .nodes = 64, .texts = 16, .customs = 2, .strings = 256, .depth = 8 });
        var run: LRun = .{};
    };
    const hot = Literal.hot;
    const run = &Literal.run;
    run.init();
    var input: Input = .{ .viewport = .{ 320, 200 } };
    var output = try run.frame(&input);
    const go = output.runtime.tree.find(.from("go"));
    try std.testing.expect(output.runtime.tree.c.look[go].fill != hot.bitsOf());
    const r = output.runtime.tree.rect(go);
    input.pointer = .{ (r.x0 + r.x1) / 2, (r.y0 + r.y1) / 2 };
    output = try run.frame(&input);
    try std.testing.expectEqual(hot.bitsOf(), output.runtime.tree.c.look[go].fill);
}

test "a recipe box follows hover and the viewport in both front ends, its children inside" {
    @setEvalBranchQuota(200_000);
    const Boxes = struct {
        const hot: types.Color = .rgb(200, 10, 10);
        const narrow: types.Color = .rgb(10, 200, 10);
        const card_rules = [_]style.Rule{.{ .part = style.Parts.root, .require = .{ .hovered = true }, .declarations = &.{style.set(.fill, hot)} }};
        const card: model.Recipe = .{ .parts = &.{.{ .id = style.Parts.root, .base = .{ .box = .{ .pad = @splat(10), .fill = .rgb(1, 2, 3) } } }}, .rules = &card_rules };
        const bar_rules = [_]style.Rule{.{ .part = style.Parts.root, .when = .{ .width = .{ .max = 300 } }, .declarations = &.{ style.set(.fill, narrow), style.set(.padding_left, 30) } }};
        const bar: model.Recipe = .{ .parts = &.{.{ .id = style.Parts.root, .base = .{ .box = .{ .dir = .x, .gap = 4 } } }}, .rules = &bar_rules };
        const App = struct {
            pub fn build(_: *@This(), f: *Frame) void {
                _ = f.open(.none, panel);
                const c = controls.beginBox(f, .from("card"), true, .{ .recipe = card }) catch unreachable;
                _ = f.textStyled("Card", .{ .px = 14, .color = .white }, .{});
                controls.endBox(f, c);
                const b = controls.beginBox(f, .none, false, .{ .recipe = bar }) catch unreachable;
                _ = f.textStyled("Bar", .{ .px = 14, .color = .white }, .{});
                controls.endBox(f, b);
                f.close();
            }
        };
        const label: spec.Spec = spec.textStyled(spec.label("Card"), .{ .px = 14, .color = .white });
        const bar_label: spec.Spec = spec.textStyled(spec.label("Bar"), .{ .px = 14, .color = .white });
        const BUi = base.ComptimeUi(struct {}, spec.col(panel, .{ ct.box(.card, .{ .recipe = card }, .{label}), ct.box(null, .{ .recipe = bar }, .{bar_label}) }), .default);
        const BRun = base.Harness(App, BUi, .{ .nodes = 16, .texts = 4, .customs = 1, .strings = 64, .depth = 8 });
        var run: BRun = .{};
    };
    const run = &Boxes.run;
    run.init();
    var input: Input = .{ .viewport = .{ 320, 200 } };
    var output = try run.frame(&input);
    const t = output.runtime.tree;
    const card = t.find(.from("card"));
    try std.testing.expect(t.c.look[card].fill != Boxes.hot.bitsOf());
    const r = t.rect(card);
    input.pointer = .{ (r.x0 + r.x1) / 2, (r.y0 + r.y1) / 2 };
    output = try run.frame(&input);
    try std.testing.expectEqual(Boxes.hot.bitsOf(), output.runtime.tree.c.look[card].fill);
    try std.testing.expectEqual(Boxes.hot.bitsOf(), output.comptime_.tree.c.look[card].fill);
    // The bar is the card's next sibling: its subtree ends where the bar starts.
    const bar = output.runtime.tree.c.end[card];
    try std.testing.expect(output.runtime.tree.c.look[bar].fill != Boxes.narrow.bitsOf());
    input.viewport = .{ 280, 200 };
    output = try run.frame(&input);
    try std.testing.expectEqual(Boxes.narrow.bitsOf(), output.runtime.tree.c.look[bar].fill);
}

test "a recipe box is focus-within while a widget inside it has focus, in both front ends" {
    @setEvalBranchQuota(200_000);
    const Within = struct {
        const lit: types.Color = .rgb(9, 99, 9);
        const rules = [_]style.Rule{.{ .part = style.Parts.root, .require = .{ .focus_within = true }, .declarations = &.{style.set(.fill, lit)} }};
        const group: model.Recipe = .{ .parts = &.{.{ .id = style.Parts.root, .base = .{ .box = .{ .pad = @splat(4) } } }}, .rules = &rules };
        const App = struct {
            pub fn build(_: *@This(), f: *Frame) void {
                _ = f.open(.none, panel);
                const g = controls.beginBox(f, .from("group"), false, .{ .recipe = group }) catch unreachable;
                _ = controls.button(f, .from("inner"), "In", .{}) catch unreachable;
                controls.endBox(f, g);
                _ = controls.button(f, .from("outer"), "Out", .{}) catch unreachable;
                f.close();
            }
        };
        const WUi = base.ComptimeUi(struct {}, spec.col(panel, .{ ct.box(.group, .{ .recipe = group }, .{ct.button(.inner, "In", .{})}), ct.button(.outer, "Out", .{}) }), .default);
        const WRun = base.Harness(App, WUi, .{ .nodes = 32, .texts = 8, .customs = 4, .strings = 64, .depth = 8 });
        var run: WRun = .{};
    };
    const run = &Within.run;
    run.init();
    var input: Input = .{ .viewport = .{ 320, 200 } };
    var output = try run.frame(&input);
    const group = output.runtime.tree.find(.from("group"));
    try std.testing.expect(output.runtime.tree.c.look[group].fill != Within.lit.bitsOf());
    const tab = (@import("../interact/focus.zig").Keymap{}).tab;
    input.events = &.{.{ .kind = .press, .code = tab }};
    output = try run.frame(&input);
    input.events = &.{};
    output = try run.frame(&input);
    try std.testing.expectEqual(Within.lit.bitsOf(), output.runtime.tree.c.look[group].fill);
    input.events = &.{.{ .kind = .press, .code = tab }};
    output = try run.frame(&input);
    input.events = &.{};
    output = try run.frame(&input);
    try std.testing.expect(output.runtime.tree.c.look[group].fill != Within.lit.bitsOf());
}

test "a required text field is invalid while empty, in both front ends as it is typed into" {
    @setEvalBranchQuota(200_000);
    const Valid = struct {
        const bad: types.Color = .rgb(220, 20, 20);
        const rules = model.input_rules ++ [_]style.Rule{.{ .part = style.Parts.root, .require = .{ .invalid = true }, .declarations = &.{style.set(.border_color, bad)} }};
        const recipe: model.Recipe = .{ .parts = model.input.parts, .rules = &rules };
        const validation: controls.Validation = .{ .required = true, .max_length = 3 };
        const App = struct {
            pub fn build(_: *@This(), f: *Frame) void {
                _ = f.open(.none, panel);
                _ = controls.textfield(f, .from("name"), &name, "Name", .{ .recipe = recipe, .validation = validation }) catch unreachable;
                f.close();
            }
            var name: textfield_zig.Text(16) = .{};
        };
        const State_ = struct { name: textfield_zig.Text(16) = .{} };
        const VUi = base.ComptimeUi(State_, spec.col(panel, .{ct.textfield(.name, .name, "Name", .{ .recipe = recipe, .validation = validation })}), .default);
        const VRun = base.Harness(App, VUi, .{ .nodes = 64, .texts = 16, .customs = 2, .strings = 256, .depth = 8 });
        var run: VRun = .{};
    };
    const run = &Valid.run;
    Valid.App.name = .{};
    run.init();
    var input: Input = .{ .viewport = .{ 320, 200 } };
    var output = try run.frame(&input);
    const field = output.runtime.tree.find(.from("name"));
    try std.testing.expectEqual(Valid.bad.bitsOf(), output.runtime.tree.c.look[field].border_color);
    const r = output.runtime.tree.rect(field);
    input.pointer = .{ (r.x0 + r.x1) / 2, (r.y0 + r.y1) / 2 };
    input.buttons.left = true;
    output = try run.frame(&input);
    input.buttons.left = false;
    output = try run.frame(&input);
    input.text = "ab";
    input.events = &.{.{ .kind = .text, .at = 0, .len = 2 }};
    output = try run.frame(&input);
    try std.testing.expect(output.runtime.tree.c.look[field].border_color != Valid.bad.bitsOf());
    input.text = "cd";
    output = try run.frame(&input);
    try std.testing.expectEqual(Valid.bad.bitsOf(), output.runtime.tree.c.look[field].border_color);
}

test "a transition eases the face to its hover fill over its seconds, the same in both front ends" {
    @setEvalBranchQuota(200_000);
    const Eased = struct {
        const hot: types.Color = .rgb(200, 100, 0);
        const rest: types.Color = .rgb(0, 0, 0);
        const rules = model.button_rules ++ [_]style.Rule{
            .{ .part = style.Parts.root, .declarations = &.{style.set(.fill, rest)} },
            .{ .part = style.Parts.root, .require = .{ .hovered = true }, .declarations = &.{style.set(.fill, hot)} },
        };
        const recipe: model.Recipe = .{ .parts = model.button.parts, .rules = &rules };
        const transition: controls.Transition = .{ .seconds = 0.1, .ease = .linear, .fill = true };
        const App = struct {
            fade: controls.Fade = .{},
            pub fn build(app: *@This(), f: *Frame) void {
                _ = f.open(.none, panel);
                _ = controls.button(f, .from("go"), "Go", .{ .recipe = recipe, .transition = transition, .fade = &app.fade }) catch unreachable;
                f.close();
            }
        };
        const State_ = struct { fade: controls.Fade = .{} };
        const EUi = base.ComptimeUi(State_, spec.col(panel, .{ct.button(.go, "Go", .{ .recipe = recipe, .transition = transition, .fade_field = "fade" })}), .default);
        const ERun = base.Harness(App, EUi, .{ .nodes = 16, .texts = 4, .customs = 2, .strings = 64, .depth = 8 });
        var run: ERun = .{};
    };
    const run = &Eased.run;
    run.init();
    var input: Input = .{ .viewport = .{ 320, 200 }, .dt = 0.025 };
    var output = try run.frame(&input);
    const go = output.runtime.tree.find(.from("go"));
    try std.testing.expectEqual(Eased.rest.bitsOf(), output.runtime.tree.c.look[go].fill);
    const r = output.runtime.tree.rect(go);
    input.pointer = .{ (r.x0 + r.x1) / 2, (r.y0 + r.y1) / 2 };
    output = try run.frame(&input);
    // A quarter of the way after one 25 ms frame of a 100 ms linear leg.
    try std.testing.expectEqual(types.Color.rgb(50, 25, 0).bitsOf(), output.runtime.tree.c.look[go].fill);
    try std.testing.expect(output.comptime_.wake == 0);
    for (0..3) |_| output = try run.frame(&input);
    try std.testing.expectEqual(Eased.hot.bitsOf(), output.runtime.tree.c.look[go].fill);
    output = try run.frame(&input);
    try std.testing.expect(output.comptime_.wake > 0);
}

test "an animation plays its keyframes over the root, alternating, the same in both front ends" {
    @setEvalBranchQuota(200_000);
    const Played = struct {
        const fade_keys = [_]@import("../anim/keyframes.zig").Key{ .{ .at = 0, .value = 1 }, .{ .at = 0.1, .value = 0.2 } };
        const animation: controls.Animation = .{ .tracks = &.{.{ .channel = 12, .keys = &fade_keys }}, .seconds = 0.1, .iterations = std.math.inf(f32), .alternate = true };
        const App = struct {
            clock: controls.Clock = .{},
            pub fn build(app: *@This(), f: *Frame) void {
                _ = f.open(.none, panel);
                _ = controls.button(f, .from("go"), "Go", .{ .animation = animation, .clock = &app.clock }) catch unreachable;
                f.close();
            }
        };
        const State_ = struct { clock: controls.Clock = .{} };
        const PUi = base.ComptimeUi(State_, spec.col(panel, .{ct.button(.go, "Go", .{ .animation = animation, .clock_field = "clock" })}), .default);
        const PRun = base.Harness(App, PUi, .{ .nodes = 16, .texts = 4, .customs = 2, .strings = 64, .depth = 8 });
        var run: PRun = .{};
    };
    try std.testing.expectEqual(@as(f32, 0.05), Played.animation.local(0.05));
    try std.testing.expectApproxEqAbs(@as(f32, 0.05), Played.animation.local(0.15), 1e-6);
    const run = &Played.run;
    run.init();
    const input: Input = .{ .viewport = .{ 320, 200 }, .dt = 0.025 };
    var output = try run.frame(&input);
    for (0..9) |_| output = try run.frame(&input);
    try std.testing.expect(output.comptime_.wake == 0);
}

test "a recipe box stays hovered and active while the pointer is over and holds a widget inside it" {
    @setEvalBranchQuota(200_000);
    const Nest = struct {
        const hot: types.Color = .rgb(10, 20, 200);
        const held: types.Color = .rgb(200, 20, 10);
        const rules = [_]style.Rule{
            .{ .part = style.Parts.root, .require = .{ .hovered = true }, .declarations = &.{style.set(.fill, hot)} },
            .{ .part = style.Parts.root, .require = .{ .held = true }, .declarations = &.{style.set(.fill, held)} },
        };
        const card: model.Recipe = .{ .parts = &.{.{ .id = style.Parts.root, .base = .{ .box = .{ .pad = @splat(20) } } }}, .rules = &rules };
        const App = struct {
            pub fn build(_: *@This(), f: *Frame) void {
                _ = f.open(.none, panel);
                const c = controls.beginBox(f, .from("card"), true, .{ .recipe = card }) catch unreachable;
                _ = controls.button(f, .from("inner"), "In", .{}) catch unreachable;
                controls.endBox(f, c);
                f.close();
            }
        };
        const NUi = base.ComptimeUi(struct {}, spec.col(panel, .{ct.box(.card, .{ .recipe = card }, .{ct.button(.inner, "In", .{})})}), .default);
        const NRun = base.Harness(App, NUi, .{ .nodes = 32, .texts = 8, .customs = 4, .strings = 64, .depth = 8 });
        var run: NRun = .{};
    };
    const run = &Nest.run;
    run.init();
    var input: Input = .{ .viewport = .{ 320, 200 } };
    var output = try run.frame(&input);
    const card = output.runtime.tree.find(.from("card"));
    const r = output.runtime.tree.rect(output.runtime.tree.find(.from("inner")));
    input.pointer = .{ (r.x0 + r.x1) / 2, (r.y0 + r.y1) / 2 };
    output = try run.frame(&input);
    try std.testing.expectEqual(Nest.hot.bitsOf(), output.runtime.tree.c.look[card].fill);
    input.buttons.left = true;
    output = try run.frame(&input);
    output = try run.frame(&input);
    try std.testing.expectEqual(Nest.held.bitsOf(), output.runtime.tree.c.look[card].fill);
    input.buttons.left = false;
    input.pointer = .{ 319, 199 };
    output = try run.frame(&input);
    output = try run.frame(&input);
    try std.testing.expect(output.runtime.tree.c.look[card].fill != Nest.hot.bitsOf());
}

test "a recipe link and toggle button hover, press and flip the same in both front ends" {
    @setEvalBranchQuota(200_000);
    const Pair = struct {
        const hot: types.Color = .rgb(200, 10, 10);
        const rules = model.link_rules ++ [_]style.Rule{.{ .part = style.Parts.root, .require = .{ .hovered = true }, .declarations = &.{style.set(.fill, hot)} }};
        const recipe: model.Recipe = .{ .parts = model.link.parts, .rules = &rules };
        const App = struct {
            on: bool = false,
            pub fn build(app: *@This(), f: *Frame) void {
                _ = f.open(.none, panel);
                _ = controls.link(f, .from("docs"), "Docs", .{ .recipe = recipe }) catch unreachable;
                _ = controls.toggle(f, .from("bold"), &app.on, "B", .{}) catch unreachable;
                f.close();
            }
        };
        const State_ = struct { on: bool = false };
        const PUi = base.ComptimeUi(State_, spec.col(panel, .{ ct.link(.docs, "Docs", .{ .recipe = recipe }), ct.toggle(.bold, .on, "B", .{}) }), .default);
        const PRun = base.Harness(App, PUi, .{ .nodes = 32, .texts = 8, .customs = 2, .strings = 64, .depth = 8 });
        var run: PRun = .{};
    };
    const run = &Pair.run;
    run.init();
    var input: Input = .{ .viewport = .{ 320, 200 } };
    var output = try run.frame(&input);
    const t = output.runtime.tree;
    const docs = t.find(.from("docs"));
    const bold = t.find(.from("bold"));
    try std.testing.expectEqual(@backingInt(types.Role.link), t.c.role[docs]);
    try std.testing.expectEqual(@import("../widgets/toggle.zig").role, t.c.role[bold]);
    const released = t.c.look[bold].fill;
    input.pointer = aimRect(t.rect(docs));
    output = try run.frame(&input);
    try std.testing.expectEqual(Pair.hot.bitsOf(), output.runtime.tree.c.look[docs].fill);
    input.pointer = aimRect(output.runtime.tree.rect(bold));
    input.buttons.left = true;
    _ = try run.frame(&input);
    input.buttons.left = false;
    output = try run.frame(&input);
    try std.testing.expect(run.app.on and run.ui.signals.state.on);
    input.pointer = .{ 319, 199 };
    output = try run.frame(&input);
    try std.testing.expectEqual(@as(f32, 1), output.runtime.tree.c.value[bold]);
    try std.testing.expect(released != output.runtime.tree.c.look[bold].fill);
}

fn aimRect(r: types.Rect) [2]f32 {
    return .{ (r.x0 + r.x1) / 2, (r.y0 + r.y1) / 2 };
}

test "color on a recipe box restyles the text inside that inherits it, in both front ends" {
    @setEvalBranchQuota(200_000);
    const Ink = struct {
        const base_ink: types.Color = .rgb(200, 200, 200);
        const hot_ink: types.Color = .rgb(255, 200, 0);
        const own: types.Color = .rgb(0, 255, 255);
        const rules = [_]style.Rule{.{ .part = style.Parts.root, .require = .{ .hovered = true }, .declarations = &.{style.set(.text_color, hot_ink)} }};
        const card: model.Recipe = .{ .parts = &.{.{ .id = style.Parts.root, .base = .{ .box = .{ .pad = @splat(10) }, .text = .{ .color = base_ink } } }}, .rules = &rules };
        const App = struct {
            pub fn build(_: *@This(), f: *Frame) void {
                _ = f.open(.none, panel);
                const c = controls.beginBox(f, .from("card"), true, .{ .recipe = card }) catch unreachable;
                _ = f.textStyled("Inherits", .{ .px = 14, .color = base_ink }, .{});
                _ = f.textStyled("Own", .{ .px = 14, .color = own }, .{});
                controls.endBox(f, c);
                f.close();
            }
        };
        const a: spec.Spec = spec.textStyled(spec.label("Inherits"), .{ .px = 14, .color = base_ink });
        const b: spec.Spec = spec.textStyled(spec.label("Own"), .{ .px = 14, .color = own });
        const IUi = base.ComptimeUi(struct {}, spec.col(panel, .{ct.box(.card, .{ .recipe = card }, .{ a, b })}), .default);
        const IRun = base.Harness(App, IUi, .{ .nodes = 16, .texts = 4, .customs = 1, .strings = 64, .depth = 8 });
        var run: IRun = .{};
    };
    const run = &Ink.run;
    run.init();
    var input: Input = .{ .viewport = .{ 320, 200 } };
    var output = try run.frame(&input);
    const r = output.runtime.tree.rect(output.runtime.tree.find(.from("card")));
    input.pointer = .{ (r.x0 + r.x1) / 2, (r.y0 + r.y1) / 2 };
    output = try run.frame(&input);
    try std.testing.expectEqual(Ink.hot_ink.bitsOf(), output.runtime.texts.c.color[0]);
    try std.testing.expectEqual(Ink.own.bitsOf(), output.runtime.texts.c.color[1]);
}

test "a transition eases padding and transform, and a keyframe without a value takes the resolved one" {
    @setEvalBranchQuota(200_000);
    const Moves = struct {
        const rules = [_]style.Rule{.{ .part = style.Parts.root, .require = .{ .hovered = true }, .declarations = &.{ style.set(.padding_left, 30), style.set(.transform, .{ 1, 0, 0, 1, 0, 8 }) } }};
        const card: model.Recipe = .{ .parts = &.{.{ .id = style.Parts.root, .base = .{ .box = .{ .pad = @splat(10), .fill = .rgb(10, 10, 10) } } }}, .rules = &rules };
        const transition: controls.Transition = .{ .seconds = 0.1, .ease = .linear, .padding = true, .transform = true };
        const fade_in: controls.Animation = .{ .seconds = 0.1, .iterations = 1, .tracks = &.{.{ .channel = 0, .keys = &.{ .{ .at = 0, .value = 250 }, .{ .at = 0.1, .value = controls.Fade.unset } } }} };
        const App = struct {
            fade: controls.Fade = .{},
            clock: controls.Clock = .{},
            pub fn build(app: *@This(), f: *Frame) void {
                _ = f.open(.none, panel);
                const c = controls.beginBox(f, .from("card"), true, .{ .recipe = card, .transition = transition, .fade = &app.fade, .animation = fade_in, .clock = &app.clock }) catch unreachable;
                _ = f.textStyled("Card", .{ .px = 14, .color = .white }, .{});
                controls.endBox(f, c);
                f.close();
            }
        };
        const label: spec.Spec = spec.textStyled(spec.label("Card"), .{ .px = 14, .color = .white });
        const State_ = struct { fade: controls.Fade = .{}, clock: controls.Clock = .{} };
        const MUi = base.ComptimeUi(State_, spec.col(panel, .{ct.box(.card, .{ .recipe = card, .transition = transition, .fade_field = "fade", .animation = fade_in, .clock_field = "clock" }, .{label})}), .default);
        const MRun = base.Harness(App, MUi, .{ .nodes = 16, .texts = 4, .customs = 1, .strings = 64, .depth = 8 });
        var run: MRun = .{};
    };
    const run = &Moves.run;
    run.init();
    var input: Input = .{ .viewport = .{ 320, 200 }, .dt = 0.025 };
    var output = try run.frame(&input);
    const card = output.runtime.tree.find(.from("card"));
    // The fill's animation runs from 250 to the resolved 10 over 100 ms.
    const red = output.runtime.tree.c.look[card].fill & 0xff;
    try std.testing.expect(red > 10 and red < 250);
    const w0 = output.runtime.tree.rect(card).w();
    const r = output.runtime.tree.rect(card);
    input.pointer = .{ (r.x0 + r.x1) / 2, (r.y0 + r.y1) / 2 };
    output = try run.frame(&input);
    output = try run.frame(&input);
    const w1 = output.runtime.tree.rect(card).w();
    try std.testing.expect(w1 > w0 and w1 < w0 + 20);
    for (0..4) |_| output = try run.frame(&input);
    try std.testing.expectEqual(w0 + 20, output.runtime.tree.rect(card).w());
    try std.testing.expectEqual(types.Color.rgb(10, 10, 10).bitsOf(), output.runtime.tree.c.look[card].fill);
}
