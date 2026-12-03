# GUI framework benchmark results

Measured 2026-12-03 21:40 UTC at [`e6ad9977b3`](https://github.com/OmarSiwy/LCGF/commit/e6ad9977b3597b670736bbc214c6aa2c00b2cb67). [CI run](https://github.com/OmarSiwy/LCGF/actions/runs/47202607460)

AMD EPYC 9V74 80-Core Processor, Linux 7.0.0-1020-azure x86_64. Frame harnesses used CPU 2. Start/end load readings ranged from 0.7 to 1.6.

## LCGF against the lowest other measurement

The ratio divides LCGF's measured value by the lowest other value in the same run. Values below 1 favor LCGF. Ties share the comparison column.

| Measurement | LCGF | Lowest other | Ratio |
|---|---|---|---|
| Form frame median | 0.1 µs | 0.8 µs (LVGL) | 0.125 |
| List frame median | 8.9 µs | 4.7 µs (microui) | 1.894 |
| Text frame median | 0.1 µs | 1.2 µs (LVGL) | 0.083 |
| Springs frame median | 31 µs | 16.8 µs (microui) | 1.845 |
| Resize frame median | 24.1 µs | 24.2 µs (microui) | 0.996 |
| First frame | 0.404 ms | 0.385 ms (Nuklear) | 1.048 |
| Idle resident memory | 416 KiB | 412 KiB (Nuklear) | 1.010 |

## Frame time

Each harness ran 3,000 polls per scene in each of 5 runs. Each cell shows the median of the run medians and the median of the run p99s, in microseconds per poll. The cost can include command generation, tessellation or software rasterization depending on the toolkit. Idle polling and idle process wake-ups are separate measurements.

| Framework | Form | List | Text | Springs | Resize | Idle |
|---|---|---|---|---|---|---|
| LCGF | 0.1 / 15.8 | 8.9 / 14.6 | 0.1 / 0.1 | 31.0 / 40.7 | 24.1 / 31.9 | 0.1 / 0.1 |
| Clay | 32.4 / 40.9 | 26.0 / 34.9 | 36.6 / 45.0 | 123.0 / 138.7 | 36.6 / 45.4 | 32.3 / 40.9 |
| Dear ImGui | 16.3 / 23.8 | 12.3 / 19.4 | 96.3 / 109.6 | 67.9 / 78.2 | 92.2 / 151.0 | 16.2 / 23.7 |
| egui | 202.1 / 355.9 | 244.7 / 278.6 | 115.4 / 140.4 | 286.9 / 340.5 | 283.1 / 362.6 | 0.0 / 0.0 |
| Iced | 23.9 / 32.3 | 124.0 / 182.6 | 21.8 / 29.8 | 166.7 / 184.9 | 145.2 / 263.9 | 0.0 / 0.0 |
| LVGL | 0.8 / 1.0 | 835.3 / 964.5 | 1.2 / 2.4 | 3577.8 / 3697.6 | 2015.6 / 3910.0 | 0.3 / 0.3 |
| Slint | 24.9 / 317.0 | 1448.1 / 1516.6 | 15.2 / 22.4 | 5442.5 / 5732.6 | 2469.2 / 5083.8 | 0.2 / 0.2 |
| Qt Quick | 59.3 / 78.6 | 90.8 / 113.0 | 99.3 / 124.6 | 12404.1 / 17344.5 | 165.5 / 2105.0 | 2.7 / 2.9 |
| Nuklear | 8.9 / 15.3 | 6.1 / 9.4 | 64.1 / 76.5 | 27.8 / 35.7 | 64.3 / 94.0 | 8.9 / 14.0 |
| microui | 10.3 / 18.9 | 4.7 / 4.9 | 23.8 / 31.8 | 16.8 / 24.5 | 24.2 / 39.2 | 10.3 / 17.1 |
| GTK 4 | 41.5 / 61.0 | 2792.7 / 11353.4 | 42.6 / 62.6 | 1283.8 / 2758.0 | 2269.5 / 5346.2 | 2.5 / 2.8 |
| Qt Widgets | 1862.7 / 2164.8 | 554.8 / 602.3 | 1482.4 / 1571.0 | 8646.2 / 11043.0 | 5591.0 / 7599.8 | 1.5 / 1.5 |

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
| Slint | 698 | 3000 | 1 | 3000 | 3000 | 1 |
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
| Iced | 5,804 / 5,804 | 5,732 / 5,732 | 8,380 / 8,380 | 4,752 / 4,752 | 10,184 / 10,184 | 5,796 / 5,796 |
| LVGL | 3,636 / 3,636 | 3,620 / 3,620 | 3,636 / 3,636 | 3,828 / 3,828 | 3,648 / 3,648 | 3,636 / 3,636 |
| Slint | 14,020 / 14,020 | 15,628 / 15,628 | 15,900 / 15,900 | 13,716 / 13,716 | 21,012 / 21,012 | 13,996 / 13,996 |
| Qt Quick | 68,800 / 68,800 | 67,752 / 67,752 | 70,372 / 70,372 | 939,248 / 939,248 | 76,996 / 93,916 | 66,912 / 66,912 |
| Nuklear | 2,712 / 2,712 | 2,700 / 2,700 | 2,712 / 2,712 | 2,728 / 2,728 | 2,712 / 2,712 | 2,712 / 2,712 |
| microui | 2,720 / 2,720 | 2,720 / 2,720 | 2,720 / 2,720 | 2,724 / 2,724 | 2,720 / 2,720 | 2,720 / 2,720 |
| GTK 4 | 42,940 / 46,356 | 51,676 / 55,536 | 42,688 / 50,364 | 44,644 / 46,848 | 44,976 / 44,976 | 42,808 / 46,356 |
| Qt Widgets | 36,776 / 36,776 | 39,644 / 39,644 | 38,752 / 38,752 | 59,084 / 59,084 | 46,804 / 54,448 | 36,812 / 36,812 |

## Startup and footprint

Startup is the median of 11 launches to the first completed frame. Idle RSS and the peak observed through the first idle frame include touched shared pages. Executable bytes sum text, read-only data and initialized data in the size build. Mapped libraries are the on-disk sizes of shared objects mapped by the speed build at idle. Clay, Nuklear and microui use static musl builds for startup, idle RSS and idle wake-ups. BSS is zero-initialized address space.

| Framework | Startup ms | Idle RSS KiB | Peak RSS KiB | Wake-ups/s | Executable bytes | BSS bytes | Mapped library bytes |
|---|---|---|---|---|---|---|---|
| LCGF | 0.404 | 416 | 416 | 0.0 | 86,356 | 40,360 | 0 |
| Clay | 0.410 | 424 | 424 | 0.0 | 99,576 | 100,864 | 2,457,760 |
| Dear ImGui | 1.107 | 3560 | 3560 | 0.0 | 763,991 | 58,656 | 3,377,608 |
| egui | 3.001 | 7152 | 7508 | 0.0 | 3,939,941 | 400 | 4,231,432 |
| Iced | 4.274 | 5776 | 5776 | 0.0 | 1,627,364 | 264 | 6,055,936 |
| LVGL | 3.243 | 3528 | 3528 | 30.0 | 669,317 | 1,020,080 | 2,457,760 |
| Slint | 29.615 | 13996 | 13996 | 0.0 | 8,017,341 | 2,312 | 6,752,256 |
| Qt Quick | 77.831 | 66904 | 66904 | 0.0 | 47,927 | 32,240 | 151,370,192 |
| Nuklear | 0.385 | 412 | 412 | 0.0 | 202,313 | 51,496 | 4,029,872 |
| microui | 0.415 | 436 | 436 | 0.0 | 27,498 | 303,128 | 4,029,872 |
| GTK 4 | 83.365 | 42780 | 46356 | 2.0 | 22,279 | 40,184 | 79,052,064 |
| Qt Widgets | 39.074 | 36832 | 36832 | 0.0 | 43,680 | 40,128 | 110,470,864 |

## Window resize to verified pixels

Median / p95 milliseconds across 25 samples per resize type. An independent X11 observer verifies every pixel of the resized window on the X server.

| Framework | Grow | Shrink | Drag and settle |
|---|---|---|---|
| LCGF | 6.53 / 7.79 | 2.56 / 2.77 | 6.06 / 6.62 |
| Clay | 5.26 / 6.43 | 2.46 / 2.60 | 5.09 / 5.97 |
| Dear ImGui | 5.43 / 7.33 | 2.49 / 2.72 | 4.44 / 5.67 |
| egui | 5.59 / 6.14 | 2.44 / 2.68 | 4.39 / 4.78 |
| Iced | 5.24 / 6.84 | 2.49 / 2.76 | 4.67 / 6.08 |
| LVGL | 5.29 / 6.45 | 2.43 / 2.62 | 4.24 / 5.55 |
| Slint | 8.29 / 9.45 | 2.50 / 2.76 | 8.32 / 10.35 |
| Qt Quick | 12.84 / 13.22 | 6.63 / 6.87 | 16.09 / 16.36 |
| Nuklear | 6.27 / 6.47 | 2.57 / 2.92 | 5.30 / 5.91 |
| microui | 5.50 / 6.51 | 2.46 / 2.83 | 5.09 / 5.91 |
| GTK 4 | 36.16 / 36.77 | 11.49 / 12.85 | 28.89 / 40.39 |
| Qt Widgets | 13.62 / 13.89 | 6.76 / 6.96 | 15.20 / 15.71 |

[Workloads and adapter boundaries](https://github.com/OmarSiwy/LCGF/tree/e6ad9977b3597b670736bbc214c6aa2c00b2cb67/bench/vs) · [Release thresholds](https://github.com/OmarSiwy/LCGF/blob/e6ad9977b3597b670736bbc214c6aa2c00b2cb67/bench/gates/README.md)

Measured with Zig `0.18.0-dev.1151+8dfb7a7cc`. The raw file includes the frame counts, load readings and individual verified window-resize samples.
[Raw measurements and runner metadata](measurements.json)
