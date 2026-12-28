---
title: 1. Your first window
nav_order: 2
---

# Your first window

You will learn to add LCGF to a Zig project, write an `App` struct and open it in a desktop
window with one call.

## Step 1: add the package

From your project's root:

```sh
zig fetch --save https://github.com/OmarSiwy/LCGF/archive/refs/tags/v0.3.0.tar.gz
```

This writes an `lcgf` entry into your `build.zig.zon`.

## Step 2: the build script

`lcgf.addApp` makes an executable that can import two modules: `lcgf` (the library) and
`lcgf_app` (the window layer). This is the whole `build.zig` of
[examples/app](https://github.com/OmarSiwy/LCGF/tree/main/examples/app):

```zig
pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const dep = b.dependency("lcgf", .{ .target = target, .optimize = optimize });
    const exe = lcgf.addApp(b, dep, .{
        .name = "app",
        .root_source_file = b.path("main.zig"),
        .target = target,
        .optimize = optimize,
    });
    b.installArtifact(exe);
    b.step("run", "Open the window").dependOn(&b.addRunArtifact(exe).step);
```

Notice what is missing: no back end, no window system, no GPU API. The defaults pick them for
the target you build for. [Lesson 5](choices.md) shows exactly how.

## Step 3: the application

An application is a struct. Its fields are your state. Its `build` function describes the UI for
that state:

```zig
const App = struct {
    /// Follows the system's light or dark appearance (`lcgf_app` sets it).
    theme: lcgf.widgets_base.Theme = .default,
    waves: u32 = 0,
    volume: f32 = 0.5,
    glow: lcgf.types.Color = .rgb(90, 140, 255),

    pub fn build(app: *App, f: *lcgf.frame.Frame, _: *const lcgf.shell_iface.Events) void {
        const th = &app.theme;
        _ = f.open(.from("center"), .{ .size = .{ .fill, .fill }, .main = .center, .cross = .center });
        _ = f.open(.from("panel"), .{ .pad = @splat(16), .gap = 8, .cross = .center, .fill = th.panel, .radius = th.radius });
        const ui = lcgf.widgets.on(f, th);
        _ = ui.label("Hello, window");
        if (ui.button(.wave, .{ .label = "Wave" }).clicked) app.waves += 1;
        _ = ui.text("Waved {d} times", .{app.waves});
        _ = ui.slider(.volume, &app.volume, .{ .lo = 0, .hi = 1 });
        // A colour on springs: it eases to the next one after each wave.
        const target: lcgf.types.Color = if (app.waves % 2 == 0) .rgb(90, 140, 255) else .rgb(255, 140, 90);
        app.glow = f.animate(.from("glow"), target, .{});
        _ = f.leaf(.from("swatch"), .{ .size = .{ .px(120), .px(8) }, .fill = app.glow, .radius = 4 });
        f.close();
        f.close();
    }
};

pub fn main(init: std.process.Init) !void {
    var app: App = .{};
    try lcgf_app.run(App, &app, init, .{ .title = "Hello", .size = .{ 480, 320 } });
}
```

Read it top to bottom:

- `f.open` starts a container and `f.close` ends it. `f.leaf` adds a node with no children.
  The tree is the nesting of these calls.
- `.from("center")` is the node's id, a hash of the name. Ids let LCGF match a node across
  frames, which is how a click on last frame's button reaches this frame's code.
- `ui.button(...)` returns what input did to the button. `.clicked` is a plain `bool`, so the
  event handler is an `if`.
- `ui.slider(.volume, &app.volume, ...)` writes the new value straight into your field. The
  widget keeps no state of its own.
- `f.animate` returns this frame's value of a spring that moves toward `target`.

Run it with `zig build run`. The window ends when the user closes it, or when a frame sets
`f.ctx.platform.close = true`. Give `App` a `pub fn closing(app: *App) bool` to be asked first:
return false to keep the window open, for unsaved work.

{: .tip }
There is no event callback, no widget object and no retained tree. `build` runs again whenever
something changed and describes the whole UI from your fields. Your struct is the only source
of truth, so the UI can never disagree with it.

## Check yourself

<details markdown="1">
<summary>Where does the slider's value live between frames?</summary>

In `app.volume`. The slider gets a pointer to it each frame and writes through it.
</details>

<details markdown="1">
<summary>Why does every node take an id like <code>.from("panel")</code>?</summary>

Input is judged against last frame's rectangles. The id is how a node in this frame finds its
rectangle, hover state and animation from last frame.
</details>

<details markdown="1">
<summary>Which line picks Vulkan, Metal or Direct3D 12?</summary>

None. `addApp` leaves the back end at its default, which is the target's own API.
</details>

Next: [2. A UI built at run time](runtime.md).
