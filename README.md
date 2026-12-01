# GUI framework benchmark results

Measured 2026-12-01 00:05 UTC at [`669c681a49`](https://github.com/OmarSiwy/LCGF/commit/669c681a498b77dc9944cffca821f42cf7e84d27). [CI run](https://github.com/OmarSiwy/LCGF/actions/runs/46535428305)

AMD EPYC 7763 64-Core Processor, Linux 7.0.0-1020-azure x86_64. Frame harnesses used CPU 2. Start/end load readings ranged from 0.8 to 1.5.

## LCGF against the lowest other measurement

The ratio divides LCGF's measured value by the lowest other value in the same run. Values below 1 favor LCGF. Ties share the comparison column.

| Measurement | LCGF | Lowest other | Ratio |
|---|---|---|---|
| Form frame median | 0.3 µs | 1 µs (LVGL) | 0.300 |
| List frame median | 10.6 µs | 5.8 µs (microui) | 1.828 |
| Text frame median | 0.1 µs | 1.5 µs (LVGL) | 0.067 |
| Springs frame median | 39.2 µs | 20.9 µs (microui) | 1.876 |
| Resize frame median | 29 µs | 30.7 µs (microui) | 0.945 |
| First frame | 0.475 ms | 0.445 ms (Nuklear) | 1.066 |
| Idle resident memory | 416 KiB | 416 KiB (Nuklear) | 1.000 |

## Frame time

Each harness ran 3,000 polls per scene in each of 5 runs. Each cell shows the median of the run medians and the median of the run p99s, in microseconds per poll. The cost can include command generation, tessellation or software rasterization depending on the toolkit. Idle polling and idle process wake-ups are separate measurements.

| Framework | Form | List | Text | Springs | Resize | Idle |
|---|---|---|---|---|---|---|
| LCGF | 0.3 / 19.1 | 10.6 / 18.4 | 0.1 / 0.1 | 39.2 / 52.7 | 29.0 / 37.7 | 0.3 / 0.3 |
| Clay | 39.0 / 48.1 | 30.9 / 40.4 | 44.2 / 55.1 | 162.6 / 181.7 | 44.2 / 53.7 | 38.6 / 47.1 |
| Dear ImGui | 23.0 / 31.9 | 15.4 / 23.3 | 129.5 / 145.3 | 74.8 / 88.4 | 112.3 / 189.7 | 23.1 / 32.0 |
| egui | 263.3 / 443.9 | 313.4 / 361.4 | 149.9 / 183.1 | 372.2 / 414.7 | 373.9 / 469.1 | 0.0 / 0.0 |
| Iced | 30.1 / 40.0 | 157.9 / 242.5 | 26.8 / 35.6 | 212.7 / 241.0 | 187.1 / 325.6 | 0.0 / 0.0 |
| LVGL | 1.0 / 1.2 | 1115.1 / 1287.8 | 1.5 / 2.7 | 4245.3 / 4519.8 | 2624.9 / 5107.5 | 0.3 / 0.4 |
| Slint | 31.5 / 430.3 | 1766.1 / 1876.8 | 18.7 / 26.9 | 6408.5 / 7067.1 | 2955.9 / 6095.9 | 0.2 / 0.3 |
| Qt Quick | 93.4 / 121.1 | 149.8 / 182.6 | 155.6 / 193.0 | 15347.8 / 22230.6 | 208.1 / 2536.8 | 3.4 / 3.6 |
| Nuklear | 12.5 / 19.9 | 8.2 / 12.1 | 82.9 / 209.4 | 39.3 / 47.3 | 83.6 / 199.9 | 12.4 / 19.6 |
| microui | 13.5 / 20.9 | 5.8 / 6.8 | 30.3 / 38.1 | 20.9 / 28.3 | 30.7 / 50.1 | 13.5 / 20.8 |
| GTK 4 | 48.0 / 94.0 | 4397.2 / 15321.6 | 47.5 / 77.9 | 1752.4 / 3713.3 | 3242.9 / 7344.5 | 2.6 / 3.2 |
| Qt Widgets | 5249.9 / 5600.4 | 695.4 / 794.3 | 1634.7 / 1792.9 | 11597.9 / 14936.0 | 7336.6 / 9335.0 | 1.6 / 1.7 |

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
| Slint | 749 | 3000 | 1 | 3000 | 3000 | 1 |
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
| Iced | 5,744 / 5,744 | 5,668 / 5,668 | 8,312 / 8,312 | 4,688 / 4,688 | 10,120 / 10,120 | 5,732 / 5,732 |
| LVGL | 3,556 / 3,556 | 3,476 / 3,476 | 3,492 / 3,492 | 3,684 / 3,684 | 3,504 / 3,504 | 3,556 / 3,556 |
| Slint | 13,956 / 13,956 | 15,564 / 15,564 | 15,836 / 15,836 | 13,656 / 13,656 | 20,948 / 20,948 | 13,928 / 13,928 |
| Qt Quick | 68,732 / 68,732 | 67,692 / 67,692 | 70,308 / 70,308 | 939,184 / 939,184 | 77,392 / 93,856 | 66,848 / 66,848 |
| Nuklear | 2,648 / 2,648 | 2,636 / 2,636 | 2,648 / 2,648 | 2,664 / 2,664 | 2,648 / 2,648 | 2,648 / 2,648 |
| microui | 2,656 / 2,656 | 2,656 / 2,656 | 2,656 / 2,656 | 2,660 / 2,660 | 2,656 / 2,656 | 2,656 / 2,656 |
| GTK 4 | 42,848 / 46,320 | 51,580 / 55,392 | 42,728 / 50,468 | 44,600 / 46,848 | 44,836 / 44,836 | 42,768 / 46,320 |
| Qt Widgets | 36,720 / 36,720 | 39,588 / 39,588 | 38,696 / 38,696 | 59,028 / 59,028 | 46,744 / 53,956 | 36,756 / 36,756 |

## Startup and footprint

Startup is the median of 11 launches to the first completed frame. Idle RSS and the peak observed through the first idle frame include touched shared pages. Executable bytes sum text, read-only data and initialized data in the size build. Mapped libraries are the on-disk sizes of shared objects mapped by the speed build at idle. Clay, Nuklear and microui use static musl builds for startup, idle RSS and idle wake-ups. BSS is zero-initialized address space.

| Framework | Startup ms | Idle RSS KiB | Peak RSS KiB | Wake-ups/s | Executable bytes | BSS bytes | Mapped library bytes |
|---|---|---|---|---|---|---|---|
| LCGF | 0.475 | 416 | 416 | 0.0 | 88,674 | 38,048 | 0 |
| Clay | 0.496 | 424 | 424 | 0.0 | 99,530 | 100,936 | 2,457,760 |
| Dear ImGui | 1.305 | 3548 | 3548 | 0.0 | 757,415 | 61,104 | 3,377,608 |
| egui | 3.743 | 7088 | 7444 | 0.0 | 3,939,941 | 400 | 4,231,432 |
| Iced | 4.985 | 5712 | 5712 | 0.0 | 1,627,364 | 264 | 6,055,936 |
| LVGL | 4.013 | 3448 | 3448 | 30.0 | 659,329 | 1,021,920 | 2,457,760 |
| Slint | 36.835 | 13928 | 13928 | 0.0 | 8,017,341 | 2,312 | 6,752,256 |
| Qt Quick | 94.738 | 66836 | 66836 | 0.0 | 47,927 | 32,240 | 151,370,192 |
| Nuklear | 0.445 | 416 | 416 | 0.0 | 202,313 | 51,496 | 4,029,872 |
| microui | 0.495 | 436 | 436 | 0.0 | 27,498 | 303,128 | 4,029,872 |
| GTK 4 | 101.606 | 42740 | 46320 | 2.0 | 22,279 | 40,184 | 79,052,064 |
| Qt Widgets | 52.191 | 36776 | 36776 | 0.0 | 43,680 | 40,128 | 110,470,864 |

## Window resize to verified pixels

Median / p95 milliseconds across 25 samples per resize type. An independent X11 observer verifies every pixel of the resized window on the X server.

| Framework | Grow | Shrink | Drag and settle |
|---|---|---|---|
| LCGF | 6.74 / 7.18 | 2.36 / 2.49 | 6.54 / 6.92 |
| Clay | 6.49 / 6.88 | 2.49 / 2.87 | 5.73 / 6.54 |
| Dear ImGui | 6.45 / 7.32 | 2.35 / 2.67 | 5.79 / 6.41 |
| egui | 6.26 / 7.86 | 2.34 / 3.07 | 5.23 / 6.76 |
| Iced | 6.96 / 7.87 | 2.52 / 2.72 | 5.93 / 7.54 |
| LVGL | 6.65 / 7.15 | 2.38 / 3.77 | 6.10 / 6.62 |
| Slint | 10.51 / 11.04 | 2.47 / 2.57 | 10.39 / 12.43 |
| Qt Quick | 15.10 / 15.50 | 7.57 / 8.34 | 23.57 / 24.75 |
| Nuklear | 5.59 / 6.98 | 2.42 / 2.91 | 5.13 / 6.74 |
| microui | 6.67 / 7.07 | 2.35 / 2.62 | 6.13 / 6.53 |
| GTK 4 | 39.61 / 41.48 | 19.26 / 21.22 | 34.91 / 36.04 |
| Qt Widgets | 15.78 / 16.35 | 7.43 / 7.75 | 23.63 / 25.57 |

[Workloads and adapter boundaries](https://github.com/OmarSiwy/LCGF/tree/669c681a498b77dc9944cffca821f42cf7e84d27/bench/vs) · [Release thresholds](https://github.com/OmarSiwy/LCGF/blob/669c681a498b77dc9944cffca821f42cf7e84d27/bench/gates/README.md)

Measured with Zig `0.18.0-dev.1151+8dfb7a7cc`. The raw file includes the frame counts, load readings and individual verified window-resize samples.
[Raw measurements and runner metadata](measurements.json)
