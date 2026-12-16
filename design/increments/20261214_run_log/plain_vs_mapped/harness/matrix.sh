#!/bin/sh
# Plain against mapped log storage, paced at 1 kHz, 10 240 cells, the default bound reserved.
OUT=/Users/miguel/.julia/dev/Redstone.jl-worktrees/run_log/plain_vs_mapped/out/matrix.txt; : > $OUT
one() { label=$1; tree=$2; api=$3; shift 3
  echo "=== $label $* load $(sysctl -n vm.loadavg)" >> $OUT
  /Users/miguel/.julia/dev/Redstone.jl-worktrees/run_log/plain_vs_mapped/harness/rt.sh "$tree" api="$api" cells=10240 hz=1000 log=on init:log_every=50 label="$label" "$@" >> $OUT 2>&1; }
for rep in 1 2; do for busy in 0.5 0.8; do
  one step1_mapped /Users/miguel/.julia/dev/Redstone.jl-worktrees/run_log/wt_candidate new device=gui busy=$busy seconds=60
  one step1_plain /Users/miguel/.julia/dev/Redstone.jl-worktrees/run_log/plain_vs_mapped/wt_plain new device=gui busy=$busy seconds=60
done; done
one step1_mapped_gcoff /Users/miguel/.julia/dev/Redstone.jl-worktrees/run_log/wt_candidate new device=gui busy=0.5 seconds=30 gc=off
one step2_plain_gcoff /Users/miguel/.julia/dev/Redstone.jl-worktrees/publication_garbage/wt_combined old device=gui gui_reps=10 busy=0.5 seconds=60 gc=off
one step2_mapped /Users/miguel/.julia/dev/Redstone.jl-worktrees/run_log/plain_vs_mapped/wt_combined_mapped old device=gui+churn busy=0.5 seconds=120
one step2_plain /Users/miguel/.julia/dev/Redstone.jl-worktrees/publication_garbage/wt_combined old device=gui+churn busy=0.5 seconds=120
one step2_mapped /Users/miguel/.julia/dev/Redstone.jl-worktrees/run_log/plain_vs_mapped/wt_combined_mapped old device=gui gui_reps=10 busy=0.5 seconds=240
one step2_plain /Users/miguel/.julia/dev/Redstone.jl-worktrees/publication_garbage/wt_combined old device=gui gui_reps=10 busy=0.5 seconds=240
echo DONE >> $OUT
