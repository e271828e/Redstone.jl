#!/bin/sh
# phase_b_smoke.sh <out>: each row of phase_b.sh for a few seconds, to show it runs.
H=/Users/miguel/.julia/dev/Redstone.jl-worktrees/staging_garbage/probes/harness
WT=/Users/miguel/.julia/dev/Redstone.jl-worktrees/staging_garbage/wt
BL=/Users/miguel/.julia/dev/Redstone.jl-worktrees/staging_garbage/probes/wt_baseline
OUT="$1"; : > "$OUT"
one() { label=$1; tree=$2; shift 2
  res=$("$H/rt2.sh" "$tree" cells=10240 hz=1000 seconds=6 log=off busy=0.8 label="$label" api=new "$@" 2>&1)
  echo "$res" >> "$OUT"; echo "$res" | grep -q '^RESULT' || echo "FAILED $label" >> "$OUT"; }
one hil_ruled "$WT" device=hil
one hot_ruled "$WT" device=hot count=on
one hot_baseline "$BL" device=hot
one late_ruled "$WT" device=late late_s=3 precompile=off
one late_ruled_pre "$WT" device=late late_s=3 precompile=on
