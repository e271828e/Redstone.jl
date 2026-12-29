#!/bin/bash
# The report's timings again, on a quiet machine, with the cache of native code off, under the machine lock.
S=/private/tmp/claude-501/s/163742677511/scratchpad; Q=$S/quiet
LOCK=/Users/miguel/.julia/dev/Redstone.jl-worktrees/machine.lock
B13=$(julia +1.13 --startup-file=no -e 'print(joinpath(Sys.BINDIR,"julia"))'); B14=$(julia +1.14 --startup-file=no -e 'print(joinpath(Sys.BINDIR,"julia"))')
for i in $(seq 1 36000); do mkdir "$LOCK" 2>/dev/null && { got=1; break; }; sleep 0.2; done
[ -n "$got" ] || { echo "no lock in two hours, nothing measured"; exit 1; }
trap 'rm -f "$LOCK/holder"; rmdir "$LOCK"; caffeinate -u -t 2' EXIT
trap 'exit 130' INT TERM
echo "julia-114-2 $$ quiet" > "$LOCK/holder"; echo "lock taken $(date)"
unset JULIA_PROJECT JULIA_NUM_THREADS JULIA_LOAD_PATH
export JULIA_OBJCACHE=0 JULIA_LOAD_PATH="@" JULIA_PKG_OFFLINE=true
for i in $(seq 1 90); do pgrep -x julia > /dev/null || break; sleep 5; done
cd $S/after
for b in $B13 $B14; do $b --startup-file=no --project=examples -e 'using Redstone, RedstoneExamples' > $Q/prep.log 2>&1 || { echo "examples do not load"; tail -20 $Q/prep.log; exit 1; }
  $b --startup-file=no --project=test -e 'using Redstone, JSONSchema, ComponentArrays' >> $Q/prep.log 2>&1; done
(cd $S/before; $B14 --startup-file=no --project=test -e 'using Redstone' >> $Q/prep.log 2>&1)
for i in $(seq 1 60); do pgrep -x julia > /dev/null || break; sleep 5; done
if pgrep -x julia > /dev/null; then echo "other Julia processes run, nothing measured:"; ps -o pid,etime,command -p $(pgrep -x julia | tr '\n' ',' | sed 's/,$//') | cut -c1-200; exit 1; fi
pmset displaysleepnow; sleep 45
others() { pgrep -x julia | wc -l | tr -d ' '; }
echo "measuring $(date), $(uptime | sed 's/.*load/load/')"
: > $Q/first_run.txt
for r in 1 2 3 4 5 6 7 8; do for m in small aircraft repeated distinct; do
  if [ $((r % 2)) = 1 ]; then order="$B13 $B14"; else order="$B14 $B13"; fi
  for b in $order; do v=1.13; [ $b = $B14 ] && v=1.14
    echo "$m $v $($b -t 1 --startup-file=no --project=examples design/tools/bench/first_run.jl $m 2>&1 | awk '/^DATA/{print $4}') others $(others)" >> $Q/first_run.txt; done; done; done
echo "first runs done $(date), $(uptime | sed 's/.*load/load/')"
for t in before after; do (cd $S/$t; echo "## $t"; $B14 --startup-file=no --project=test $S/session_cold.jl 2>&1 | grep -E "session|ERROR"); done > $Q/session.txt
echo "sessions done $(date), $(uptime | sed 's/.*load/load/')"
show() { v=1.13; [ $1 = $B14 ] && v=1.14; $1 -t auto --startup-file=no --warn-overwrite=yes --depwarn=yes --project=test $2 $3 "$4" 2>&1 | grep -E "passed|ERROR"; }
for r in 1 2; do for b in $B13 $B14; do
  show $b $S/trial.jl $S/test_show_whole.jl one_function
  show $b $S/trial.jl $S/test_show_split.jl six_functions
  show $b $S/trial2.jl $S/after/test/test_show.jl per_testset; done; done > $Q/show.txt
echo "show done $(date), $(uptime | sed 's/.*load/load/'), Julia processes left: $(others)"
