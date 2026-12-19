#!/bin/sh
# quiet_run.sh: sleep the display, let the session's drawing and the load settle, then run the matrix.
P=/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots
OUT=$P/results/matrix_quiet_20261219.txt
pmset displaysleepnow
sleep 120
caffeinate -i sh $P/probes/harness/matrix.sh $OUT 20 3
python3 $P/probes/harness/tabulate.py $OUT > $P/results/matrix_quiet_20261219.tables.md
echo "runs: $(grep -c '^RESULT' $OUT)  failed: $(grep -c '^FAILED' $OUT)"
echo "load before each run:"; grep '^LOAD ' $OUT | awk '{print $3}' | sort -n | sed -n '1p;$p' | tr '\n' ' '; echo
echo "windowserver and ghostty CPU before each run (max):"; grep '^ENV' $OUT | sed -E 's/.*windowserver=([0-9.]+) ghostty=([0-9.]+).*/\1 \2/' | awk '{if($1>a)a=$1; if($2>b)b=$2} END{print a, b}'
