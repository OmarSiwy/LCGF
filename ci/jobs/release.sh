# all: no
# The release gates in one job: the optimized test runs, the lane counts the tests force, the branch
# census and the section sizes. `all` already runs each of them (except size, in bench and gates), so this
# job is left out of it.
ci/run.sh release-safe
ci/run.sh release-fast
ci/run.sh lanes-1
ci/run.sh lanes-2
ci/run.sh lanes-16
ci/run.sh census-src
zig build size
