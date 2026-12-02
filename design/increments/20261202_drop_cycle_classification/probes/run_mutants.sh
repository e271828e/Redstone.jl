#!/bin/zsh
P=/Users/miguel/.julia/dev/Redstone.jl-worktrees/drop_cycle_classification_probes
cd /Users/miguel/.julia/dev/Redstone.jl-worktrees/drop_cycle_classification
for spec in "field build" "discrete_edges build" "selfloop build" "nosort build library" "descriptor_key descriptor" "no_ladder diagnostics"; do
  parts=(${=spec}); m=$parts[1]; files=(${parts[2,-1]})
  python3 $P/mutant.py apply $m
  JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl $files > $P/mutant_$m.log 2>&1
  echo "exit $?" >> $P/mutant_$m.log
  python3 $P/mutant.py revert $m
done
git status --short src
