"""Account linked MCU sections using ELF allocation flags; addresses may start at zero."""
import re
import subprocess
import sys

FLASH_LIMIT = 64 * 1024
# Every build mode runs the same code, including the software renderer's specialised loops
# (rectQuad, texturedQuad, textStrip, the glyph blend) and the speed forms of the tree, layout
# and draw passes, which a size build used to leave out. They cost the RV32IMAC demo 43 KiB
# (62,962 to 106,628 bytes; 101,362 with -Dfixed-point=true) and the Cortex-M7 demo 25 KiB
# (41,392 to 67,020; 63,844 with -Dfixed-point=true). Limits are the measured size plus about 5%:
# RV32IMAC 110 KiB, Cortex-M7 70 KiB. A target not named here keeps FLASH_LIMIT.
FLASH_LIMITS = {"rv32imac": 110 * 1024, "cortex-m7": 70 * 1024}
RAM_LIMIT = 48 * 1024
SECTION = re.compile(
    r"^\s*\[\s*\d+\]\s+(\S+)\s+(\w+)\s+[\da-fA-F]+\s+[\da-fA-F]+\s+"
    r"([\da-fA-F]+)\s+[\da-fA-F]+\s+([A-Z]*)\s+\d+\s+\d+\s+\d+\s*$"
)


def footprint(table):
    flash = ram = 0
    for line in table.splitlines():
        match = SECTION.match(line)
        if not match:
            continue
        _, kind, size, flags = match.groups()
        if "A" in flags:
            n = int(size, 16)
            if kind != "NOBITS":
                flash += n
            if "W" in flags:
                ram += n
    if flash == 0:
        raise ValueError("ELF has no allocated, file-backed sections")
    return flash, ram


def limit_of(path):
    return next((v for k, v in FLASH_LIMITS.items() if k in path), FLASH_LIMIT)


def within(flash, ram, limit=FLASH_LIMIT):
    return flash <= limit and ram <= RAM_LIMIT


def self_test():
    # Addresses start at zero on some boards. Unnamed/custom writable sections
    # must count, initialized RAM needs a flash image, and debug stays on the host.
    table = """
    [ 1] .text PROGBITS 00000000 000100 000010 00 AX  0 0 4
    [ 2] .rodata PROGBITS 00000010 000110 000020 00 A  0 0 4
    [ 3] .board.values PROGBITS 00008000 000130 000004 00 WA 0 0 4
    [ 4] .board.pixels NOBITS 00008004 000134 000100 00 WA 0 0 4
    [ 5] .debug_info PROGBITS 00000000 000134 ffffff 00    0 0 1
    """
    assert footprint(table) == (52, 260)
    assert within(FLASH_LIMIT, RAM_LIMIT)
    assert not within(FLASH_LIMIT + 1, RAM_LIMIT)
    assert not within(FLASH_LIMIT, RAM_LIMIT + 1)
    assert limit_of("zig-out/bin/embedded-demo-cortex-m7") == 70 * 1024
    assert limit_of("zig-out/bin/embedded-demo-rv32imac") == 110 * 1024
    assert within(96 * 1024, RAM_LIMIT, 96 * 1024) and not within(96 * 1024 + 1, RAM_LIMIT, 96 * 1024)


def main(args):
    if args == ["--self-test"]:
        self_test()
        return 0
    if not args:
        raise SystemExit("usage: budget.py --self-test | ELF...")
    ok = True
    for path in args:
        sections = subprocess.check_output(["readelf", "-SW", path], text=True)
        flash, ram = footprint(sections)
        limit = limit_of(path)
        print(f"{path}: flash {flash}/{limit} bytes, static RAM {ram}/{RAM_LIMIT} bytes")
        ok &= within(flash, ram, limit)
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
