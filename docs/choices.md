---
title: 5. What LCGF picks for you
nav_order: 6
---

# What LCGF picks for you

You will learn every choice LCGF makes without being asked, which of them the compiler makes
and which wait for run time, and how to override each one.

Before this: lessons [1](first-window.md) to [4](comptime.md).

![Compile-time choices on the left; the run-time window fallback chain on the right](assets/diagrams/choices.excalidraw.svg)

## The rule

LCGF decides everything it can at compile time. A choice made by the compiler costs nothing
when the program runs: no branch, no table of function pointers, no code for the options not
taken. Only facts about the machine the program runs on (is there a compositor, does the GPU
driver load) are left for run time.

## Compile time: the render back end

The `lcgf_render` module exposes exactly one back end, picked by `-Drender`. The default,
`auto`, picks the target's own GPU API:

| Target | `auto` picks |
|---|---|
| macOS, iOS | `metal` |
| Windows | `d3d12` |
| Linux, Android | `vk` (Vulkan) |
| wasm32 | `web` (WebGPU) |
| freestanding (microcontrollers) | `sw` (software) |

Only that back end is compiled. `lcgf_render.Renderer` is the back end's own type, not an
interface, so a call through it is the same machine code as a direct call. CI checks this by
comparing the two builds' `.text` byte for byte.

Code that must know which one it got switches on `render.kind` at compile time. The branch not
taken is never compiled:

```zig
// What a pass is depends on the back end: here a framebuffer and its scissor.
const pass: render.Pass = switch (render.kind) {
    .sw => .{ .fb = &fb, .scissor = fb.all() },
    else => @compileError("this example draws in software"),
};
```

Override it with `zig build -Drender=vk` (or `sw`, `metal`, `d3d12`, `gles`, `web`, `wgpu`).
Leave it at `auto` for a desktop app. `sw` is for microcontrollers, machines that must not load
a GPU driver, and the smallest static binary.

## Compile time: the features your App has

`lcgf_app.run` inspects your `App` type with `@hasDecl` and `@hasField`. What you declare is
wired in. What you leave out is not compiled and takes no memory.

| If your `App` has | `lcgf_app` |
|---|---|
| `pub fn build` | runs it each frame (required; without it the build fails and says so) |
| a `theme: widgets_base.Theme` field | keeps it in step with the system's light or dark mode |
| `pub fn images` | uploads those images; `Style.texture` k + 1 draws image k |
| a `labels: lcgf_app.Labels` field | carves a glyph atlas for sharp canvas labels |
| `pub fn draw` | calls it to draw your GPU `Surface`s ([lesson 7](own-drawing.md)) |
| `pub fn page` and `pub fn compose` | runs a comptime page with a runtime region in it |

`addApp` also links only the window systems the target needs: Wayland and X11 on Linux, Win32
on Windows, AppKit on macOS.

## Compile time: widths and lanes

- The comptime front end picks the smallest index type for the node count (`u4` for 13 nodes)
  and a dirty mask of one bit per node: an integer up to 32 nodes, an array of `u32` past that.
- The SIMD width is the target CPU's suggested vector length for `f32`, capped at 8 lanes.
  `-Dlanes=N` overrides it (a power of two).
- `Limits` become a buffer length through `requiredBytes` ([lesson 3](sizing.md)).

## Run time: which window opens

This is the one choice the compiler cannot make, because it depends on the machine. On Linux, a
Vulkan build (the default) tries these in order and falls through when one cannot open:

1. If `LCGF_RENDER=sw` is set, go straight to the software window.
2. A native Wayland window drawn with Vulkan, when `WAYLAND_DISPLAY` is set and the compositor
   accepts shared GPU buffers.
3. An X11 window drawn with Vulkan, when `DISPLAY` is set.
4. The software window, on Wayland or X11.

Vulkan needs the GPU's driver and nothing else. Where `libvulkan` is not installed, or not where
programs look (NixOS), LCGF reads the drivers' manifests (`/run/opengl-driver`, `/etc` and `/usr`,
each `share/vulkan/icd.d`) and opens the best driver itself.

A Vulkan device that is a CPU (lavapipe, when the GPU's driver is missing or does not load) is
passed over in 2 and 3: LCGF's software window draws a UI in a fraction of its time. An
application with a `draw` takes it, and `LCGF_RENDER=gpu` takes it for any application.

Windows tries Direct3D 12 in a Win32 window, then software. macOS opens an AppKit window drawn
with Metal.

The window says once in the log (`std.log`, scope `lcgf_app`, level `info`) which of these it is,
and why it passed one over: `no GPU window on Wayland: NoLoader`, then `software window on Wayland`.

Your code does not change between these. In a software window `draw` is never called and
`Surface.live()` returns `false`, so `build` can show something else in its place.

Text follows the same pattern: the fonts in `Options.fonts`, else the system's default faces
where the build can ask for them, else the bundled bitmap font.

## Run time: whether to draw at all

Each turn of the loop asks `needsFrame`. No input, no changed signal and no running animation
means no frame: the loop sleeps until the next event. An idle window measures 0 wake-ups in
2 seconds (`zig build probe`).

{: .tip }
The split follows one question: can the compiler know this? The target, your App's
declarations and your spec's size are known when you build, so they cost nothing at run time.
The display server and the GPU driver are not, so they are tried in order with a software floor
that always works.

## Check yourself

<details markdown="1">
<summary>You build for <code>x86_64-windows</code> with no flags. Which back end is compiled?</summary>

Direct3D 12, and only Direct3D 12.
</details>

<details markdown="1">
<summary>Your app has no <code>images</code> function. What does the image support cost it?</summary>

Nothing. `lcgf_app` checks for the declaration at compile time and compiles no image path.
</details>

<details markdown="1">
<summary>A user runs your Vulkan build over SSH with no display. What happens?</summary>

With neither `WAYLAND_DISPLAY` nor `DISPLAY` set there is no window to open, so `run` returns
the error. With `DISPLAY` set but no Vulkan device, it opens the software X11 window.
</details>

Next: [6. Architecture](architecture.md).
