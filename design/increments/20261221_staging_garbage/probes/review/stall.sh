#!/bin/sh
# stall.sh <out> <repeats> [seconds]: the hot-loop stager's row without the counter
# on the tip (review_wt, e2185ca0) and on the spinning drain (probes/wt_baseline),
# interleaved, through the prototypers' harness. Run in the background:
#   pmset displaysleepnow; caffeinate -i sh stall.sh stall.out 10; caffeinate -u -t 2
H=/Users/miguel/.julia/dev/Redstone.jl-worktrees/staging_garbage/probes/harness
WT=/Users/miguel/.julia/dev/Redstone.jl-worktrees/staging_garbage/review_wt
BL=/Users/miguel/.julia/dev/Redstone.jl-worktrees/staging_garbage/probes/wt_baseline
OUT="$1"; REP="$2"; SECONDS_RUN="${3:-60}"
: > "$OUT"
echo "START $(date '+%Y-%m-%d %H:%M:%S')" >> "$OUT"
one() { label=$1; tree=$2; shift 2
  echo "LOAD $(sysctl -n vm.loadavg) $label rep=$i $(date '+%H:%M:%S')" >> "$OUT"
  res=$("$H/rt2.sh" "$tree" cells=10240 hz=1000 seconds=$SECONDS_RUN log=off busy=0.8 label="$label" api=new "$@" 2>&1)
  echo "$res" >> "$OUT"; echo "$res" | grep -q '^RESULT' || echo "FAILED $label rep=$i" >> "$OUT"; }
i=1
while [ $i -le $REP ]; do
  one hot_ruled_nocount "$WT" device=hot count=off
  one hot_spinning "$BL" device=hot
  i=$((i+1))
done
echo "END $(date '+%Y-%m-%d %H:%M:%S')" >> "$OUT"
