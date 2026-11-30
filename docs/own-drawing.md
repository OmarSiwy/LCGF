---
title: 7. Drawing your own content
nav_order: 8
---

# Drawing your own content

You will learn the three ways to draw what the widgets cannot (a plot, a map, a video frame,
a 3D viewport) and how to pick between them.

Before this: lessons [5](choices.md) and [6](architecture.md).

## Pick by what the content needs

| You need | Use | LCGF does | You do |
|---|---|---|---|
| 2D shapes that look the same on every back end, software included | `Frame.canvas` | the shader, its software twin, redraw on camera moves | fill the rows, move the camera |
| your own shaders and passes on the GPU | `lcgf_app.Surface` | the texture, its place in paint order, independent redraw | pipelines, WGSL, passes |
| pixels computed on the CPU | `lcgf_app.Image` | show it, redraw what shows it when it changes | fill the pixels |

Start with the canvas. Move to a surface only for what needs shaders of your own.

## The canvas: 2D rows under a camera

`Frame.canvas` adds a batch of rows to the `DrawList`: segments, rectangles, arcs, polygons and
glyphs, each with its own colour or its layer's. Because it is in the `DrawList`, every back end
draws it, and the software back end draws the same pixels as the GPU ones (golden tests hold
them together). Polylines have no joins and there are no curves or gradients. A path that needs
them goes through `src/draw/paths.zig` into an image.

In an `lcgf_app` window, an `lcgf_app.Canvas` pans and zooms without rebuilding the UI: change
its camera and call `redraw()`. Only the camera and the rows you changed are uploaded.

## A surface: your own GPU drawing

A `Surface` is a rectangle of the window with a texture of its own. You place it in `build`
like any node, and LCGF calls your `draw` when it needs pixels. From
[examples/surface](https://github.com/OmarSiwy/LCGF/tree/main/examples/surface):

```zig
app.live = app.plot.live();
if (!app.live) _ = ui.label("No GPU here (LCGF_RENDER=sw, or no Vulkan device): no rings.");
// A fill tints the rings; without them it is what the node shows.
const fill: lcgf.types.Color = if (app.live) .{} else th.control;
_ = app.plot.node(f, .from("plot"), .{ .size = .{ .fill, .fill }, .radius = 8, .fill = fill });
```

```zig
/// A frame in which the rings must be drawn: never because a widget changed.
pub fn draw(app: *App, g: *lcgf_app.GpuFrame) !void {
    if (g.fresh) app.wave = try .init(g.device, g.arena);
    app.wave.draw(g, &app.plot, @as(f32, @floatFromInt(app.draws)) / 60);
    app.draws += 1;
    if (app.running) app.plot.redraw();
}
```

You write the drawing once against `lcgf_app.gpu`, WebGPU's object model in WGSL, and the
compiler maps it onto the build's API (Vulkan, Metal or Direct3D 12). Its types are the native
handles, so nothing sits between your calls and the driver.

The window redraws each part on its own:

| What changed | `build` runs | `draw` runs |
|---|---|---|
| a widget (input, a signal, a timer) | yes | no |
| a surface (`plot.redraw()`) | no | yes |
| nothing | no | no |

An animated surface calls `redraw()` at the end of `draw`, and the display's refresh paces it.
The widgets around it are not built again.

A surface has no software fallback, because its pixels come from your shaders. In a software
window `plot.live()` is `false`, `draw` never runs and the node paints its `fill`. The example
above uses that to show a message instead.

{: .tip }
The canvas is owned by LCGF so that application code never names a back end. Anything drawn
outside the `DrawList` is drawn with some back end's API, and then the app no longer builds for
every target.

## Check yourself

<details markdown="1">
<summary>You draw a schematic of 10,000 lines that must also work over SSH with software rendering. Which layer?</summary>

The canvas. It is part of the `DrawList`, so the software back end draws it.
</details>

<details markdown="1">
<summary>A slider next to your surface moves. Does <code>draw</code> run?</summary>

No. A widget change runs `build` and redraws the damaged area from the surface texture already
on the GPU.
</details>

Next: [8. Owning the loop](own-loop.md).
