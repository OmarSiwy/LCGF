---
title: 3. Sizing memory
nav_order: 4
---

# Sizing memory

You will learn how LCGF decides how much memory a UI takes, how to size it for your app and
what happens when a frame needs more than you gave it.

Before this: [lesson 2](runtime.md).

![Limits go through requiredBytes at compile time into one static buffer, which Context.init carves into columns](assets/diagrams/sizing.excalidraw.svg)

## One buffer, computed by the compiler

LCGF never calls an allocator. Every capacity is a field of `Limits`, and
`Context.requiredBytes(limits)` returns the exact bytes those capacities take. It runs at
compile time, so the buffer can be a static array:

```zig
const Context = lcgf.context.Context;
const limits: lcgf.context.Limits = .{ .nodes = 256, .texts = 64, .customs = 4 };
var buffer: [Context.requiredBytes(limits)]u8 align(lcgf.mem.column_align) = undefined;
```

`Context.init(&buffer, limits)` carves every column out of that buffer once. The `align` puts
each column on a 64-byte cache line, so the SIMD passes load whole vectors. Forget it and the
call is a compile error. A buffer that is too short is `error.BufferTooSmall`.

## What the limits count

| Field | Default | Counts |
|---|---:|---|
| `nodes` | 4096 | nodes in one frame |
| `texts` | 1024 | text runs in one frame |
| `strings` | 65536 | bytes of text in one frame |
| `customs` | 64 | rectangles you draw yourself |
| `anims`, `tweens` | 256, 128 | springs and tweens alive at once |
| `signals` | 256 | signals (`Cell`, `Derived`) |
| `memos` | 128 | subtrees remembered by `reuse` |
| `depth` | 64 | deepest nesting of open nodes |
| `timers`, `flips` | 32, 64 | timers, and nodes animating their layout |

The cost is linear. Each node of capacity costs 1,005 bytes, checked by a test:

```zig
const small = Context.requiredBytes(.{ .nodes = 4096 });
const large = Context.requiredBytes(.{ .nodes = 8192 });
try testing.expectEqual(1005 * 4096, large - small); // 1005 bytes per node
```

Most of that is two copies of the tree: this frame's, and last frame's for hit testing and
`reuse`. At the defaults the buffer is 4,118,144 bytes.

`lcgf_app` makes this buffer for you from `Options.limits`, which defaults to 1,024 nodes and
256 text runs. Pass your own when your UI is bigger:
`lcgf_app.run(App, &app, init, .{ .limits = .{ .nodes = 4096, .texts = 1024 } })`.

## When a frame needs more

Running out is not a crash. LCGF stops adding to the full column, writes nothing out of bounds
and reports it in the frame's `Output.status`:

```zig
var f = ctx.begin(&in);
for (0..10) |i| _ = f.leaf(lcgf.types.Id.from("cell").with(@intCast(i)), .{ .size = .{ .px(8), .px(8) } });
const out = f.end(.{});
// Ten leaves, room for four: the frame is short and says why.
try testing.expect(out.status.nodes);
try testing.expect(!out.status.ok());
```

Check `out.status.ok()` in a debug build or a test. A false value names the limit to raise.

{: .tip }
A fixed buffer makes the worst case visible before you ship. The program cannot grow past what
you measured, and it runs on a microcontroller with no heap the same way it runs on a desktop.

## How to pick the numbers

1. Size for the largest frame the user can see, not the largest data set. A list of 100,000
   rows only builds the rows on screen (`widgets_vlist`).
2. Start from the defaults, run your heaviest screen and read `out.status`.
3. Lower the limits until the buffer fits your target, and keep a test that builds that screen
   and asserts `status.ok()`.

## The comptime front end sizes itself

A UI fixed at compile time ([lesson 4](comptime.md)) has no limits to pick. The compiler counts
the nodes and picks the smallest integer type that holds an index or a bit per node. The
13-node mixer of that lesson keeps its state and dirty masks in 40 bytes:

```zig
const S = lcgf.signals.Signals(Mixer, mixer);
try testing.expectEqual(32, @sizeOf(Mixer));
try testing.expectEqual(u13, S.Mask); // 13 nodes, one bit each
try testing.expectEqual(40, @sizeOf(S.Runtime)); // the state, two masks, padding
```

The structure itself lives in read-only tables in the binary, not in RAM.

## Check yourself

<details markdown="1">
<summary>You raise <code>nodes</code> from 1,024 to 2,048. How much bigger is the buffer?</summary>

About 1,024 × 1,005 bytes, roughly 1 MB.
</details>

<details markdown="1">
<summary>A frame shows only half a list and nothing crashed. Where do you look?</summary>

`out.status`. One of its flags (`nodes`, `texts`, `strings`, ...) is set and names the limit
that ran out.
</details>

<details markdown="1">
<summary>Why can the buffer be a global <code>var</code> instead of heap memory?</summary>

`requiredBytes` is evaluated at compile time, so its result is a constant array length.
</details>

Next: [4. A UI fixed at compile time](comptime.md).
