# GUI framework benchmark results

Measured 2026-11-30 04:08 UTC at [`852538f1eb`](https://github.com/OmarSiwy/LCGF/commit/852538f1ebfb1869603be54c74270e9d5303c195). [CI run](https://github.com/OmarSiwy/LCGF/actions/runs/46347338963)

AMD EPYC 9V74 80-Core Processor, Linux 7.0.0-1020-azure x86_64. Frame harnesses used CPU 2. Start/end load readings ranged from 0.7 to 2.0.

## LCGF against the lowest other measurement

The ratio divides LCGF's measured value by the lowest other value in the same run. Values below 1 favor LCGF. Ties share the comparison column.

| Measurement | LCGF | Lowest other | Ratio |
|---|---|---|---|
| Form frame median | 0.1 µs | 0.8 µs (LVGL) | 0.125 |
| List frame median | 9 µs | 4.7 µs (microui) | 1.915 |
| Text frame median | 0.1 µs | 1.2 µs (LVGL) | 0.083 |
| Springs frame median | 30.6 µs | 16.9 µs (microui) | 1.811 |
| Resize frame median | 24.1 µs | 24.4 µs (microui) | 0.988 |
| First frame | 0.391 ms | 0.386 ms (Nuklear) | 1.013 |
| Idle resident memory | 416 KiB | 412 KiB (Nuklear) | 1.010 |

## Frame time

Each harness ran 3,000 polls per scene in each of 5 runs. Each cell shows the median of the run medians and the median of the run p99s, in microseconds per poll. The cost can include command generation, tessellation or software rasterization depending on the toolkit. Idle polling and idle process wake-ups are separate measurements.

| Framework | Form | List | Text | Springs | Resize | Idle |
|---|---|---|---|---|---|---|
| LCGF | 0.1 / 15.7 | 9.0 / 15.1 | 0.1 / 0.1 | 30.6 / 39.9 | 24.1 / 31.9 | 0.1 / 0.1 |
| Clay | 32.4 / 40.9 | 26.1 / 34.2 | 36.6 / 44.8 | 122.9 / 138.2 | 36.6 / 47.1 | 32.3 / 40.5 |
| Dear ImGui | 16.2 / 23.9 | 12.3 / 19.0 | 96.4 / 114.1 | 67.9 / 81.0 | 91.5 / 146.7 | 16.2 / 25.5 |
| egui | 202.7 / 352.8 | 243.8 / 274.9 | 115.1 / 135.5 | 285.9 / 310.3 | 282.0 / 344.1 | 0.0 / 0.0 |
| Iced | 24.8 / 32.9 | 123.5 / 182.6 | 21.9 / 29.7 | 166.0 / 184.7 | 145.0 / 262.4 | 0.0 / 0.0 |
| LVGL | 0.8 / 1.0 | 837.0 / 960.4 | 1.2 / 2.2 | 3577.3 / 3674.6 | 2010.3 / 3880.0 | 0.3 / 0.3 |
| Slint | 25.1 / 307.3 | 1446.0 / 1512.8 | 15.2 / 22.3 | 5566.2 / 5729.5 | 2462.2 / 5073.8 | 0.2 / 0.3 |
| Qt Quick | 59.3 / 73.6 | 91.0 / 106.7 | 99.6 / 116.8 | 12319.0 / 16630.6 | 162.8 / 2097.8 | 2.7 / 3.0 |
| Nuklear | 8.9 / 13.8 | 6.1 / 7.3 | 64.2 / 74.3 | 27.7 / 36.2 | 64.3 / 79.2 | 8.9 / 11.5 |
| microui | 10.3 / 17.4 | 4.7 / 9.3 | 24.0 / 32.2 | 16.9 / 24.3 | 24.4 / 39.2 | 10.3 / 17.0 |
| GTK 4 | 33.1 / 47.7 | 2774.0 / 10963.3 | 33.4 / 59.1 | 1286.5 / 2707.3 | 2261.4 / 5296.9 | 2.5 / 2.9 |
| Qt Widgets | 1864.0 / 1978.7 | 553.4 / 597.3 | 1484.2 / 1556.5 | 8327.9 / 10295.8 | 5560.8 / 7327.6 | 1.4 / 1.5 |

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
| Slint | 697 | 3000 | 1 | 3000 | 3000 | 1 |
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
| Iced | 5,808 / 5,808 | 5,732 / 5,732 | 8,376 / 8,376 | 4,752 / 4,752 | 10,160 / 10,160 | 5,796 / 5,796 |
| LVGL | 3,636 / 3,636 | 3,620 / 3,620 | 3,636 / 3,636 | 3,828 / 3,828 | 3,648 / 3,648 | 3,636 / 3,636 |
| Slint | 14,016 / 14,016 | 15,628 / 15,628 | 15,900 / 15,900 | 13,720 / 13,720 | 21,012 / 21,012 | 13,988 / 13,988 |
| Qt Quick | 68,796 / 68,796 | 67,756 / 67,756 | 70,372 / 70,372 | 939,252 / 939,252 | 77,760 / 93,924 | 66,916 / 66,916 |
| Nuklear | 2,712 / 2,712 | 2,700 / 2,700 | 2,712 / 2,712 | 2,728 / 2,728 | 2,712 / 2,712 | 2,712 / 2,712 |
| microui | 2,720 / 2,720 | 2,720 / 2,720 | 2,720 / 2,720 | 2,724 / 2,724 | 2,720 / 2,720 | 2,720 / 2,720 |
| GTK 4 | 42,952 / 46,356 | 51,672 / 55,532 | 42,792 / 50,532 | 44,644 / 46,848 | 44,904 / 44,904 | 42,816 / 46,364 |
| Qt Widgets | 36,776 / 36,776 | 39,644 / 39,644 | 38,752 / 38,752 | 59,084 / 59,084 | 46,892 / 55,088 | 36,812 / 36,812 |

## Startup and footprint

Startup is the median of 11 launches to the first completed frame. Idle RSS and the peak observed through the first idle frame include touched shared pages. Executable bytes sum text, read-only data and initialized data in the size build. Mapped libraries are the on-disk sizes of shared objects mapped by the speed build at idle. Clay, Nuklear and microui use static musl builds for startup, idle RSS and idle wake-ups. BSS is zero-initialized address space.

| Framework | Startup ms | Idle RSS KiB | Peak RSS KiB | Wake-ups/s | Executable bytes | BSS bytes | Mapped library bytes |
|---|---|---|---|---|---|---|---|
| LCGF | 0.391 | 416 | 416 | 0.0 | 86,390 | 40,328 | 0 |
| Clay | 0.412 | 424 | 424 | 0.0 | 99,576 | 100,864 | 2,457,760 |
| Dear ImGui | 1.093 | 3560 | 3560 | 0.0 | 763,991 | 58,656 | 3,377,608 |
| egui | 2.931 | 7152 | 7508 | 0.0 | 3,939,941 | 400 | 4,231,432 |
| Iced | 4.210 | 5776 | 5776 | 0.0 | 1,627,364 | 264 | 6,055,936 |
| LVGL | 3.206 | 3528 | 3528 | 30.0 | 669,317 | 1,020,080 | 2,457,760 |
| Slint | 29.271 | 13988 | 13988 | 0.0 | 8,017,341 | 2,312 | 6,752,256 |
| Qt Quick | 77.072 | 66892 | 66892 | 0.0 | 47,927 | 32,240 | 151,370,192 |
| Nuklear | 0.386 | 412 | 412 | 0.0 | 202,313 | 51,496 | 4,029,872 |
| microui | 0.411 | 436 | 436 | 0.0 | 27,498 | 303,128 | 4,029,872 |
| GTK 4 | 81.739 | 42792 | 46364 | 2.0 | 22,279 | 40,184 | 79,052,064 |
| Qt Widgets | 38.505 | 36832 | 36832 | 0.0 | 43,680 | 40,128 | 110,470,864 |

## Window resize to verified pixels

Median / p95 milliseconds across 25 samples per resize type. An independent X11 observer verifies every pixel of the resized window on the X server.

| Framework | Grow | Shrink | Drag and settle |
|---|---|---|---|
| LCGF | 6.49 / 6.97 | 2.52 / 2.89 | 6.03 / 7.35 |
| Clay | 6.10 / 6.41 | 2.35 / 2.52 | 5.36 / 6.02 |
| Dear ImGui | 7.03 / 7.45 | 2.38 / 2.65 | 5.68 / 5.81 |
| egui | 7.04 / 7.39 | 2.43 / 2.59 | 5.70 / 5.95 |
| Iced | 6.58 / 6.99 | 2.45 / 2.66 | 5.80 / 6.10 |
| LVGL | 6.19 / 6.37 | 2.32 / 2.44 | 5.34 / 5.60 |
| Slint | 9.20 / 9.43 | 2.59 / 3.11 | 10.17 / 10.52 |
| Qt Quick | 12.81 / 13.22 | 6.59 / 6.77 | 15.55 / 16.10 |
| Nuklear | 5.21 / 6.04 | 2.44 / 2.63 | 4.23 / 5.46 |
| microui | 5.00 / 6.34 | 2.33 / 2.50 | 4.09 / 5.54 |
| GTK 4 | 35.73 / 36.73 | 11.20 / 13.10 | 28.10 / 29.74 |
| Qt Widgets | 13.26 / 13.71 | 6.60 / 6.80 | 14.81 / 15.11 |

[Workloads and adapter boundaries](https://github.com/OmarSiwy/LCGF/blob/852538f1ebfb1869603be54c74270e9d5303c195/docs/perf/vs.md) · [Release thresholds](https://github.com/OmarSiwy/LCGF/blob/852538f1ebfb1869603be54c74270e9d5303c195/bench/gates/README.md)

Measured with Zig `0.18.0-dev.1151+8dfb7a7cc`. The raw file includes the frame counts, load readings and individual verified window-resize samples.
[Raw measurements and runner metadata](measurements.json)
