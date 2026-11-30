---
title: 6. Architecture
nav_order: 7
---

# Architecture

You will learn how LCGF is layered, what happens to a frame from input to pixels, and why the
data is laid out the way it is. With this map you can find where any feature lives.

Before this: lessons [1](first-window.md) to [5](choices.md).

## The tiers

![Five layers stacked: tier 0 core at the bottom, front ends, widgets, the outside layer of renderers and shells, and lcgf_app on top](assets/diagrams/tiers.excalidraw.svg)

One rule holds the layers apart: a tier imports only the tiers below it.

| Tier | What it is | Where |
|---|---|---|
| 0 | Plain data and free functions over columns. No allocator, no OS, no GPU. | `src/core`, `layout`, `interact`, `draw`, `text`, `anim`, `a11y` |
| 1 | Front ends. Each owns the columns and runs the tier-0 passes in order. | `src/runtime` (`Context`, `Frame`), `src/comptime` (`Ui`) |
| 2 | Widgets and themes, written only against the public API of tiers 0 and 1. | `src/widgets`, `src/theme` |
| outside | Renderers turn a `DrawList` into pixels. Shells turn OS events into `Input`. | `src/render/*`, `src/shell/*` |
| 3 | `lcgf_app`: the window, the loop, the device and the fonts, in one call. | `src/app` |

Two things follow from the rule. Tier 0 touches no OS, so it builds for any target Zig
supports, a microcontroller with no OS included. And every tier-1 or tier-2 call can be
replaced by a few tier-0 calls, so you can drop to a lower level for one screen without
leaving the library.

## A frame, step by step

![A frame flows from Input through the front end, layout and paint to a DrawList and a renderer](assets/diagrams/frame-pipeline.excalidraw.svg)

1. A shell (or a test) fills an `Input`: pointer, buttons, keys, text, viewport size.
2. The front end steps interaction against last frame's rectangles, then your code describes
   the tree. Nodes become rows in the tree's columns.
3. Layout runs in passes over the columns: prepare, measure text, fit to content, resolve sizes
   along each axis, place, finalize.
4. Paint walks the laid-out tree and writes the `DrawList`.
5. A renderer draws the `DrawList` into your pass or framebuffer.

The `DrawList` holds four kinds of command, in paint order: batches of quads (rounded boxes),
text runs, canvas batches (2D shapes under a camera) and custom rectangles you draw yourself.

There are no callbacks anywhere in this chain. Text measurement, custom drawing, the cursor
shape, clipboard requests and the IME position all cross as rows and fields that your host reads
and answers.

## Why columns

A node is not an object. It is an index, and each property is an array (a column) indexed by
it. Properties read by the same pass sit together.

This layout lets the passes do three things a tree of objects cannot:

- Passes over independent rows run as SIMD over whole vectors. Columns are padded to a multiple
  of the lane count, so there is no scalar tail.
- Per-row loops have no data-dependent branches. A choice is a select or a table lookup, so
  timing does not depend on the content.
- Nodes, text runs and custom draws point at each other with `u32` indices, never pointers. The
  whole tree can be copied, compared or kept from last frame with a memory copy.

Passes that follow parent links (a child needs its parent's size) stay scalar. They are the
largest share of layout time, which is why `reuse` keeps unchanged subtrees out of them.

## One back end, chosen when you build

Back ends are native: Vulkan, Metal, Direct3D 12, GL ES, WebGPU on the web, software, and wgpu
for apps that already use it. A build compiles one ([lesson 5](choices.md)). The software back
end is always available and is the only one on microcontrollers.

{: .tip }
Every design choice here trades generality for a cost you can measure. Columns over objects,
indices over pointers, compile-time choice over run-time dispatch, and no callbacks: each
removes work the CPU would otherwise do every frame, and each keeps the data plain enough to
test without a window.

## Check yourself

<details markdown="1">
<summary>Can a widget import a renderer?</summary>

No. Widgets are tier 2 and renderers sit outside the tiers. A widget produces nodes; whatever
renderer the host chose draws them.
</details>

<details markdown="1">
<summary>How does a host learn that the app wants the text cursor shape?</summary>

From the frame's output: `Output.platform` carries the cursor, IME rectangle and clipboard
request. Nothing calls the host.
</details>

<details markdown="1">
<summary>Why does LCGF build for a microcontroller with no OS?</summary>

Tier 0 and the front ends use no allocator, no I/O and no OS calls, and the software renderer
draws into a plain framebuffer.
</details>

Next: [7. Drawing your own content](own-drawing.md).
