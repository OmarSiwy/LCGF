# Changelog

## Unreleased

### New

- The window says once in the log which back end it draws with, and why it passed a faster one over: `info(lcgf_app): GPU window on Wayland: NVIDIA GeForce RTX 3070`, or `no GPU window on Wayland: NoLoader` and `software window on Wayland`. Before, a program that fell back to the CPU gave no sign of it.
- `Frame.setCanvas(node, shapes, options)` gives a canvas node of this frame another camera, palette, ranges or batch than `Frame.canvas` did: a pan or a zoom built from the input the node itself answered is in that frame, not one refresh behind the hand. `Frame.canvas` calls it. Test "audit: a canvas node whose camera changes".
- A shell may have `ready` (src/shell/iface.zig): the loop waits there for the display before it reads the input. The Wayland shell waits for the frame callback, the X11 shell for a refresh of the display's rate.
- An application titles its window: `f.ctx.platform.title = "amp.txt"` in `build` (what the window shows now, each frame or when it changes), and the X11, Wayland, Win32, macOS and web shells give it to the window when it is another one (`context.Title`). Before, a window kept the title it was opened with, so two windows of one application could not be told apart in a task bar. Test "x11: the title the frame names is the window's, until another one".
- An application ends its own window: `f.ctx.platform.close = true` in `build` (its Quit command, say), and `lcgf_app.run` and `shell_iface.run` return after that frame. Before, only the window's own close button ended them.
- An App with `pub fn closing(*App) bool` is asked before the user's close ends the window; false keeps it open and builds a frame at once, to ask about unsaved work. A shell takes the request back with the optional `keepOpen` (src/shell/iface.zig); X11, Wayland, Win32 and macOS have it. A host with a loop of its own may call it too. An App without `closing` closes as before. Test "loop: a close the application refuses builds a frame at once; its own ends the loop".

### Changed

Measured in ReleaseSafe on a Ryzen 9 3950X, in a 1920 x 1080 window of a headless sway at 60 Hz, with a pointer that reports 1,000 times a second, on Schemify with 4,096 transistors open.

- The software windows on Wayland and X11 build one frame a refresh. They built one for every pointer event, and drew most of them for nobody: hovering for 2 s took 3,542 frames and 738 ms of CPU, now 123 and 23 ms. A frame that itself takes longer than a refresh does not wait for the next one as well. Test "wayland: one frame a refresh, and none for a frame that changes nothing".
- The answer to a click or a key is shown when it is whole. A frame often owes another at once (the settle frame, a `Wake` posted because what the click changed is laid out in the next frame), and each was shown a refresh after the one before. Up to four are now built one after the other and shown as one (`lcgf_app.Chain`), on the GPU windows and the software ones. The window opens with its first frames shown as one too. Frames that no click or key asked for are each shown, as before. A frame not shown uploads nothing: an application that calls `Instances.clearDirty` on its canvas rows, which is the window's to call after an upload, now draws stale rows on the GPU, and has to leave it out. Test "loop: the frames a key's answer takes are shown as one; others are each shown".
- A frame that changes no pixel sends the compositor none, on both Wayland windows: it asks for the next frame's turn and commits no buffer. The GPU copied the whole picture and the CPU waited for it, 1.7 to 5 ms.
- The software windows draw large repaints with up to eight threads (`sw.bands`, which no window used): panning took 23 ms a frame, now 6. A small repaint stays on one (`sw.Setup.draw`).
- `Frame.lastRect` looks first in the rows after its last answer: a frame that asks for its nodes in the order it builds them pays O(1) for each, not a scan of the tree. Test "lastRect: the same answer in any order, near its last one or far from it".
- A GPU window of an App with no `draw` does not reserve the memory only `draw` uses: 64 MB of the GPU's and 26 MB of the process's.

### Fixed

- Rows that came or went before others in the tree damaged everything after them: scrolling a list by a wheel notch redrew the window beside it. When two frames have different counts of nodes, damage compares the rows from both ends (src/draw/damage.zig, `splitOf`). And a node that paints nothing damages nothing: opening or closing a menu redrew the whole window for the transparent node that catches the clicks outside it. A wheel notch over a list beside a dense canvas took 30 ms in software, now 1; opening a menu 31 ms, now 2. Test "audit: rows that come and go before others damage what they covered, not what follows".
- `sw.bands.Pool.init` hit an `unreachable` in a safe build that links libc: its 256 KB stacks are smaller than that build's thread-local storage.
- A program drew on the CPU on a machine with a GPU when the Vulkan loader (libvulkan) was not where `dlopen` looks: NixOS keeps it out of every default path, and it is a package of its own elsewhere. `loader.Library.open` then opens the driver itself (src/render/vk/icd.zig): the manifests in `/run/opengl-driver/share/vulkan/icd.d`, `/etc/vulkan/icd.d`, `/usr/local/share/vulkan/icd.d` and `/usr/share/vulkan/icd.d`, the best device's driver by `device.pick`'s order. A machine with the loader is as before. Tests "driver: opened from its manifest, it makes an instance and has a device, with no loader" and "manifest: an absolute path, one relative to the manifest, a bare name, none".
- A click whose press and release arrived between two polls was lost: the held state never showed it. The first click on a window that was still starting, and any click during a slow frame, did nothing. A press followed by a move in one poll also landed where the pointer had gone, not where the button went down. The X11, Wayland, Win32, macOS and web shells now hand out the changes one step a poll, each at its place (`Input.Clicks`, src/core/input.zig), and do not sleep while more is owed; Android and iOS already did so for taps. A frame's input is the same as before when no button went both ways and the pointer did not move after it.
- A frame that kept more text runs than the frame before it (`lcgf.kept`, a text area that appears) panicked in a safe build: the search for last frame's run began past its end. Test "a frame that keeps more runs than the last one kept has nothing older to compare".
- A frame whose key events, typed text or wheel read the same as the frame before's was skipped, and the input with it: a held Backspace or arrow, a letter typed twice and a steady wheel lost every other step. `needsFrame` says yes whenever something was typed or turned. Test "needsFrame: the same key or wheel step twice in a row is two frames".

## 0.5.0 — 2026-12-03

[v0.5.0](https://github.com/OmarSiwy/LCGF/releases/tag/v0.5.0) ([v0.3.4...v0.5.0](https://github.com/OmarSiwy/LCGF/compare/v0.3.4...v0.5.0)): the kit's loop ids, integer sliders and disabled groups; a faster software renderer, text breaking, shaping and distance fields; four crashes fixed; and the contracts of the public API stated in its doc comments. No API breaks: `kit.slider` takes `value: anytype` instead of `*f32`, which every existing call still passes.

### New

- `widgets` (the kit, src/widgets/kit.zig) takes the forms zgui offers for loops, integers and disabled groups. An id may be a name with an index, `.{ .row, i }`, which is `Id.from("row").with(i)`, with no id stack to balance. `ui.slider` takes a pointer to any integer as well as a `*f32`. A drag rounds the integer to the nearest whole number, and on a range under 100 wide each arrow key moves it by one instead of a hundredth of the range, so a 0 to 10 slider is not stuck under the keys. Assistive technology reads the whole number too. `ui.disabled(off)` opens `base.disabled`'s group. A `*f32` slider and the other id forms are unchanged. Tests "kit: an integer slider moves in whole steps and reports the whole number", "kit: an unsigned slider clamps at its ends", "kit: a button in a disabled group takes no click", and `test idOf`.
- `zig build text-bench` (bench/micro/textbench.zig): the text passes over 4,480 bytes of Latin, CJK, Hangul, Arabic and emoji, in ns per byte, glyph or pixel, with a digest of the raster and distance images. bench/micro/drawpaths.zig (path building and SVG path data) and bench/micro/bandsbench.zig (the software renderer's band pool) are run as their headers say.

### Changed

Measured in ReleaseFast for `-Dcpu=x86_64_v3` with Zig 0.18.0-dev.1151+8dfb7a7cc on a shared 4-vCPU Xeon at 2.30 GHz, the fastest of many runs. Every fast path keeps its first version beside it and a test that the two agree; no pixel changes (`ci/run.sh sw-golden`, and the image digests of the text bench).

- Software renderer: a translucent span or rounded frame is masked once rather than per vector, `swbench`'s translucent scene from 3132 to 2430 µs (rounded 5% faster, bordered 4%). The band pool's atomics sit on their own cache lines: at 4 threads a band costs 28.5 ns instead of 46.6 (1,024 bands).
- Text: the line, word and script break iterators look each code point up once, 13.10 to 10.61, 5.20 to 4.92 and 3.22 to 2.52 ns per byte. Kerning reads each glyph's GDEF class once, 58.5 to 56.1 ns per glyph. `sdf.distances` computes each segment's direction and length once per call instead of once per pixel, 43.7 to 38.2 ns per pixel; its branch census baseline rises by the check and setup loop before the pixel loop.
- Draw: `Path.add` and SVG path data keep their counts in locals, 2.95 to 2.65 ns per verb and 2.38 to 2.01 ns per byte.
- Doc comments of the public API state what each function asserts, invalidates and leaves to its caller, and assertions check those preconditions in Debug and ReleaseSafe builds. A call that broke one was already wrong; it now stops at the assertion instead of misbehaving later. The perf_tidy baseline falls from 9,691 findings to 9,074.
- `datepicker.title` and `valueText` assert that their buffer holds `text_capacity` (32) bytes and the day is `first_day` (0001-01-01) or later; a release build given less writes empty text.

### Fixed

- A number field holding 1e24 or more, or less than about 1e-14, panicked: its text was longer than the 24-byte buffer. Those values are written in e notation. Test "format: a value whose decimal text is longer than the buffer is written in e notation".
- A decoration whose shadow spread, blur, offset or padding overflowed f32 panicked in `decoration.bounds` and `paint` ("attempt to unwrap error: InvalidGeometry"). Its insets are clamped to the finite range. Test "an inset, spread or blur that overflows f32 paints and bounds without failing".
- A scroll area given a NaN or infinite offset panicked while building its rows; it now reports the failure through `ui.fail` and builds them at offset 0.
- A date picker's title or value text for a buffer too short for it, or for a day before year 1, reached a `catch unreachable` or a negative year's cast (see Changed). Test `text_capacity`.
- tools/stylegen/stylegen.py writes its generated file's header as a `//!` module comment, as the committed file has it.

## 0.3.4 — 2026-11-30

[v0.3.4](https://github.com/OmarSiwy/LCGF/releases/tag/v0.3.4) ([v0.3.3...v0.3.4](https://github.com/OmarSiwy/LCGF/compare/v0.3.3...v0.3.4)): the Wayland GPU window without its 100 ms stalls and with a refresh less latency, and the software window instead of a CPU Vulkan device. No API breaks; `text.Options` gains `warm`, and a Vulkan window with only a CPU device now opens in software (see Changed).

### New

- `Options.text.warm` (src/app/text.zig): characters the window will draw that no file of `Options.fonts` has. Their system faces are looked up as the window opens; before, the first frame that drew one stalled on fontconfig and the whole window was drawn again.
- `LCGF_RENDER=gpu` draws on the Vulkan device there is, a CPU one too.

### Changed

- A Vulkan build whose only device is a CPU (lavapipe, when the GPU's driver is missing or does not load) opens the software window, unless the App has a `draw` or `LCGF_RENDER` is `gpu`. A 1920 x 1080 pan of Schemify's canvas took 11.2 s of CPU in lavapipe (28 frames a second) and 0.6 s in the software window.
- The GPU loop waits for the display before it reads the input, where the platform can (`P.ready`, Wayland): a frame was built from input read before the wait, a refresh old when it was drawn. From input read to frame committed: 15.8 ms to 1.2 ms at 60 Hz.

### Fixed

- The Wayland GPU window froze for up to 100 ms after a click, a key or anything else followed by no more events: `Wayland.settle` handled the events already there, the frame callback among them, and then slept its whole timeout. Test "wayland: settle does not sleep past a frame callback that already came".

## 0.3.3 — 2026-11-30

[v0.3.3](https://github.com/OmarSiwy/LCGF/releases/tag/v0.3.3) ([v0.3.2...v0.3.3](https://github.com/OmarSiwy/LCGF/compare/v0.3.2...v0.3.3)): a text fix for composing Apps. No API changes; `text_stack.Stack` gains `styled_tx` and the public `richOf` and `options`.

### Fixed

- A composing App whose frame and compiled page both had text rows drew the page's row with the frame's styled row of the same index: its spans, sizes and paragraph options, or a panic ("index out of bounds" in `spans.shapeCached`, through `Text.glyphsOf`) when that row's span starts ran past the page row's text. `Stack.style` now records the `Texts` table its rows belong to (`Stack.styled_tx`), and another table's row takes `default_paragraph` and no spans (`Stack.richOf`, `Stack.options`); `lcgf_app`'s run cache keys use the same lookup. Rows set on a `Stack` directly, without `style`, still apply to any table. Only one table's rows are styled at a time: when the page and the frame both style rows, the last `style` call's table keeps its styles. Test "styled rows belong to their table: another table's row of the same index stays plain".

## 0.3.2 — 2026-11-30

[v0.3.2](https://github.com/OmarSiwy/LCGF/releases/tag/v0.3.2) ([v0.3.1...v0.3.2](https://github.com/OmarSiwy/LCGF/compare/v0.3.1...v0.3.2)): a Wayland presentation fix. No API changes.

### Fixed

- The software Wayland window lost a frame's picture when the compositor still held both of its buffers (sway's pixman renderer does, for a frame or two): the frame was dropped after its draw list had been culled to its damage, so later frames repainted only their own damage over stale pixels, and an opened panel could show its space but not its contents until something redrew it. Each window now draws into a third, client-only store and copies the rows a buffer lacks into it before showing it; a frame drawn while both buffers are held is committed at the next `wl_buffer.release`. The window's shared memory grows from two to three pictures. Test "wayland: a frame drawn while the compositor holds both buffers is shown at the next release".

## 0.3.1 — 2026-11-30

[v0.3.1](https://github.com/OmarSiwy/LCGF/releases/tag/v0.3.1) ([v0.3.0...v0.3.1](https://github.com/OmarSiwy/LCGF/compare/v0.3.0...v0.3.1)): a Wayland keyboard fix. No API changes; the rest of the range is documentation, CI and test-only changes.

### Fixed

- Typing did nothing on Wayland under wlroots compositors (sway 1.12, river 0.4): their `wl_keyboard.keymap` writes every keysym as a number (`key <AC01> { [ 0x61, 0x41 ] };`), and the keymap parser only read keysym names and the `0x1XXXXXX` Unicode form, so every key typed nothing. Key events and shortcuts were not affected, since they come from the evdev code. Numeric keysyms now type their Latin-1 or Unicode character (`xkb.unicode`, src/shell/wayland/xkb.zig); test "xkb: a wlroots keymap with numeric keysyms types its keys".

## 0.3.0 — 2026-11-29

[v0.3.0](https://github.com/OmarSiwy/LCGF/releases/tag/v0.3.0): audit fixes, the API consolidation and the build system (`zig build check`, per-area test steps, `precommit`, `ci/gc.sh`). The incompatible changes come first under Changed.

### New

- A faster edit loop (`docs/CHECKS.md`): `zig build check` (analysis only), `test-core`, `test-layout`, `test-draw`, `test-text`, `test-widgets`, `test-runtime`, `test-render`, `test-shell`, `test-comptime`, `test-theme`, `test-app` and `test-areas`, `-Dtest-filter=NAME` and `precommit` (check, test, lint); `ci/test_coverage.py` fails `lint` when a test is reachable from no root, and `ci/gc.sh` prunes a build cache.
- One text leaf in several styles: `f.textSpans(str, style, &spans, leaf_style)` takes `protocol.Span`s (from a byte on: size, colour, font), and `lcgf_app` lays the paragraph out and draws it so, each span in its face of `Options.fonts` through the text service (`Frame.endTextStyled`) and at its size and colour in the bundled font (`MonoParagraphs`). A host turns it on with `Context.enableSpans`; a frame without spans ends as before. The software `app-example` grew by the bundled font's paragraph code (1,198,672 bytes ReleaseSmall, within its gate). [Text](docs/guide/text.md)
- A text area that wraps and grows: `textarea(f, th, id, &draft, .{ .rows = .{ .min = 1, .max = 8 }, .enter = .submit }, hint)` takes `textarea.Options` where it took a row count. Each line between newlines wraps at the box's width in the font that draws it, the box grows from `rows.min` to `rows.max` lines in the same frame and then scrolls with the caret in view, and the caret, clicks, selection, Up and Down (keeping the caret's x) and Home and End follow the wrapped lines. `enter = .submit` makes Enter submit (`result.submitted`) and Shift+Enter a newline, for a chat input or a commit message. The state is still `textfield.Text(cap)`, and a row count draws and behaves as before. Under a shaper the widget reads the lines from runs the frame keeps for it (`Frame.keepText`, `Context.enableKept`, src/runtime/kept.zig), which `lcgf_app` turns on with the text service. After an edit the shaper broke otherwise than the frame's guess, the window builds one more frame with no input, so the box settles on the shaper's lines and then idles. Runtime front end only. [Text](docs/guide/text.md)
- Test an application without a window: `lcgf_app.replay` (src/app/replay.zig) plays a recording into an `App` through the frame path `lcgf_app.run` takes on a software window, the same code: `build`, or `page`, `build` and `compose` for a composing App, its images, canvases and `lcgf_app.Canvas`, and canvas labels when the replay has font files. `replay.run(&app, recording)` (800 x 600, scale 1, the bundled font) or `runWith(&app, recording, .{ .size, .scale, .fonts })` returns where a node is in the window (`rect`, a composing App's region included, whose corner is `origin`), output, drawn list (`list`, the composed one for a composing App) and pixels (`at`); `replay.draw` paints a list a test composed itself; `clicks` and `center` write recordings. Every example's `zig build test` uses it, and it replaces copies of the old example host's `Smoke` and `draw`. [Runtime guide](docs/guide/runtime.md#testing-it-without-a-window)
- Canvas labels align on their origin: `Label.alignment` (`lcgf_app.Labels`, src/app/labels.zig) and `Mono.Label.alignment` (`Mono.canvasGlyphs`) place the origin at the label's start (0, the default), middle (0.5) or end (1), as a fraction of its advance and along its own axis when turned, so a pin name can end at its pin without measuring the rows. A label without it is written as before, byte for byte. It is `alignment` because `align` is a Zig keyword.
- `lcgf_app` draws on the GPU on native Wayland: a Vulkan build under a compositor that takes LINEAR XRGB8888 dma-bufs (zwp_linux_dmabuf_v1) opens a Wayland window, Vulkan draws into images it exports, and the Wayland shell shares and attaches them on its own connection, paced by frame callbacks. XWayland is the fallback. One GPU loop drives every GPU window (src/app/gpu.zig's window contract). [Surfaces](docs/guide/surface.md)
- `lcgf_app` draws on the GPU on macOS and Windows, through the same loop as Linux (src/app/gpu.zig's window contract): Metal in an AppKit window (src/app/gpu_macos.zig), with application images and the text service over Core Text; Direct3D 12 in a Win32 window (src/app/gpu_win32.zig), the default back end there. Both keep the window's picture and redraw only damage. Metal is cross-built and checked by recorded Objective-C calls, not run on a Mac; Direct3D 12 is tested under Wine with vkd3d, not on Windows. On macOS `LCGF_RENDER=sw` opens the shell's own Metal window, which has no live `Surface`.

### Changed (incompatible)

- Sibling widgets share one shape: `button.buttonFace` takes the face, then the text style, and `breadcrumb.trailFace`, `card.openFace`, `chip.chipFace`, `colorpicker.colorpickerFace`, `range.rangeFace`, `spinner.spinnerFace`, `table.tableFace` and `vlist.vlistFace` take the styles the theme's functions hard-coded, so each `xStyle(th)` helper is a real degree of freedom. `ct.buttonFace` replaces `ct.buttonStyled`.
- Containers open and close the same way: `card.close` ends what `card.open` started, and `widgets_scroll.close` takes the handle `open` or `openArea` returned.
- `lcgf.widgets_scroll` holds both scroll areas: the one-axis `open` over last frame's measured content, and the two-axis `openArea` and `openAreaFace` over a given extent (formerly `scroll_area.open` and `openFace`), with `State`, `Behavior`, `Appearance` and `ct.scrollArea`.
- `kit` `SliderOptions` is `{ lo, hi }`, like `slider(.., lo, hi)`. The form example builds its fields with `widgets_textfield.textfield` and `widgets_number.number`.
- Flex line tables hold every line a tree can make (`2 * nodes - 1`); nested wrapping rows no longer write past them. `Flex` takes 28 more bytes per node of capacity (seven line columns).
- `Frame.end` takes named options and replaces 28 ways to end a frame:
  `f.end(.{ .text = font, .flex = &fx, .grids = &gs, .anchors = &an, .sticky = &st, .layers = &ly,
  .directions = &rtl, .rounding = grid })`,
  each compiled in only when named, in any combination (a real shaper with grids, rounding with
  side tables). `f.end(.{})` is unchanged. `layout`, `arrange`, `finalizeLayout` and `finish` are
  its halves. A real shaper is `stack.font(ascent)` or `stack.styledFont(...)`.
- The context-menu key opens only the menu of the focused target. `contextmenu.advance` takes `target_focused`.
- `list.rowAt(top, pitch, y, count)` takes the row geometry; `listFace` with its own padding or text size hits the row under the pointer; a click on an empty list selects nothing.
- Overlays (popover, dialog, menu, menubar, select, combobox, context menu, date picker, toast, tooltip) are named by an `Id` like every other widget, so one can be made per row: `menu.trigger(f, th, id.with(row), title)`. Their parts are `popover.partId(id, .panel)` and their items `popover.itemId(id, k)`; `records.build` gives every popup, menu, menubar and dialog row its own overlay.
- `ComptimeUi.frame(in, .{ .settings, .text, .directions, .rounding })` and `rebuild(in, ...)` take named options, as `Frame.end` does, and replace `frameWithSettings`, `frameWithPresentation` and `frameText`; a shaped `rebuild` exists.
- `ct_layout`'s `run` and `passes` take named options (`.live`, `.spans` and `.font`, `.rounding`) and replace their twelve variants.
- Every button-like part fires by one rule: Enter, or Space on release, with no modifier: popover, dialog, menu and select triggers and table headers now take the keyboard; accordion headers, toolbar items and tabs fire on Space's release, not its press; Ctrl+Enter activates nothing. `keys.buttonPresses` and `keys.linkPresses` are the rule.
- `dialog.show` takes the page's keyboard focus while it is open and gives it back when it closes: keys no longer reach a field behind it.

### Changed

- Every optimize mode runs the same code: the six ReleaseSmall-only forms (tree push, layout pass inlining, run-wise frame passes, draw geometry and paint short paths) are gone. The embedded demos grew (Cortex-M7 58,620 to 67,020 bytes, RV32IMAC 93,372 to 106,628), so their flash limits are now 70 KiB and 110 KiB (measured plus about 5%).

- The bundled bitmap font is crisp at its baked size and clean off it. At 14 px (`render_sw_font.bake_px`, in device pixels: 14 / scale logical) each glyph is its whole 9 x 18 cell, drawn 1:1 with its top left at the layout position rounded to a device pixel, so strokes stay one texel wide. At any other size the quad keeps its rect (`Mono`'s metrics, wrap and measure do not change) and the glyph's coverage is a 4-tap bilinear blend in integers, clamped to the glyph's own cell: sw, `quad.wgsl` (`shaders/gen` regenerated) and the GL ES 2 shader read the same taps with the same weights, so the GPU and sw pictures agree (`text-repro` at 13, 14, 15 and 20 px, scales 1, 1.25 and 2: no channel differs at 1 and 2, one level at 1.25; `gles-play` on GL ES 3 and 2: one level at 13 px). Before, every size was a nearest-sampled resampling: a 13 px `e` lost its crossbar, and 14 px dropped a texel column in 14. `Mono.bitmap` (set by `render_sw_font.mono`, which `render_sw_font.glyphs` uses) and `Mono.fitBitmap` do the placement; `DrawList.scale` carries the window scale to it. A text run's damage rect grows by 2 logical px, because a glyph cell at a device pixel reaches past the line box. Text paint in the 1280 x 800 `text` scene (9,530 glyphs, ReleaseFast): 0.46 ms before, 0.76 ms after (`swbench --scene text --bitmap old|new`). A build for ReleaseSmall keeps nearest sampling off the baked size. Glyph quads of one line that overlap by a column (a 9 px cell on a 8.4 px pitch) still draw as one strip: the second glyph is a second layer, in order.
- `Mono` breaks lines at spaces and cuts a word only when it is longer than the line, plain and styled runs alike (`Mono.strings`, which `Frame` fills; a run drawn with no bytes known keeps the column wrap). `measure`, `wrap` and `quads` take their rows from one walk, so the height layout reserves is the height drawn. Text drawn by the bundled font gained Ω, →, ≤ and ≥ in the Windows-1252 bytes 0x8D, 0x8F, 0x90 and 0x9D (`Mono.encode`; `mono.a8` rebaked, every other cell unchanged).
- A quad on the GPU draws only the pixels whose centre is inside its rect, as sw does (`quad.wgsl`; `shaders/gen` regenerated). A rasteriser snaps vertices to a sub-pixel grid, so a pixel centre a hair from the edge between two glyph quads went to the other glyph (the bundled bitmap font at 13 px, window scale 1.25). `text-repro` and `text-repro-app` compare GPU text with sw; `ci/jobs/vk.sh` runs them.
- `zig build` fetches only what the step it runs uses: a plain build or `zig build test` downloads `ucd` and `vulkan_headers` (77 MB), no longer the comparison frameworks, AccessKit, HarfBuzz and CLDR (about 750 MB more); `b.dependency("lcgf", ...)` is unchanged for dependents.
- `zig build lint` answers from a stamp when sources, linter and baseline are unchanged, and `fmt` no longer walks `zig-pkg/`; `lcgf_app`'s tests run again only when a binary changes or `LCGF_X11_TEST_DISPLAY` is set. `build.zig` is table-driven where its examples, probes and tools repeated the same module, executable and step.
- Touching a signal that was never set (`Cell.of` before its first change) is a no-op; it indexed 16 GiB past the version column.
- Canvas rows survive a frame that was begun and not finished: `Context.canvas_gen` records which generation of the host's rows `DrawList.canvases` points at, so the next canvas no longer lands past them.
- A stiff spring stays stable at a low frame rate: `step` clamps damping and stiffness per lane where the step would diverge (`2*d*h + k*h*h >= 4`); stable springs move as before.
- A cull no longer leaves stale commands behind a font's decorations (DRAW-1): `Frame.finish` runs the damage hook after `decorate`, so underline bars are culled like any quad and every batch names rows of `quad_len`. `damage.cull`'s doc says re-encoding is valid only before it.
- Hiding a node (`Style.participation`) damages its box (DRAW-2): the paint bit is a hashed paint input, as the text and custom draws it gates.
- A change of the clip a node is painted under damages it (DRAW-3): the clip rect is a hashed paint input.
- Raising a node to another stacking layer damages it (DRAW-4): `Damage.frame` takes `Folds`, whose `layer` column (`Context.damage_layers`, set around the hook) is folded into each node's hash.
- Recolouring, resizing or changing the font or decoration of a span (`Frame.textSpans`) damages its text (DRAW-5): `Damage.frame` folds each styled leaf's spans (`Spanned.fold`) into its node's hash. A paragraph style from the host's default (`Spanned.styled`) is not hashed.
- `Mono.quads` keeps a run that does not wrap on one line, as `measure` counts it, so its overflow no longer draws outside the damage it reports (DRAW-6): `TextRun` takes the run's `wrap` flag in two bytes beside `font` (now `u16`, the size of `Texts.font`); its size is unchanged.
- A subtree `Frame.reuse` would copy is built again when it held a `textSpans` leaf last frame (RUNTIME-4): the copy drew the leaf in its base style and left `Spanned` empty. `Spanned` keeps last frame's rows (`prev_rows`, one `u32` column more per row).
- `widgets_base.disabled(f, th, off)` opens a group whose widgets take no input while `off`, are drawn at `Theme.disabled_opacity` (new, 0.45) and, with `widgets_base.disabledState` on the group's node, report `disabled` to assistive technology.
- Grids: an auto item spanning more columns than a repeat grid has marks only the cells it takes; an item placed after the tree filled up is left out; a subgrid declared when the grid tables are full is an overflow, not a panic; flex shrink and baselines after a grid are those of the same page without it.
- `levels` carves one more row at one lane; CI tests one lane (`lanes-1`).
- `Limits.depth` below 2 is raised to 2.
- The row-by-row resolve computes inner sizes as the level resolve does, bit for bit.
- A span that starts past its leaf's text (or past the part of it the frame's strings kept) is cut to the text instead of panicking.
- A text run's glyph quads are drawn again when only its spans or paragraph style changed, so a highlight that moves over the same text no longer keeps last frame's colours.
- A Japanese paragraph of a hundred characters or more is measured and drawn instead of coming out empty: Han, Hiragana and Katakana in one face share a run.
- Styles dropped for want of span rows, and styled leaves past the `Spanned` rows or a full `Texts` table, are reported in `status.texts`, and a second styled leaf past a full `Texts` table no longer panics.
- A font file whose outlines reach past the integers the rasteriser holds draws no glyph instead of panicking.
- A text area read back after its box changed width gets the frame that lays it out again, instead of last frame's lines until the next input.
- One styled leaf no longer takes every other run of the frame out of the kept extents: plain labels keep costing a lookup each frame.
- Delete or Backspace with nothing to remove no longer joins the next deletion to the typing before it in one undo step.
- End on a CRLF line stops before the CR, not between CR and LF.
- `shape.measure` of a run longer than its scratch measures the glyphs that fit instead of the run before it.
- A subtree `Frame.reuse` copies now lays out, animates and scales as a rebuild does:
  - a copy that moved to other rows is laid out again, so centred or end-aligned content lands where
    a rebuild puts it;
  - a copy under an ancestor whose transform changed is clipped again, so a pane that slides in
    with reused content is painted and hit-testable;
  - one paint inheritance sweep per frame, not one per kept subtree (finalizing a list of kept
    cards is no longer slower than finalizing it whole);
  - with `directions` named, a copy is not mirrored twice;
  - a signal set during the build leaves a frame due (`Signals.dirty` is cleared when a frame
    begins, not when it ends), so a timer or mailbox that changes what a reused subtree read is shown;
  - a subtree that called `animateLayout` is built each frame, so its slide starts, and a node
    that animates its layout inside another that does moves once;
  - nothing is copied from a frame that hit `Limits.depth`;
  - a full memo table gives new ids the rows of ids no longer asked for;
  - `reuse` finds a subtree's text, custom and extras rows by a scan of a short column or a binary search of a long one, not by scanning the frame;
  - `end` on the default grid after a frame on another grid lays a copy out again;
  - `Frame.transition` scans the tween table only when it is nearly full.
- The desktop examples are packages on `lcgf_app`, written as an application is: `main` calls `lcgf_app.run`, build.zig calls `lcgf.addApp` with the render back end left at its default. dashboard draws its charts with `Frame.canvas`; viewport's sphere is a `Surface` drawn by a WGSL shader, and a CPU-shaded `lcgf_app.Image` in the software window; texture gives its inner UI as an `lcgf_app.Image`. `ci/run.sh examples` builds and tests each package, `examples-x11` runs each window on the GPU and in software. [Examples](examples/README.md)
- `zig build examples` tests the microcontroller demo and links it for a Cortex-M7; it no longer builds `example-<name>` X11 programs.
- The window-resize comparison (bench/vs/window-resize) runs LCGF through `lcgf_app`'s X11 software window, where it ran on the example host.
- A combo box loses its typing focus with the page's focus (Tab away no longer leaves it taking text).
- `number.Number`: the value is the master while the field is not focused; a value the application writes is shown, and the text is committed when focus leaves or on Enter.
- A shown toast keeps the host building frames until it hides.
- `records.build`: tab and toolbar ids are derived from their own row, so a tab whose panel is a split no longer moves the split.
- A run-time slider or number field over a reversed range clamps into it instead of panicking.
- Combobox, context menu, date picker and toast have `ct.*` forms that work inside `ComptimeUi` beside any other widget.
- `dialog.showFace`, `combobox.inputFace`/`listFace`, `contextmenu.showFace`, `datepicker.buttonFace`/`dialogFace` and `toast.showFace` restyle them.
- `Frame.reuse` over 1,000 memoized subtrees takes 268.2 µs a frame instead of 369.9 µs (12 of 12 interleaved pairs, ReleaseFast, Ryzen 7 8700F, one pinned core); with 100 subtrees it is 0.6 µs faster than v0.2.0 (20 of 21 pairs). [docs/perf/RESULTS.md](docs/perf/RESULTS.md)
- A frame with one styled text leaf (`f.textSpans`) takes 52.3 µs instead of 699.3 µs (TEXT-7; the `app-text-bench` frame, 12 of 12 pairs, same machine); the plain frame is unchanged within noise.
- The list frame takes 7.10 µs against v0.2.0's 7.15 µs, and springs and resize are level within noise; the form and rows scenes are 0.3 µs and 7.6 µs faster on like-for-like scenes (v0.2.0 built with the same scene files: 221 and 4,291 nodes).
- SIMD uses at most 8 lanes unless `-Dlanes` asks for more (AVX-512 hosts: springs 5.1 µs faster, 21 pairs, native build).
- `Frame.reuse` finds a subtree's text, custom and extras rows by a scan (short columns) or a binary search (long ones), with the two bounds searched together (`reuse1000` 27% faster, `reuse100` 0.6 µs faster than v0.2.0).

### Removed

- Removed the build steps `swbench-build`, `ct-layout-size` and `vk-canvasbench` (nothing used them).
- `popover.ComptimePage` and the generators built for it (`Popover`, `Menu`, `Select`, `MenuBar`, `Dialog`, `Modal`, `ModalFill`, `Tooltip`, `Toast`, `Combobox`, `ContextMenu`, `Datepicker`): the `ct.*` forms in a `ComptimeUi` page replace them. The recipe overlays' `ct.Menu`, `ct.Popover`, `ct.Tooltip` and `ct.Toast` hooks run on a page private to `recipe_overlays.zig`.
- `button.buttonStyled` and `ct.buttonStyled` (`buttonFace` takes the face, then the text style); `lcgf.scroll_area` (merged into `lcgf.widgets_scroll`).
- `widgets_base.label`, `button`, `checkbox` and `slider` and their `ct` forms (and `ct.custom`): the same-named functions of `widgets_label`, `widgets_button`, `widgets_checkbox` and `widgets_slider` replace them, and unlike them take the keyboard. `widgets_base`'s look helpers (`labelText`, `buttonStyle`, ...) are private; use the production modules'. `keys.activations`. The test modules exported as `lcgf.widgets_check`, `lcgf.theme_tests`, `lcgf.image_tests`, `lcgf.text_edit_tests` and `lcgf.fallback_tests`, and `theme.recipes.tests` and `extra_tests`: they are still compiled and run by `zig build test`.
- Runtime frame finishing overloads. Replace `end(font)`, `layoutWith`, `arrangeWith` and
  `finish()` with `end`, `layout`, `arrange` and `finish` taking options (default `.{}`).
  For `endParagraphs`, `layoutParagraphs` and `finishParagraphs`, pass the font as `text`.
  For `endFlex`, `layoutFlex`, `endFlexParagraphs` and `layoutFlexParagraphs`, add `flex`;
  for `endFlexOpts` and `layoutFlexOpts`, add `flex_options` too.
  Spread the fields of `Frame.Sides` into `end` or `layout` for `endSides`, `layoutSides`
  and `layoutSidesOpts` (also pass `flex_options`), or pass `layers` and the font to `finish`
  for `finishSides`. For `endGrid` and `layoutGrid`, pass `grids`; for `endRounded` and
  `layoutRounded`, pass `rounding`. For `endText`, `layoutText` and `arrangeText`, pass
  `stack.font(ascent)` as `text`; for `endTextRounded` and `layoutTextRounded`, also pass
  `rounding`. For `endTextStyled`, pass `stack.styledFont(ascent, styled, rows, rects)`.
  Replace `style.locale.end`, `layoutWith`, `endText` and `layoutText` with the frame's
  `end` or `layout` taking `directions`, `rounding` and the chosen font.
- The software-only example host (src/example/host.zig: `Smoke`, the `under`, `drawCustom`, `images`, `glyphs` and `textImages` hooks, `Incremental`), its X11 runner (src/example/window.zig) and `buildDesktopExample`. An application copied from an example: build it with `lcgf.addApp` and run it with `lcgf_app.run`; draw what a hook drew with a `Surface`, `Frame.canvas` or an `lcgf_app.Image` (docs/guide/surface.md).
- `spec.checkbox`/`spec.slider` and `Spec.Kind.checkbox`/`.slider`: `checkbox.ct.checkbox`/`slider.ct.slider` replace them. `validate.check` now types a bound widget by its `bindError` and asks a widget (`Spec.widget`) that holds no label for an accessible name.
- `ComptimeUi.frameWithSettings`, `frameWithPresentation` and `frameText`; `ct_layout`'s `runText`, `runLive`, `runLiveText`, `runRounded`, `runTextRounded`, `runLiveRounded`, `runLiveTextRounded`, `passesText`, `passesLive` and `passesLiveText`; and `locale.Presentation`, `LayoutError`, `validateDirections` and `beforeLayout`. Name the options of `frame`, `rebuild`, `run` and `passes` instead.

### Known limits

- The comptime front end reports `pressed` as a level, not an edge; the overlays use `popover.ctPress` for the edge.
- The recipe overlays keep a private page for per-row hiding.
- The one-axis scroll form (`widgets_scroll.open`) is not yet a tier over the two-axis core (`openArea`).
- sw draws the bundled font at 1.7 times its old cost (0.76 against 0.45 ms for 9,530 glyphs); trimming blank cell columns is the follow-up.
- `Context.initZeroed` builds its Context on the stack (about 12 KiB of resident memory); an `initZeroedInto` is a follow-up.

## 0.2.0 — 2026-11-27

The first tagged release: [v0.2.0](https://github.com/OmarSiwy/LCGF/releases/tag/v0.2.0).

### New

- Write a desktop application with `lcgf_app.run` from `main` and `lcgf.addApp` in build.zig, with `-Drender` left at its default. A dependent package gets the `lcgf_app` module (`dep.module("lcgf_app")`, `addApp`); examples/app is such a package. On Linux an `lcgf_app` build links libc when its back end is a GPU one; a `-Drender=sw` build stays static. `-Drender=sw` is for microcontrollers, machines that must not load a GPU driver and the smallest static binary. [Runtime guide](docs/guide/runtime.md#a-window-in-one-call), [back ends](docs/guide/backends.md)
- `lcgf_app` draws on the GPU: a Linux build with the default back end (`vk`) opens the window as X11 with Vulkan, keeps the window's picture and redraws only inside each frame's damage. An `App` with `pub fn draw(*App, *lcgf_app.GpuFrame) !void` draws its own widgets, `lcgf_app.Surface`, through `lcgf_render.gpu`; a widget frame never calls `draw` and a surface frame never builds. `LCGF_RENDER=sw`, no `DISPLAY`, an X server that cannot be reached or no Vulkan device falls back to the software window, where every `App` runs: `draw` is never called, a surface's node paints its fill, and `Surface.live()` is false so `build` can show something in its place. A build without the GPU path has `Surface` and `GpuFrame` too (never live); only `lcgf_app.gpu` is a compile error there. In a debug build, a `Frame.custom` node in an `lcgf_app` window, which draws nothing for it, is said once in the log. [Surfaces](docs/guide/surface.md), [examples/surface](examples/surface/main.zig)
- Three layers for what widgets cannot draw: `Surface` for raw GPU drawing, `Frame.canvas` for 2D content that draws the same on every back end, software included, and `lcgf_app.Image` for CPU pixels. [Design](docs/DESIGN.md)
- `lcgf_app` draws text with real fonts at the window's scale: `Options.fonts` (font k is file k), else the system's default faces where the build can ask for them, else the bundled bitmap font. `Options.text` sizes the text service. [Text guide](docs/guide/text.md)
- `lcgf_app` takes an application's images through an optional `pub fn images(*App) []const lcgf_app.Image`: straight RGBA8 `pixels`, or `alpha` (coverage, tinted by the node's fill), a size and a generation; at most `images_max`. `Style.texture` k + 1 is image k. A new generation, set in a frame the application asks for, redraws only the nodes that show the image (`damage.addTextures`); a change in the number of images or an image's size redraws the whole window, as does, on the GPU, a new generation in a surface's frame.
- The canvas row format is general: a row has its own colour (`Instances.colors`, on by default; `setColor`) over its layer's, the palette is optional (`CanvasOptions.palette` defaults to `Palette.none`, every row `Layer.default`), a stroke is its layer's width in logical pixels or the row's world-unit `.width`, and a dashed layer holds its on and off lengths (`Layer.of(.{ .dash = .{ on, off } })`). A changed row uploads 36 bytes to the GPU. The limits are stated in src/draw/canvas.zig: no joins between segments, a polygon tests every edge per pixel, no curves or gradients. The [migration table](https://github.com/OmarSiwy/LCGF/blob/v0.2.0/docs/plans/schemify.md) is in the v0.2.0 tree.
- `lcgf_app` turns damage on: an unchanged frame presents nothing and a changed one redraws only what changed.
- `lcgf_app.Canvas`: a canvas whose camera and palette the application changes and `redraw()`s with no `build` on the GPU window, which draws the canvas node's rectangle again from the rows it already holds, uploading the camera and nothing of the UI's; a software window builds a frame for it. Also in a composed page and with labels. [Surfaces](docs/guide/surface.md)
- Canvas labels in real fonts, sharp at any zoom: an `App` with a field `labels: lcgf_app.Labels` gets the window's text service and a distance atlas (`Options.labels`) before its first `build`, and makes labels with `labels.label(&shapes, str, .{ .origin, .px })`. `Options.canvas` sizes the GPU window's canvas rows (4096 rows and 4096 polygon vertices by default).
- An `App` can draw its frame inside a page of its own: `pub fn page` lays out a compiled page (`ComptimeUi`) and returns the frame's region, and `pub fn compose` returns the composed list; the window draws only the union of both sides' damage.
- Damage: `Context.trackDamageWhole` records the region and leaves the draw list whole, for a host that keeps the rows on the GPU. A text run that overflows its node damages where its glyphs reach. `ct_interop.compose` carries the union of both sides' damage instead of the whole window, with `ComptimeUi.recordDamage` on the comptime side.
- `vk.setup.Window` keeps the window's picture: `begin` and `present` split a frame around the application's own passes, and `draw` stays the one-call form.
- `x11.Connection.overrideScale` sets the scale; the screen's real size is read from RandR when the connection opens; display pacing follows each window's refresh rate from RandR (a 120 Hz panel paces at 120 Hz).
- The bundled bitmap font has a cell for every byte from 32 to 255 (ASCII, Windows-1252, and the infinity sign at 0x81); `Mono.encode` turns UTF-8 into those bytes.
- Comptime front ends support bounded dynamic regions, shared geometry and ordered paint. Applications can mix runtime and comptime regions in the same draw list. [Comptime guide](docs/guide/comptime.md)
- Embedded builds support Q12.4 geometry, RGB565 and monochrome panels, single-scanline rendering and a fixed-panel integer firmware profile. The SPI simulator replays the board's counter example and checks the displayed pixels. [Package options](docs/release/package.md)
- Dependency builds can import the core and selected renderer without configuring the repository's benchmarks, example programs or documentation tests. [Package options](docs/release/package.md)
- Styling: typed style resolution, semantic tokens, scoped recipes and parts, combined states, system/contrast/locale policies, authoring/import tools and computed-style diagnostics; common geometry across transforms, clip chains, input, text, custom drawing, accessibility and damage, with explicit participation, device-grid rounding and caller-owned hit targets; composed decorations, brushes/image sampling, vector imports, masks, isolated groups, filters/backdrop operations, projective planes and managed color conversion; intrinsic sizes, rich shaping/fallback, font generations, advanced grids, typography/publication helpers and optional HarfBuzz variable/color-font consumers; cursor/native-material presentation, and animation-capacity failure that is observable without replacing unrelated controls. The styling gallery, a five-workload CPU benchmark and an inventory evidence check come with it. See [the implementation guide](docs/styling/README.md), [capability profiles](docs/styling/coverage.md) and [validation report](docs/styling/validation.md).

### Changed (incompatible)

- The framework is named LCGF. Downstream packages use `.lcgf` in their manifest, `@import("lcgf")` in Zig and `lcgf_render` for the selected renderer. The browser integration is `lcgf.js`.
- CPU `TextRun` and `CustomDraw` are 96 bytes: recompile consumers and update raw CPU-row serialization. The GPU `Quad` stays 136 bytes and `Look` 32. Runtime `Context` capacity is 1004 bytes a node.
- The X11, Wayland and Win32 shells take the caller's glyphs and images: `presentWith(out, glyphs, images)` (Wayland also `presentWindowWith`). `present(out)` draws with the bundled bitmap font, and the `font` and `text_texture` fields are gone. Text drawn through `present` is letters, where it was boxes unless the host set those fields.
- `x11.Window.refresh` is a per-window field read from RandR, not the constant 1/60 s.
- Shorten a tree with `Tree.truncate(n)`, not by assigning `len`: a push writes only the fields a node sets, and `truncate` puts the dropped rows back to their defaults.
- In ReleaseFast, `Tree.push`, `Frame.open` and `Frame.leaf` are `callconv(.@"inline")` (`tree.style_call`): they cannot be taken as run-time function pointers there.
- `lcgf_app`: `error.NoGpu` is gone. An `App` with `draw` runs in the software window too, where `Surface.live()` is false and `draw` is never called; branch on `live()` instead of the error.
- Canvas: `Instances.glyphs` is `protocol.Mono.canvasGlyphs` (`Instances.Text` is `Mono.Label`); `Options.marks`, `mark` and the `marks` column are `colors` (on by default) and `setColor`; the builders' `weight` and `dash = n` are gone (a layer per width, or a world-unit `.width`; a dashed layer); `Camera.zoom` and `Palette.zoom_scale` are gone (a layer width is logical pixels at every zoom); `View.of(cam, corner, px)` takes no palette. One `Instances` holds one kind of glyph, coverage or distance (a debug assertion). Each row carries 4 more bytes for its colour unless `.colors = false`.
- `ct_interop.region`, `fitRegion` and `canvas` with `.float = true` and a `.fill` size are a compile error that says to write `.pct(1)` or `.px(n)`; `Frame.custom` and `Frame.canvas` assert it in debug builds. Such a region was laid out 0 by 0 and `compose` returned `NoRegion`.
- `vk.Setup.init` takes the canvas capacities (`vk.Setup.Canvas`, `.{}` for none). A `vk.setup.Window` frame the window does not take returns `error.NotShown` instead of blocking.
- A timer of 0 seconds fires on the next frame, not in the call that starts it: `Output.wake` is 0, so the host gets the frame it asked for.

### Removed

- The HTML and CSS front end (`tools/lcgf-gen`, `addMarkup`) and the C ABI with the C++ and Rust bindings (`src/abi`, `tools/abi-gen`, `bindings/`). Write UIs with the runtime or comptime front ends in Zig.

### Known limits

- The GPU window is Vulkan over X11 on Linux (a Wayland session through XWayland when `DISPLAY` is set). Windows, macOS and native Wayland have no GPU window through `lcgf_app`: they draw in software, or with Metal on macOS.
- The composed path (`page` and `compose`) is tested on X11, in software and on Vulkan; on Wayland and Win32 it only compiles.
- macOS text is the bundled bitmap font, and the macOS window takes no application images yet.
- The canvas draws polylines without joins (a translucent stroke doubles where segments meet), tests every edge of a polygon per pixel, and has no curves or gradients; an arbitrary path goes through src/draw/paths.zig.
- A `Surface` draws only on the GPU window; the software window paints its node's fill.
- The examples other than examples/app and examples/surface still run on the software-only example host (`src/example/host.zig`, built with `-Drender=sw`). Read them for their UI code, not as the pattern for a build.
- The Metal back end is cross-built only; its device tests and goldens need a macOS runner (`ci/run.sh macos`, outside `all`).
- A canvas pan that comes from pointer input builds a frame, because input is handled in `build`: `Canvas.redraw` saves the build only for camera moves the program makes itself (an animation, follow, zoom to fit).
- A row of the canvas has one colour of its own, for both its stroke and its fill.
- Measurements on hardware: the GPU window was measured on an NVIDIA GeForce RTX 5060 at commit 71cae28e ([docs/plans/window.md at v0.2.0](https://github.com/OmarSiwy/LCGF/blob/v0.2.0/docs/plans/window.md) has the numbers and their conditions). At this tag the run could not be repeated: the display took about 30 of every 300 frames, on the earlier whole-redraw path as well, so the canvas redraw and the 100,000-row canvas have no hardware number. The GPU evidence for this tag is Mesa lavapipe.

## Maintaining the changelog

Add user-visible entries under **Unreleased** with the change that introduces them. Explain what a caller can do, which existing callers are affected and any migration needed. Link the guide, test or measured result that demonstrates it. Internal implementation changes need an entry when callers observe a behavior, performance, size, toolchain or compatibility difference.

Before a tag, compare the proposed revision to the previous release, review its dependency and compiler changes, and reconcile the entries with the actual diff. Rename the section to the released version and date, link the exact tag and comparison range, and start a new **Unreleased** section. The first release links the source tag directly. Publish the same notes with the tag, alongside the gate report for that revision. Mark unavailable or failing measurements explicitly. Apply the [compatibility policy](docs/release/compatibility.md) when classifying breaks or deprecations.
