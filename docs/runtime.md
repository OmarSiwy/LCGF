---
title: 2. A UI built at run time
nav_order: 3
---

# A UI built at run time

You will learn how a frame is built from your state, how widgets report input, how to write a
widget of your own and how to skip work for parts of the UI that did not change.

Before this: [lesson 1](first-window.md).

## The frame is a tree you describe again each time

The runtime front end rebuilds the tree on every frame that needs one. You call `open`, `leaf`
and `close` on a `Frame`. Layout and paint run after your function returns.

```zig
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
```

The second argument of `open` and `leaf` is a `Style`. Four fields do most of the layout work:

| Field | Meaning |
|---|---|
| `dir` | children run along `.x` (a row) or `.y` (a column, the default) |
| `size` | per axis: `.px(n)` fixed, `.fit` to content, `.fill` the space left, `.pct(f)` of the parent |
| `pad`, `gap` | space inside the edges, and between children |
| `fill`, `radius` | background colour and corner radius |

The toolbar above is a row that fills the width and fits its content's height.

{: .tip }
Rebuilding everything every frame sounds slow. It is not, because a frame of 3,961 nodes
builds, lays out and paints in about 0.4 ms (ReleaseFast, i9-14900HX), and a frame in which
nothing changed is never built at all. In exchange you never keep a widget tree in sync with
your data.

## Widgets are functions

A widget builds a few nodes and returns a `Response`. The positional form takes the frame, the
theme and an id. The kit form, `lcgf.widgets.on(f, th)`, holds the frame and theme for you and
takes options by name. Both build the same nodes:

```zig
const ui = lcgf.widgets.on(f, &app.theme);
if (ui.button(.add, .{ .label = "Add" }).clicked) app.count.set(sig, app.count.get() + 1);
_ = ui.slider(.gain, &app.gain, .{ .lo = 0, .hi = 4 });
```

`ui.text` formats straight into the frame's string storage, so a temporary buffer is never
needed. A widget made in a loop takes its name with an index, `.{ .row, i }`, which is
`Id.from("row").with(i)`. `ui.slider` also takes a pointer to an integer, which moves in whole
steps, and `ui.disabled(off)` opens a group that takes no input while `off`; close it with
`f.close()`.

## Write your own widget

A widget of your own uses the same calls the built-in ones use. Build a node, then ask what
input did to it:

```zig
/// A widget is a function over `Frame`: build its nodes, ask what input did to them.
fn swatch(f: *Frame, id: Id, color: *lcgf.types.Color, other: lcgf.types.Color) bool {
    const node = f.leaf(id, .{ .size = .{ .px(24), .px(24) }, .radius = 4, .fill = color.*, .role = .button });
    const r = f.interact(node, .button);
    f.setCursor(.pointer, r.hovered);
    if (r.clicked) color.* = other;
    return r.clicked;
}
```

`interact` judges this frame's input against the rectangle the node had last frame. That is why
the node needs an id. `.role = .button` is what a screen reader announces.

## Skip what did not change

A `Cell(T)` is a value with a version number, called a signal. `f.reuse(id, deps)` returns
`true` when the subtree `id` can be copied from last frame: no signal in `deps` changed, the
pointer is not inside it and nothing in it animates. Then you skip building it.

```zig
_ = f.open(.from("body"), .{ .dir = .x, .size = .{ .fill, .fill } });
// Rebuilt only when `layers` changes or the pointer is on one of its widgets.
if (!f.reuse(.from("sidebar"), &.{app.layers.signal})) {
    app.sidebar_builds += 1;
    _ = f.open(.from("sidebar"), .{ .size = .{ .px(160), .fill }, .pad = @splat(8), .gap = 4 });
```

Setting a cell to a new value bumps its signal and asks for a frame:

```zig
app.layers.set(&ctx.signals, 5); // wakes the host: needsFrame is now true
```

Building is usually the largest share of a frame, and it is your code. `reuse` is the lever
that removes it.

## Animate any value

`f.animate(id, target, spring)` returns this frame's value of a spring moving toward `target`.
It works on an `f32`, a `Color`, a `Rect` or any struct of numbers, one spring per number. The
window stays awake only while something still moves.

## Check yourself

<details markdown="1">
<summary>A list of 500 rows changes once a minute. What keeps it from costing a build every frame?</summary>

Keep the list's data behind a `Cell` and wrap the list in `f.reuse(.from("list"), &.{cell.signal})`.
The subtree is copied until the cell changes.
</details>

<details markdown="1">
<summary>Why does <code>interact</code> use last frame's rectangle?</summary>

This frame's layout has not run yet when your code asks. Last frame's rectangle is what the user
saw and clicked.
</details>

<details markdown="1">
<summary>What does <code>.size = .{ .fill, .fit }</code> mean?</summary>

Fill the parent's free width, and be as tall as the content.
</details>

Next: [3. Sizing memory](sizing.md).
