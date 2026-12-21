#!/bin/sh
# phase_b.sh <out> <repeats>: staging's paced rows at cells=10240 hz=1000 busy=0.8
# seconds=60, log off, repeats interleaved: `hil` on the ruled cell (wt), `hot` on
# the ruled cell with its skips counted, `hot` on the baseline (wt_baseline, whose
# drain spins out a stage in flight as Julia's field lock would), and `late` on the ruled cell: a
# device whose first `stage!` comes 5 s into the paced run, without and with the
# probe's `precompile` of that call shape. Run in the background with the
# display asleep:  pmset displaysleepnow; caffeinate -i sh phase_b.sh out.txt 3; caffeinate -u -t 2
H=/Users/miguel/.julia/dev/Redstone.jl-worktrees/staging_garbage/probes/harness
WT=/Users/miguel/.julia/dev/Redstone.jl-worktrees/staging_garbage/wt
BL=/Users/miguel/.julia/dev/Redstone.jl-worktrees/staging_garbage/probes/wt_baseline
OUT="$1"; REP="$2"
: > "$OUT"
one() { # label tree extra...
  label=$1; tree=$2; shift 2
  echo "LOAD $(sysctl -n vm.loadavg) $label rep=$i" >> "$OUT"
  res=$("$H/rt2.sh" "$tree" cells=10240 hz=1000 seconds=60 log=off busy=0.8 label="$label" api=new "$@" 2>&1)
  echo "$res" >> "$OUT"
  echo "$res" | grep -q '^RESULT' || echo "FAILED $label rep=$i" >> "$OUT"
}
i=1
while [ $i -le $REP ]; do
  one hil_ruled "$WT" device=hil
  one hot_ruled "$WT" device=hot count=on
  one hot_baseline "$BL" device=hot
  one late_ruled "$WT" device=late late_s=5 precompile=off
  one late_ruled_pre "$WT" device=late late_s=5 precompile=on
  i=$((i+1))
done
