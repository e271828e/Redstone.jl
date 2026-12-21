#!/bin/sh
# phase_b2.sh <out> <repeats> [seconds]: the hot stager's attribution rows, interleaved:
# `hot` on the ruled cell with the counting `_drain!`, without it, and on the baseline.
# Run in the background with the display asleep:
#   pmset displaysleepnow; caffeinate -i sh phase_b2.sh out.txt 5; caffeinate -u -t 2
H=/Users/miguel/.julia/dev/Redstone.jl-worktrees/staging_garbage/probes/harness
WT=/Users/miguel/.julia/dev/Redstone.jl-worktrees/staging_garbage/wt
BL=/Users/miguel/.julia/dev/Redstone.jl-worktrees/staging_garbage/probes/wt_baseline
OUT="$1"; REP="$2"; SECONDS_RUN="${3:-60}"
: > "$OUT"
one() { label=$1; tree=$2; shift 2
  echo "LOAD $(sysctl -n vm.loadavg) $label rep=$i" >> "$OUT"
  res=$("$H/rt2.sh" "$tree" cells=10240 hz=1000 seconds=$SECONDS_RUN log=off busy=0.8 label="$label" api=new "$@" 2>&1)
  echo "$res" >> "$OUT"; echo "$res" | grep -q '^RESULT' || echo "FAILED $label rep=$i" >> "$OUT"; }
i=1
while [ $i -le $REP ]; do
  one hot_ruled_count "$WT" device=hot count=on
  one hot_ruled_nocount "$WT" device=hot count=off
  one hot_baseline "$BL" device=hot
  i=$((i+1))
done
