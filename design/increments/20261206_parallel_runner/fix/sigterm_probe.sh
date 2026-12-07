#!/bin/bash
# Probe, not a check: check 8 with SIGTERM in place of SIGINT, on the tree under test. Reports the driver's status
# and which workers outlive it at 5 s and 30 s. Paths as in driver_checks.sh.
BASE=/Users/miguel/.julia/dev/Redstone.jl-worktrees/parallel_runner_fix
WT=${CHECKS_TREE:-$BASE/tree}
P=${CHECKS_PROBES:-$BASE/probes}
S=${CHECKS_SCRATCH:-$BASE/scratch_tree}
LOG=$P/logs/sigterm.log; mkdir -p "$P/logs"
unset JULIA_NUM_THREADS REDSTONE_TEST_WORKERS
FLAGS="-t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test"
mkdir -p "$S"
rsync -a "$WT/Project.toml" "$WT/Manifest.toml" "$S/"
for d in src ext test; do rsync -a --delete "$WT/$d/" "$S/$d/"; done

(cd "$S" && JULIA_LOAD_PATH="@" exec julia $FLAGS test/runtests.jl library declare) > "$LOG" 2>&1 &
D=$!
sleep 90
kids=$(pgrep -P $D -f -- --worker | tr '\n' ' ')
echo "workers before: [$kids]"
kill -TERM $D; wait $D; st=$?
echo "driver status $st"
alive() { local a=""; for k in $kids; do kill -0 $k 2>/dev/null && a+="$k "; done; echo "$a"; }
sleep 5; echo "+5 s alive: [$(alive)]"
sleep 25; left=$(alive); echo "+30 s alive: [$left]"
grep -E '^Running|^Redstone: |signal|Forcibly' "$LOG" | cut -c1-160
[[ -n $left ]] && kill -9 $left
true
