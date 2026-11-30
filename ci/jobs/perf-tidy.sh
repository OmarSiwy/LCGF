# Formatting and the build-time rules of the performance guide (ci/perf_tidy.py), as a ratchet:
# fails when a file gains a finding over ci/perf_tidy_baseline.json. Fewer is fine: lower it with
# `python3 ci/perf_tidy_gate.py --record src build.zig`. `zig build lint` also runs ci/test_coverage.py: every
# file with tests is reachable from a root of build.zig, and every directory of src/ is in one test area.
zig build lint
