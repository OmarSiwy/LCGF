# GUI framework benchmark results

Measured 2026-11-30 06:24 UTC at [`b4343f6b24`](https://github.com/OmarSiwy/LCGF/commit/b4343f6b24aa63ebd1896e6fcd0f22ce50d8446b). [CI run](https://github.com/OmarSiwy/LCGF/actions/runs/46360838742)

AMD EPYC 7763 64-Core Processor, Linux 7.0.0-1020-azure x86_64. Frame harnesses used CPU 2. Start/end load readings ranged from 0.7 to 1.7.

## LCGF against the lowest other measurement

The ratio divides LCGF's measured value by the lowest other value in the same run. Values below 1 favor LCGF. Ties share the comparison column.

| Measurement | LCGF | Lowest other | Ratio |
|---|---|---|---|
| Form frame median | 0.3 µs | 1 µs (LVGL) | 0.300 |
| List frame median | 10.6 µs | 5.8 µs (microui) | 1.828 |
| Text frame median | 0.1 µs | 1.5 µs (LVGL) | 0.067 |
| Springs frame median | 39.5 µs | 20.9 µs (microui) | 1.890 |
| Resize frame median | 29.2 µs | 30.8 µs (microui) | 0.948 |
| First frame | 0.479 ms | 0.47 ms (Nuklear) | 1.018 |
| Idle resident memory | 416 KiB | 416 KiB (Nuklear) | 1.000 |

## Frame time

Each harness ran 3,000 polls per scene in each of 5 runs. Each cell shows the median of the run medians and the median of the run p99s, in microseconds per poll. The cost can include command generation, tessellation or software rasterization depending on the toolkit. Idle polling and idle process wake-ups are separate measurements.

| Framework | Form | List | Text | Springs | Resize | Idle |
|---|---|---|---|---|---|---|
| LCGF | 0.3 / 19.1 | 10.6 / 18.3 | 0.1 / 0.1 | 39.5 / 54.1 | 29.2 / 55.2 | 0.3 / 0.3 |
| Clay | 38.7 / 49.0 | 30.9 / 41.1 | 44.5 / 56.3 | 162.7 / 185.1 | 44.4 / 53.9 | 38.3 / 48.6 |
| Dear ImGui | 23.1 / 33.2 | 15.4 / 23.4 | 124.3 / 150.3 | 74.8 / 89.3 | 115.0 / 194.7 | 23.1 / 31.8 |
| egui | 263.8 / 440.2 | 312.9 / 366.0 | 150.1 / 180.8 | 375.4 / 412.3 | 377.6 / 463.5 | 0.0 / 0.0 |
| Iced | 29.4 / 39.2 | 157.6 / 240.1 | 27.0 / 36.1 | 213.4 / 246.4 | 187.9 / 326.8 | 0.0 / 0.0 |
| LVGL | 1.0 / 1.2 | 1137.0 / 1314.8 | 1.5 / 2.7 | 4256.2 / 4515.1 | 2638.4 / 5107.1 | 0.3 / 0.4 |
| Slint | 31.6 / 440.1 | 1790.2 / 1910.0 | 18.8 / 27.3 | 6412.7 / 6933.5 | 2959.5 / 6085.7 | 0.2 / 0.4 |
| Qt Quick | 91.4 / 114.6 | 145.5 / 175.7 | 158.8 / 200.2 | 15641.6 / 23930.1 | 245.4 / 2577.1 | 3.4 / 4.2 |
| Nuklear | 12.6 / 20.1 | 8.2 / 9.1 | 82.9 / 175.3 | 39.3 / 48.9 | 83.5 / 158.4 | 12.4 / 19.7 |
| microui | 13.5 / 21.0 | 5.8 / 8.6 | 30.2 / 38.3 | 20.9 / 28.3 | 30.8 / 50.3 | 13.5 / 21.2 |
| GTK 4 | 47.8 / 74.5 | 5489.2 / 14670.4 | 47.8 / 90.6 | 1751.5 / 3827.9 | 3266.0 / 7551.8 | 2.6 / 2.8 |
| Qt Widgets | 5265.4 / 6073.3 | 704.7 / 794.6 | 1661.4 / 2278.0 | 11948.0 / 21945.2 | 7360.2 / 9579.8 | 1.6 / 1.7 |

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
| Iced | 5,740 / 5,740 | 5,664 / 5,664 | 8,316 / 8,316 | 4,688 / 4,688 | 10,120 / 10,120 | 5,732 / 5,732 |
| LVGL | 3,556 / 3,556 | 3,476 / 3,476 | 3,492 / 3,492 | 3,684 / 3,684 | 3,504 / 3,504 | 3,556 / 3,556 |
| Slint | 13,948 / 13,948 | 15,564 / 15,564 | 15,840 / 15,840 | 13,652 / 13,652 | 20,948 / 20,948 | 13,924 / 13,924 |
| Qt Quick | 68,732 / 68,732 | 67,692 / 67,692 | 70,308 / 70,308 | 939,188 / 939,188 | 77,628 / 93,840 | 66,852 / 66,852 |
| Nuklear | 2,648 / 2,648 | 2,636 / 2,636 | 2,648 / 2,648 | 2,664 / 2,664 | 2,648 / 2,648 | 2,648 / 2,648 |
| microui | 2,656 / 2,656 | 2,656 / 2,656 | 2,656 / 2,656 | 2,660 / 2,660 | 2,656 / 2,656 | 2,656 / 2,656 |
| GTK 4 | 42,848 / 46,292 | 51,608 / 55,392 | 42,728 / 50,468 | 44,596 / 46,848 | 44,876 / 44,876 | 42,772 / 46,320 |
| Qt Widgets | 36,720 / 36,720 | 39,588 / 39,588 | 38,696 / 38,696 | 59,028 / 59,028 | 46,668 / 54,204 | 36,752 / 36,752 |

## Startup and footprint

Startup is the median of 11 launches to the first completed frame. Idle RSS and the peak observed through the first idle frame include touched shared pages. Executable bytes sum text, read-only data and initialized data in the size build. Mapped libraries are the on-disk sizes of shared objects mapped by the speed build at idle. Clay, Nuklear and microui use static musl builds for startup, idle RSS and idle wake-ups. BSS is zero-initialized address space.

| Framework | Startup ms | Idle RSS KiB | Peak RSS KiB | Wake-ups/s | Executable bytes | BSS bytes | Mapped library bytes |
|---|---|---|---|---|---|---|---|
| LCGF | 0.479 | 416 | 416 | 0.0 | 88,674 | 38,048 | 0 |
| Clay | 0.497 | 424 | 424 | 0.0 | 99,530 | 100,936 | 2,457,760 |
| Dear ImGui | 1.333 | 3548 | 3548 | 0.0 | 757,415 | 61,104 | 3,377,608 |
| egui | 3.706 | 7088 | 7444 | 0.0 | 3,939,941 | 400 | 4,231,432 |
| Iced | 5.050 | 5712 | 5712 | 0.0 | 1,627,364 | 264 | 6,055,936 |
| LVGL | 4.023 | 3448 | 3448 | 30.0 | 659,329 | 1,021,920 | 2,457,760 |
| Slint | 37.244 | 13932 | 13932 | 0.0 | 8,017,341 | 2,312 | 6,752,256 |
| Qt Quick | 94.878 | 66836 | 66836 | 0.0 | 47,927 | 32,240 | 151,370,192 |
| Nuklear | 0.470 | 416 | 416 | 0.0 | 202,313 | 51,496 | 4,029,872 |
| microui | 0.494 | 436 | 436 | 0.0 | 27,498 | 303,128 | 4,029,872 |
| GTK 4 | 102.778 | 42744 | 46320 | 2.0 | 22,279 | 40,184 | 79,052,064 |
| Qt Widgets | 52.731 | 36776 | 36776 | 0.0 | 43,680 | 40,128 | 110,470,864 |

## Window resize to verified pixels

Median / p95 milliseconds across 25 samples per resize type. An independent X11 observer verifies every pixel of the resized window on the X server.

| Framework | Grow | Shrink | Drag and settle |
|---|---|---|---|
| LCGF | 7.36 / 7.87 | 2.59 / 2.74 | 7.17 / 7.68 |
| Clay | 6.76 / 7.09 | 2.50 / 3.01 | 6.14 / 6.55 |
| Dear ImGui | 7.31 / 7.75 | 2.51 / 3.07 | 6.56 / 6.97 |
| egui | 7.48 / 8.01 | 2.53 / 3.04 | 6.50 / 7.65 |
| Iced | 6.87 / 7.80 | 2.50 / 2.88 | 6.12 / 7.71 |
| LVGL | 6.00 / 7.75 | 2.60 / 3.31 | 5.34 / 7.18 |
| Slint | 10.73 / 11.23 | 2.61 / 2.78 | 10.77 / 12.52 |
| Qt Quick | 15.33 / 15.52 | 7.62 / 8.02 | 23.84 / 25.33 |
| Nuklear | 6.08 / 7.04 | 2.57 / 3.07 | 5.90 / 7.05 |
| microui | 6.52 / 8.51 | 2.57 / 3.05 | 5.73 / 10.75 |
| GTK 4 | 39.94 / 42.60 | 18.66 / 21.88 | 34.68 / 36.20 |
| Qt Widgets | 16.25 / 16.51 | 7.63 / 7.89 | 24.23 / 25.09 |

[Workloads and adapter boundaries](https://github.com/OmarSiwy/LCGF/tree/b4343f6b24aa63ebd1896e6fcd0f22ce50d8446b/bench/vs) · [Release thresholds](https://github.com/OmarSiwy/LCGF/blob/b4343f6b24aa63ebd1896e6fcd0f22ce50d8446b/bench/gates/README.md)

Measured with Zig `0.18.0-dev.1151+8dfb7a7cc`. The raw file includes the frame counts, load readings and individual verified window-resize samples.
[Raw measurements and runner metadata](measurements.json)
