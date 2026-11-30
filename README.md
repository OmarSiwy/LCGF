# LCGF (Lightweight Comptime Graphics Framework)

A Zig GUI framework with runtime and comptime front ends over shared layout, interaction and draw-list data. The application owns its buffers, frame loop and graphics resources, or hands them to the window layer, `lcgf_app`. Every capacity is a field you size, and a frame in which nothing changed does no work.

## Status

Pre-1.0: the API changes between minor versions, with migration notes in the [changelog](CHANGELOG.md) and the rules in the [compatibility policy](docs/release/compatibility.md). The latest version is **v0.3.0** (2026-11-29): audit fixes, a consolidated widget API and a faster build system. [What changed](CHANGELOG.md)

- Platforms: Linux (Wayland, X11, Vulkan), macOS (Metal), Windows (Direct3D 12), a software window on every desktop, web on wasm32, and microcontrollers through the software renderer. The Metal path compiles and links but has not run on a Mac; the Windows path is tested under Wine ([design](docs/DESIGN.md)).
- Compiler: the Zig development build named in `build.zig.zon` (`0.18.0-dev.1151+8dfb7a7cc`).
- Licence: MIT ([LICENSE](LICENSE)); [dependency licences](docs/release/licenses.md).

## Install

```sh
zig fetch --save https://github.com/OmarSiwy/LCGF/archive/refs/tags/v0.3.0.tar.gz
```

Then `build.zig` takes LCGF as a dependency and calls `lcgf.addApp` ([examples/app/build.zig](examples/app/build.zig)); `-Drender` stays at its default. [Package options](docs/release/package.md)

```zig
const std = @import("std");
const lcgf = @import("lcgf");

/// The hello window as a package of its own: what an application's build.zig is. LCGF is the
/// dependency, with its render back end left at the default, and `addApp` gives the
/// executable `lcgf` and `lcgf_app`.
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
    // ci/run.sh examples runs `install test` in every example; ci/run.sh app runs the window.
    b.step("test", "Build the application").dependOn(&exe.step);
}
```

## A runtime page

To write a desktop application, call `lcgf_app.run` from `main`. It draws on the GPU where it has a window for it and falls back to software by itself, so the code names no back end. This is [examples/app/main.zig](examples/app/main.zig):

```zig
const std = @import("std");
const lcgf = @import("lcgf");
const lcgf_app = @import("lcgf_app");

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

A host that owns its loop builds a frame itself and ends it with `f.end(.{ ... })`, which takes named options (from the [runtime guide](docs/guide/runtime.md)):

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

[A window in one call](docs/guide/runtime.md#a-window-in-one-call) · [examples/surface](examples/surface/main.zig) for your own GPU drawing.

## A comptime page

The comptime front end fixes the tree when you compile: the state is a struct, the spec a tree of builders, and `ComptimeUi` holds its own buffer, sized by the compiler. From the [comptime guide](docs/guide/comptime.md):

```zig
const lcgf = @import("lcgf");
const Input = lcgf.input.Input;
const s = lcgf.spec;
const w = lcgf.widgets_base;
const checkbox_zig = lcgf.widgets_checkbox;
const slider_zig = lcgf.widgets_slider;
const th: w.Theme = .default;

const button_zig = lcgf.widgets_button;

const Toolbar = struct {
    reset_text: []const u8 = "Reset",
    wireframe: bool = false,
    wire_text: []const u8 = "Wireframe",
    exposure: f32 = 0.25,
};

const toolbar = s.row(.{ .gap = 8 }, .{
    button_zig.ct.button(th, .reset, .reset_text),
    checkbox_zig.ct.checkbox(th, .wire, .wireframe, .wire_text),
    slider_zig.ct.slider(th, .exposure, .exposure, .{ .lo = 0, .hi = 1 }),
});

const Ui = w.ComptimeUi(Toolbar, toolbar, th);
var ui: Ui = .{}; // the buffer is inside: no allocator, sized by the compiler

var in: Input = .{ .viewport = .{ 400, 100 } };
var out = ui.frame(&in, .{});
in.pointer = .{ 5, 5 }; // over the button, which is the first child of the row
in.buttons.left = true;
out = ui.frame(&in, .{}); // input is judged against the last frame's rects
in.buttons.left = false;
out = ui.frame(&in, .{}); // a click is a press and a release over the widget
if (out.event) |e| switch (e) {
    .reset => resets += 1, // a button's click comes back to the caller
    .wire, .exposure => {}, // checkboxes and sliders have already written their field
};
const draw = out.draw; // hand it to a renderer
```

`out.draw` is the same `DrawList` the runtime front end produces, so every renderer takes it.

## Performance

Numbers below are copied with their conditions; the sources say how to reproduce them. Where LCGF is not the fastest, the table says so.

### Against other GUI frameworks (gate run recorded 2026-11-16)

CI measures LCGF and eleven alternatives on one Linux runner and publishes every result, including losses: [latest comparison](https://github.com/OmarSiwy/LCGF/blob/benchmark-results/README.md) · [raw data](https://github.com/OmarSiwy/LCGF/blob/benchmark-results/measurements.json). The table is the run of the release gates recorded on 2026-11-16, before the November 27 layout and paint work: it is not the v0.3.0 code ([bench/gates/README.md](bench/gates/README.md)): every framework in one `ci/run.sh gates-vs` run on one machine (32 CPUs, Linux, no GPU), pinned to the same CPU. Frame CPU time is the median of 3,000 frames per scene, median of 5 runs; the lowest of each row is the best. What a frame contains in each harness is in [docs/perf/vs.md](docs/perf/vs.md): the harnesses end at different stages, and Qt Quick, Slint and LVGL include rasterisation.

| | LCGF | Clay | egui | Iced | Dear ImGui | LVGL | Qt Quick | Slint |
|---|---|---|---|---|---|---|---|---|
| Frame, form (median µs) | **0.1** | 28.6 | 215.9 | 21.3 | 15.7 | 0.7 | 116.4 | 46.2 |
| Frame, list (median µs) | 11.6 | 23.6 | 236.1 | 217.1 | **11.0** | 798.7 | 206.2 | 2,234.4 |
| Frame, text (median µs) | **0.1** | 34.2 | 129.3 | 20.0 | 89.4 | 1.0 | 215.2 | 31.6 |
| Frame, springs (median µs) | 74.6 | 121.0 | 316.9 | 161.1 | **52.6** | 3,253.4 | 12,267.4 | 5,285.2 |
| Frame, resize (median µs) | **16.7** | 34.3 | 282.6 | 142.2 | 90.7 | 1,967.7 | 322.7 | 2,623.2 |
| Time to first frame (ms) | 0.32 | **0.31** | 2.44 | 9.01 | 0.93 | 2.91 | 60.72 | 26.64 |

A poll in which nothing changed builds no frame, so the 0.1 µs medians of form and text are the cost of a poll that builds nothing: in the Capy run of [docs/perf/vs.md](docs/perf/vs.md), 908 of 3,000 form polls and 2 of 3,000 text polls built a frame. The comparison also covers GTK 4, Qt Widgets and Capy ([Capy beside GTK 4 and LCGF](docs/perf/vs.md#capy-beside-gtk-4-and-lcgf-on-one-machine)), a pixel-verified window resize ([docs/perf/RESULTS.md](docs/perf/RESULTS.md)) and the [capability matrix](docs/TARGETS.md).

Re-measured at v0.3.0 on one machine (AMD Ryzen 7 8700F, ReleaseFast with `-Dcpu=x86_64_v3`, the `bench/vs` harnesses, pinned to one core, 11 interleaved pairs):

- springs: LCGF 32.5 µs, Dear ImGui 78.8 µs (LCGF faster in 11 of 11 pairs);
- list: LCGF 8.6 µs, Dear ImGui 15.3 µs (11 of 11);
- resident after one idle frame: LCGF 368 KiB, Clay 376 KiB;
- first frame: level with Clay, within noise.

The frames do not contain the same work: Dear ImGui emits 8 anti-aliased vertices per springs bar and builds glyph vertices on list, which LCGF does not ([docs/perf/vs.md](docs/perf/vs.md)). CI re-measures every framework on each push to main and publishes the result (the links above).

### Binary size and memory

| | LCGF | Clay | egui | Iced | Dear ImGui | LVGL | Qt Quick | Slint |
|---|---|---|---|---|---|---|---|---|
| Resident after one idle frame (KiB) | 436 | **420** | 6,632 | 6,152 | 3,904 | 3,496 | 70,712 | 15,008 |

Same run and conditions as above: VmRSS after the idle scene's first frame, median of 5; GPU driver memory is not included because no harness opens a device. [bench/gates/README.md](bench/gates/README.md)

- Binary size, recorded gates at v0.3.0 (`zig build size -Dtarget=x86_64-linux -Dcpu=x86_64_v3`; text + rodata + data, then bss): the golden-dump example 102,903 B loaded and 1,551,312 B bss; the bench harness 522,134 B loaded and 11,558,796 B bss. The bench harness's static buffers are sized for 8,192 nodes, so these are upper bounds, not a footprint. [bench/gates/README.md](bench/gates/README.md)
- Embedded demos: the Cortex-M7 demo takes 67,020 B of flash (limit 70 KiB) and the RV32IMAC demo 106,628 B (limit 110 KiB); static RAM is 26,740 B, and `-Dno-float` builds take 30,638 and 30,834 B.
- Memory per node: `Context.requiredBytes` measures 1005 bytes per node of capacity, and `Look` and the GPU `Quad` stay at 32 and 136 bytes. [docs/perf/bytes.md](docs/perf/bytes.md)
- Loaded bytes against Capy and GTK 4 on one 2-core VM: LCGF 63,666 B (ReleaseSmall) and 380 KiB resident after one frame, Capy 377,098 B (ReleaseFast, GTK shared) and 100,800 KiB, GTK 4 22,671 B (GTK shared) and 101,360 KiB. [docs/perf/vs.md](docs/perf/vs.md)

### v0.3.0 against v0.2.0

AMD Ryzen 7 8700F, Linux 7.0.10, Zig 0.18.0-dev.1151+8dfb7a7cc, ReleaseFast, benchmark pinned to one core, interleaved before/after pairs, against `cacfa428` (v0.2.0); medians of 3,000 frames (`bench`) or 200 (`app-text-bench`).

| Frame | v0.2.0 | v0.3.0 | Median paired change | Pairs faster in v0.3.0 |
|---|---:|---:|---:|---:|
| 1,000 cards under `Frame.reuse` (`reuse1000`) | 369.9 µs | 268.2 µs | −99.5 µs | 12 of 12 |
| 100 cards under `Frame.reuse` (`reuse100`) | | | −0.6 µs | 20 of 21 |
| One styled text leaf (`f.textSpans`, TEXT-7) | 699.3 µs | 52.3 µs | −647.1 µs | 12 of 12 |
| list | 7.15 µs | 7.10 µs | 0.0 µs | level |
| springs | 39.9 µs | 39.8 µs | within noise | level |
| resize | 12.8 µs | 12.1 µs | within noise | level |
| form (221 nodes in both, same scene files) | | | −0.3 µs | 14 of 15 |
| rows (4,291 nodes in both, same scene files) | | | −7.6 µs | 14 of 15 |
| springs on an AVX-512 host (8-lane cap, native build) | | | −5.1 µs | 20 of 21 |

`reuse100` was measured with 16 lanes after the scan-or-search fix. Bundled bitmap text in the software back end costs 0.76 ms against 0.45 ms for 9,530 glyphs, the price of drawing it correctly. [docs/perf/RESULTS.md](docs/perf/RESULTS.md)

Reproduce with [docs/guide/perf.md](docs/guide/perf.md) and [docs/CHECKS.md](docs/CHECKS.md).

## Documentation

| To | Start here |
|---|---|
| Run or copy a standalone sample application | [Example projects](examples/README.md) |
| Add the package and select a renderer | [Package options](docs/release/package.md) |
| Build a UI | [Runtime guide](docs/guide/runtime.md), [comptime guide](docs/guide/comptime.md) |
| Integrate a renderer, platform or custom drawing | [Backends](docs/guide/backends.md), [porting](docs/guide/porting.md), [custom rendering](docs/guide/custom.md), [your own pixels in an `lcgf_app` window](docs/guide/surface.md) |
| Work with text or diagnose a compile error | [Text guide](docs/guide/text.md), [compiler errors](docs/guide/errors.md) |
| Look up a declaration | [Public API index](docs/api/API.md), [ownership and API review](docs/release/api-review.md) |
| Compare frameworks | [Latest twelve-framework CI results](https://github.com/OmarSiwy/LCGF/blob/benchmark-results/README.md), [workloads and methodology](docs/perf/vs.md), [historical results](docs/perf/RESULTS.md), [capability matrix](docs/TARGETS.md) |
| Reproduce performance and footprint measurements | [Performance guide](docs/guide/perf.md), [CI checks](docs/CHECKS.md) |
| Find release information | [Changelog](CHANGELOG.md), [compatibility policy](docs/release/compatibility.md), [dependency licences](docs/release/licenses.md) |
| Use the comprehensive styling branch | [Implementation guide and rendered gallery](docs/styling/README.md), [coverage and profiles](docs/styling/coverage.md), [validation](docs/styling/validation.md) |
| Review the research baseline and API constraints | [Comprehensive styling research](docs/research/styling/README.md), [capability inventory](docs/research/styling/inventory.md) |

Use `nix develop -c zig build test` to run the framework tests and `nix develop -c zig build docs` to regenerate the declaration index and verify the guides. Run `nix develop -c zig build embedded-sim` to replay the counter on the simulated SPI board.

## What is here

| Path | What it is |
|---|---|
| `AGENTS.md` | Repository conventions and the build and verification commands. |
| `docs/ZIG_0_17_1.md` | What changed in Zig, verified on the compiler. The single most useful file for an agent. |
| `docs/DESIGN.md` | Architecture, the four rules, the tiers up to the window layer, and the settled decisions. |
| `docs/CHECKS.md` | How to repeat every measurement, with the recorded output. |
| `docs/TARGETS.md`, `GATES.md`, `DEPENDENCIES.md`, `REFERENCES.md` | Framework targets, release gates, dependencies and implementation references. |
| `ci/zigcheck.py` | 70 compile checks behind the Zig notes. Run it on your machine first. |
| `.claude/skills/` | The two design guides the API follows (system API design, data-oriented design). |

## Build and verify

From the repository root with the pinned toolchain: `nix develop -c zig build precommit` before a commit, `nix develop -c zig build check` for a quick type check. The platform and renderer jobs run through `ci/run.sh`. [Verification commands](docs/CHECKS.md) · [Contributing](CONTRIBUTING.md) · [AGENTS.md](AGENTS.md)
