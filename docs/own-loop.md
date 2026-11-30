---
title: 8. Owning the loop
nav_order: 9
---

# Owning the loop

You will learn to run LCGF without `lcgf_app`: make the context, build frames only when needed
and hand the `DrawList` to a renderer on a device you own. This is what `lcgf_app` does for you,
and what a game engine, an editor with its own render loop or a microcontroller does itself.

Before this: lessons [2](runtime.md), [3](sizing.md) and [6](architecture.md).

## Step 1: the context

The context holds what outlives a frame: the columns, last frame's tree, signals and animation
state. You give it the buffer from [lesson 3](sizing.md):

```zig
var ctx = try Context.init(&buffer, limits);
var app: App = .{ .layers = .init(&ctx.signals, 3) };
var in: lcgf.input.Input = .{ .viewport = .{ 800, 600 } };
```

## Step 2: the loop

Each turn, fill `in` from your window's events, then build a frame only if one is needed:

```zig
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
```

- `begin` judges the input against last frame's rectangles.
- `f.end(.{})` measures text, lays out and paints. Its options name the features a frame uses,
  such as a real font: `f.end(.{ .text = stack.font(ascent) })`.
- `out` is plain data: the draw list, the laid-out tree (what an accessibility bridge reads),
  `platform` (cursor, IME rectangle, clipboard request) and `wake`, the seconds until a frame is
  due with no input. `wake` is infinite when nothing is pending: block on your event queue.

After input stops, one settle frame follows. Then `needsFrame` is false until the next event,
signal or timer.

## Step 3: draw it

`lcgf_render` is the back end the build selected ([lesson 5](choices.md)). Code written against
its names compiles for all of them:

```zig
const render = @import("lcgf_render");

/// One frame on whichever back end the build selected: the same code for all of them.
fn drawFrame(gfx: *render.Renderer, queue: render.Queue, pass: render.Pass, draw: *const DrawList, glyphs: lcgf.render_iface.Glyphs, viewport: [2]f32, scale: f32) void {
    gfx.prepare(queue, draw, glyphs, viewport, scale); // uploads, before the pass begins
    lcgf.render_iface.render(gfx, pass, draw);
}
```

You own the device, the queue and the pass. What a `Pass` is differs per back end: a
`VkCommandBuffer` for Vulkan, an `MTLRenderCommandEncoder` for Metal, an
`ID3D12GraphicsCommandList` for Direct3D 12, a framebuffer for software. `prepare` uploads
before the pass begins, and `render` records into it.

If you bring no device, `render.Setup` makes one for `vk`, `metal` and `sw`.

## Bringing your own platform

A shell is any type with the declarations listed in `src/shell/iface.zig` (`poll`, `apply`,
`present`, `wait`, ...). A renderer is any type that meets `src/render/iface.zig`. Neither is
an interface you inherit: the compiler checks the declarations and names the missing one.

```text
not_a_shell.MyShell is not a shell: missing `wait` (src/shell/iface.zig)
```

{: .tip }
The library never owns your loop, so it fits inside someone else's. A game can build a UI
frame between its own passes, a test can drive frames with a hand-written `Input`, and a
microcontroller can render into a framebuffer in static RAM.

## Check yourself

<details markdown="1">
<summary>Your loop calls <code>needsFrame</code> and gets <code>false</code>. What should it do?</summary>

Nothing this turn. Sleep until the next event, or for `out.wake` seconds if a timer or
animation is due.
</details>

<details markdown="1">
<summary>Where does a <code>custom</code> command's rectangle come from?</summary>

From `f.custom(id, style, user)` in your build function. Layout places it, and the command
arrives in paint order with `out.draw.customs[k].rect` and the value you passed.
</details>

Reference: [compile errors](errors.md) and the [API index](api.md).
