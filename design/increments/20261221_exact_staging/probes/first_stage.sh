#!/bin/zsh
# Interleaved fresh processes: with the statement, without it, and without it or the workload's stage.
W=/Users/miguel/.julia/dev/Redstone.jl-worktrees/exact_staging
pmset displaysleepnow
sleep 20
for i in {1..20}; do
  julia --startup-file=no --project=$W/wt $W/probes/first_stage.jl with
  julia --startup-file=no --project=$W/mutants/tree $W/probes/first_stage.jl without
  julia --startup-file=no --project=$W/mutants/tree2 $W/probes/first_stage.jl control
done > $W/probes/first_stage.out 2>&1
caffeinate -u -t 2
