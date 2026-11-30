# GUI framework benchmark results

Measured 2026-11-30 04:24 UTC at [`bb843de890`](https://github.com/OmarSiwy/LCGF/commit/bb843de890f047ddddd6e543569bd98cc242308e). [CI run](https://github.com/OmarSiwy/LCGF/actions/runs/46347983300)

Intel(R) Xeon(R) 6975P-C, Linux 7.0.0-1018-aws x86_64. Frame harnesses used CPU 2. Start/end load readings ranged from 0.6 to 1.9.

## LCGF against the lowest other measurement

The ratio divides LCGF's measured value by the lowest other value in the same run. Values below 1 favor LCGF. Ties share the comparison column.

| Measurement | LCGF | Lowest other | Ratio |
|---|---|---|---|
| Form frame median | 0.1 µs | 0.7 µs (LVGL) | 0.143 |
| List frame median | 7 µs | 4.2 µs (microui) | 1.667 |
| Text frame median | 0.1 µs | 1 µs (LVGL) | 0.100 |
| Springs frame median | 27.1 µs | 15.5 µs (microui) | 1.748 |
| Resize frame median | 22.4 µs | 23.1 µs (microui) | 0.970 |
| First frame | 0.267 ms | 0.244 ms (Nuklear) | 1.094 |
| Idle resident memory | 416 KiB | 412 KiB (Nuklear) | 1.010 |

## Frame time

Each harness ran 3,000 polls per scene in each of 5 runs. Each cell shows the median of the run medians and the median of the run p99s, in microseconds per poll. The cost can include command generation, tessellation or software rasterization depending on the toolkit. Idle polling and idle process wake-ups are separate measurements.

| Framework | Form | List | Text | Springs | Resize | Idle |
|---|---|---|---|---|---|---|
| LCGF | 0.1 / 12.1 | 7.0 / 10.2 | 0.1 / 0.1 | 27.1 / 35.9 | 22.4 / 31.0 | 0.1 / 0.2 |
| Clay | 25.6 / 34.5 | 21.7 / 30.4 | 31.7 / 40.7 | 115.5 / 127.5 | 31.8 / 41.0 | 25.4 / 34.1 |
| Dear ImGui | 13.8 / 22.3 | 9.4 / 17.3 | 95.3 / 109.2 | 49.6 / 59.9 | 94.5 / 144.4 | 13.8 / 22.4 |
| egui | 205.5 / 280.5 | 230.5 / 250.5 | 119.7 / 136.9 | 283.7 / 304.6 | 271.5 / 334.5 | 0.0 / 0.0 |
| Iced | 22.1 / 32.4 | 111.0 / 166.1 | 19.1 / 27.9 | 155.5 / 168.9 | 153.6 / 255.4 | 0.0 / 0.0 |
| LVGL | 0.7 / 0.9 | 773.8 / 877.1 | 1.0 / 1.8 | 3094.1 / 3163.7 | 1848.7 / 3368.0 | 0.3 / 0.3 |
| Slint | 43.8 / 356.6 | 1614.5 / 1652.3 | 30.4 / 39.2 | 5563.3 / 5641.7 | 2392.9 / 4802.1 | 0.2 / 0.2 |
| Qt Quick | 153.1 / 184.8 | 292.6 / 316.3 | 299.4 / 324.9 | 11712.4 / 15968.8 | 392.3 / 1764.8 | 2.3 / 3.2 |
| Nuklear | 8.0 / 13.7 | 5.8 / 10.2 | 56.0 / 66.8 | 27.2 / 35.4 | 56.4 / 70.7 | 7.9 / 13.5 |
| microui | 9.3 / 16.9 | 4.2 / 5.7 | 22.5 / 31.0 | 15.5 / 23.3 | 23.1 / 37.2 | 9.4 / 17.2 |
| GTK 4 | 17.5 / 33.7 | 2312.5 / 9419.8 | 18.3 / 48.1 | 1207.1 / 3345.6 | 2207.8 / 5287.7 | 1.2 / 1.3 |
| Qt Widgets | 4143.6 / 4233.0 | 640.9 / 680.8 | 1255.8 / 1309.7 | 7213.6 / 8962.8 | 5634.6 / 7061.7 | 1.2 / 1.3 |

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
| Slint | 751 | 3000 | 1 | 3000 | 3000 | 1 |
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
| Iced | 5,808 / 5,808 | 5,732 / 5,732 | 8,380 / 8,380 | 4,752 / 4,752 | 10,152 / 10,152 | 5,796 / 5,796 |
| LVGL | 3,636 / 3,636 | 3,620 / 3,620 | 3,636 / 3,636 | 3,828 / 3,828 | 3,648 / 3,648 | 3,636 / 3,636 |
| Slint | 14,016 / 14,016 | 15,632 / 15,632 | 15,904 / 15,904 | 13,720 / 13,720 | 21,012 / 21,012 | 13,992 / 13,992 |
| Qt Quick | 68,796 / 68,796 | 67,760 / 67,760 | 70,372 / 70,372 | 939,252 / 939,252 | 77,448 / 93,916 | 66,916 / 66,916 |
| Nuklear | 2,712 / 2,712 | 2,700 / 2,700 | 2,712 / 2,712 | 2,728 / 2,728 | 2,712 / 2,712 | 2,712 / 2,712 |
| microui | 2,720 / 2,720 | 2,720 / 2,720 | 2,720 / 2,720 | 2,724 / 2,724 | 2,720 / 2,720 | 2,720 / 2,720 |
| GTK 4 | 43,052 / 46,300 | 52,164 / 55,968 | 42,820 / 50,412 | 44,628 / 46,848 | 44,908 / 44,908 | 42,820 / 46,356 |
| Qt Widgets | 36,776 / 36,776 | 39,644 / 39,644 | 38,756 / 38,756 | 59,084 / 59,084 | 46,724 / 54,584 | 36,812 / 36,812 |

## Startup and footprint

Startup is the median of 11 launches to the first completed frame. Idle RSS and the peak observed through the first idle frame include touched shared pages. Executable bytes sum text, read-only data and initialized data in the size build. Mapped libraries are the on-disk sizes of shared objects mapped by the speed build at idle. Clay, Nuklear and microui use static musl builds for startup, idle RSS and idle wake-ups. BSS is zero-initialized address space.

| Framework | Startup ms | Idle RSS KiB | Peak RSS KiB | Wake-ups/s | Executable bytes | BSS bytes | Mapped library bytes |
|---|---|---|---|---|---|---|---|
| LCGF | 0.267 | 416 | 416 | 0.0 | 86,390 | 40,328 | 0 |
| Clay | 0.269 | 424 | 424 | 0.0 | 99,573 | 100,864 | 2,457,760 |
| Dear ImGui | 0.970 | 3772 | 3772 | 0.0 | 763,991 | 58,656 | 3,377,608 |
| egui | 2.429 | 7152 | 7508 | 0.0 | 3,939,941 | 400 | 4,231,432 |
| Iced | 2.732 | 5776 | 5776 | 0.0 | 1,627,364 | 264 | 6,055,936 |
| LVGL | 2.895 | 3528 | 3528 | 30.0 | 669,357 | 1,020,048 | 2,457,760 |
| Slint | 22.087 | 13996 | 13996 | 0.0 | 8,017,341 | 2,312 | 6,752,256 |
| Qt Quick | 55.918 | 66896 | 66896 | 0.0 | 47,927 | 32,240 | 151,370,192 |
| Nuklear | 0.244 | 412 | 412 | 0.0 | 202,313 | 51,496 | 4,029,872 |
| microui | 0.290 | 436 | 436 | 0.0 | 27,498 | 303,128 | 4,029,872 |
| GTK 4 | 64.003 | 42808 | 46332 | 2.0 | 22,279 | 40,184 | 79,052,064 |
| Qt Widgets | 30.439 | 36832 | 36832 | 0.0 | 43,680 | 40,128 | 110,470,864 |

## Window resize to verified pixels

Median / p95 milliseconds across 25 samples per resize type. An independent X11 observer verifies every pixel of the resized window on the X server.

| Framework | Grow | Shrink | Drag and settle |
|---|---|---|---|
| LCGF | 5.64 / 6.18 | 1.68 / 1.92 | 6.14 / 6.47 |
| Clay | 4.20 / 4.70 | 1.53 / 1.67 | 4.32 / 4.91 |
| Dear ImGui | 4.30 / 5.23 | 1.56 / 1.92 | 4.45 / 5.27 |
| egui | 4.33 / 5.36 | 1.52 / 1.97 | 4.43 / 5.23 |
| Iced | 5.32 / 6.07 | 1.57 / 2.08 | 5.23 / 6.38 |
| LVGL | 4.37 / 5.38 | 1.59 / 1.98 | 4.71 / 6.33 |
| Slint | 7.39 / 7.93 | 1.56 / 2.02 | 7.05 / 7.34 |
| Qt Quick | 7.48 / 8.18 | 2.99 / 3.31 | 7.96 / 8.58 |
| Nuklear | 4.51 / 6.07 | 1.56 / 1.93 | 4.46 / 6.14 |
| microui | 4.41 / 5.29 | 1.60 / 1.93 | 4.76 / 5.21 |
| GTK 4 | 31.54 / 32.26 | 18.23 / 19.34 | 21.73 / 22.73 |
| Qt Widgets | 8.28 / 11.10 | 3.41 / 4.54 | 8.16 / 10.81 |

[Workloads and adapter boundaries](https://github.com/OmarSiwy/LCGF/tree/bb843de890f047ddddd6e543569bd98cc242308e/bench/vs) · [Release thresholds](https://github.com/OmarSiwy/LCGF/blob/bb843de890f047ddddd6e543569bd98cc242308e/bench/gates/README.md)

Measured with Zig `0.18.0-dev.1151+8dfb7a7cc`. The raw file includes the frame counts, load readings and individual verified window-resize samples.
[Raw measurements and runner metadata](measurements.json)
