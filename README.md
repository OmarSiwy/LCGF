# GUI framework benchmark results

Measured 2026-12-30 05:25 UTC at [`1c1026f5df`](https://github.com/OmarSiwy/LCGF/commit/1c1026f5dfeddc2a03c25d1f1a0d62ea9de6c141). [CI run](https://github.com/OmarSiwy/LCGF/actions/runs/52681951860)

AMD EPYC 9V74 80-Core Processor, Linux 7.0.0-1024-azure x86_64. Frame harnesses used CPU 2. Start/end load readings ranged from 0.7 to 1.8.

## LCGF against the lowest other measurement

The ratio divides LCGF's measured value by the lowest other value in the same run. Values below 1 favor LCGF. Ties share the comparison column.

| Measurement | LCGF | Lowest other | Ratio |
|---|---|---|---|
| Form frame median | 0.1 µs | 0.8 µs (LVGL) | 0.125 |
| List frame median | 8.9 µs | 4.7 µs (microui) | 1.894 |
| Text frame median | 0.1 µs | 1.2 µs (LVGL) | 0.083 |
| Springs frame median | 30.6 µs | 16.9 µs (microui) | 1.811 |
| Resize frame median | 23.9 µs | 24.3 µs (microui) | 0.984 |
| First frame | 0.394 ms | 0.397 ms (Clay) | 0.993 |
| Idle resident memory | 416 KiB | 416 KiB (Nuklear) | 1.000 |

## Frame time

Each harness ran 3,000 polls per scene in each of 5 runs. Each cell shows the median of the run medians and the median of the run p99s, in microseconds per poll. The cost can include command generation, tessellation or software rasterization depending on the toolkit. Idle polling and idle process wake-ups are separate measurements.

| Framework | Form | List | Text | Springs | Resize | Idle |
|---|---|---|---|---|---|---|
| LCGF | 0.1 / 16.0 | 8.9 / 15.2 | 0.1 / 0.1 | 30.6 / 40.4 | 23.9 / 31.9 | 0.1 / 0.1 |
| Clay | 32.4 / 42.2 | 26.0 / 34.0 | 36.6 / 45.1 | 122.8 / 142.0 | 36.6 / 44.9 | 32.3 / 40.9 |
| Dear ImGui | 16.2 / 23.4 | 12.3 / 19.4 | 96.4 / 111.8 | 67.8 / 78.5 | 91.3 / 146.5 | 16.2 / 23.4 |
| egui | 203.3 / 357.6 | 243.7 / 274.5 | 115.2 / 133.8 | 286.4 / 312.5 | 282.1 / 345.9 | 0.0 / 0.0 |
| Iced | 25.0 / 33.2 | 123.7 / 184.3 | 22.0 / 30.0 | 166.2 / 192.5 | 145.0 / 265.6 | 0.0 / 0.0 |
| LVGL | 0.8 / 1.0 | 830.6 / 960.7 | 1.2 / 2.1 | 3574.6 / 3665.4 | 2015.3 / 3895.2 | 0.3 / 0.3 |
| Slint | 25.5 / 317.1 | 1448.1 / 1867.6 | 15.1 / 22.3 | 5418.4 / 5661.9 | 2470.6 / 5091.9 | 0.2 / 0.2 |
| Qt Quick | 59.5 / 72.3 | 91.8 / 105.8 | 99.8 / 115.3 | 12407.3 / 17452.1 | 162.6 / 2141.3 | 2.7 / 3.0 |
| Nuklear | 8.9 / 15.2 | 6.1 / 7.6 | 64.1 / 74.4 | 27.8 / 35.5 | 64.3 / 80.3 | 8.9 / 15.0 |
| microui | 10.4 / 17.2 | 4.7 / 4.9 | 23.9 / 31.7 | 16.9 / 24.1 | 24.3 / 39.1 | 10.3 / 17.0 |
| GTK 4 | 32.8 / 47.2 | 2821.9 / 11811.3 | 32.9 / 53.7 | 1315.5 / 2738.2 | 2275.1 / 5371.6 | 2.5 / 2.8 |
| Qt Widgets | 1860.7 / 1963.7 | 554.5 / 598.7 | 1484.2 / 1566.9 | 8585.7 / 10766.4 | 5556.0 / 7342.1 | 1.4 / 1.6 |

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
| Slint | 693 | 3000 | 1 | 3000 | 3000 | 1 |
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
| Iced | 5,808 / 5,808 | 5,728 / 5,728 | 8,372 / 8,372 | 4,752 / 4,752 | 10,156 / 10,156 | 5,796 / 5,796 |
| LVGL | 3,636 / 3,636 | 3,620 / 3,620 | 3,636 / 3,636 | 3,828 / 3,828 | 3,648 / 3,648 | 3,636 / 3,636 |
| Slint | 14,016 / 14,016 | 15,628 / 15,628 | 15,900 / 15,900 | 13,716 / 13,716 | 21,012 / 21,012 | 13,996 / 13,996 |
| Qt Quick | 68,796 / 68,796 | 67,756 / 67,756 | 70,368 / 70,368 | 939,248 / 939,248 | 77,448 / 96,140 | 66,916 / 66,916 |
| Nuklear | 2,712 / 2,712 | 2,700 / 2,700 | 2,712 / 2,712 | 2,728 / 2,728 | 2,712 / 2,712 | 2,712 / 2,712 |
| microui | 2,720 / 2,720 | 2,720 / 2,720 | 2,720 / 2,720 | 2,724 / 2,724 | 2,720 / 2,720 | 2,720 / 2,720 |
| GTK 4 | 42,956 / 46,360 | 51,676 / 55,536 | 42,688 / 50,364 | 44,652 / 46,848 | 44,892 / 44,892 | 42,808 / 46,360 |
| Qt Widgets | 36,776 / 36,776 | 39,640 / 39,640 | 38,756 / 38,756 | 59,084 / 59,084 | 47,356 / 54,012 | 36,812 / 36,812 |

## Startup and footprint

Startup is the median of 11 launches to the first completed frame. Idle RSS and the peak observed through the first idle frame include touched shared pages. Executable bytes sum text, read-only data and initialized data in the size build. Mapped libraries are the on-disk sizes of shared objects mapped by the speed build at idle. Clay, Nuklear and microui use static musl builds for startup, idle RSS and idle wake-ups. BSS is zero-initialized address space.

| Framework | Startup ms | Idle RSS KiB | Peak RSS KiB | Wake-ups/s | Executable bytes | BSS bytes | Mapped library bytes |
|---|---|---|---|---|---|---|---|
| LCGF | 0.394 | 416 | 416 | 0.0 | 86,542 | 40,176 | 0 |
| Clay | 0.397 | 424 | 424 | 0.0 | 99,576 | 100,864 | 2,457,760 |
| Dear ImGui | 1.094 | 3560 | 3560 | 0.0 | 763,991 | 58,656 | 3,377,608 |
| egui | 2.957 | 7152 | 7508 | 0.0 | 3,939,941 | 400 | 4,231,432 |
| Iced | 4.126 | 5776 | 5776 | 0.0 | 1,627,364 | 264 | 6,055,936 |
| LVGL | 3.225 | 3528 | 3528 | 30.0 | 669,317 | 1,020,080 | 2,457,760 |
| Slint | 29.234 | 13996 | 13996 | 0.0 | 8,017,341 | 2,312 | 6,752,256 |
| Qt Quick | 77.416 | 66896 | 66896 | 0.0 | 47,927 | 32,240 | 151,370,192 |
| Nuklear | 0.427 | 416 | 416 | 0.0 | 202,313 | 51,496 | 4,029,872 |
| microui | 0.416 | 436 | 436 | 0.0 | 27,498 | 303,128 | 4,029,872 |
| GTK 4 | 83.222 | 42784 | 46360 | 2.0 | 22,279 | 40,184 | 79,052,064 |
| Qt Widgets | 39.137 | 36832 | 36832 | 0.0 | 43,680 | 40,128 | 110,470,864 |

## Window resize to verified pixels

Median / p95 milliseconds across 25 samples per resize type. An independent X11 observer verifies every pixel of the resized window on the X server.

| Framework | Grow | Shrink | Drag and settle |
|---|---|---|---|
| LCGF | 6.55 / 6.97 | 2.44 / 2.84 | 6.33 / 7.53 |
| Clay | 6.32 / 6.66 | 2.54 / 2.77 | 5.49 / 6.31 |
| Dear ImGui | 7.34 / 7.62 | 2.62 / 2.69 | 6.03 / 6.76 |
| egui | 7.42 / 7.91 | 2.67 / 3.12 | 6.30 / 7.13 |
| Iced | 6.00 / 7.14 | 2.53 / 3.07 | 5.52 / 7.16 |
| LVGL | 5.65 / 6.67 | 2.50 / 2.76 | 5.01 / 6.40 |
| Slint | 9.39 / 9.64 | 2.73 / 2.97 | 11.11 / 11.83 |
| Qt Quick | 12.99 / 13.57 | 6.74 / 7.19 | 16.93 / 18.67 |
| Nuklear | 6.31 / 6.64 | 2.62 / 2.92 | 5.68 / 6.24 |
| microui | 6.38 / 6.81 | 2.52 / 2.98 | 5.71 / 6.39 |
| GTK 4 | 35.20 / 36.18 | 12.99 / 14.36 | 28.52 / 30.56 |
| Qt Widgets | 13.49 / 13.96 | 6.81 / 7.09 | 15.79 / 17.11 |

[Workloads and adapter boundaries](https://github.com/OmarSiwy/LCGF/tree/1c1026f5dfeddc2a03c25d1f1a0d62ea9de6c141/bench/vs) · [Release thresholds](https://github.com/OmarSiwy/LCGF/blob/1c1026f5dfeddc2a03c25d1f1a0d62ea9de6c141/bench/gates/README.md)

Measured with Zig `0.18.0-dev.1151+8dfb7a7cc`. The raw file includes the frame counts, load readings and individual verified window-resize samples.
[Raw measurements and runner metadata](measurements.json)
