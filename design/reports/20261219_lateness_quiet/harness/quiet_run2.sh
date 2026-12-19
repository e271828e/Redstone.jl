#!/bin/sh
# quiet_run2.sh: sleep the display, let the session's drawing and the load settle, then run the second matrix.
P=/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots
OUT=$P/results/matrix2_quiet_20261219.txt
pmset displaysleepnow
sleep 180
caffeinate -i sh $P/probes/harness/matrix2.sh $OUT 20 3
python3 $P/probes/harness/tabulate2.py $OUT > $P/results/matrix2_quiet_20261219.tables.md
echo "runs: $(grep -c '^RESULT' $OUT)  failed: $(grep -c '^FAILED' $OUT)"
echo "load before each run (min max):"; grep '^LOAD ' $OUT | awk '{print $3}' | sort -n | sed -n '1p;$p' | tr '\n' ' '; echo
echo "windowserver and ghostty CPU before each run (max), least idle seconds:"; grep '^ENV' $OUT | sed -E 's/.*windowserver=([0-9.]+) ghostty=([0-9.]+) idle_s=([0-9]+).*/\1 \2 \3/' | awk 'NR==1{c=$3} {if($1>a)a=$1; if($2>b)b=$2; if($3<c)c=$3} END{print a, b, c}'
