#!/bin/sh
# quiet_b.sh: compile both trees' test environments, sleep the display, let the
# load settle, then run phase B's rows under caffeinate and tabulate them.
H=/Users/miguel/.julia/dev/Redstone.jl-worktrees/trace_storage/probes/harness
R=/Users/miguel/.julia/dev/Redstone.jl-worktrees/trace_storage/probes/results
mkdir -p $R
OUT=$R/phase_b_$(date +%Y%m%d_%H%M).txt
for tree in /Users/miguel/.julia/dev/Redstone.jl-worktrees/trace_storage/wt /Users/miguel/.julia/dev/Redstone.jl; do
  julia --startup-file=no --project=$tree/test -e 'using Redstone, JSON, StaticArrays' || echo "COMPILE FAILED $tree"
done
pmset displaysleepnow
sleep 180
caffeinate -i sh $H/matrix_b.sh $OUT 3
python3 $H/tabulate_b.py $OUT > $OUT.tables.md
echo "out: $OUT"
echo "runs: $(grep -c '^RESULT' $OUT)  failed: $(grep -c '^FAILED' $OUT)"
echo "load before each run (min max):"; grep '^LOAD ' $OUT | awk '{print $3}' | sort -n | sed -n '1p;$p' | tr '\n' ' '; echo
cat $OUT.tables.md
