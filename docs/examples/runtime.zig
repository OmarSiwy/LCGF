//! The examples of the docs site's pages (docs/*.md), compiled and run by `zig build docs`. Every ```zig
//! block a page shows is a verbatim piece of a file here (ci/snippets.py checks that).

const std = @import("std");
const testing = std.testing;
const lcgf = @import("lcgf");

// -- memory
const Context = lcgf.context.Context;
const limits: lcgf.context.Limits = .{ .nodes = 256, .texts = 64, .customs = 4 };
var buffer: [Context.requiredBytes(limits)]u8 align(lcgf.mem.column_align) = undefined;
// -- end

// -- build
const Frame = lcgf.frame.Frame;
const Id = lcgf.types.Id;
const w = lcgf.widgets_base;
const button_zig = lcgf.widgets_button;
const checkbox_zig = lcgf.widgets_checkbox;
const label_zig = lcgf.widgets_label;
const slider_zig = lcgf.widgets_slider;

const App = struct {
    theme: w.Theme = .default,
    resets: u32 = 0,
    wireframe: bool = false,
    exposure: f32 = 1,
    layers: lcgf.runtime_signals.Cell(u32),
    sidebar_builds: u32 = 0,

    fn build(app: *App, f: *Frame) void {
        const th = &app.theme;
        _ = f.open(.from("toolbar"), .{ .dir = .x, .size = .{ .fill, .fit }, .pad = @splat(8), .gap = 8, .fill = th.panel });
        if (button_zig.button(f, th, .from("reset"), "Reset").clicked) app.resets += 1;
        _ = checkbox_zig.checkbox(f, th, .from("wire"), &app.wireframe, "Wireframe");
        _ = slider_zig.slider(f, th, .from("exposure"), &app.exposure, 0, 4);
        f.close();

        _ = f.open(.from("body"), .{ .dir = .x, .size = .{ .fill, .fill } });
        // Rebuilt only when `layers` changes or the pointer is on one of its widgets.
        if (!f.reuse(.from("sidebar"), &.{app.layers.signal})) {
            app.sidebar_builds += 1;
            _ = f.open(.from("sidebar"), .{ .size = .{ .px(160), .fill }, .pad = @splat(8), .gap = 4 });
            var name: [24]u8 = undefined;
            for (0..app.layers.get()) |i| {
                _ = label_zig.label(f, th, std.fmt.bufPrint(&name, "Layer {d}", .{i}) catch "?");
            }
            f.close();
        }
        // The UI only reserves this rect; the host draws into it.
        _ = f.custom(.from("viewport"), .{ .size = .{ .fill, .fill } }, 0);
        f.close();
    }
};
// -- end

// -- widget
/// A widget is a function over `Frame`: build its nodes, ask what input did to them.
fn swatch(f: *Frame, id: Id, color: *lcgf.types.Color, other: lcgf.types.Color) bool {
    const node = f.leaf(id, .{ .size = .{ .px(24), .px(24) }, .radius = 4, .fill = color.*, .role = .button });
    const r = f.interact(node, .button);
    f.setCursor(.pointer, r.hovered);
    if (r.clicked) color.* = other;
    return r.clicked;
}
// -- end

// -- kit
const Mixer = struct {
    theme: w.Theme = .default,
    gain: f32 = 1,
    count: lcgf.runtime_signals.Cell(u32) = .of(0),
    doubled: lcgf.runtime_signals.Derived(u32) = .of(0),
    box: lcgf.types.Rect = .{ .x1 = 40, .y1 = 10 },

    fn build(app: *Mixer, f: *Frame) void {
        const sig = &f.ctx.signals;
        const ui = lcgf.widgets.on(f, &app.theme);
        if (ui.button(.add, .{ .label = "Add" }).clicked) app.count.set(sig, app.count.get() + 1);
        _ = ui.slider(.gain, &app.gain, .{ .lo = 0, .hi = 4 });
        const twice = app.doubled.update(sig, &.{app.count.signal}, double, .{app.count.get()});
        _ = ui.text("{d} added, {d} doubled, gain {d:.1}", .{ app.count.get(), twice, app.gain });
        // Any value made of numbers moves on springs, one per number.
        const r = f.animate(.from("box"), app.box, .{});
        _ = f.leaf(.from("swatch"), .{ .size = .{ .px(r.x1 - r.x0), .px(r.y1 - r.y0) }, .fill = th_accent });
    }

    fn double(n: u32) u32 {
        return 2 * n;
    }
    const th_accent: lcgf.types.Color = .rgb(90, 140, 255);
};
// -- end

test "the kit: options by name, text formatted in place, state that sets itself up" {
    const S = struct {
        var buf: [Context.requiredBytes(.{ .nodes = 32, .texts = 8, .customs = 1 })]u8 align(lcgf.mem.column_align) = undefined;
    };
    var ctx = try Context.init(&S.buf, .{ .nodes = 32, .texts = 8, .customs = 1 });
    var app: Mixer = .{};
    const in: lcgf.input.Input = .{ .viewport = .{ 300, 100 } };
    var f = ctx.begin(&in);
    app.build(&f);
    const out = f.end(.{});
    try testing.expect(std.mem.indexOf(u8, out.draw.strings, "0 added, 0 doubled, gain 1.0") != null);
}

fn center(r: lcgf.types.Rect) [2]f32 {
    return .{ (r.x0 + r.x1) * 0.5, (r.y0 + r.y1) * 0.5 };
}

test "host loop: init, frames, idle, click" {
    // -- init
    var ctx = try Context.init(&buffer, limits);
    var app: App = .{ .layers = .init(&ctx.signals, 3) };
    var in: lcgf.input.Input = .{ .viewport = .{ 800, 600 } };
    // -- end
    var frames: u32 = 0;
    var customs: u32 = 0;
    var viewport: [4]f32 = @splat(0);
    var out: lcgf.context.Output = undefined;
    for (0..3) |_| {
        // -- loop
        if (ctx.needsFrame(&in)) {
            var f = ctx.begin(&in);
            app.build(&f);
            out = f.end(.{}); // measure with the built-in monospace font, lay out, paint
            frames += 1;

            for (0..out.draw.cmd_len) |i| switch (out.draw.command(@intCast(i))) {
                .quads => |batch| _ = batch, // renderer.drawBatch(pass, batch)
                .text => |run| _ = run, // renderer.drawText(pass, run)
                .canvas => |k| _ = k, // renderer.drawCanvas(pass, k), on back ends with one
                .custom => |k| { // your own pipeline, in paint order
                    customs += 1;
                    viewport = out.draw.customs[k].rect;
                },
            };
        }
        // -- end
    }
    // One frame, one settle frame, then idle.
    try testing.expectEqual(2, frames);
    try testing.expectEqual(lcgf.types.inf, out.wake);
    try testing.expect(out.status.ok());
    try testing.expectEqual([4]f32{ 160, 50, 800, 600 }, viewport);
    try testing.expectEqual(1, app.sidebar_builds);

    // A click is a press and a release over the button, found in last frame's geometry.
    in.pointer = center(out.tree.rect(out.tree.find(.from("reset"))));
    for ([_]bool{ false, true, false }) |down| {
        in.buttons.left = down;
        var f = ctx.begin(&in);
        app.build(&f);
        out = f.end(.{});
    }
    try testing.expectEqual(1, app.resets);

    // A changed signal wakes the host and rebuilds the sidebar once.
    in.pointer = .{ 700, 500 };
    {
        var f = ctx.begin(&in);
        app.build(&f);
        _ = f.end(.{});
    }
    const builds = app.sidebar_builds;
    // -- signal
    app.layers.set(&ctx.signals, 5); // wakes the host: needsFrame is now true
    // -- end
    try testing.expect(ctx.needsFrame(&in));
    var f = ctx.begin(&in);
    app.build(&f);
    _ = f.end(.{});
    try testing.expectEqual(builds + 1, app.sidebar_builds);
}

test "a widget of your own" {
    const S = struct {
        var buf: [Context.requiredBytes(.{ .nodes = 16, .texts = 4, .customs = 1 })]u8 align(lcgf.mem.column_align) = undefined;
    };
    var ctx = try Context.init(&S.buf, .{ .nodes = 16, .texts = 4, .customs = 1 });
    var color: lcgf.types.Color = .rgb(200, 0, 0);
    var in: lcgf.input.Input = .{ .viewport = .{ 100, 100 }, .pointer = .{ 12, 12 } };
    var clicked = false;
    for ([_]bool{ false, true, false }) |down| {
        in.buttons.left = down;
        var f = ctx.begin(&in);
        clicked = swatch(&f, .from("swatch"), &color, .rgb(0, 0, 200));
        _ = f.end(.{});
    }
    try testing.expect(clicked);
    try testing.expectEqual(lcgf.types.Color.rgb(0, 0, 200), color);
}

// -- data
const records = lcgf.widgets_records;
const theme = lcgf.theme;

/// A settings panel as data: one row per node, depth-first, its look an index into `looks`.
const panel: records.Table = .{
    .kind = &.{ .col, .label, .row, .checkbox, .button },
    .depth = &.{ 0, 1, 1, 2, 2 },
    .text = &.{ "", "Display", "", "Grid", "Apply" },
    .look = &.{ 0, 1, 2, 3, 4 },
};

const Settings = struct {
    tokens: lcgf.theme_table.ThemeTable(theme.Tokens) = .{},
    seen: u32 = 0,
    state: records.SceneState(panel.kind.len) = .{},

    fn build(s: *Settings, f: *Frame) void {
        // Styles come from the tokens each frame: a changed token shows on the next one.
        const th = theme.widgets(&s.tokens.values);
        const k = records.kindLooks(&th);
        var looks = [_]records.Look{ k[@backingInt(records.Kind.col)], k[@backingInt(records.Kind.label)], k[@backingInt(records.Kind.row)], k[@backingInt(records.Kind.checkbox)], k[@backingInt(records.Kind.button)] };
        looks[1].text.px = s.tokens.values.textAt(.lg); // the heading
        records.build(f, &th, .from("settings"), panel, &looks, s.state.state());
        s.seen = s.tokens.generation;
    }
};
// -- end

test "a frame from data, restyled by a token" {
    const S = struct {
        var buf: [Context.requiredBytes(.{ .nodes = 32, .texts = 8, .customs = 1 })]u8 align(lcgf.mem.column_align) = undefined;
        var settings: Settings = .{};
    };
    var ctx = try Context.init(&S.buf, .{ .nodes = 32, .texts = 8, .customs = 1 });
    const s = &S.settings;
    var in: lcgf.input.Input = .{ .viewport = .{ 300, 200 } };
    var out: lcgf.context.Output = undefined;
    for (0..2) |_| {
        var f = ctx.begin(&in);
        s.build(&f);
        out = f.end(.{});
    }
    try testing.expect(!ctx.needsFrame(&in));
    // -- token
    var palette = s.tokens.values.palette;
    palette[@backingInt(theme.Role.surface)] = .rgb(40, 60, 90);
    s.tokens.set(.palette, palette);
    in.redraw = s.tokens.changedSince(s.seen); // the table is not a signal: tell the host
    // -- end
    try testing.expect(ctx.needsFrame(&in));
    var f = ctx.begin(&in);
    s.build(&f);
    out = f.end(.{});
    const root = out.tree.find(Id.from("settings").with(0));
    try testing.expectEqual(lcgf.types.Color.rgb(40, 60, 90).bitsOf(), out.tree.c.look[root].fill);
}
