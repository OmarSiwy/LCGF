# GUI framework benchmark results

Measured 2026-11-30 06:57 UTC at [`9de9488c77`](https://github.com/OmarSiwy/LCGF/commit/9de9488c77d62c88ac8f907e7d95e349783c0202). [CI run](https://github.com/OmarSiwy/LCGF/actions/runs/46365634719)

AMD EPYC 9V74 80-Core Processor, Linux 7.0.0-1020-azure x86_64. Frame harnesses used CPU 2. Start/end load readings ranged from 0.8 to 1.6.

## LCGF against the lowest other measurement

The ratio divides LCGF's measured value by the lowest other value in the same run. Values below 1 favor LCGF. Ties share the comparison column.

| Measurement | LCGF | Lowest other | Ratio |
|---|---|---|---|
| Form frame median | 0.1 µs | 0.8 µs (LVGL) | 0.125 |
| List frame median | 8.9 µs | 4.7 µs (microui) | 1.894 |
| Text frame median | 0.1 µs | 1.2 µs (LVGL) | 0.083 |
| Springs frame median | 30.4 µs | 16.9 µs (microui) | 1.799 |
| Resize frame median | 24.2 µs | 24.3 µs (microui) | 0.996 |
| First frame | 0.394 ms | 0.38 ms (Nuklear) | 1.039 |
| Idle resident memory | 416 KiB | 416 KiB (Nuklear) | 1.000 |

## Frame time

Each harness ran 3,000 polls per scene in each of 5 runs. Each cell shows the median of the run medians and the median of the run p99s, in microseconds per poll. The cost can include command generation, tessellation or software rasterization depending on the toolkit. Idle polling and idle process wake-ups are separate measurements.

| Framework | Form | List | Text | Springs | Resize | Idle |
|---|---|---|---|---|---|---|
| LCGF | 0.1 / 15.7 | 8.9 / 15.0 | 0.1 / 0.1 | 30.4 / 39.6 | 24.2 / 31.4 | 0.1 / 0.1 |
| Clay | 32.4 / 40.9 | 26.1 / 34.1 | 36.8 / 44.7 | 123.0 / 138.6 | 36.6 / 45.9 | 32.4 / 40.3 |
| Dear ImGui | 16.3 / 23.5 | 12.7 / 19.3 | 96.3 / 111.2 | 67.8 / 80.4 | 91.6 / 153.2 | 16.2 / 23.8 |
| egui | 203.2 / 357.2 | 245.7 / 274.3 | 115.8 / 136.6 | 287.2 / 318.1 | 284.0 / 353.5 | 0.0 / 0.0 |
| Iced | 24.8 / 33.7 | 123.4 / 184.1 | 21.9 / 29.6 | 166.4 / 190.8 | 146.3 / 288.0 | 0.0 / 0.0 |
| LVGL | 0.8 / 1.0 | 833.4 / 963.9 | 1.2 / 2.2 | 3574.1 / 3668.9 | 2013.4 / 3877.3 | 0.3 / 0.3 |
| Slint | 25.1 / 348.2 | 1448.3 / 1546.6 | 15.2 / 22.1 | 5509.1 / 5776.8 | 2481.8 / 5196.2 | 0.2 / 0.2 |
| Qt Quick | 59.7 / 73.7 | 91.8 / 107.7 | 99.0 / 115.8 | 13134.0 / 17626.1 | 174.7 / 2411.8 | 2.7 / 3.2 |
| Nuklear | 8.9 / 15.2 | 6.1 / 8.2 | 64.2 / 76.1 | 27.7 / 35.9 | 64.3 / 80.4 | 8.9 / 15.1 |
| microui | 10.3 / 17.1 | 4.7 / 5.1 | 23.8 / 32.1 | 16.9 / 26.3 | 24.3 / 39.1 | 10.3 / 17.2 |
| GTK 4 | 40.9 / 58.4 | 3060.4 / 12896.4 | 32.7 / 47.0 | 1310.9 / 2950.7 | 2283.5 / 5419.4 | 2.6 / 2.8 |
| Qt Widgets | 1869.1 / 2007.5 | 554.9 / 613.4 | 1483.7 / 1826.5 | 9748.4 / 12138.4 | 5611.3 / 7504.2 | 1.4 / 1.5 |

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
| Slint | 687 | 3000 | 1 | 3000 | 3000 | 1 |
| Qt Quick | 3000 | 3000 | 3000 | 3000 | 3000 | 2 |
| Nuklear | 3000 | 3000 | 3000 | 3000 | 3000 | 3000 |
| microui | 3000 | 3000 | 3000 | 3000 | 3000 | 3000 |
| GTK 4 | 3000 | 3000 | 3000 | 3000 | 3000 | 1 |
| Qt Widgets | 3000 | 3000 | 3000 | 3000 | 3000 | 1 |

## Resident memory by workload

Each cell shows end-of-scene RSS / peak RSS in KiB. Each run launches a fresh speed-build process. Linux reports its resident pages after 3,000 polls and the highest resident count since launch. Both columns are medians across runs and include resident shared pages.

| Framework | Form | List | Text | Springs | Resize | Idle |
|---|---|---|---|---|---|---|
| LCGF | 524 / 524 | 504 / 504 | 520 / 520 | 1,512 / 1,512 | 520 / 520 | 524 / 524 |
| Clay | 2,140 / 2,140 | 2,124 / 2,124 | 2,128 / 2,128 | 2,444 / 2,444 | 2,132 / 2,132 | 2,140 / 2,140 |
| Dear ImGui | 3,644 / 3,644 | 3,648 / 3,648 | 3,936 / 3,936 | 3,828 / 3,912 | 4,356 / 4,444 | 3,644 / 3,644 |
| egui | 7,252 / 7,572 | 7,348 / 7,348 | 8,144 / 8,164 | 6,096 / 6,096 | 9,272 / 9,272 | 7,488 / 7,572 |
| Iced | 5,808 / 5,808 | 5,732 / 5,732 | 8,376 / 8,376 | 4,752 / 4,752 | 10,180 / 10,180 | 5,796 / 5,796 |
| LVGL | 3,636 / 3,636 | 3,620 / 3,620 | 3,636 / 3,636 | 3,828 / 3,828 | 3,648 / 3,648 | 3,636 / 3,636 |
| Slint | 14,016 / 14,016 | 15,628 / 15,628 | 15,900 / 15,900 | 13,720 / 13,720 | 21,012 / 21,012 | 13,996 / 13,996 |
| Qt Quick | 68,792 / 68,792 | 67,756 / 67,756 | 70,376 / 70,376 | 939,252 / 939,252 | 77,760 / 93,916 | 66,912 / 66,912 |
| Nuklear | 2,712 / 2,712 | 2,700 / 2,700 | 2,712 / 2,712 | 2,728 / 2,728 | 2,712 / 2,712 | 2,712 / 2,712 |
| microui | 2,720 / 2,720 | 2,720 / 2,720 | 2,720 / 2,720 | 2,724 / 2,724 | 2,720 / 2,720 | 2,720 / 2,720 |
| GTK 4 | 42,968 / 46,384 | 51,860 / 55,828 | 42,696 / 50,372 | 44,652 / 46,848 | 44,892 / 44,892 | 42,836 / 46,384 |
| Qt Widgets | 36,776 / 36,776 | 39,644 / 39,644 | 38,752 / 38,752 | 59,084 / 59,084 | 47,136 / 55,876 | 36,812 / 36,812 |

## Startup and footprint

Startup is the median of 11 launches to the first completed frame. Idle RSS and the peak observed through the first idle frame include touched shared pages. Executable bytes sum text, read-only data and initialized data in the size build. Mapped libraries are the on-disk sizes of shared objects mapped by the speed build at idle. Clay, Nuklear and microui use static musl builds for startup, idle RSS and idle wake-ups. BSS is zero-initialized address space.

| Framework | Startup ms | Idle RSS KiB | Peak RSS KiB | Wake-ups/s | Executable bytes | BSS bytes | Mapped library bytes |
|---|---|---|---|---|---|---|---|
| LCGF | 0.394 | 416 | 416 | 0.0 | 86,390 | 40,328 | 0 |
| Clay | 0.417 | 424 | 424 | 0.0 | 99,576 | 100,864 | 2,457,760 |
| Dear ImGui | 1.106 | 3560 | 3560 | 0.0 | 763,991 | 58,656 | 3,377,608 |
| egui | 3.024 | 7152 | 7508 | 0.0 | 3,939,941 | 400 | 4,231,432 |
| Iced | 4.701 | 5776 | 5776 | 0.0 | 1,627,364 | 264 | 6,055,936 |
| LVGL | 3.211 | 3528 | 3528 | 30.0 | 669,317 | 1,020,080 | 2,457,760 |
| Slint | 31.208 | 13996 | 13996 | 0.0 | 8,017,341 | 2,312 | 6,752,256 |
| Qt Quick | 81.427 | 66896 | 66896 | 0.0 | 47,927 | 32,240 | 151,370,192 |
| Nuklear | 0.380 | 416 | 416 | 0.0 | 202,313 | 51,496 | 4,029,872 |
| microui | 0.402 | 436 | 436 | 0.0 | 27,498 | 303,128 | 4,029,872 |
| GTK 4 | 85.488 | 42792 | 46364 | 2.0 | 22,279 | 40,184 | 79,052,064 |
| Qt Widgets | 41.603 | 36832 | 36832 | 0.0 | 43,680 | 40,128 | 110,470,864 |

## Window resize to verified pixels

Median / p95 milliseconds across 25 samples per resize type. An independent X11 observer verifies every pixel of the resized window on the X server.

| Framework | Grow | Shrink | Drag and settle |
|---|---|---|---|
| LCGF | 6.78 / 7.07 | 2.81 / 2.92 | 6.52 / 7.90 |
| Clay | 5.77 / 6.49 | 2.59 / 2.74 | 5.09 / 5.89 |
| Dear ImGui | 5.70 / 8.12 | 2.58 / 2.84 | 5.05 / 6.58 |
| egui | 7.43 / 7.77 | 2.70 / 2.85 | 6.22 / 6.81 |
| Iced | 6.65 / 7.24 | 2.71 / 3.10 | 6.22 / 6.77 |
| LVGL | 5.57 / 6.67 | 2.55 / 2.77 | 4.86 / 6.19 |
| Slint | 8.84 / 10.19 | 2.63 / 2.96 | 9.04 / 11.45 |
| Qt Quick | 13.29 / 13.63 | 6.84 / 7.19 | 17.19 / 17.97 |
| Nuklear | 5.90 / 6.64 | 2.63 / 2.96 | 5.25 / 6.04 |
| microui | 5.63 / 6.44 | 2.56 / 2.98 | 5.01 / 6.08 |
| GTK 4 | 35.86 / 36.89 | 10.20 / 11.75 | 29.35 / 31.04 |
| Qt Widgets | 14.10 / 14.43 | 7.03 / 7.23 | 17.19 / 17.94 |

[Workloads and adapter boundaries](https://github.com/OmarSiwy/LCGF/tree/9de9488c77d62c88ac8f907e7d95e349783c0202/bench/vs) · [Release thresholds](https://github.com/OmarSiwy/LCGF/blob/9de9488c77d62c88ac8f907e7d95e349783c0202/bench/gates/README.md)

Measured with Zig `0.18.0-dev.1151+8dfb7a7cc`. The raw file includes the frame counts, load readings and individual verified window-resize samples.
[Raw measurements and runner metadata](measurements.json)
