# GUI framework benchmark results

Measured 2026-11-30 03:35 UTC at [`0715b01987`](https://github.com/OmarSiwy/LCGF/commit/0715b01987ba49d36198861b581a4f03eb2340a9). [CI run](https://github.com/OmarSiwy/LCGF/actions/runs/46343011676)

AMD EPYC 7763 64-Core Processor, Linux 7.0.0-1020-azure x86_64. Frame harnesses used CPU 2. Start/end load readings ranged from 0.6 to 1.6.

## LCGF against the lowest other measurement

The ratio divides LCGF's measured value by the lowest other value in the same run. Values below 1 favor LCGF. Ties share the comparison column.

| Measurement | LCGF | Lowest other | Ratio |
|---|---|---|---|
| Form frame median | 0.3 µs | 1 µs (LVGL) | 0.300 |
| List frame median | 10.6 µs | 5.9 µs (microui) | 1.797 |
| Text frame median | 0.1 µs | 1.5 µs (LVGL) | 0.067 |
| Springs frame median | 39 µs | 20.9 µs (microui) | 1.866 |
| Resize frame median | 29 µs | 30.7 µs (microui) | 0.945 |
| First frame | 0.507 ms | 0.512 ms (Clay) | 0.990 |
| Idle resident memory | 416 KiB | 416 KiB (Nuklear) | 1.000 |

## Frame time

Each harness ran 3,000 polls per scene in each of 5 runs. Each cell shows the median of the run medians and the median of the run p99s, in microseconds per poll. The cost can include command generation, tessellation or software rasterization depending on the toolkit. Idle polling and idle process wake-ups are separate measurements.

| Framework | Form | List | Text | Springs | Resize | Idle |
|---|---|---|---|---|---|---|
| LCGF | 0.3 / 19.7 | 10.6 / 18.7 | 0.1 / 0.1 | 39.0 / 51.8 | 29.0 / 38.4 | 0.3 / 0.3 |
| Clay | 38.8 / 50.4 | 30.9 / 41.5 | 44.3 / 55.9 | 163.0 / 193.3 | 44.3 / 55.4 | 38.7 / 48.6 |
| Dear ImGui | 23.1 / 33.6 | 15.4 / 25.5 | 125.3 / 156.7 | 75.1 / 95.9 | 114.2 / 194.3 | 23.1 / 35.2 |
| egui | 266.1 / 450.3 | 308.4 / 353.5 | 149.6 / 180.2 | 372.2 / 408.0 | 375.5 / 471.3 | 0.0 / 0.0 |
| Iced | 30.1 / 39.7 | 162.4 / 251.0 | 26.9 / 37.1 | 212.8 / 243.9 | 187.7 / 329.4 | 0.0 / 0.0 |
| LVGL | 1.0 / 1.3 | 1139.8 / 1332.8 | 1.5 / 2.8 | 4314.7 / 4586.9 | 2647.8 / 5171.0 | 0.3 / 0.4 |
| Slint | 31.9 / 449.8 | 1784.9 / 1944.7 | 19.0 / 27.9 | 6407.8 / 6808.2 | 2999.0 / 6320.8 | 0.2 / 0.3 |
| Qt Quick | 76.3 / 101.4 | 116.7 / 148.3 | 130.3 / 162.3 | 16915.3 / 23514.5 | 265.4 / 2855.6 | 3.3 / 3.7 |
| Nuklear | 12.6 / 20.4 | 8.3 / 12.4 | 90.4 / 224.4 | 39.3 / 50.1 | 139.6 / 248.8 | 12.4 / 20.1 |
| microui | 13.5 / 21.3 | 5.9 / 9.5 | 30.3 / 40.3 | 20.9 / 29.1 | 30.7 / 50.7 | 13.5 / 21.4 |
| GTK 4 | 47.8 / 79.2 | 13737.6 / 16274.3 | 48.3 / 89.8 | 1777.4 / 4367.5 | 3416.1 / 7949.8 | 2.6 / 3.3 |
| Qt Widgets | 5364.9 / 5732.7 | 710.6 / 831.1 | 1659.8 / 1829.3 | 12754.9 / 15859.4 | 7562.7 / 9878.7 | 1.6 / 1.7 |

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
| Slint | 752 | 3000 | 1 | 3000 | 3000 | 1 |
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
| Iced | 5,744 / 5,744 | 5,668 / 5,668 | 8,312 / 8,312 | 4,688 / 4,688 | 10,096 / 10,096 | 5,732 / 5,732 |
| LVGL | 3,556 / 3,556 | 3,476 / 3,476 | 3,492 / 3,492 | 3,684 / 3,684 | 3,504 / 3,504 | 3,556 / 3,556 |
| Slint | 13,956 / 13,956 | 15,564 / 15,564 | 15,840 / 15,840 | 13,656 / 13,656 | 20,948 / 20,948 | 13,928 / 13,928 |
| Qt Quick | 68,728 / 68,728 | 67,684 / 67,684 | 70,308 / 70,308 | 939,188 / 939,188 | 77,692 / 93,852 | 66,848 / 66,848 |
| Nuklear | 2,648 / 2,648 | 2,636 / 2,636 | 2,648 / 2,648 | 2,664 / 2,664 | 2,648 / 2,648 | 2,648 / 2,648 |
| microui | 2,656 / 2,656 | 2,656 / 2,656 | 2,656 / 2,656 | 2,660 / 2,660 | 2,656 / 2,656 | 2,656 / 2,656 |
| GTK 4 | 42,868 / 46,320 | 51,608 / 55,392 | 42,624 / 50,300 | 44,572 / 46,784 | 44,892 / 44,892 | 42,772 / 46,320 |
| Qt Widgets | 36,720 / 36,720 | 39,588 / 39,588 | 38,700 / 38,700 | 59,028 / 59,028 | 45,888 / 54,628 | 36,756 / 36,756 |

## Startup and footprint

Startup is the median of 11 launches to the first completed frame. Idle RSS and the peak observed through the first idle frame include touched shared pages. Executable bytes sum text, read-only data and initialized data in the size build. Mapped libraries are the on-disk sizes of shared objects mapped by the speed build at idle. Clay, Nuklear and microui use static musl builds for startup, idle RSS and idle wake-ups. BSS is zero-initialized address space.

| Framework | Startup ms | Idle RSS KiB | Peak RSS KiB | Wake-ups/s | Executable bytes | BSS bytes | Mapped library bytes |
|---|---|---|---|---|---|---|---|
| LCGF | 0.507 | 416 | 416 | 0.0 | 88,674 | 38,048 | 0 |
| Clay | 0.512 | 424 | 424 | 0.0 | 99,530 | 100,936 | 2,457,760 |
| Dear ImGui | 1.510 | 3548 | 3548 | 0.0 | 757,415 | 61,104 | 3,377,608 |
| egui | 3.824 | 7088 | 7444 | 0.0 | 3,939,941 | 400 | 4,231,432 |
| Iced | 5.483 | 5712 | 5712 | 0.0 | 1,627,364 | 264 | 6,055,936 |
| LVGL | 4.512 | 3448 | 3448 | 30.0 | 659,329 | 1,021,920 | 2,457,760 |
| Slint | 38.070 | 13932 | 13932 | 0.0 | 8,017,341 | 2,312 | 6,752,256 |
| Qt Quick | 99.016 | 66836 | 66836 | 0.0 | 47,927 | 32,240 | 151,370,192 |
| Nuklear | 0.516 | 416 | 416 | 0.0 | 202,313 | 51,496 | 4,029,872 |
| microui | 0.551 | 436 | 436 | 0.0 | 27,498 | 303,128 | 4,029,872 |
| GTK 4 | 107.005 | 42716 | 46292 | 2.0 | 22,279 | 40,184 | 79,052,064 |
| Qt Widgets | 51.990 | 36776 | 36776 | 0.0 | 43,680 | 40,128 | 110,470,864 |

## Window resize to verified pixels

Median / p95 milliseconds across 25 samples per resize type. An independent X11 observer verifies every pixel of the resized window on the X server.

| Framework | Grow | Shrink | Drag and settle |
|---|---|---|---|
| LCGF | 7.42 / 8.04 | 2.58 / 2.85 | 7.51 / 8.31 |
| Clay | 6.96 / 7.79 | 2.60 / 3.16 | 6.37 / 7.71 |
| Dear ImGui | 7.22 / 7.77 | 2.46 / 3.40 | 6.68 / 6.93 |
| egui | 7.65 / 7.89 | 2.56 / 3.08 | 6.93 / 7.65 |
| Iced | 7.63 / 8.16 | 2.46 / 2.78 | 7.30 / 7.72 |
| LVGL | 6.55 / 8.78 | 2.59 / 2.89 | 5.85 / 6.95 |
| Slint | 10.72 / 11.24 | 2.52 / 2.72 | 11.38 / 14.27 |
| Qt Quick | 15.27 / 15.51 | 7.60 / 7.91 | 24.23 / 26.12 |
| Nuklear | 6.91 / 9.30 | 2.46 / 2.86 | 6.23 / 6.65 |
| microui | 6.93 / 8.80 | 2.50 / 2.85 | 6.35 / 9.01 |
| GTK 4 | 40.49 / 41.15 | 18.40 / 21.26 | 35.47 / 36.79 |
| Qt Widgets | 16.22 / 16.55 | 7.67 / 7.95 | 24.44 / 26.04 |

[Workloads and adapter boundaries](https://github.com/OmarSiwy/LCGF/blob/0715b01987ba49d36198861b581a4f03eb2340a9/docs/perf/vs.md) · [Release thresholds](https://github.com/OmarSiwy/LCGF/blob/0715b01987ba49d36198861b581a4f03eb2340a9/bench/gates/README.md)

Measured with Zig `0.18.0-dev.1151+8dfb7a7cc`. The raw file includes the frame counts, load readings and individual verified window-resize samples.
[Raw measurements and runner metadata](measurements.json)
