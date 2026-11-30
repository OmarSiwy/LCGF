---
title: Home
nav_order: 1
---

# LCGF

LCGF is a GUI framework for Zig. You describe the UI as a function of your state, LCGF turns it
into a flat list of draw commands, and a renderer puts them on the screen. Your program owns the
memory, the loop and the GPU. LCGF owns none of them unless you hand them over.

Three ideas carry the whole library. Each lesson comes back to them.

1. The UI is data. Nodes are rows in columns, linked by `u32` indices. A frame goes in as
   `Input` and comes out as a `DrawList`. Nothing calls you back.
2. You size everything. Every capacity is a number you pick. LCGF computes the bytes at
   compile time and never allocates after that.
3. Choices are made as early as possible. The back end, the index widths and the features
   your app uses are fixed by the compiler. Only what depends on the machine (which window
   opens) is left for run time.

![A frame flows from Input through the front end, layout and paint to a DrawList and a renderer](assets/diagrams/frame-pipeline.excalidraw.svg)

## How to read these pages

The lessons build on each other. Read them in order the first time. Each one states what you
will learn, works through one example, explains why LCGF does it that way, and ends with
questions to test yourself. Every Zig block is cut from code that `zig build docs` compiles and
runs, so what you see works on the current version.

| Lesson | You will be able to |
|---|---|
| [1. Your first window](first-window.md) | add LCGF to a project and open a window |
| [2. A UI built at run time](runtime.md) | build frames from state, handle input, keep idle frames free |
| [3. Sizing memory](sizing.md) | pick limits, compute the buffer and read what overflowed |
| [4. A UI fixed at compile time](comptime.md) | turn a fixed screen into tables the compiler checks |
| [5. What LCGF picks for you](choices.md) | predict which back end, window and features you get |
| [6. Architecture](architecture.md) | find any feature by its tier and its pass |
| [7. Drawing your own content](own-drawing.md) | choose between a canvas, a surface and an image |
| [8. Owning the loop](own-loop.md) | run LCGF without `lcgf_app`, on your own device |

Reference: [compile errors and their fixes](errors.md) and the [API index](api.md).

## What you need

- Zig `0.18.0-dev.1151+8dfb7a7cc`. LCGF pins one exact compiler build.
- Linux, Windows or macOS for a desktop window. LCGF also runs on the web (wasm32) and on
  microcontrollers through its software renderer.
- Comfort with Zig structs, slices and `comptime` parameters. No GUI background needed.
