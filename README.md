# GUI framework benchmark results

Measured 2026-12-30 19:14 UTC at [`566b588664`](https://github.com/OmarSiwy/LCGF/commit/566b58866488ae082bc7b68f55ffb0b74d6cf6fe). [CI run](https://github.com/OmarSiwy/LCGF/actions/runs/52813424719)

AMD EPYC 7763 64-Core Processor, Linux 7.0.0-1024-azure x86_64. Frame harnesses used CPU 2. Start/end load readings ranged from 0.8 to 1.8.

## LCGF against the lowest other measurement

The ratio divides LCGF's measured value by the lowest other value in the same run. Values below 1 favor LCGF. Ties share the comparison column.

| Measurement | LCGF | Lowest other | Ratio |
|---|---|---|---|
| Form frame median | 0.3 µs | 0.9 µs (LVGL) | 0.333 |
| List frame median | 10.5 µs | 5.7 µs (microui) | 1.842 |
| Text frame median | 0.1 µs | 1.5 µs (LVGL) | 0.067 |
| Springs frame median | 39.4 µs | 20.9 µs (microui) | 1.885 |
| Resize frame median | 30.1 µs | 30.7 µs (microui) | 0.980 |
| First frame | 0.477 ms | 0.436 ms (Nuklear) | 1.093 |
| Idle resident memory | 416 KiB | 416 KiB (Nuklear) | 1.000 |

## Frame time

Each harness ran 3,000 polls per scene in each of 5 runs. Each cell shows the median of the run medians and the median of the run p99s, in microseconds per poll. The cost can include command generation, tessellation or software rasterization depending on the toolkit. Idle polling and idle process wake-ups are separate measurements.

| Framework | Form | List | Text | Springs | Resize | Idle |
|---|---|---|---|---|---|---|
| LCGF | 0.3 / 19.0 | 10.5 / 18.2 | 0.1 / 0.1 | 39.4 / 50.6 | 30.1 / 39.8 | 0.3 / 0.3 |
| Clay | 38.3 / 47.1 | 31.0 / 39.9 | 44.2 / 52.6 | 162.4 / 182.3 | 44.1 / 53.4 | 38.4 / 46.8 |
| Dear ImGui | 22.9 / 33.1 | 15.4 / 23.8 | 123.3 / 140.0 | 74.8 / 86.6 | 112.6 / 188.7 | 23.0 / 31.6 |
| egui | 259.6 / 434.0 | 305.8 / 343.5 | 148.0 / 171.9 | 370.6 / 400.0 | 370.1 / 446.1 | 0.0 / 0.0 |
| Iced | 29.8 / 39.4 | 157.0 / 236.8 | 26.5 / 35.2 | 212.5 / 232.3 | 186.1 / 319.1 | 0.0 / 0.0 |
| LVGL | 0.9 / 1.3 | 1121.6 / 1296.6 | 1.5 / 2.7 | 4145.5 / 4469.5 | 2576.3 / 5017.0 | 0.3 / 0.4 |
| Slint | 31.5 / 421.8 | 1774.8 / 1863.9 | 18.5 / 26.9 | 6344.4 / 6543.9 | 2919.3 / 6015.0 | 0.2 / 0.3 |
| Qt Quick | 88.9 / 109.1 | 142.1 / 168.5 | 154.3 / 180.7 | 14797.2 / 22025.0 | 226.2 / 2270.2 | 3.4 / 3.7 |
| Nuklear | 12.4 / 19.7 | 8.2 / 9.1 | 82.9 / 209.3 | 38.8 / 46.8 | 81.9 / 107.6 | 12.4 / 19.6 |
| microui | 12.6 / 20.8 | 5.7 / 6.1 | 30.2 / 37.9 | 20.9 / 28.2 | 30.7 / 50.2 | 13.5 / 21.1 |
| GTK 4 | 66.0 / 92.2 | 3920.0 / 13031.1 | 46.7 / 71.8 | 1731.5 / 3526.2 | 3217.6 / 7260.1 | 2.6 / 2.7 |
| Qt Widgets | 5227.9 / 5523.7 | 699.7 / 784.9 | 1623.5 / 1755.6 | 10638.0 / 13359.0 | 7217.2 / 9224.5 | 1.6 / 1.7 |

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
| Slint | 739 | 3000 | 1 | 3000 | 3000 | 1 |
| Qt Quick | 3000 | 3000 | 3000 | 3000 | 3000 | 2 |
| Nuklear | 3000 | 3000 | 3000 | 3000 | 3000 | 3000 |
| microui | 3000 | 3000 | 3000 | 3000 | 3000 | 3000 |
| GTK 4 | 3000 | 3000 | 3000 | 3000 | 3000 | 2 |
| Qt Widgets | 3000 | 3000 | 3000 | 3000 | 3000 | 1 |

## Resident memory by workload

Each cell shows end-of-scene RSS / peak RSS in KiB. Each run launches a fresh speed-build process. Linux reports its resident pages after 3,000 polls and the highest resident count since launch. Both columns are medians across runs and include resident shared pages.

| Framework | Form | List | Text | Springs | Resize | Idle |
|---|---|---|---|---|---|---|
| LCGF | 524 / 524 | 504 / 504 | 520 / 520 | 1,512 / 1,512 | 520 / 520 | 524 / 524 |
| Clay | 2,140 / 2,140 | 2,124 / 2,124 | 2,128 / 2,128 | 2,444 / 2,444 | 2,132 / 2,132 | 2,140 / 2,140 |
| Dear ImGui | 3,636 / 3,636 | 3,640 / 3,640 | 3,928 / 3,928 | 3,820 / 3,820 | 4,348 / 4,432 | 3,636 / 3,636 |
| egui | 7,188 / 7,508 | 7,284 / 7,284 | 8,080 / 8,100 | 6,032 / 6,032 | 9,208 / 9,208 | 7,424 / 7,508 |
| Iced | 5,744 / 5,744 | 5,664 / 5,664 | 8,316 / 8,316 | 4,688 / 4,688 | 10,068 / 10,068 | 5,732 / 5,732 |
| LVGL | 3,556 / 3,556 | 3,476 / 3,476 | 3,492 / 3,492 | 3,684 / 3,684 | 3,504 / 3,504 | 3,556 / 3,556 |
| Slint | 13,956 / 13,956 | 15,564 / 15,564 | 15,836 / 15,836 | 13,652 / 13,652 | 20,948 / 20,948 | 13,932 / 13,932 |
| Qt Quick | 68,732 / 68,732 | 67,688 / 67,688 | 70,308 / 70,308 | 939,184 / 939,184 | 76,396 / 93,864 | 66,848 / 66,848 |
| Nuklear | 2,648 / 2,648 | 2,636 / 2,636 | 2,648 / 2,648 | 2,664 / 2,664 | 2,648 / 2,648 | 2,648 / 2,648 |
| microui | 2,656 / 2,656 | 2,656 / 2,656 | 2,656 / 2,656 | 2,660 / 2,660 | 2,656 / 2,656 | 2,656 / 2,656 |
| GTK 4 | 42,852 / 46,320 | 51,680 / 55,636 | 42,712 / 50,468 | 44,600 / 46,848 | 44,896 / 44,896 | 42,772 / 46,320 |
| Qt Widgets | 36,720 / 36,720 | 39,588 / 39,588 | 38,700 / 38,700 | 59,028 / 59,028 | 46,620 / 54,800 | 36,756 / 36,756 |

## Startup and footprint

Startup is the median of 11 launches to the first completed frame. Idle RSS and the peak observed through the first idle frame include touched shared pages. Executable bytes sum text, read-only data and initialized data in the size build. Mapped libraries are the on-disk sizes of shared objects mapped by the speed build at idle. Clay, Nuklear and microui use static musl builds for startup, idle RSS and idle wake-ups. BSS is zero-initialized address space.

| Framework | Startup ms | Idle RSS KiB | Peak RSS KiB | Wake-ups/s | Executable bytes | BSS bytes | Mapped library bytes |
|---|---|---|---|---|---|---|---|
| LCGF | 0.477 | 416 | 416 | 0.0 | 88,725 | 37,992 | 0 |
| Clay | 0.454 | 424 | 424 | 0.0 | 99,530 | 100,936 | 2,457,760 |
| Dear ImGui | 1.227 | 3548 | 3548 | 0.0 | 757,415 | 61,104 | 3,377,608 |
| egui | 3.701 | 7088 | 7444 | 0.0 | 3,939,941 | 400 | 4,231,432 |
| Iced | 4.985 | 5712 | 5712 | 0.0 | 1,627,364 | 264 | 6,055,936 |
| LVGL | 4.039 | 3448 | 3448 | 30.0 | 659,329 | 1,021,920 | 2,457,760 |
| Slint | 36.116 | 13928 | 13928 | 0.0 | 8,017,341 | 2,312 | 6,752,256 |
| Qt Quick | 91.250 | 66836 | 66836 | 0.0 | 47,927 | 32,240 | 151,370,192 |
| Nuklear | 0.436 | 416 | 416 | 0.0 | 202,313 | 51,496 | 4,029,872 |
| microui | 0.505 | 436 | 436 | 0.0 | 27,498 | 303,128 | 4,029,872 |
| GTK 4 | 97.611 | 42744 | 46320 | 2.0 | 22,279 | 40,184 | 79,052,064 |
| Qt Widgets | 48.433 | 36776 | 36776 | 0.0 | 43,680 | 40,128 | 110,470,864 |

## Window resize to verified pixels

Median / p95 milliseconds across 25 samples per resize type. An independent X11 observer verifies every pixel of the resized window on the X server.

| Framework | Grow | Shrink | Drag and settle |
|---|---|---|---|
| LCGF | 20.34 / 20.57 | 10.62 / 11.73 | 12.12 / 12.32 |
| Clay | 6.02 / 6.45 | 2.27 / 2.64 | 5.53 / 5.96 |
| Dear ImGui | 6.43 / 6.75 | 2.19 / 2.43 | 5.64 / 5.95 |
| egui | 6.69 / 7.00 | 2.27 / 2.59 | 5.85 / 6.08 |
| Iced | 7.01 / 7.12 | 2.22 / 2.83 | 6.21 / 6.65 |
| LVGL | 6.25 / 6.54 | 2.16 / 2.57 | 5.48 / 5.78 |
| Slint | 9.91 / 10.15 | 2.37 / 2.56 | 9.95 / 13.02 |
| Qt Quick | 14.39 / 14.62 | 7.14 / 7.49 | 20.83 / 21.58 |
| Nuklear | 5.18 / 6.31 | 2.03 / 2.35 | 5.22 / 5.72 |
| microui | 5.85 / 6.52 | 2.23 / 2.59 | 4.65 / 5.94 |
| GTK 4 | 38.43 / 39.44 | 10.07 / 21.00 | 31.18 / 32.38 |
| Qt Widgets | 14.83 / 15.51 | 7.23 / 7.47 | 21.09 / 21.67 |

[Workloads and adapter boundaries](https://github.com/OmarSiwy/LCGF/tree/566b58866488ae082bc7b68f55ffb0b74d6cf6fe/bench/vs) · [Release thresholds](https://github.com/OmarSiwy/LCGF/blob/566b58866488ae082bc7b68f55ffb0b74d6cf6fe/bench/gates/README.md)

Measured with Zig `0.18.0-dev.1151+8dfb7a7cc`. The raw file includes the frame counts, load readings and individual verified window-resize samples.
[Raw measurements and runner metadata](measurements.json)
