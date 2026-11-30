# GUI framework benchmark results

Measured 2026-11-30 02:02 UTC at [`188b8303e3`](https://github.com/OmarSiwy/LCGF/commit/188b8303e3021c2f0c0da288142398a2867e00b1). [CI run](https://github.com/OmarSiwy/LCGF/actions/runs/46334858900)

Intel(R) Xeon(R) 6975P-C, Linux 7.0.0-1018-aws x86_64. Frame harnesses used CPU 2. Start/end load readings ranged from 0.6 to 1.9.

## LCGF against the lowest other measurement

The ratio divides LCGF's measured value by the lowest other value in the same run. Values below 1 favor LCGF. Ties share the comparison column.

| Measurement | LCGF | Lowest other | Ratio |
|---|---|---|---|
| Form frame median | 0.1 µs | 0.7 µs (LVGL) | 0.143 |
| List frame median | 6.9 µs | 4.2 µs (microui) | 1.643 |
| Text frame median | 0.1 µs | 1 µs (LVGL) | 0.100 |
| Springs frame median | 27.5 µs | 15.5 µs (microui) | 1.774 |
| Resize frame median | 22.8 µs | 22.9 µs (microui) | 0.996 |
| First frame | 0.271 ms | 0.244 ms (Nuklear) | 1.106 |
| Idle resident memory | 416 KiB | 416 KiB (Nuklear) | 1.000 |

## Frame time

Each harness ran 3,000 polls per scene in each of 5 runs. Each cell shows the median of the run medians and the median of the run p99s, in microseconds per poll. The cost can include command generation, tessellation or software rasterization depending on the toolkit. Idle polling and idle process wake-ups are separate measurements.

| Framework | Form | List | Text | Springs | Resize | Idle |
|---|---|---|---|---|---|---|
| LCGF | 0.1 / 12.5 | 6.9 / 11.2 | 0.1 / 0.1 | 27.5 / 38.4 | 22.8 / 32.2 | 0.1 / 0.1 |
| Clay | 25.9 / 36.0 | 21.8 / 31.2 | 31.7 / 41.8 | 118.9 / 132.3 | 31.8 / 42.0 | 25.7 / 35.2 |
| Dear ImGui | 13.7 / 23.1 | 9.4 / 18.2 | 95.1 / 110.6 | 50.9 / 61.8 | 94.2 / 143.2 | 13.8 / 23.5 |
| egui | 204.7 / 280.5 | 230.0 / 250.7 | 119.5 / 135.9 | 282.1 / 301.2 | 270.9 / 346.8 | 0.0 / 0.0 |
| Iced | 22.9 / 34.3 | 110.4 / 164.3 | 19.1 / 28.3 | 155.0 / 167.7 | 152.4 / 256.1 | 0.0 / 0.0 |
| LVGL | 0.7 / 0.9 | 774.6 / 873.6 | 1.0 / 1.8 | 3081.8 / 3142.1 | 1846.3 / 3367.9 | 0.3 / 0.3 |
| Slint | 43.9 / 349.1 | 1613.8 / 1651.8 | 30.3 / 40.0 | 5568.3 / 5648.5 | 2390.6 / 4871.1 | 0.2 / 0.2 |
| Qt Quick | 157.2 / 187.2 | 301.7 / 327.7 | 306.9 / 331.2 | 12811.2 / 17393.1 | 406.3 / 2158.2 | 2.3 / 2.8 |
| Nuklear | 8.0 / 13.7 | 5.8 / 9.8 | 55.9 / 67.7 | 27.2 / 36.3 | 56.2 / 71.8 | 7.8 / 13.7 |
| microui | 9.3 / 17.3 | 4.2 / 5.9 | 22.5 / 31.6 | 15.5 / 23.8 | 22.9 / 37.5 | 9.3 / 17.0 |
| GTK 4 | 37.5 / 55.4 | 2564.9 / 12069.4 | 17.9 / 33.9 | 1206.7 / 3834.8 | 2228.7 / 5530.9 | 1.2 / 1.2 |
| Qt Widgets | 4137.7 / 4223.5 | 641.9 / 677.6 | 1246.1 / 1298.7 | 9158.1 / 11210.1 | 5691.7 / 7244.7 | 1.2 / 1.4 |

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
| Slint | 750 | 3000 | 1 | 3000 | 3000 | 1 |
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
| Dear ImGui | 3,856 / 3,856 | 3,860 / 3,860 | 4,148 / 4,148 | 4,040 / 4,124 | 4,568 / 4,656 | 3,856 / 3,856 |
| egui | 7,252 / 7,572 | 7,348 / 7,348 | 8,144 / 8,164 | 6,096 / 6,096 | 9,272 / 9,272 | 7,488 / 7,572 |
| Iced | 5,808 / 5,808 | 5,732 / 5,732 | 8,380 / 8,380 | 4,752 / 4,752 | 10,148 / 10,148 | 5,796 / 5,796 |
| LVGL | 3,636 / 3,636 | 3,620 / 3,620 | 3,636 / 3,636 | 3,828 / 3,828 | 3,648 / 3,648 | 3,636 / 3,636 |
| Slint | 14,020 / 14,020 | 15,632 / 15,632 | 15,900 / 15,900 | 13,720 / 13,720 | 21,008 / 21,008 | 13,992 / 13,992 |
| Qt Quick | 68,796 / 68,796 | 67,756 / 67,756 | 70,372 / 70,372 | 939,248 / 939,248 | 77,764 / 93,924 | 66,912 / 66,912 |
| Nuklear | 2,712 / 2,712 | 2,700 / 2,700 | 2,712 / 2,712 | 2,728 / 2,728 | 2,712 / 2,712 | 2,712 / 2,712 |
| microui | 2,720 / 2,720 | 2,720 / 2,720 | 2,720 / 2,720 | 2,724 / 2,724 | 2,720 / 2,720 | 2,720 / 2,720 |
| GTK 4 | 42,924 / 46,372 | 52,144 / 55,984 | 42,900 / 50,448 | 44,636 / 46,912 | 45,000 / 45,000 | 42,836 / 46,384 |
| Qt Widgets | 36,780 / 36,780 | 39,644 / 39,644 | 38,756 / 38,756 | 59,084 / 59,084 | 46,212 / 54,460 | 36,808 / 36,808 |

## Startup and footprint

Startup is the median of 11 launches to the first completed frame. Idle RSS and the peak observed through the first idle frame include touched shared pages. Executable bytes sum text, read-only data and initialized data in the size build. Mapped libraries are the on-disk sizes of shared objects mapped by the speed build at idle. Clay, Nuklear and microui use static musl builds for startup, idle RSS and idle wake-ups. BSS is zero-initialized address space.

| Framework | Startup ms | Idle RSS KiB | Peak RSS KiB | Wake-ups/s | Executable bytes | BSS bytes | Mapped library bytes |
|---|---|---|---|---|---|---|---|
| LCGF | 0.271 | 416 | 416 | 0.0 | 86,375 | 40,344 | 0 |
| Clay | 0.289 | 424 | 424 | 0.0 | 99,573 | 100,864 | 2,457,760 |
| Dear ImGui | 1.026 | 3772 | 3772 | 0.0 | 763,991 | 58,656 | 3,377,608 |
| egui | 2.527 | 7152 | 7508 | 0.0 | 3,939,941 | 400 | 4,231,432 |
| Iced | 2.805 | 5776 | 5776 | 0.0 | 1,627,364 | 264 | 6,055,936 |
| LVGL | 3.012 | 3528 | 3528 | 30.0 | 669,357 | 1,020,048 | 2,457,760 |
| Slint | 24.450 | 13996 | 13996 | 0.0 | 8,017,341 | 2,312 | 6,752,256 |
| Qt Quick | 67.192 | 66896 | 66896 | 0.0 | 47,927 | 32,240 | 151,370,192 |
| Nuklear | 0.244 | 416 | 416 | 0.0 | 202,313 | 51,496 | 4,029,872 |
| microui | 0.283 | 436 | 436 | 0.0 | 27,498 | 303,128 | 4,029,872 |
| GTK 4 | 71.487 | 42808 | 46384 | 2.0 | 22,279 | 40,184 | 79,052,064 |
| Qt Widgets | 36.654 | 36832 | 36832 | 0.0 | 43,680 | 40,128 | 110,470,864 |

## Window resize to verified pixels

Median / p95 milliseconds across 25 samples per resize type. An independent X11 observer verifies every pixel of the resized window on the X server.

| Framework | Grow | Shrink | Drag and settle |
|---|---|---|---|
| LCGF | 9.72 / 10.88 | 3.29 / 3.49 | 8.96 / 10.42 |
| Clay | 7.03 / 9.27 | 2.27 / 2.70 | 6.68 / 9.73 |
| Dear ImGui | 7.08 / 9.66 | 2.28 / 2.86 | 6.12 / 8.78 |
| egui | 7.21 / 10.00 | 2.18 / 3.06 | 6.22 / 8.17 |
| Iced | 7.16 / 10.61 | 2.04 / 2.90 | 6.52 / 11.36 |
| LVGL | 6.46 / 9.72 | 2.19 / 2.91 | 5.95 / 9.89 |
| Slint | 10.33 / 13.67 | 2.25 / 3.16 | 10.22 / 12.23 |
| Qt Quick | 10.36 / 10.85 | 4.83 / 5.03 | 10.61 / 10.98 |
| Nuklear | 6.48 / 9.62 | 2.13 / 2.76 | 6.22 / 8.26 |
| microui | 6.21 / 7.56 | 2.05 / 2.62 | 5.82 / 6.63 |
| GTK 4 | 35.19 / 41.60 | 11.65 / 12.98 | 27.06 / 30.64 |
| Qt Widgets | 11.54 / 11.96 | 4.84 / 5.11 | 10.56 / 11.13 |

[Workloads and adapter boundaries](https://github.com/OmarSiwy/LCGF/blob/188b8303e3021c2f0c0da288142398a2867e00b1/docs/perf/vs.md) · [Release thresholds](https://github.com/OmarSiwy/LCGF/blob/188b8303e3021c2f0c0da288142398a2867e00b1/bench/gates/README.md)

Measured with Zig `0.18.0-dev.1151+8dfb7a7cc`. The raw file includes the frame counts, load readings and individual verified window-resize samples.
[Raw measurements and runner metadata](measurements.json)
