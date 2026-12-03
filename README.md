# GUI framework benchmark results

Measured 2026-12-03 20:35 UTC at [`8a2e28934d`](https://github.com/OmarSiwy/LCGF/commit/8a2e28934d12b078bee42c8ab800ce2042c9aecc). [CI run](https://github.com/OmarSiwy/LCGF/actions/runs/47190828976)

AMD EPYC 9V74 80-Core Processor, Linux 7.0.0-1020-azure x86_64. Frame harnesses used CPU 2. Start/end load readings ranged from 0.7 to 1.8.

## LCGF against the lowest other measurement

The ratio divides LCGF's measured value by the lowest other value in the same run. Values below 1 favor LCGF. Ties share the comparison column.

| Measurement | LCGF | Lowest other | Ratio |
|---|---|---|---|
| Form frame median | 0.1 µs | 0.8 µs (LVGL) | 0.125 |
| List frame median | 9 µs | 4.6 µs (microui) | 1.957 |
| Text frame median | 0.1 µs | 1.2 µs (LVGL) | 0.083 |
| Springs frame median | 31 µs | 16.9 µs (microui) | 1.834 |
| Resize frame median | 24 µs | 24.4 µs (microui) | 0.984 |
| First frame | 0.411 ms | 0.385 ms (Nuklear) | 1.069 |
| Idle resident memory | 416 KiB | 416 KiB (Nuklear) | 1.000 |

## Frame time

Each harness ran 3,000 polls per scene in each of 5 runs. Each cell shows the median of the run medians and the median of the run p99s, in microseconds per poll. The cost can include command generation, tessellation or software rasterization depending on the toolkit. Idle polling and idle process wake-ups are separate measurements.

| Framework | Form | List | Text | Springs | Resize | Idle |
|---|---|---|---|---|---|---|
| LCGF | 0.1 / 15.7 | 9.0 / 14.5 | 0.1 / 0.1 | 31.0 / 41.3 | 24.0 / 32.2 | 0.1 / 0.1 |
| Clay | 32.5 / 41.1 | 26.0 / 33.6 | 36.7 / 45.4 | 122.8 / 138.8 | 36.6 / 45.2 | 32.3 / 40.9 |
| Dear ImGui | 16.3 / 23.7 | 12.3 / 19.0 | 96.3 / 112.4 | 67.9 / 79.7 | 91.6 / 147.1 | 16.3 / 24.5 |
| egui | 202.2 / 356.9 | 243.3 / 271.9 | 115.2 / 135.2 | 286.9 / 321.1 | 282.8 / 344.7 | 0.0 / 0.0 |
| Iced | 24.9 / 32.6 | 123.6 / 183.4 | 22.2 / 30.6 | 165.7 / 185.5 | 145.4 / 261.7 | 0.0 / 0.0 |
| LVGL | 0.8 / 1.1 | 837.9 / 968.6 | 1.2 / 2.1 | 3574.7 / 3678.9 | 2010.2 / 3886.4 | 0.3 / 0.3 |
| Slint | 25.1 / 320.3 | 1445.6 / 1547.4 | 15.2 / 22.1 | 5664.9 / 5910.1 | 2468.7 / 5101.3 | 0.2 / 0.2 |
| Qt Quick | 59.4 / 75.5 | 91.6 / 108.3 | 100.2 / 119.3 | 13124.5 / 17989.3 | 163.1 / 2248.9 | 2.7 / 3.0 |
| Nuklear | 8.9 / 12.5 | 6.1 / 8.9 | 64.1 / 75.1 | 27.7 / 35.9 | 64.4 / 81.3 | 8.9 / 15.2 |
| microui | 10.3 / 16.9 | 4.6 / 4.8 | 23.9 / 31.6 | 16.9 / 24.2 | 24.4 / 39.3 | 10.3 / 17.2 |
| GTK 4 | 33.1 / 48.2 | 2965.8 / 11906.7 | 33.0 / 48.1 | 1292.2 / 3080.0 | 2282.5 / 5479.4 | 2.6 / 2.8 |
| Qt Widgets | 1876.1 / 1997.4 | 549.9 / 596.3 | 1489.9 / 1580.4 | 9472.5 / 11515.1 | 5621.3 / 7694.4 | 1.4 / 1.7 |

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
| Slint | 688 | 3000 | 1 | 3000 | 3000 | 1 |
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
| Iced | 5,808 / 5,808 | 5,728 / 5,728 | 8,372 / 8,372 | 4,752 / 4,752 | 10,160 / 10,160 | 5,796 / 5,796 |
| LVGL | 3,636 / 3,636 | 3,620 / 3,620 | 3,636 / 3,636 | 3,828 / 3,828 | 3,648 / 3,648 | 3,636 / 3,636 |
| Slint | 14,016 / 14,016 | 15,628 / 15,628 | 15,904 / 15,904 | 13,716 / 13,716 | 21,008 / 21,008 | 13,992 / 13,992 |
| Qt Quick | 68,796 / 68,796 | 67,760 / 67,760 | 70,372 / 70,372 | 939,252 / 939,252 | 76,464 / 93,920 | 66,912 / 66,912 |
| Nuklear | 2,712 / 2,712 | 2,700 / 2,700 | 2,712 / 2,712 | 2,728 / 2,728 | 2,712 / 2,712 | 2,712 / 2,712 |
| microui | 2,720 / 2,720 | 2,720 / 2,720 | 2,720 / 2,720 | 2,724 / 2,724 | 2,720 / 2,720 | 2,720 / 2,720 |
| GTK 4 | 42,928 / 46,356 | 51,864 / 55,824 | 42,792 / 50,532 | 44,652 / 46,848 | 44,908 / 44,908 | 42,816 / 46,364 |
| Qt Widgets | 36,776 / 36,776 | 39,644 / 39,644 | 38,752 / 38,752 | 59,084 / 59,084 | 47,212 / 55,528 | 36,808 / 36,808 |

## Startup and footprint

Startup is the median of 11 launches to the first completed frame. Idle RSS and the peak observed through the first idle frame include touched shared pages. Executable bytes sum text, read-only data and initialized data in the size build. Mapped libraries are the on-disk sizes of shared objects mapped by the speed build at idle. Clay, Nuklear and microui use static musl builds for startup, idle RSS and idle wake-ups. BSS is zero-initialized address space.

| Framework | Startup ms | Idle RSS KiB | Peak RSS KiB | Wake-ups/s | Executable bytes | BSS bytes | Mapped library bytes |
|---|---|---|---|---|---|---|---|
| LCGF | 0.411 | 416 | 416 | 0.0 | 86,356 | 40,360 | 0 |
| Clay | 0.408 | 424 | 424 | 0.0 | 99,576 | 100,864 | 2,457,760 |
| Dear ImGui | 1.151 | 3560 | 3560 | 0.0 | 763,991 | 58,656 | 3,377,608 |
| egui | 2.953 | 7152 | 7508 | 0.0 | 3,939,941 | 400 | 4,231,432 |
| Iced | 4.309 | 5776 | 5776 | 0.0 | 1,627,364 | 264 | 6,055,936 |
| LVGL | 3.216 | 3528 | 3528 | 30.0 | 669,317 | 1,020,080 | 2,457,760 |
| Slint | 31.127 | 13996 | 13996 | 0.0 | 8,017,341 | 2,312 | 6,752,256 |
| Qt Quick | 78.512 | 66896 | 66896 | 0.0 | 47,927 | 32,240 | 151,370,192 |
| Nuklear | 0.385 | 416 | 416 | 0.0 | 202,313 | 51,496 | 4,029,872 |
| microui | 0.429 | 436 | 436 | 0.0 | 27,498 | 303,128 | 4,029,872 |
| GTK 4 | 84.813 | 42808 | 46384 | 2.0 | 22,279 | 40,184 | 79,052,064 |
| Qt Widgets | 40.950 | 36832 | 36832 | 0.0 | 43,680 | 40,128 | 110,470,864 |

## Window resize to verified pixels

Median / p95 milliseconds across 25 samples per resize type. An independent X11 observer verifies every pixel of the resized window on the X server.

| Framework | Grow | Shrink | Drag and settle |
|---|---|---|---|
| LCGF | 6.60 / 6.77 | 2.48 / 2.73 | 6.33 / 7.33 |
| Clay | 5.70 / 6.59 | 2.62 / 3.13 | 5.58 / 6.20 |
| Dear ImGui | 7.25 / 8.20 | 2.67 / 2.99 | 6.37 / 7.47 |
| egui | 7.37 / 7.97 | 2.62 / 2.76 | 6.74 / 7.17 |
| Iced | 6.99 / 7.24 | 2.69 / 3.17 | 6.74 / 7.12 |
| LVGL | 6.66 / 6.99 | 2.71 / 2.99 | 6.09 / 6.55 |
| Slint | 9.59 / 10.36 | 2.72 / 3.08 | 10.71 / 12.18 |
| Qt Quick | 13.16 / 13.49 | 6.79 / 7.15 | 17.53 / 19.05 |
| Nuklear | 6.22 / 7.55 | 2.55 / 3.03 | 5.93 / 6.89 |
| microui | 6.18 / 6.96 | 2.50 / 3.06 | 5.75 / 6.23 |
| GTK 4 | 36.19 / 37.27 | 11.04 / 12.42 | 29.56 / 30.53 |
| Qt Widgets | 13.79 / 14.40 | 6.62 / 6.91 | 17.00 / 18.40 |

[Workloads and adapter boundaries](https://github.com/OmarSiwy/LCGF/tree/8a2e28934d12b078bee42c8ab800ce2042c9aecc/bench/vs) · [Release thresholds](https://github.com/OmarSiwy/LCGF/blob/8a2e28934d12b078bee42c8ab800ce2042c9aecc/bench/gates/README.md)

Measured with Zig `0.18.0-dev.1151+8dfb7a7cc`. The raw file includes the frame counts, load readings and individual verified window-resize samples.
[Raw measurements and runner metadata](measurements.json)
