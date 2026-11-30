# GUI framework benchmark results

Measured 2026-11-30 04:35 UTC at [`5b702ad041`](https://github.com/OmarSiwy/LCGF/commit/5b702ad041e2e6c16cf9b2de820bdc61decd90bf). [CI run](https://github.com/OmarSiwy/LCGF/actions/runs/46348343414)

INTEL(R) XEON(R) PLATINUM 8573C, Linux 7.0.0-1020-azure x86_64. Frame harnesses used CPU 2. Start/end load readings ranged from 0.7 to 1.6.

## LCGF against the lowest other measurement

The ratio divides LCGF's measured value by the lowest other value in the same run. Values below 1 favor LCGF. Ties share the comparison column.

| Measurement | LCGF | Lowest other | Ratio |
|---|---|---|---|
| Form frame median | 0.2 µs | 0.9 µs (LVGL) | 0.222 |
| List frame median | 8.9 µs | 5.8 µs (microui) | 1.534 |
| Text frame median | 0.1 µs | 1.4 µs (LVGL) | 0.071 |
| Springs frame median | 35.7 µs | 20.1 µs (microui) | 1.776 |
| Resize frame median | 28.4 µs | 31.5 µs (microui) | 0.902 |
| First frame | 0.341 ms | 0.304 ms (Nuklear) | 1.121 |
| Idle resident memory | 416 KiB | 416 KiB (Nuklear) | 1.000 |

## Frame time

Each harness ran 3,000 polls per scene in each of 5 runs. Each cell shows the median of the run medians and the median of the run p99s, in microseconds per poll. The cost can include command generation, tessellation or software rasterization depending on the toolkit. Idle polling and idle process wake-ups are separate measurements.

| Framework | Form | List | Text | Springs | Resize | Idle |
|---|---|---|---|---|---|---|
| LCGF | 0.2 / 15.3 | 8.9 / 14.7 | 0.1 / 0.1 | 35.7 / 46.8 | 28.4 / 37.7 | 0.2 / 0.2 |
| Clay | 33.9 / 42.5 | 28.3 / 36.6 | 41.0 / 50.1 | 141.9 / 157.3 | 40.7 / 49.4 | 33.3 / 42.4 |
| Dear ImGui | 18.8 / 26.2 | 13.4 / 20.4 | 113.3 / 138.8 | 64.8 / 77.4 | 108.1 / 172.6 | 18.9 / 27.4 |
| egui | 269.8 / 378.3 | 298.6 / 335.0 | 157.8 / 214.6 | 395.0 / 444.0 | 347.6 / 436.3 | 0.0 / 0.0 |
| Iced | 28.0 / 39.4 | 140.4 / 207.9 | 24.8 / 33.3 | 193.8 / 221.1 | 178.7 / 328.9 | 0.0 / 0.0 |
| LVGL | 0.9 / 1.2 | 1032.2 / 1329.7 | 1.4 / 2.5 | 4266.8 / 4463.9 | 2448.4 / 4489.4 | 0.3 / 0.3 |
| Slint | 58.6 / 459.3 | 1969.0 / 2062.6 | 40.2 / 47.5 | 7039.3 / 7489.2 | 3000.5 / 6159.6 | 0.2 / 0.3 |
| Qt Quick | 158.9 / 184.6 | 297.5 / 322.4 | 307.8 / 332.6 | 15427.7 / 20990.5 | 439.8 / 2539.0 | 2.7 / 2.9 |
| Nuklear | 10.4 / 17.4 | 7.2 / 11.8 | 70.1 / 85.7 | 34.4 / 48.0 | 70.9 / 90.8 | 10.1 / 17.2 |
| microui | 12.5 / 20.1 | 5.8 / 8.8 | 30.9 / 39.5 | 20.1 / 27.3 | 31.5 / 50.1 | 12.5 / 19.5 |
| GTK 4 | 36.6 / 58.2 | 3046.8 / 11937.2 | 36.7 / 59.9 | 1641.3 / 3803.1 | 2769.6 / 6760.3 | 1.6 / 1.7 |
| Qt Widgets | 5291.0 / 5798.2 | 753.0 / 907.0 | 1553.7 / 1723.2 | 10773.6 / 13171.8 | 7134.3 / 9141.8 | 1.4 / 1.5 |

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
| Slint | 829 | 3000 | 1 | 3000 | 3000 | 1 |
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
| Dear ImGui | 3,652 / 3,652 | 3,656 / 3,656 | 3,944 / 3,944 | 3,836 / 3,920 | 4,364 / 4,452 | 3,652 / 3,652 |
| egui | 7,252 / 7,572 | 7,348 / 7,348 | 8,144 / 8,164 | 6,096 / 6,096 | 9,272 / 9,272 | 7,488 / 7,572 |
| Iced | 5,804 / 5,804 | 5,732 / 5,732 | 8,372 / 8,372 | 4,752 / 4,752 | 10,160 / 10,160 | 5,796 / 5,796 |
| LVGL | 3,636 / 3,636 | 3,620 / 3,620 | 3,636 / 3,636 | 3,828 / 3,828 | 3,648 / 3,648 | 3,636 / 3,636 |
| Slint | 14,016 / 14,016 | 15,628 / 15,628 | 15,900 / 15,900 | 13,720 / 13,720 | 21,012 / 21,012 | 13,988 / 13,988 |
| Qt Quick | 68,792 / 68,792 | 67,752 / 67,752 | 70,368 / 70,368 | 939,248 / 939,248 | 77,744 / 93,908 | 66,912 / 66,912 |
| Nuklear | 2,712 / 2,712 | 2,700 / 2,700 | 2,712 / 2,712 | 2,728 / 2,728 | 2,712 / 2,712 | 2,712 / 2,712 |
| microui | 2,720 / 2,720 | 2,720 / 2,720 | 2,720 / 2,720 | 2,724 / 2,724 | 2,720 / 2,720 | 2,720 / 2,720 |
| GTK 4 | 42,948 / 46,336 | 51,860 / 55,828 | 42,792 / 50,532 | 44,652 / 46,848 | 44,960 / 44,960 | 42,820 / 46,384 |
| Qt Widgets | 36,776 / 36,776 | 39,644 / 39,644 | 38,752 / 38,752 | 59,084 / 59,084 | 46,588 / 54,972 | 36,812 / 36,812 |

## Startup and footprint

Startup is the median of 11 launches to the first completed frame. Idle RSS and the peak observed through the first idle frame include touched shared pages. Executable bytes sum text, read-only data and initialized data in the size build. Mapped libraries are the on-disk sizes of shared objects mapped by the speed build at idle. Clay, Nuklear and microui use static musl builds for startup, idle RSS and idle wake-ups. BSS is zero-initialized address space.

| Framework | Startup ms | Idle RSS KiB | Peak RSS KiB | Wake-ups/s | Executable bytes | BSS bytes | Mapped library bytes |
|---|---|---|---|---|---|---|---|
| LCGF | 0.341 | 416 | 416 | 0.0 | 86,390 | 40,328 | 0 |
| Clay | 0.350 | 424 | 424 | 0.0 | 99,576 | 100,864 | 2,457,760 |
| Dear ImGui | 1.211 | 3568 | 3568 | 0.0 | 763,991 | 58,656 | 3,377,608 |
| egui | 3.208 | 7152 | 7508 | 0.0 | 3,939,941 | 400 | 4,231,432 |
| Iced | 3.537 | 5776 | 5776 | 0.0 | 1,627,364 | 264 | 6,055,936 |
| LVGL | 3.873 | 3528 | 3528 | 30.0 | 669,317 | 1,020,080 | 2,457,760 |
| Slint | 32.378 | 13996 | 13996 | 0.0 | 8,017,341 | 2,312 | 6,752,256 |
| Qt Quick | 83.049 | 66900 | 66900 | 0.0 | 47,927 | 32,240 | 151,370,192 |
| Nuklear | 0.304 | 416 | 416 | 0.0 | 202,313 | 51,496 | 4,029,872 |
| microui | 0.372 | 436 | 436 | 0.0 | 27,498 | 303,128 | 4,029,872 |
| GTK 4 | 88.361 | 42824 | 46400 | 2.0 | 22,279 | 40,184 | 79,052,064 |
| Qt Widgets | 45.428 | 36832 | 36832 | 0.0 | 43,680 | 40,128 | 110,470,864 |

## Window resize to verified pixels

Median / p95 milliseconds across 25 samples per resize type. An independent X11 observer verifies every pixel of the resized window on the X server.

| Framework | Grow | Shrink | Drag and settle |
|---|---|---|---|
| LCGF | 10.75 / 13.89 | 3.25 / 3.78 | 9.03 / 11.57 |
| Clay | 9.46 / 10.48 | 2.97 / 3.12 | 9.40 / 12.13 |
| Dear ImGui | 8.20 / 10.64 | 2.81 / 3.17 | 7.15 / 11.63 |
| egui | 10.34 / 10.76 | 2.98 / 3.15 | 10.31 / 11.03 |
| Iced | 10.81 / 11.40 | 2.98 / 3.25 | 12.47 / 13.83 |
| LVGL | 9.64 / 10.50 | 2.90 / 3.11 | 10.77 / 11.86 |
| Slint | 13.75 / 15.42 | 3.16 / 3.35 | 17.09 / 18.14 |
| Qt Quick | 13.14 / 13.79 | 6.10 / 6.37 | 14.25 / 15.52 |
| Nuklear | 9.39 / 10.37 | 2.92 / 3.17 | 11.22 / 12.40 |
| microui | 9.51 / 10.11 | 2.87 / 3.33 | 11.13 / 13.95 |
| GTK 4 | 39.77 / 40.83 | 10.82 / 19.31 | 35.00 / 37.36 |
| Qt Widgets | 14.23 / 14.98 | 6.01 / 6.64 | 13.95 / 14.92 |

[Workloads and adapter boundaries](https://github.com/OmarSiwy/LCGF/tree/5b702ad041e2e6c16cf9b2de820bdc61decd90bf/bench/vs) · [Release thresholds](https://github.com/OmarSiwy/LCGF/blob/5b702ad041e2e6c16cf9b2de820bdc61decd90bf/bench/gates/README.md)

Measured with Zig `0.18.0-dev.1151+8dfb7a7cc`. The raw file includes the frame counts, load readings and individual verified window-resize samples.
[Raw measurements and runner metadata](measurements.json)
