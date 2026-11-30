# GUI framework benchmark results

Measured 2026-11-30 06:38 UTC at [`a890db1f25`](https://github.com/OmarSiwy/LCGF/commit/a890db1f256f5f441301be183ce7c821f6bc2741). [CI run](https://github.com/OmarSiwy/LCGF/actions/runs/46362784141)

INTEL(R) XEON(R) PLATINUM 8573C, Linux 7.0.0-1020-azure x86_64. Frame harnesses used CPU 2. Start/end load readings ranged from 0.8 to 1.8.

## LCGF against the lowest other measurement

The ratio divides LCGF's measured value by the lowest other value in the same run. Values below 1 favor LCGF. Ties share the comparison column.

| Measurement | LCGF | Lowest other | Ratio |
|---|---|---|---|
| Form frame median | 0.2 µs | 0.9 µs (LVGL) | 0.222 |
| List frame median | 8.9 µs | 5.8 µs (microui) | 1.534 |
| Text frame median | 0.1 µs | 1.4 µs (LVGL) | 0.071 |
| Springs frame median | 35.5 µs | 20.1 µs (microui) | 1.766 |
| Resize frame median | 28.5 µs | 31.5 µs (microui) | 0.905 |
| First frame | 0.34 ms | 0.314 ms (Nuklear) | 1.083 |
| Idle resident memory | 416 KiB | 416 KiB (Nuklear) | 1.000 |

## Frame time

Each harness ran 3,000 polls per scene in each of 5 runs. Each cell shows the median of the run medians and the median of the run p99s, in microseconds per poll. The cost can include command generation, tessellation or software rasterization depending on the toolkit. Idle polling and idle process wake-ups are separate measurements.

| Framework | Form | List | Text | Springs | Resize | Idle |
|---|---|---|---|---|---|---|
| LCGF | 0.2 / 15.6 | 8.9 / 15.2 | 0.1 / 0.1 | 35.5 / 45.3 | 28.5 / 37.1 | 0.2 / 0.2 |
| Clay | 33.4 / 41.4 | 28.0 / 35.5 | 40.7 / 50.9 | 141.0 / 163.7 | 40.6 / 50.5 | 33.8 / 42.2 |
| Dear ImGui | 18.8 / 27.0 | 13.4 / 20.5 | 113.9 / 171.1 | 64.8 / 73.8 | 108.0 / 171.6 | 18.9 / 26.1 |
| egui | 269.2 / 378.4 | 298.5 / 349.1 | 157.8 / 189.1 | 394.2 / 442.9 | 348.1 / 431.4 | 0.0 / 0.0 |
| Iced | 29.6 / 39.6 | 140.7 / 212.2 | 24.7 / 33.4 | 193.4 / 219.7 | 186.2 / 346.4 | 0.0 / 0.0 |
| LVGL | 0.9 / 1.2 | 1026.8 / 1271.1 | 1.4 / 2.5 | 4301.1 / 4691.1 | 2446.6 / 4482.7 | 0.3 / 0.3 |
| Slint | 58.6 / 463.9 | 1987.1 / 2307.1 | 40.2 / 47.8 | 7080.8 / 7530.2 | 3015.8 / 6176.8 | 0.2 / 0.3 |
| Qt Quick | 167.3 / 195.8 | 313.9 / 348.2 | 324.5 / 352.2 | 15617.0 / 20940.8 | 459.7 / 2617.3 | 2.7 / 2.9 |
| Nuklear | 10.4 / 16.3 | 7.2 / 12.1 | 70.1 / 81.4 | 34.4 / 44.4 | 70.9 / 90.3 | 10.2 / 16.4 |
| microui | 12.8 / 34.7 | 5.8 / 8.1 | 30.9 / 40.8 | 20.1 / 27.7 | 31.5 / 50.0 | 12.5 / 19.4 |
| GTK 4 | 36.3 / 56.1 | 3235.2 / 12982.9 | 38.8 / 71.0 | 1644.0 / 4406.2 | 2795.8 / 7257.6 | 1.6 / 1.7 |
| Qt Widgets | 5301.8 / 5992.1 | 813.8 / 967.3 | 1574.8 / 1895.1 | 11173.6 / 13568.8 | 7147.4 / 9155.8 | 1.5 / 1.5 |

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
| Slint | 839 | 3000 | 1 | 3000 | 3000 | 1 |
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
| Slint | 14,016 / 14,016 | 15,624 / 15,624 | 15,904 / 15,904 | 13,716 / 13,716 | 21,008 / 21,008 | 13,992 / 13,992 |
| Qt Quick | 68,796 / 68,796 | 67,752 / 67,752 | 70,376 / 70,376 | 939,252 / 939,252 | 76,456 / 93,916 | 66,916 / 66,916 |
| Nuklear | 2,712 / 2,712 | 2,700 / 2,700 | 2,712 / 2,712 | 2,728 / 2,728 | 2,712 / 2,712 | 2,712 / 2,712 |
| microui | 2,720 / 2,720 | 2,720 / 2,720 | 2,720 / 2,720 | 2,724 / 2,724 | 2,720 / 2,720 | 2,720 / 2,720 |
| GTK 4 | 42,944 / 46,352 | 51,736 / 55,696 | 42,688 / 50,364 | 44,660 / 46,912 | 44,876 / 44,876 | 42,804 / 46,352 |
| Qt Widgets | 36,772 / 36,772 | 39,644 / 39,644 | 38,752 / 38,752 | 59,084 / 59,084 | 47,448 / 54,204 | 36,812 / 36,812 |

## Startup and footprint

Startup is the median of 11 launches to the first completed frame. Idle RSS and the peak observed through the first idle frame include touched shared pages. Executable bytes sum text, read-only data and initialized data in the size build. Mapped libraries are the on-disk sizes of shared objects mapped by the speed build at idle. Clay, Nuklear and microui use static musl builds for startup, idle RSS and idle wake-ups. BSS is zero-initialized address space.

| Framework | Startup ms | Idle RSS KiB | Peak RSS KiB | Wake-ups/s | Executable bytes | BSS bytes | Mapped library bytes |
|---|---|---|---|---|---|---|---|
| LCGF | 0.340 | 416 | 416 | 0.0 | 86,390 | 40,328 | 0 |
| Clay | 0.368 | 424 | 424 | 0.0 | 99,576 | 100,864 | 2,457,760 |
| Dear ImGui | 1.229 | 3568 | 3568 | 0.0 | 763,991 | 58,656 | 3,377,608 |
| egui | 3.325 | 7152 | 7508 | 0.0 | 3,939,941 | 400 | 4,231,432 |
| Iced | 3.634 | 5776 | 5776 | 0.0 | 1,627,364 | 264 | 6,055,936 |
| LVGL | 3.915 | 3528 | 3528 | 30.0 | 669,317 | 1,020,080 | 2,457,760 |
| Slint | 31.612 | 13992 | 13992 | 0.0 | 8,017,341 | 2,312 | 6,752,256 |
| Qt Quick | 84.158 | 66900 | 66900 | 0.0 | 47,927 | 32,240 | 151,370,192 |
| Nuklear | 0.314 | 416 | 416 | 0.0 | 202,313 | 51,496 | 4,029,872 |
| microui | 0.362 | 436 | 436 | 0.0 | 27,498 | 303,128 | 4,029,872 |
| GTK 4 | 91.637 | 42808 | 46384 | 2.0 | 22,279 | 40,184 | 79,052,064 |
| Qt Widgets | 45.025 | 36832 | 36832 | 0.0 | 43,680 | 40,128 | 110,470,864 |

## Window resize to verified pixels

Median / p95 milliseconds across 25 samples per resize type. An independent X11 observer verifies every pixel of the resized window on the X server.

| Framework | Grow | Shrink | Drag and settle |
|---|---|---|---|
| LCGF | 10.86 / 11.51 | 3.28 / 3.73 | 10.15 / 11.08 |
| Clay | 9.35 / 9.78 | 2.79 / 2.89 | 10.55 / 11.53 |
| Dear ImGui | 9.12 / 10.02 | 2.71 / 2.81 | 8.44 / 10.17 |
| egui | 7.87 / 10.07 | 2.75 / 2.99 | 7.01 / 10.17 |
| Iced | 7.98 / 10.67 | 2.70 / 3.03 | 8.39 / 12.18 |
| LVGL | 9.12 / 9.75 | 2.76 / 3.03 | 10.07 / 10.75 |
| Slint | 13.01 / 13.59 | 2.93 / 3.11 | 16.03 / 16.80 |
| Qt Quick | 12.68 / 13.02 | 5.81 / 6.14 | 13.52 / 14.37 |
| Nuklear | 9.30 / 9.93 | 2.67 / 2.87 | 10.61 / 11.08 |
| microui | 9.24 / 9.64 | 2.70 / 3.00 | 10.48 / 11.47 |
| GTK 4 | 39.17 / 40.67 | 10.47 / 15.62 | 34.01 / 36.70 |
| Qt Widgets | 13.68 / 14.63 | 5.79 / 6.10 | 13.38 / 14.30 |

[Workloads and adapter boundaries](https://github.com/OmarSiwy/LCGF/tree/a890db1f256f5f441301be183ce7c821f6bc2741/bench/vs) · [Release thresholds](https://github.com/OmarSiwy/LCGF/blob/a890db1f256f5f441301be183ce7c821f6bc2741/bench/gates/README.md)

Measured with Zig `0.18.0-dev.1151+8dfb7a7cc`. The raw file includes the frame counts, load readings and individual verified window-resize samples.
[Raw measurements and runner metadata](measurements.json)
