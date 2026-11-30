# GUI framework benchmark results

Measured 2026-11-30 03:00 UTC at [`18b21c98e6`](https://github.com/OmarSiwy/LCGF/commit/18b21c98e6ec21b3c2cff8065164dcff6587eeea). [CI run](https://github.com/OmarSiwy/LCGF/actions/runs/46339544937)

AMD EPYC 7763 64-Core Processor, Linux 7.0.0-1020-azure x86_64. Frame harnesses used CPU 2. Start/end load readings ranged from 0.7 to 1.8.

## LCGF against the lowest other measurement

The ratio divides LCGF's measured value by the lowest other value in the same run. Values below 1 favor LCGF. Ties share the comparison column.

| Measurement | LCGF | Lowest other | Ratio |
|---|---|---|---|
| Form frame median | 0.3 µs | 1 µs (LVGL) | 0.300 |
| List frame median | 10.6 µs | 5.8 µs (microui) | 1.828 |
| Text frame median | 0.1 µs | 1.5 µs (LVGL) | 0.067 |
| Springs frame median | 39.1 µs | 20.9 µs (microui) | 1.871 |
| Resize frame median | 29 µs | 30.7 µs (microui) | 0.945 |
| First frame | 0.471 ms | 0.46 ms (Nuklear) | 1.022 |
| Idle resident memory | 416 KiB | 412 KiB (Nuklear) | 1.010 |

## Frame time

Each harness ran 3,000 polls per scene in each of 5 runs. Each cell shows the median of the run medians and the median of the run p99s, in microseconds per poll. The cost can include command generation, tessellation or software rasterization depending on the toolkit. Idle polling and idle process wake-ups are separate measurements.

| Framework | Form | List | Text | Springs | Resize | Idle |
|---|---|---|---|---|---|---|
| LCGF | 0.3 / 19.5 | 10.6 / 18.3 | 0.1 / 0.1 | 39.1 / 51.3 | 29.0 / 37.7 | 0.3 / 0.3 |
| Clay | 38.5 / 47.9 | 30.9 / 39.4 | 44.2 / 52.9 | 162.3 / 180.7 | 44.2 / 54.5 | 38.4 / 49.0 |
| Dear ImGui | 23.0 / 31.7 | 15.4 / 23.5 | 123.1 / 144.0 | 74.7 / 92.4 | 112.8 / 190.3 | 23.1 / 34.7 |
| egui | 264.3 / 440.7 | 309.7 / 360.5 | 148.5 / 189.3 | 374.8 / 416.3 | 376.2 / 469.4 | 0.0 / 0.0 |
| Iced | 29.7 / 39.5 | 159.1 / 245.0 | 27.0 / 36.8 | 212.3 / 240.8 | 186.9 / 345.1 | 0.0 / 0.0 |
| LVGL | 1.0 / 1.2 | 1110.2 / 1282.7 | 1.5 / 2.7 | 4267.0 / 4534.6 | 2621.8 / 5106.0 | 0.3 / 0.4 |
| Slint | 31.7 / 437.8 | 1789.7 / 1945.1 | 18.6 / 28.0 | 6514.1 / 6844.3 | 2962.7 / 6244.7 | 0.2 / 0.4 |
| Qt Quick | 75.4 / 97.7 | 115.4 / 141.4 | 128.4 / 155.2 | 15914.8 / 26428.1 | 208.7 / 2521.5 | 3.3 / 3.5 |
| Nuklear | 12.6 / 20.1 | 8.2 / 11.1 | 83.0 / 209.7 | 39.3 / 48.8 | 83.7 / 149.3 | 12.4 / 19.7 |
| microui | 13.5 / 21.1 | 5.8 / 6.5 | 30.3 / 38.2 | 20.9 / 28.5 | 30.7 / 49.8 | 13.5 / 20.9 |
| GTK 4 | 47.3 / 76.7 | 4580.6 / 14973.5 | 47.7 / 75.6 | 1756.7 / 4153.7 | 3366.6 / 7846.8 | 2.6 / 2.8 |
| Qt Widgets | 5367.8 / 5729.9 | 701.7 / 815.6 | 1649.6 / 1808.3 | 12273.6 / 15349.7 | 7437.4 / 9706.6 | 1.6 / 1.7 |

## Polls that produced a frame

Median count per 3,000 polls. Retained toolkits can reuse their previous output. The time table includes the polls they skipped.

| Framework | Form | List | Text | Springs | Resize | Idle |
|---|---|---|---|---|---|---|
| LCGF | 908 | 3000 | 2 | 3000 | 3000 | 2 |
| Clay | 3000 | 3000 | 3000 | 3000 | 3000 | 3000 |
| Dear ImGui | 3000 | 3000 | 3000 | 3000 | 3000 | 3000 |
| egui | 3000 | 3000 | 3000 | 3000 | 3000 | 3 |
| Iced | 3000 | 3000 | 3000 | 3000 | 3000 | 1 |
| LVGL | 1 | 3000 | 1 | 1882 | 3000 | 1 |
| Slint | 754 | 3000 | 1 | 3000 | 3000 | 1 |
| Qt Quick | 3000 | 3000 | 3000 | 3000 | 3000 | 2 |
| Nuklear | 3000 | 3000 | 3000 | 3000 | 3000 | 3000 |
| microui | 3000 | 3000 | 3000 | 3000 | 3000 | 3000 |
| GTK 4 | 3000 | 3000 | 3000 | 3000 | 3000 | 2 |
| Qt Widgets | 3000 | 3000 | 3000 | 3000 | 3000 | 1 |

## Resident memory by workload

Each cell shows end-of-scene RSS / peak RSS in KiB. Each run launches a fresh speed-build process. Linux reports its resident pages after 3,000 polls and the highest resident count since launch. Both columns are medians across runs and include resident shared pages.

| Framework | Form | List | Text | Springs | Resize | Idle |
|---|---|---|---|---|---|---|
| LCGF | 524 / 524 | 504 / 504 | 520 / 520 | 1,512 / 1,512 | 520 / 520 | 524 / 524 |
| Clay | 2,140 / 2,140 | 2,124 / 2,124 | 2,128 / 2,128 | 2,444 / 2,444 | 2,132 / 2,132 | 2,140 / 2,140 |
| Dear ImGui | 3,636 / 3,636 | 3,640 / 3,640 | 3,928 / 3,928 | 3,820 / 3,820 | 4,348 / 4,432 | 3,636 / 3,636 |
| egui | 7,188 / 7,508 | 7,284 / 7,284 | 8,080 / 8,100 | 6,032 / 6,032 | 9,208 / 9,208 | 7,424 / 7,508 |
| Iced | 5,744 / 5,744 | 5,668 / 5,668 | 8,316 / 8,316 | 4,688 / 4,688 | 10,120 / 10,120 | 5,732 / 5,732 |
| LVGL | 3,556 / 3,556 | 3,476 / 3,476 | 3,492 / 3,492 | 3,684 / 3,684 | 3,504 / 3,504 | 3,556 / 3,556 |
| Slint | 13,952 / 13,952 | 15,564 / 15,564 | 15,840 / 15,840 | 13,652 / 13,652 | 20,948 / 20,948 | 13,924 / 13,924 |
| Qt Quick | 68,736 / 68,736 | 67,692 / 67,692 | 70,308 / 70,308 | 939,192 / 939,192 | 77,016 / 93,860 | 66,848 / 66,848 |
| Nuklear | 2,648 / 2,648 | 2,636 / 2,636 | 2,648 / 2,648 | 2,664 / 2,664 | 2,648 / 2,648 | 2,648 / 2,648 |
| microui | 2,656 / 2,656 | 2,656 / 2,656 | 2,656 / 2,656 | 2,660 / 2,660 | 2,656 / 2,656 | 2,656 / 2,656 |
| GTK 4 | 42,848 / 46,320 | 51,608 / 55,392 | 42,728 / 50,468 | 44,572 / 46,784 | 44,900 / 44,900 | 42,772 / 46,320 |
| Qt Widgets | 36,720 / 36,720 | 39,588 / 39,588 | 38,700 / 38,700 | 59,028 / 59,028 | 46,820 / 53,940 | 36,756 / 36,756 |

## Startup and footprint

Startup is the median of 11 launches to the first completed frame. Idle RSS and the peak observed through the first idle frame include touched shared pages. Executable bytes sum text, read-only data and initialized data in the size build. Mapped libraries are the on-disk sizes of shared objects mapped by the speed build at idle. Clay, Nuklear and microui use static musl builds for startup, idle RSS and idle wake-ups. BSS is zero-initialized address space.

| Framework | Startup ms | Idle RSS KiB | Peak RSS KiB | Wake-ups/s | Executable bytes | BSS bytes | Mapped library bytes |
|---|---|---|---|---|---|---|---|
| LCGF | 0.471 | 416 | 416 | 0.0 | 88,659 | 38,064 | 0 |
| Clay | 0.496 | 424 | 424 | 0.0 | 99,530 | 100,936 | 2,457,760 |
| Dear ImGui | 1.323 | 3548 | 3548 | 0.0 | 757,415 | 61,104 | 3,377,608 |
| egui | 3.876 | 7088 | 7444 | 0.0 | 3,939,941 | 400 | 4,231,432 |
| Iced | 5.805 | 5712 | 5712 | 0.0 | 1,627,364 | 264 | 6,055,936 |
| LVGL | 4.019 | 3448 | 3448 | 30.0 | 659,329 | 1,021,920 | 2,457,760 |
| Slint | 38.057 | 13928 | 13928 | 0.0 | 8,017,341 | 2,312 | 6,752,256 |
| Qt Quick | 93.995 | 66836 | 66836 | 0.0 | 47,927 | 32,240 | 151,370,192 |
| Nuklear | 0.460 | 412 | 412 | 0.0 | 202,313 | 51,496 | 4,029,872 |
| microui | 0.486 | 436 | 436 | 0.0 | 27,498 | 303,128 | 4,029,872 |
| GTK 4 | 106.040 | 42744 | 46320 | 2.0 | 22,279 | 40,184 | 79,052,064 |
| Qt Widgets | 53.504 | 36776 | 36776 | 0.0 | 43,680 | 40,128 | 110,470,864 |

## Window resize to verified pixels

Median / p95 milliseconds across 25 samples per resize type. An independent X11 observer verifies every pixel of the resized window on the X server.

| Framework | Grow | Shrink | Drag and settle |
|---|---|---|---|
| LCGF | 7.13 / 7.88 | 2.40 / 2.71 | 7.14 / 7.86 |
| Clay | 6.49 / 7.42 | 2.28 / 2.69 | 5.69 / 7.19 |
| Dear ImGui | 6.94 / 8.23 | 2.38 / 2.69 | 5.98 / 8.16 |
| egui | 7.74 / 8.13 | 2.41 / 2.75 | 7.30 / 8.04 |
| Iced | 7.88 / 8.48 | 2.38 / 2.88 | 7.63 / 8.82 |
| LVGL | 7.12 / 7.66 | 2.23 / 2.80 | 6.80 / 7.70 |
| Slint | 10.53 / 11.38 | 2.42 / 3.05 | 10.42 / 14.77 |
| Qt Quick | 15.32 / 15.88 | 7.55 / 7.77 | 25.00 / 26.93 |
| Nuklear | 6.79 / 7.58 | 2.22 / 2.84 | 6.31 / 7.04 |
| microui | 6.92 / 8.73 | 2.44 / 2.86 | 6.62 / 8.47 |
| GTK 4 | 40.70 / 41.28 | 19.18 / 21.34 | 36.25 / 37.55 |
| Qt Widgets | 16.46 / 16.94 | 7.62 / 8.38 | 25.62 / 27.25 |

[Workloads and adapter boundaries](https://github.com/OmarSiwy/LCGF/blob/18b21c98e6ec21b3c2cff8065164dcff6587eeea/docs/perf/vs.md) · [Release thresholds](https://github.com/OmarSiwy/LCGF/blob/18b21c98e6ec21b3c2cff8065164dcff6587eeea/bench/gates/README.md)

Measured with Zig `0.18.0-dev.1151+8dfb7a7cc`. The raw file includes the frame counts, load readings and individual verified window-resize samples.
[Raw measurements and runner metadata](measurements.json)
