# GUI framework benchmark results

Measured 2026-11-30 04:19 UTC at [`856f3c96a1`](https://github.com/OmarSiwy/LCGF/commit/856f3c96a161423a9dc706f0e710173daca2314a). [CI run](https://github.com/OmarSiwy/LCGF/actions/runs/46347481897)

AMD EPYC 7763 64-Core Processor, Linux 7.0.0-1020-azure x86_64. Frame harnesses used CPU 2. Start/end load readings ranged from 0.8 to 1.7.

## LCGF against the lowest other measurement

The ratio divides LCGF's measured value by the lowest other value in the same run. Values below 1 favor LCGF. Ties share the comparison column.

| Measurement | LCGF | Lowest other | Ratio |
|---|---|---|---|
| Form frame median | 0.3 µs | 1 µs (LVGL) | 0.300 |
| List frame median | 10.6 µs | 5.9 µs (microui) | 1.797 |
| Text frame median | 0.1 µs | 1.5 µs (LVGL) | 0.067 |
| Springs frame median | 39.4 µs | 21 µs (microui) | 1.876 |
| Resize frame median | 29.2 µs | 30.8 µs (microui) | 0.948 |
| First frame | 0.49 ms | 0.453 ms (Nuklear) | 1.082 |
| Idle resident memory | 416 KiB | 416 KiB (Nuklear) | 1.000 |

## Frame time

Each harness ran 3,000 polls per scene in each of 5 runs. Each cell shows the median of the run medians and the median of the run p99s, in microseconds per poll. The cost can include command generation, tessellation or software rasterization depending on the toolkit. Idle polling and idle process wake-ups are separate measurements.

| Framework | Form | List | Text | Springs | Resize | Idle |
|---|---|---|---|---|---|---|
| LCGF | 0.3 / 19.6 | 10.6 / 18.3 | 0.1 / 0.1 | 39.4 / 51.8 | 29.2 / 38.2 | 0.3 / 0.3 |
| Clay | 38.6 / 47.4 | 30.9 / 39.7 | 44.4 / 54.1 | 162.5 / 180.9 | 44.1 / 54.4 | 38.5 / 47.3 |
| Dear ImGui | 23.0 / 32.6 | 15.4 / 23.5 | 123.0 / 137.8 | 74.7 / 88.9 | 113.0 / 188.0 | 23.1 / 33.9 |
| egui | 261.2 / 436.1 | 307.3 / 358.2 | 148.3 / 181.7 | 370.7 / 415.5 | 370.8 / 459.5 | 0.0 / 0.0 |
| Iced | 29.5 / 38.6 | 160.2 / 240.2 | 26.9 / 37.6 | 211.9 / 234.9 | 186.4 / 325.4 | 0.0 / 0.0 |
| LVGL | 1.0 / 1.2 | 1129.4 / 1299.6 | 1.5 / 2.7 | 4402.2 / 4534.0 | 2626.1 / 5110.2 | 0.3 / 0.3 |
| Slint | 31.7 / 435.7 | 1763.6 / 1907.0 | 18.7 / 26.9 | 6383.2 / 6988.7 | 2933.0 / 6054.9 | 0.2 / 0.3 |
| Qt Quick | 93.1 / 118.6 | 150.1 / 178.3 | 165.0 / 194.3 | 15272.0 / 26111.6 | 241.7 / 2487.8 | 3.3 / 3.6 |
| Nuklear | 12.5 / 20.0 | 8.2 / 13.6 | 82.9 / 138.6 | 39.3 / 46.9 | 83.5 / 107.7 | 12.4 / 19.8 |
| microui | 13.5 / 21.2 | 5.9 / 6.5 | 30.4 / 38.6 | 21.0 / 28.3 | 30.8 / 51.1 | 13.5 / 20.7 |
| GTK 4 | 47.3 / 84.8 | 4629.9 / 16115.0 | 49.0 / 95.1 | 1741.1 / 3948.1 | 3265.1 / 7669.2 | 2.6 / 3.3 |
| Qt Widgets | 5259.5 / 5920.0 | 691.3 / 787.0 | 1631.8 / 2138.9 | 11679.0 / 14906.5 | 7331.8 / 9696.2 | 1.6 / 1.7 |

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
| Slint | 746 | 3000 | 1 | 3000 | 3000 | 1 |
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
| Iced | 5,744 / 5,744 | 5,668 / 5,668 | 8,312 / 8,312 | 4,688 / 4,688 | 10,120 / 10,120 | 5,732 / 5,732 |
| LVGL | 3,556 / 3,556 | 3,476 / 3,476 | 3,492 / 3,492 | 3,684 / 3,684 | 3,504 / 3,504 | 3,556 / 3,556 |
| Slint | 13,952 / 13,952 | 15,564 / 15,564 | 15,836 / 15,836 | 13,652 / 13,652 | 20,948 / 20,948 | 13,928 / 13,928 |
| Qt Quick | 68,732 / 68,732 | 67,688 / 67,688 | 70,308 / 70,308 | 939,188 / 939,188 | 77,688 / 93,856 | 66,852 / 66,852 |
| Nuklear | 2,648 / 2,648 | 2,636 / 2,636 | 2,648 / 2,648 | 2,664 / 2,664 | 2,648 / 2,648 | 2,648 / 2,648 |
| microui | 2,656 / 2,656 | 2,656 / 2,656 | 2,656 / 2,656 | 2,660 / 2,660 | 2,656 / 2,656 | 2,656 / 2,656 |
| GTK 4 | 42,848 / 46,320 | 51,608 / 55,392 | 42,624 / 50,300 | 44,600 / 46,784 | 44,892 / 44,892 | 42,772 / 46,320 |
| Qt Widgets | 36,720 / 36,720 | 39,588 / 39,588 | 38,696 / 38,696 | 59,028 / 59,028 | 46,532 / 55,184 | 36,756 / 36,756 |

## Startup and footprint

Startup is the median of 11 launches to the first completed frame. Idle RSS and the peak observed through the first idle frame include touched shared pages. Executable bytes sum text, read-only data and initialized data in the size build. Mapped libraries are the on-disk sizes of shared objects mapped by the speed build at idle. Clay, Nuklear and microui use static musl builds for startup, idle RSS and idle wake-ups. BSS is zero-initialized address space.

| Framework | Startup ms | Idle RSS KiB | Peak RSS KiB | Wake-ups/s | Executable bytes | BSS bytes | Mapped library bytes |
|---|---|---|---|---|---|---|---|
| LCGF | 0.490 | 416 | 416 | 0.0 | 88,674 | 38,048 | 0 |
| Clay | 0.491 | 424 | 424 | 0.0 | 99,530 | 100,936 | 2,457,760 |
| Dear ImGui | 1.335 | 3548 | 3548 | 0.0 | 757,415 | 61,104 | 3,377,608 |
| egui | 3.755 | 7088 | 7444 | 0.0 | 3,939,941 | 400 | 4,231,432 |
| Iced | 5.194 | 5712 | 5712 | 0.0 | 1,627,364 | 264 | 6,055,936 |
| LVGL | 4.068 | 3448 | 3448 | 30.0 | 659,329 | 1,021,920 | 2,457,760 |
| Slint | 36.591 | 13928 | 13928 | 0.0 | 8,017,341 | 2,312 | 6,752,256 |
| Qt Quick | 93.281 | 66836 | 66836 | 0.0 | 47,927 | 32,240 | 151,370,192 |
| Nuklear | 0.453 | 416 | 416 | 0.0 | 202,313 | 51,496 | 4,029,872 |
| microui | 0.499 | 436 | 436 | 0.0 | 27,498 | 303,128 | 4,029,872 |
| GTK 4 | 103.548 | 42744 | 46320 | 2.0 | 22,279 | 40,184 | 79,052,064 |
| Qt Widgets | 52.199 | 36776 | 36776 | 0.0 | 43,680 | 40,128 | 110,470,864 |

## Window resize to verified pixels

Median / p95 milliseconds across 25 samples per resize type. An independent X11 observer verifies every pixel of the resized window on the X server.

| Framework | Grow | Shrink | Drag and settle |
|---|---|---|---|
| LCGF | 6.96 / 7.57 | 2.47 / 2.72 | 6.67 / 7.92 |
| Clay | 6.09 / 7.47 | 2.38 / 2.89 | 5.31 / 6.40 |
| Dear ImGui | 7.41 / 8.59 | 2.49 / 2.80 | 6.42 / 7.19 |
| egui | 7.63 / 9.40 | 2.58 / 2.77 | 6.51 / 7.67 |
| Iced | 7.35 / 7.77 | 2.50 / 2.60 | 7.01 / 7.71 |
| LVGL | 6.79 / 7.15 | 2.39 / 3.02 | 5.84 / 6.21 |
| Slint | 10.64 / 11.20 | 2.63 / 3.83 | 10.80 / 14.25 |
| Qt Quick | 15.32 / 17.29 | 7.76 / 8.10 | 23.16 / 30.77 |
| Nuklear | 6.76 / 7.66 | 2.59 / 3.12 | 6.20 / 7.05 |
| microui | 6.65 / 7.28 | 2.54 / 2.96 | 5.75 / 6.29 |
| GTK 4 | 40.05 / 40.90 | 19.00 / 21.48 | 34.56 / 35.67 |
| Qt Widgets | 15.97 / 16.68 | 7.62 / 8.79 | 23.42 / 24.67 |

[Workloads and adapter boundaries](https://github.com/OmarSiwy/LCGF/blob/856f3c96a161423a9dc706f0e710173daca2314a/docs/perf/vs.md) · [Release thresholds](https://github.com/OmarSiwy/LCGF/blob/856f3c96a161423a9dc706f0e710173daca2314a/bench/gates/README.md)

Measured with Zig `0.18.0-dev.1151+8dfb7a7cc`. The raw file includes the frame counts, load readings and individual verified window-resize samples.
[Raw measurements and runner metadata](measurements.json)
