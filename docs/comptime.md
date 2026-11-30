---
title: 4. A UI fixed at compile time
nav_order: 5
---

# A UI fixed at compile time

You will learn to write a screen as a compile-time value, what the compiler turns it into, and
when to use this front end instead of the runtime one.

Before this: [lesson 3](sizing.md).

![Both front ends fill the same tier-0 columns and produce the same DrawList](assets/diagrams/front-ends.excalidraw.svg)

## Two front ends, one core

A settings page, a toolbar or a device panel has the same structure every time it is drawn.
Only the values change. For such a screen the compiler can do the work the runtime front end
does every frame: number the nodes, find which nodes a value touches, check every binding. At
run time only the state, the rectangles and a few bitmasks are left in RAM.

Both front ends fill the same columns and produce the same `DrawList`, so every renderer takes
either.

## Step 1: state and spec

The state is a plain struct with defaults. The spec is a tree of builder calls. Ids and the
fields they bind to are enum literals:

```zig
const Mixer = struct {
    title: []const u8 = "Mixer",
    volume: f32 = 0.5,
    muted: bool = false,
    pan: f32 = 0,
};

const mixer = s.col(.{ .pad = @splat(8), .gap = 4 }, .{
    s.label(.title),
    s.row(.{ .gap = 8 }, .{ s.named(checkbox_zig.ct.checkbox(th, .mute, .muted, "Mute"), "Mute"), s.named(slider_zig.ct.slider(th, .volume, .volume, .{}), "Volume") }),
    s.row(.{ .gap = 8 }, .{ s.label(.title), s.named(slider_zig.ct.slider(th, .pan, .pan, .{}), "Pan") }),
});

comptime {
    lcgf.validate.check(Mixer, mixer, .{});
}
```

`validate.check` turns mistakes into compile errors that name the node's path: a duplicate id,
a binding to a missing field, a slider bound to something other than `f32`, a widget with no
accessible name. Misspell `.volume` and the build stops with:

```text
col > row[0]: state missing_field.State has no field 'volum'
```

## Step 2: what the compiler builds

`Flat(spec)` numbers the nodes depth-first and stores the parent links as constant tables. The
index type is the smallest that fits. Thirteen nodes need four bits:

```zig
const F = lcgf.flatten.Flat(mixer);
try testing.expectEqual(13, F.node_count);
try testing.expectEqual(u4, F.Index);
```

`Signals(State, spec)` makes each field a signal. Which nodes a field touches is known at
compile time, so a setter is one store and one OR with a constant mask. The masks are split by
pass. A slider keeps its size when its value changes, so it only repaints. A label's text can
change its size, so it is laid out again:

```zig
rt.set(.volume, 0.9); // a slider keeps its size: repaint its row, lay out nothing
var d = rt.takeDirty();
try testing.expectEqual(0, d.layout);
try testing.expectEqual(0b0_0000_1000_0000, d.paint);
```

## Step 3: widgets are an enum

Every node with an id becomes a tag of a generated `Widget` enum. Handling input is a switch,
and a widget you forget to handle is a compile error:

```zig
const hit: E.Widget = .mute;
const label = switch (hit) { // a widget missing here is a compile error
    .mute => "mute",
    .volume, .pan => "slider",
};
```

Add a widget to the spec and the compiler lists every switch that must handle it.

## Step 4: run frames

`ComptimeUi(State, spec, theme)` puts it together. Its buffer is inside the struct, sized by the
compiler:

```zig
const Ui = w.ComptimeUi(Toolbar, toolbar, th);
var ui: Ui = .{}; // the buffer is inside: no allocator, sized by the compiler
```

Each frame you pass an `Input`. Checkboxes and sliders have already written their fields when
`frame` returns. A button's click comes back as an event:

```zig
out = ui.frame(&in, .{}); // a click is a press and a release over the widget
if (out.event) |e| switch (e) {
    .reset => resets += 1, // a button's click comes back to the caller
    .wire, .exposure => {}, // checkboxes and sliders have already written their field
};
const draw = out.draw; // hand it to a renderer
```

A component is a function that returns a `Spec`. Pass it the ids as comptime parameters when
you use it twice.

## Which front end to use

| Your screen | Use |
|---|---|
| Structure known when you write the code (settings, toolbars, device panels) | comptime |
| Structure comes from data (documents, lists of unknown length, plugins) | runtime |
| A fixed frame around open-ended content | comptime page with a runtime region (`ct_interop`) |

The comptime front end trades flexibility for size and checks. A 32-node settings page takes
672 bytes of retained columns, against 18,304 bytes for a runtime tree of exact capacity. Its
limits are real: changing the UI means recompiling, and compile time grows with the spec
(about 32 ms to rebuild a 1,000-node spec, 261 ms at 10,000 nodes, on the project's test
machine).

{: .tip }
Every check moved to compile time is a bug that cannot reach a user, and every table moved to
`.rodata` is RAM a microcontroller keeps. The runtime front end stays for everything whose shape
is only known at run time.

## Check yourself

<details markdown="1">
<summary>You change the mixer's volume. Which passes run?</summary>

Paint only, for the slider's row. Its size cannot change, so its layout mask is empty.
</details>

<details markdown="1">
<summary>Why is <code>F.Index</code> a <code>u4</code>?</summary>

The spec has 13 nodes. The compiler picks the smallest integer that indexes all of them.
</details>

<details markdown="1">
<summary>Your screen shows a list of files from disk. Which front end?</summary>

Runtime, or a comptime page with a runtime region for the list. The list's length is unknown
when you compile.
</details>

Next: [5. What LCGF picks for you](choices.md).
