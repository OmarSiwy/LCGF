#!/usr/bin/env python3
"""Every test in src/ must run somewhere, and every directory of src/ must belong to one test area.

    python3 ci/test_coverage.py          part of `zig build lint` and ci/jobs/perf-tidy.sh

1. A file with a `test` block runs only when a test root loads it, so each such file must be
   reachable by `@import("x.zig")` from a root: a `src/...zig` file named in build.zig (the root
   source files of its tests and modules). Zig runs the tests of every file the root loads.
2. `zig build test-<area>` filters the one binary by test name, which starts with the file's path
   (`widgets.button.test.x`) and one filter per file (`widgets.button.`) selects the file's tests. The
   table between `test-areas:begin` and `test-areas:end` in build.zig must name each directory of
   src/ once, and exactly one area takes the files directly in src/.
3. A filter matches a substring, so no file's filter may occur in a file of another area.
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = ROOT / "src"
IMPORT = re.compile(r'@import\("([^"]+\.zig)"\)')
TEST = re.compile(r'^\s*test\b\s*(?:"|\{|[A-Za-z_@])', re.M)


def code(path):
    """The file's text with line comments cut off (an `@import` in a comment is not an import)."""
    return "\n".join(line.split("//")[0] for line in path.read_text().splitlines())


def reachable(roots):
    seen, todo = set(), list(roots)
    while todo:
        f = todo.pop()
        if f in seen or not f.is_file():
            continue
        seen.add(f)
        for name in IMPORT.findall(code(f)):
            todo.append((f.parent / name).resolve())
    return seen


def dotted(f):
    return ".".join(f.relative_to(SRC).with_suffix("").parts)


def areas():
    text = (ROOT / "build.zig").read_text()
    table = text.split("// test-areas:begin")[1].split("// test-areas:end")[0]
    found = []
    for line in table.splitlines():
        m = re.search(r'\.name = "([^"]+)", \.dirs = &\.\{([^}]*)\}(, \.top_level = true)?', line)
        if m:
            found.append((m.group(1), re.findall(r'"([^"]+)"', m.group(2)), bool(m.group(3))))
    return found


def main():
    errors = []
    build = (ROOT / "build.zig").read_text()
    roots = {(ROOT / p).resolve() for p in re.findall(r'"(src/[^"{}]+\.zig)"', build)}
    files = sorted(SRC.rglob("*.zig"))
    loaded = reachable(roots)
    for f in files:
        if f.resolve() not in loaded and TEST.search(code(f)):
            errors.append(f"{f.relative_to(ROOT)}: has tests, but no root in build.zig reaches it by @import")

    table = areas()
    claimed = {}
    for name, dirs, _ in table:
        for d in dirs:
            claimed.setdefault(d, []).append(name)
    actual = {p.name for p in SRC.iterdir() if p.is_dir()}
    for d in sorted(actual - claimed.keys()):
        errors.append(f"src/{d}/: in no test area of build.zig (test-areas table)")
    for d in sorted(claimed.keys() - actual):
        errors.append(f"test area names src/{d}/, which does not exist")
    for d, names in sorted(claimed.items()):
        if len(names) > 1:
            errors.append(f"src/{d}/: in several test areas: {', '.join(names)}")
    if sum(top for _, _, top in table) != 1:
        errors.append("exactly one test area must have .top_level = true (the files directly in src/)")

    # The filter of a file is its dotted path and a dot (`widgets.button.`), a substring of the test
    # names: no other area's file may contain it (`text.layout.` would be inside `a.text.layout.x.`).
    owner = {d: names[0] for d, names in claimed.items()}
    top_owner = next((n for n, _, top in table if top), "?")
    area_of = {f: owner.get(f.relative_to(SRC).parts[0], "?") if len(f.relative_to(SRC).parts) > 1 else top_owner for f in files}
    names = {f: dotted(f) + "." for f in files}
    for f in files:
        for g in files:
            if f != g and area_of[f] != area_of[g] and names[f] in names[g]:
                errors.append(f"the test filter `{names[f]}` of {f.relative_to(ROOT)} also matches {g.relative_to(ROOT)}")
    for e in errors:
        print("test-coverage:", e, file=sys.stderr)
    if errors:
        return 1
    print(f"test-coverage: {len(files)} files, {len(loaded)} loaded by {len(roots)} roots, {len(table)} test areas")
    return 0


if __name__ == "__main__":
    sys.exit(main())
