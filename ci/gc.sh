#!/usr/bin/env bash
# Prune a Zig build cache. Zig never collects `o/`, and every edit of src/ leaves one Debug test binary of
# about 0.5 GB behind (docs/CHECKS.md, "The build cache").
#
#   ci/gc.sh [--dry-run] [--days N] [--min-mb M] [CACHE_DIR]
#
# CACHE_DIR defaults to $ZIG_LOCAL_CACHE_DIR, then .zig-cache. It removes each `o/<digest>` directory
# holding a file over M MB (default 50) that nobody read for N days (default 2). A manifest in `h/` that
# outlives its output makes the next build fail ("run test failure": measured with a deleted `o/` binary),
# so when anything is removed, every manifest in `h/` goes too: the next build misses and rebuilds, and
# never errors. `z/`, `tmp/` and the packages stay. `--dry-run` lists what would go and removes nothing.
set -euo pipefail

dry=0 days=2 min=50
while [[ ${1:-} == --* ]]; do
    case $1 in
    --dry-run) dry=1 ;;
    --days) days=${2:?--days N}; shift ;;
    --min-mb) min=${2:?--min-mb M}; shift ;;
    *) echo "usage: ci/gc.sh [--dry-run] [--days N] [--min-mb M] [CACHE_DIR]" >&2; exit 2 ;;
    esac
    shift
done
cache=${1:-${ZIG_LOCAL_CACHE_DIR:-.zig-cache}}
[[ -d $cache/o ]] || { echo "gc: $cache has no o/, nothing to do"; exit 0; }

echo "gc: $cache is $(du -sh "$cache" | cut -f1)"
mapfile -t stale < <(find "$cache/o" -mindepth 2 -maxdepth 2 -type f -size "+${min}M" -atime "+$days" -printf '%h\n' | sort -u)
if [[ ${#stale[@]} -eq 0 ]]; then
    echo "gc: no o/ entry over ${min} MB unread for ${days} days"
    exit 0
fi
echo "gc: ${#stale[@]} o/ entries over ${min} MB unread for ${days} days, $(du -sch "${stale[@]}" | tail -n1 | cut -f1) in all"
if [[ $dry -eq 1 ]]; then
    printf '  would remove %s\n' "${stale[@]}"
    echo "gc: dry run, and every manifest in $cache/h ($(find "$cache/h" -type f ! -name timestamp | wc -l) files) would go with them"
    exit 0
fi
rm -rf -- "${stale[@]}"
find "$cache/h" -type f ! -name timestamp -delete
echo "gc: removed them and the manifests; $cache is now $(du -sh "$cache" | cut -f1)"
