# GUI framework benchmark results

Measured 2026-11-30 03:54 UTC at [`5b855b2371`](https://github.com/OmarSiwy/LCGF/commit/5b855b237134435d72a0c0a8f715325e51579f0b). [CI run](https://github.com/OmarSiwy/LCGF/actions/runs/46346092789)

AMD EPYC 9V74 80-Core Processor, Linux 7.0.0-1020-azure x86_64. Frame harnesses used CPU 2. Start/end load readings ranged from 0.6 to 1.8.

## LCGF against the lowest other measurement

The ratio divides LCGF's measured value by the lowest other value in the same run. Values below 1 favor LCGF. Ties share the comparison column.

| Measurement | LCGF | Lowest other | Ratio |
|---|---|---|---|
| Form frame median | 0.1 µs | 0.8 µs (LVGL) | 0.125 |
| List frame median | 8.9 µs | 4.7 µs (microui) | 1.894 |
| Text frame median | 0.1 µs | 1.2 µs (LVGL) | 0.083 |
| Springs frame median | 30.6 µs | 16.9 µs (microui) | 1.811 |
| Resize frame median | 24.1 µs | 24.3 µs (microui) | 0.992 |
| First frame | 0.43 ms | 0.386 ms (Nuklear) | 1.114 |
| Idle resident memory | 416 KiB | 416 KiB (Nuklear) | 1.000 |

## Frame time

Each harness ran 3,000 polls per scene in each of 5 runs. Each cell shows the median of the run medians and the median of the run p99s, in microseconds per poll. The cost can include command generation, tessellation or software rasterization depending on the toolkit. Idle polling and idle process wake-ups are separate measurements.

| Framework | Form | List | Text | Springs | Resize | Idle |
|---|---|---|---|---|---|---|
| LCGF | 0.1 / 16.0 | 8.9 / 15.0 | 0.1 / 0.1 | 30.6 / 39.7 | 24.1 / 32.3 | 0.1 / 0.2 |
| Clay | 32.5 / 41.0 | 26.1 / 33.9 | 36.6 / 45.0 | 123.7 / 144.1 | 36.6 / 45.2 | 32.2 / 40.2 |
| Dear ImGui | 16.2 / 23.6 | 12.2 / 19.0 | 96.3 / 113.6 | 67.8 / 80.2 | 92.4 / 148.7 | 16.2 / 23.5 |
| egui | 202.9 / 361.6 | 243.3 / 270.5 | 115.1 / 137.8 | 286.8 / 320.5 | 283.0 / 354.8 | 0.0 / 0.0 |
| Iced | 23.7 / 32.5 | 123.6 / 185.8 | 21.8 / 29.6 | 166.6 / 185.5 | 145.9 / 277.7 | 0.0 / 0.0 |
| LVGL | 0.8 / 1.0 | 836.0 / 967.8 | 1.2 / 2.2 | 3576.0 / 3662.3 | 2016.7 / 3905.8 | 0.3 / 0.3 |
| Slint | 25.0 / 350.8 | 1446.6 / 1507.0 | 15.2 / 22.2 | 5680.1 / 6060.8 | 2489.5 / 5218.1 | 0.2 / 0.2 |
| Qt Quick | 59.2 / 72.9 | 90.9 / 106.3 | 100.7 / 118.0 | 14129.4 / 19235.9 | 173.1 / 2457.4 | 2.7 / 3.3 |
| Nuklear | 8.9 / 15.2 | 6.1 / 6.8 | 64.1 / 74.4 | 27.7 / 35.4 | 64.3 / 78.0 | 8.9 / 15.2 |
| microui | 10.3 / 17.1 | 4.7 / 5.0 | 23.8 / 32.1 | 16.9 / 26.1 | 24.3 / 38.8 | 10.3 / 17.0 |
| GTK 4 | 33.3 / 56.4 | 3084.3 / 12338.3 | 32.6 / 52.2 | 1300.2 / 3162.9 | 2299.0 / 5673.7 | 2.6 / 3.0 |
| Qt Widgets | 1875.3 / 1995.6 | 554.0 / 596.4 | 1488.6 / 1583.6 | 9864.9 / 11698.3 | 5651.0 / 8185.0 | 1.4 / 1.5 |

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
| Slint | 695 | 3000 | 1 | 3000 | 3000 | 1 |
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
| Iced | 5,808 / 5,808 | 5,732 / 5,732 | 8,372 / 8,372 | 4,752 / 4,752 | 10,184 / 10,184 | 5,796 / 5,796 |
| LVGL | 3,636 / 3,636 | 3,620 / 3,620 | 3,636 / 3,636 | 3,828 / 3,828 | 3,648 / 3,648 | 3,636 / 3,636 |
| Slint | 14,016 / 14,016 | 15,628 / 15,628 | 15,896 / 15,896 | 13,716 / 13,716 | 21,012 / 21,012 | 13,996 / 13,996 |
| Qt Quick | 68,796 / 68,796 | 67,752 / 67,752 | 70,376 / 70,376 | 939,252 / 939,252 | 77,452 / 95,964 | 66,916 / 66,916 |
| Nuklear | 2,712 / 2,712 | 2,700 / 2,700 | 2,712 / 2,712 | 2,728 / 2,728 | 2,712 / 2,712 | 2,712 / 2,712 |
| microui | 2,720 / 2,720 | 2,720 / 2,720 | 2,720 / 2,720 | 2,724 / 2,724 | 2,720 / 2,720 | 2,720 / 2,720 |
| GTK 4 | 42,948 / 46,384 | 51,816 / 55,712 | 42,684 / 50,364 | 44,652 / 46,848 | 44,896 / 44,896 | 42,836 / 46,356 |
| Qt Widgets | 36,772 / 36,772 | 39,644 / 39,644 | 38,756 / 38,756 | 59,084 / 59,084 | 46,800 / 55,540 | 36,812 / 36,812 |

## Startup and footprint

Startup is the median of 11 launches to the first completed frame. Idle RSS and the peak observed through the first idle frame include touched shared pages. Executable bytes sum text, read-only data and initialized data in the size build. Mapped libraries are the on-disk sizes of shared objects mapped by the speed build at idle. Clay, Nuklear and microui use static musl builds for startup, idle RSS and idle wake-ups. BSS is zero-initialized address space.

| Framework | Startup ms | Idle RSS KiB | Peak RSS KiB | Wake-ups/s | Executable bytes | BSS bytes | Mapped library bytes |
|---|---|---|---|---|---|---|---|
| LCGF | 0.430 | 416 | 416 | 0.0 | 86,390 | 40,328 | 0 |
| Clay | 0.433 | 424 | 424 | 0.0 | 99,576 | 100,864 | 2,457,760 |
| Dear ImGui | 1.115 | 3560 | 3560 | 0.0 | 763,991 | 58,656 | 3,377,608 |
| egui | 3.103 | 7152 | 7508 | 0.0 | 3,939,941 | 400 | 4,231,432 |
| Iced | 4.792 | 5776 | 5776 | 0.0 | 1,627,364 | 264 | 6,055,936 |
| LVGL | 3.382 | 3528 | 3528 | 30.0 | 669,317 | 1,020,080 | 2,457,760 |
| Slint | 31.477 | 13992 | 13992 | 0.0 | 8,017,341 | 2,312 | 6,752,256 |
| Qt Quick | 83.788 | 66900 | 66900 | 0.0 | 47,927 | 32,240 | 151,370,192 |
| Nuklear | 0.386 | 416 | 416 | 0.0 | 202,313 | 51,496 | 4,029,872 |
| microui | 0.400 | 436 | 436 | 0.0 | 27,498 | 303,128 | 4,029,872 |
| GTK 4 | 84.731 | 42808 | 46384 | 2.0 | 22,279 | 40,184 | 79,052,064 |
| Qt Widgets | 42.828 | 36832 | 36832 | 0.0 | 43,680 | 40,128 | 110,470,864 |

## Window resize to verified pixels

Median / p95 milliseconds across 25 samples per resize type. An independent X11 observer verifies every pixel of the resized window on the X server.

| Framework | Grow | Shrink | Drag and settle |
|---|---|---|---|
| LCGF | 6.79 / 7.24 | 2.45 / 2.58 | 6.65 / 7.50 |
| Clay | 6.37 / 6.68 | 2.54 / 2.70 | 6.12 / 6.48 |
| Dear ImGui | 7.38 / 7.80 | 2.73 / 2.91 | 6.83 / 7.24 |
| egui | 7.49 / 7.74 | 2.65 / 2.96 | 6.70 / 7.08 |
| Iced | 6.88 / 7.04 | 2.61 / 2.78 | 6.55 / 6.91 |
| LVGL | 6.49 / 6.68 | 2.54 / 2.66 | 6.11 / 6.61 |
| Slint | 9.55 / 9.98 | 2.66 / 2.79 | 9.36 / 11.49 |
| Qt Quick | 13.27 / 13.50 | 6.66 / 6.76 | 18.25 / 19.02 |
| Nuklear | 5.96 / 6.75 | 2.51 / 2.70 | 5.58 / 6.42 |
| microui | 6.19 / 6.91 | 2.58 / 2.91 | 5.59 / 6.36 |
| GTK 4 | 35.93 / 36.69 | 10.54 / 12.34 | 29.31 / 30.93 |
| Qt Widgets | 13.73 / 14.26 | 6.42 / 6.72 | 17.14 / 18.80 |

[Workloads and adapter boundaries](https://github.com/OmarSiwy/LCGF/blob/5b855b237134435d72a0c0a8f715325e51579f0b/docs/perf/vs.md) · [Release thresholds](https://github.com/OmarSiwy/LCGF/blob/5b855b237134435d72a0c0a8f715325e51579f0b/bench/gates/README.md)

Measured with Zig `0.18.0-dev.1151+8dfb7a7cc`. The raw file includes the frame counts, load readings and individual verified window-resize samples.
[Raw measurements and runner metadata](measurements.json)
