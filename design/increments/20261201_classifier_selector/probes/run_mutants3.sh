#!/bin/zsh
# The interrupt's two lines, each removed in turn on the scratch copy `red_tree/`, `build` run.
P=/Users/miguel/.julia/dev/Redstone.jl-worktrees/classifier_selector_probes
W=/Users/miguel/.julia/dev/Redstone.jl-worktrees/classifier_selector
cd $P/red_tree
for mutant in i1_member_catch_swallows_interrupt i2_guard_swallows_interrupt; do
  cp $W/src/tracer.jl src/tracer.jl; cp $W/src/diagnostics.jl src/diagnostics.jl
  python3 $P/mutate3.py $mutant $P/red_tree || { echo "$mutant: mutation failed"; continue; }
  JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --project=test test/runtests.jl build > $P/$mutant.log 2>&1
  echo "$mutant exit $?: $(rg -o 'Test Failed at .*/(test_[a-z]+\.jl:[0-9]+)' -r '$1' $P/$mutant.log | tr '\n' ' ')"
done
