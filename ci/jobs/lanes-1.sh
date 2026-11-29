# The microcontroller targets (thumb, riscv32 freestanding) run one lane: the root
# package's tests at one lane, forced with -Dlanes=1.
zig build test -Dlanes=1
