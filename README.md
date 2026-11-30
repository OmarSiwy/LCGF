<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/assets/fox-banner-dark.svg">
    <img alt="LCGF: Lightweight Comptime Graphics Framework" src=".github/assets/fox-banner-light.svg" width="680">
  </picture>
</p>

<p align="center">
  <a href="https://github.com/OmarSiwy/LCGF/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/OmarSiwy/LCGF/actions/workflows/ci.yml/badge.svg"></a>
  <a href="https://github.com/OmarSiwy/LCGF/releases/tag/v0.3.3"><img alt="Release v0.3.3" src="https://img.shields.io/badge/release-v0.3.3-5A8CFF"></a>
  <a href="LICENSE"><img alt="MIT licence" src="https://img.shields.io/badge/licence-MIT-informational"></a>
</p>

A GUI framework for Zig. One layout, interaction and draw-list core under two front ends: a runtime one you build each frame, and a comptime one whose tree the compiler fixes.

- **You own the memory.** Every capacity is a field you size. The core takes no allocator and touches no OS.
- **Idle costs nothing.** A frame in which nothing changed is not built.
- **One draw list, any renderer.** Vulkan, Metal, Direct3D 12, WebGPU and GLES, a software renderer for every desktop, and microcontrollers.

**Status:** pre-1.0. The latest version is **v0.3.3** (2026-11-30). APIs change between minor versions, and the [changelog](CHANGELOG.md) lists each break with its migration.

## Quick start

You need the Zig build pinned in LCGF's `build.zig.zon` (`0.18.0-dev.1151+8dfb7a7cc`).

**1. Add LCGF to your `build.zig.zon`:**

```sh
zig fetch --save https://github.com/OmarSiwy/LCGF/archive/refs/tags/v0.3.3.tar.gz
```

That adds an `.lcgf` entry, with its hash, under `.dependencies`.

**2. Build an application with it, in `build.zig`:**

```zig
const std = @import("std");
const lcgf = @import("lcgf");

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
}
```

**3. Write the window, in `main.zig`.** `lcgf_app.run` uses the GPU where there is one and falls back to software by itself:

```zig
const std = @import("std");
const lcgf = @import("lcgf");
const lcgf_app = @import("lcgf_app");

const App = struct {
    theme: lcgf.widgets_base.Theme = .default,
    waves: u32 = 0,
    volume: f32 = 0.5,

    pub fn build(app: *App, f: *lcgf.frame.Frame, _: *const lcgf.shell_iface.Events) void {
        const th = &app.theme;
        _ = f.open(.from("panel"), .{ .pad = @splat(16), .gap = 8, .fill = th.panel, .radius = th.radius });
        const ui = lcgf.widgets.on(f, th);
        _ = ui.label("Hello, window");
        if (ui.button(.wave, .{ .label = "Wave" }).clicked) app.waves += 1;
        _ = ui.text("Waved {d} times", .{app.waves});
        _ = ui.slider(.volume, &app.volume, .{ .lo = 0, .hi = 1 });
        f.close();
    }
};

pub fn main(init: std.process.Init) !void {
    var app: App = .{};
    try lcgf_app.run(App, &app, init, .{ .title = "Hello", .size = .{ 480, 320 } });
}
```

**4. Run it:**

```sh
zig build run
```

[examples/app](examples/app) is this project, ready to copy.

## Performance

CI measures LCGF and eleven other toolkits in one job on every push. These numbers are from the v0.3.0 commit (Intel Xeon 6975P-C, every harness pinned to one CPU), as the median µs per frame of 3,000 polls:

| | LCGF | microui | Nuklear | Dear ImGui | Clay | egui |
|---|---:|---:|---:|---:|---:|---:|
| List | 6.9 | **4.2** | 5.8 | 9.4 | 21.8 | 230.0 |
| Springs | 27.5 | **15.5** | 27.2 | 50.9 | 118.9 | 282.1 |
| Resize | **22.8** | 22.9 | 56.2 | 94.2 | 31.8 | 270.9 |
| First frame (ms) | 0.271 | 0.283 | **0.244** | 1.026 | 0.289 | 2.527 |
| Idle memory (KiB) | **416** | 436 | **416** | 3,772 | 424 | 7,152 |

microui and Nuklear are immediate-mode toolkits without a layout engine, and microui builds list and springs faster. LCGF is also slower to resize a window to verified pixels (9.7 against about 6.5 ms). The [full comparison](https://github.com/OmarSiwy/LCGF/blob/benchmark-results/README.md) covers all twelve toolkits, frame by frame, and each harness in [bench/vs](bench/vs) says what its frame contains.

## Documentation

The documentation site, **[omarsiwy.github.io/LCGF](https://omarsiwy.github.io/LCGF/)**, is a course in eight short lessons:
[first window](https://omarsiwy.github.io/LCGF/first-window.html),
[a UI built at run time](https://omarsiwy.github.io/LCGF/runtime.html),
[sizing memory](https://omarsiwy.github.io/LCGF/sizing.html),
[a UI fixed at compile time](https://omarsiwy.github.io/LCGF/comptime.html),
[what LCGF picks for you](https://omarsiwy.github.io/LCGF/choices.html),
[architecture](https://omarsiwy.github.io/LCGF/architecture.html),
[drawing your own content](https://omarsiwy.github.io/LCGF/own-drawing.html) and
[owning the loop](https://omarsiwy.github.io/LCGF/own-loop.html).
Reference: [compile errors](https://omarsiwy.github.io/LCGF/errors.html) and the [API index](https://omarsiwy.github.io/LCGF/api.html).

- [Examples](examples/README.md): sample applications to run or copy.
- [Changelog](CHANGELOG.md): what changed in each release, and how to migrate.
- [Contributing](CONTRIBUTING.md), and [AGENTS.md](AGENTS.md) for the build commands (`zig build precommit` before a commit).

## Licence

MIT ([LICENSE](LICENSE)).
