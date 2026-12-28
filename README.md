# GUI framework benchmark results

Measured 2026-12-28 13:56 UTC at [`0a907e1bfe`](https://github.com/OmarSiwy/LCGF/commit/0a907e1bfe481244cfe7e191d51bb7deddca10c5). [CI run](https://github.com/OmarSiwy/LCGF/actions/runs/52301498599)

AMD EPYC 7763 64-Core Processor, Linux 7.0.0-1024-azure x86_64. Frame harnesses used CPU 2. Start/end load readings ranged from 0.7 to 1.7.

## LCGF against the lowest other measurement

The ratio divides LCGF's measured value by the lowest other value in the same run. Values below 1 favor LCGF. Ties share the comparison column.

| Measurement | LCGF | Lowest other | Ratio |
|---|---|---|---|
| Form frame median | 0.3 µs | 1 µs (LVGL) | 0.300 |
| List frame median | 10.6 µs | 5.8 µs (microui) | 1.828 |
| Text frame median | 0.1 µs | 1.5 µs (LVGL) | 0.067 |
| Springs frame median | 38.8 µs | 20.9 µs (microui) | 1.856 |
| Resize frame median | 28.9 µs | 31.1 µs (microui) | 0.929 |
| First frame | 0.578 ms | 0.465 ms (Nuklear) | 1.242 |
| Idle resident memory | 416 KiB | 416 KiB (Nuklear) | 1.000 |

## Frame time

Each harness ran 3,000 polls per scene in each of 5 runs. Each cell shows the median of the run medians and the median of the run p99s, in microseconds per poll. The cost can include command generation, tessellation or software rasterization depending on the toolkit. Idle polling and idle process wake-ups are separate measurements.

| Framework | Form | List | Text | Springs | Resize | Idle |
|---|---|---|---|---|---|---|
| LCGF | 0.3 / 19.2 | 10.6 / 18.3 | 0.1 / 0.1 | 38.8 / 54.0 | 28.9 / 38.0 | 0.3 / 0.3 |
| Clay | 38.6 / 47.4 | 30.8 / 39.8 | 44.3 / 54.5 | 162.8 / 187.7 | 44.4 / 54.5 | 38.4 / 46.7 |
| Dear ImGui | 22.9 / 32.4 | 15.5 / 23.8 | 125.8 / 144.6 | 75.0 / 90.3 | 113.6 / 190.0 | 23.0 / 43.3 |
| egui | 263.8 / 442.7 | 309.6 / 366.5 | 149.3 / 182.0 | 375.1 / 415.7 | 376.9 / 478.0 | 0.0 / 0.0 |
| Iced | 30.4 / 40.1 | 160.0 / 242.9 | 26.7 / 36.0 | 213.1 / 243.4 | 188.1 / 335.1 | 0.0 / 0.0 |
| LVGL | 1.0 / 1.3 | 1121.0 / 1293.1 | 1.5 / 2.7 | 4270.9 / 4556.5 | 2637.9 / 5132.5 | 0.3 / 0.4 |
| Slint | 31.6 / 442.0 | 1797.1 / 1928.6 | 18.7 / 27.4 | 6418.4 / 6891.4 | 2978.4 / 6207.4 | 0.2 / 0.3 |
| Qt Quick | 75.7 / 99.3 | 113.6 / 142.5 | 129.4 / 153.1 | 16396.1 / 24323.3 | 211.4 / 2611.9 | 3.4 / 4.1 |
| Nuklear | 12.5 / 20.2 | 8.2 / 12.1 | 82.9 / 220.3 | 39.3 / 47.1 | 84.2 / 226.9 | 12.4 / 19.8 |
| microui | 13.5 / 21.2 | 5.8 / 6.0 | 30.6 / 38.6 | 20.9 / 28.5 | 31.1 / 50.8 | 13.5 / 21.1 |
| GTK 4 | 48.2 / 78.7 | 12919.8 / 15380.2 | 69.5 / 97.9 | 1762.1 / 4034.5 | 3297.9 / 7706.3 | 2.6 / 3.4 |
| Qt Widgets | 5280.6 / 5728.9 | 688.5 / 797.9 | 1644.7 / 1794.6 | 12089.7 / 14984.9 | 7430.5 / 9830.3 | 1.6 / 1.7 |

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
| Slint | 745 | 3000 | 1 | 3000 | 3000 | 1 |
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
| Iced | 5,744 / 5,744 | 5,664 / 5,664 | 8,312 / 8,312 | 4,688 / 4,688 | 10,096 / 10,096 | 5,732 / 5,732 |
| LVGL | 3,556 / 3,556 | 3,476 / 3,476 | 3,492 / 3,492 | 3,684 / 3,684 | 3,504 / 3,504 | 3,556 / 3,556 |
| Slint | 13,956 / 13,956 | 15,564 / 15,564 | 15,836 / 15,836 | 13,652 / 13,652 | 20,948 / 20,948 | 13,932 / 13,932 |
| Qt Quick | 68,732 / 68,732 | 67,688 / 67,688 | 70,312 / 70,312 | 939,188 / 939,188 | 76,348 / 93,848 | 66,852 / 66,852 |
| Nuklear | 2,648 / 2,648 | 2,636 / 2,636 | 2,648 / 2,648 | 2,664 / 2,664 | 2,648 / 2,648 | 2,648 / 2,648 |
| microui | 2,656 / 2,656 | 2,656 / 2,656 | 2,656 / 2,656 | 2,660 / 2,660 | 2,656 / 2,656 | 2,656 / 2,656 |
| GTK 4 | 42,844 / 46,292 | 51,604 / 55,392 | 42,624 / 50,300 | 44,600 / 46,784 | 44,904 / 44,904 | 42,768 / 46,320 |
| Qt Widgets | 36,720 / 36,720 | 39,588 / 39,588 | 38,696 / 38,696 | 59,028 / 59,028 | 46,748 / 55,028 | 36,756 / 36,756 |

## Startup and footprint

Startup is the median of 11 launches to the first completed frame. Idle RSS and the peak observed through the first idle frame include touched shared pages. Executable bytes sum text, read-only data and initialized data in the size build. Mapped libraries are the on-disk sizes of shared objects mapped by the speed build at idle. Clay, Nuklear and microui use static musl builds for startup, idle RSS and idle wake-ups. BSS is zero-initialized address space.

| Framework | Startup ms | Idle RSS KiB | Peak RSS KiB | Wake-ups/s | Executable bytes | BSS bytes | Mapped library bytes |
|---|---|---|---|---|---|---|---|
| LCGF | 0.578 | 416 | 416 | 0.0 | 88,616 | 38,104 | 0 |
| Clay | 0.493 | 424 | 424 | 0.0 | 99,530 | 100,936 | 2,457,760 |
| Dear ImGui | 1.439 | 3548 | 3548 | 0.0 | 757,415 | 61,104 | 3,377,608 |
| egui | 3.872 | 7088 | 7444 | 0.0 | 3,939,941 | 400 | 4,231,432 |
| Iced | 5.106 | 5712 | 5712 | 0.0 | 1,627,364 | 264 | 6,055,936 |
| LVGL | 4.179 | 3448 | 3448 | 30.0 | 659,329 | 1,021,920 | 2,457,760 |
| Slint | 38.305 | 13932 | 13932 | 0.0 | 8,017,341 | 2,312 | 6,752,256 |
| Qt Quick | 97.317 | 66832 | 66832 | 0.0 | 47,927 | 32,240 | 151,370,192 |
| Nuklear | 0.465 | 416 | 416 | 0.0 | 202,313 | 51,496 | 4,029,872 |
| microui | 0.496 | 436 | 436 | 0.0 | 27,498 | 303,128 | 4,029,872 |
| GTK 4 | 105.253 | 42740 | 46320 | 2.0 | 22,279 | 40,184 | 79,052,064 |
| Qt Widgets | 53.701 | 36776 | 36776 | 0.0 | 43,680 | 40,128 | 110,470,864 |

## Window resize to verified pixels

Median / p95 milliseconds across 25 samples per resize type. An independent X11 observer verifies every pixel of the resized window on the X server.

| Framework | Grow | Shrink | Drag and settle |
|---|---|---|---|
| LCGF | 7.61 / 7.95 | 2.52 / 2.65 | 7.26 / 8.40 |
| Clay | 7.06 / 7.58 | 2.48 / 2.87 | 6.67 / 7.22 |
| Dear ImGui | 7.33 / 8.04 | 2.49 / 2.88 | 6.89 / 8.44 |
| egui | 7.59 / 8.12 | 2.49 / 2.62 | 6.96 / 7.43 |
| Iced | 7.84 / 8.62 | 2.55 / 3.02 | 7.82 / 8.73 |
| LVGL | 7.00 / 7.39 | 2.45 / 2.84 | 6.17 / 6.88 |
| Slint | 10.85 / 11.53 | 2.67 / 2.82 | 11.76 / 16.00 |
| Qt Quick | 15.37 / 16.15 | 7.66 / 8.43 | 25.03 / 29.10 |
| Nuklear | 6.90 / 7.30 | 2.46 / 2.92 | 6.54 / 7.46 |
| microui | 6.96 / 7.28 | 2.59 / 3.03 | 6.46 / 7.12 |
| GTK 4 | 40.36 / 45.03 | 19.14 / 21.65 | 35.79 / 39.86 |
| Qt Widgets | 16.03 / 16.48 | 7.64 / 8.02 | 24.74 / 26.35 |

[Workloads and adapter boundaries](https://github.com/OmarSiwy/LCGF/tree/0a907e1bfe481244cfe7e191d51bb7deddca10c5/bench/vs) · [Release thresholds](https://github.com/OmarSiwy/LCGF/blob/0a907e1bfe481244cfe7e191d51bb7deddca10c5/bench/gates/README.md)

Measured with Zig `0.18.0-dev.1151+8dfb7a7cc`. The raw file includes the frame counts, load readings and individual verified window-resize samples.
[Raw measurements and runner metadata](measurements.json)
