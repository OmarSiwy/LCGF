# Working on LCGF

Use the Zig pinned in `flake.nix` (`nix develop`; `zig version` must match). Read the docs site in `docs/`
(lesson 6 is the architecture) and run `ci/zigcheck.py` for verified compiler behavior before changing code.

## Rules for the code

- Keep the core's columns, integer indices, SIMD over padded columns and caller-owned memory. Keep OS, allocator
  and GPU dependencies out of Tier 0.
- Follow `CONTRIBUTING.md` when changing the implementation.
- Preserve observable behavior. Verify a change on the normal production entry points.
- Report every measurement with the workload and conditions that produced it (optimize mode, CPU target, input,
  machine, Zig version).

## Which build to use

Run from the repository root inside `nix develop`. Debug builds are for editing; ReleaseFast and ReleaseSafe are
for numbers and gates, so a Debug time is never a performance result.

| Situation | Command | What it costs |
|---|---|---|
| Quick type check after any edit | `zig build check` | analysis only, no codegen |
| Editing one area | `zig build test-<core\|layout\|draw\|text\|widgets\|runtime\|render\|shell\|comptime\|theme\|app>` | that area's tests in Debug; about 4.5 s after a widget edit, against 25 s for `test` |
| One test by name | `zig build test -Dtest-filter=NAME` (also works on `test-<area>`) | the whole binary compiles, only matching tests run |
| Tight loop while editing | `zig build test-<area> --watch -fincremental --debounce 100` | in-process incremental; keep it out of CI and out of any gate |
| Before a commit | `zig build precommit` (check, test, lint with fmt) | Debug test compile plus about 5 s of lint |
| Hot-path change | `ci/run.sh census-src` after `precommit` | ReleaseFast object for `x86_64_v3`, compared with `bench/census/baseline-src.json` |
| Release gates | `ci/run.sh release`, then the rest of `ci/run.sh all` | very long; run one at a time |
| Goldens | `nix develop .#golden -c ci/run.sh widget-golden`, `draw-golden` or `vk`; `ci/run.sh sw-golden` | the golden shell carries the GPU tools |
| One CI job | `ci/run.sh <job>` (`ci/run.sh --matrix` lists them) | what `ci/jobs/<job>.sh` says |
| Docs pages or `docs/examples/` changed | `zig build docs` | compiles and runs every page's examples, checks every code block and error message |
| Benchmark | `zig build bench -Doptimize=ReleaseFast -Dcpu=<baseline>` (also `swbench`, `size`, `gates-latency`) | report the minimum of runs with the workload |

`bench/gates/` holds the release gates and their recorded numbers.

## The machine rule

One build at a time. The machine is shared and a Debug `lcgf` test binary is about 600 MB, with the compiler
holding several times that while linking.

1. Check `free -g` shows 6 GB free and `pgrep -a zig` shows no other `zig`; otherwise wait.
2. Build with `-j2` when other agents are active. Reduce the work (`check`, an area step) instead of relying on
   `--maxrss` to avoid an out-of-memory kill.
3. Give each worktree its own cache (the default `.zig-cache`, or `/tmp/lcgf-<branch>`) and remove it when the
   branch merges.
4. Prune after a work session with `ci/gc.sh --dry-run`, read what it would remove, then `ci/gc.sh`. Every edit
   leaves a new 600 MB test binary, so check `du -sh .zig-cache` before a long task.
5. Dependencies are fetched on demand into `zig-pkg/`. Delete what a task did not need rather than running
   `zig build --fetch` (about 1.4 GB).

## Gates

- **Before a commit** (`CONTRIBUTING.md`): `zig build precommit`, plus `ci/run.sh census-src` when the change
  touches a hot path. Every commit builds and passes.
- **Before a release**: `ci/run.sh release`, then the rest of `ci/run.sh all`, plus the platform jobs a change
  touched (`app`, `x11`, `wayland`, `windows`, `macos`). Gate numbers and targets live in `bench/gates/`.
- **CI** runs each `ci/jobs/<name>.sh` through `ci/run.sh <name>`. A dev flag (`--watch`, `-fincremental`)
  never appears in a job file.
