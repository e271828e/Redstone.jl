#!/bin/bash
# The charter's three runs on the real tree, one after another. Usage: costly.sh gate|pkgtest|runall
L=/Users/miguel/.julia/dev/Redstone.jl-worktrees/parallel_runner_review/runs; mkdir -p $L
cd /Users/miguel/.julia/dev/Redstone.jl
FLAGS="-t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes"
{ echo "start $(date '+%F %T') head $(git rev-parse --short HEAD) status [$(git status --short | tr '\n' ' ')]"
  echo "julia $(julia --version); JULIA_NUM_THREADS=${JULIA_NUM_THREADS-<unset>} JULIA_PROJECT=${JULIA_PROJECT-<unset>} REDSTONE_TEST_WORKERS=${REDSTONE_TEST_WORKERS-<unset>}"
  echo "other julia before: $(pgrep -f 'julia/bin/julia' | wc -l | tr -d ' '); load $(uptime | sed 's/.*load averages: //')"; } > $L/$1.cond
case $1 in
gate)    cmd=(env JULIA_LOAD_PATH="@" julia $FLAGS --project=test test/runtests.jl) ;;
pkgtest) cmd=(julia --project=. -e 'using Pkg; Pkg.test()') ;;
runall)  cmd=(env JULIA_LOAD_PATH="@" julia $FLAGS --project=test -e 'include("test/RedstoneTests.jl"); RedstoneTests.runall()') ;;
esac
echo "cmd: ${cmd[*]}" >> $L/$1.cond
start=$(date +%s)
/usr/bin/time -l "${cmd[@]}" > $L/$1.log 2> $L/$1.err
st=$?
echo "exit $st wall $(( $(date +%s) - start )) s end $(date '+%F %T')" >> $L/$1.cond
