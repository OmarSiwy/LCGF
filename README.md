<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/assets/banner-dark.svg">
    <img alt="LCGF: Lightweight Comptime Graphics Framework" src=".github/assets/banner-light.svg" width="680">
  </picture>
</p>

<p align="center">
  <a href="https://github.com/OmarSiwy/LCGF/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/OmarSiwy/LCGF/actions/workflows/ci.yml/badge.svg"></a>
  <a href="https://github.com/OmarSiwy/LCGF/releases/tag/v0.3.0"><img alt="Release v0.3.0" src="https://img.shields.io/badge/release-v0.3.0-5A8CFF"></a>
  <a href="LICENSE"><img alt="MIT licence" src="https://img.shields.io/badge/licence-MIT-informational"></a>
</p>

A GUI framework for Zig. One layout, interaction and draw-list core under two front ends: a runtime one you build each frame, and a comptime one whose tree the compiler fixes.

- **You own the memory.** Every capacity is a field you size. The core takes no allocator and touches no OS.
- **Idle costs nothing.** A frame in which nothing changed is not built.
- **One draw list, any renderer.** Vulkan, Metal, Direct3D 12, WebGPU and GLES, a software renderer for every desktop, and microcontrollers.

**Status:** pre-1.0. The latest version is **v0.3.0** (2026-11-29). APIs change between minor versions, and the [changelog](CHANGELOG.md) lists each break with its migration.

## Install

```sh
zig fetch --save https://github.com/OmarSiwy/LCGF/archive/refs/tags/v0.3.0.tar.gz
```

```zig
// build.zig
const dep = b.dependency("lcgf", .{ .target = target, .optimize = optimize });
const exe = lcgf.addApp(b, dep, .{ .name = "app", .root_source_file = b.path("main.zig"), .target = target, .optimize = optimize });
```

It needs the Zig build pinned in `build.zig.zon` (`0.18.0-dev.1151+8dfb7a7cc`). The full file is [examples/app/build.zig](examples/app/build.zig).

## A window

`lcgf_app.run` opens a window and uses the GPU where there is one, falling back to software by itself (abridged from [examples/app/main.zig](examples/app/main.zig)):

```zig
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

A host that runs its own loop calls `ctx.begin(&in)`, builds, then calls `f.end(.{})` and hands `out.draw` to a renderer ([runtime guide](docs/guide/runtime.md)). The comptime front end holds its state in a struct and its tree in a spec, `ComptimeUi(State, spec, theme)`, and returns the same draw list ([comptime guide](docs/guide/comptime.md)).

## Performance

CI measures LCGF and eleven other toolkits in one job on every push. These numbers are from the v0.3.0 commit (Intel Xeon 6975P-C, every harness pinned to one CPU), as the median µs per frame of 3,000 polls:

| | LCGF | microui | Nuklear | Dear ImGui | Clay | egui |
|---|---:|---:|---:|---:|---:|---:|
| List | 6.9 | **4.2** | 5.8 | 9.4 | 21.8 | 230.0 |
| Springs | 27.5 | **15.5** | 27.2 | 50.9 | 118.9 | 282.1 |
| Resize | **22.8** | 22.9 | 56.2 | 94.2 | 31.8 | 270.9 |
| First frame (ms) | 0.271 | 0.283 | **0.244** | 1.026 | 0.289 | 2.527 |
| Idle memory (KiB) | **416** | 436 | **416** | 3,772 | 424 | 7,152 |

microui and Nuklear are immediate-mode toolkits without a layout engine, and microui builds list and springs faster. LCGF is also slower to resize a window to verified pixels (9.7 against about 6.5 ms). The [full comparison](https://github.com/OmarSiwy/LCGF/blob/benchmark-results/README.md) covers all twelve toolkits, frame by frame, and the [methodology](docs/perf/vs.md) says what each harness's frame contains.

## Documentation

- [Examples](examples/README.md): sample applications to run or copy.
- Guides: [runtime](docs/guide/runtime.md), [comptime](docs/guide/comptime.md), [text](docs/guide/text.md), [renderers and platforms](docs/guide/backends.md), [compile errors](docs/guide/errors.md).
- [API index](docs/api/API.md) and [design](docs/DESIGN.md).
- [Changelog](CHANGELOG.md) and [compatibility policy](docs/release/compatibility.md).
- Contributing: [CONTRIBUTING.md](CONTRIBUTING.md), and [AGENTS.md](AGENTS.md) for the build commands (`zig build precommit` before a commit).

## Licence

MIT ([LICENSE](LICENSE)). The dependencies' licences are in [docs/release/licenses.md](docs/release/licenses.md).
