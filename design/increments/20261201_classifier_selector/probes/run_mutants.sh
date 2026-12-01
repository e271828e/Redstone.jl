#!/bin/zsh
# Each mutant: copy the reviewed tracer.jl, apply one change, run `build`, keep the tail.
P=/Users/miguel/.julia/dev/Redstone.jl-worktrees/classifier_selector_probes
SRC=/Users/miguel/.julia/dev/Redstone.jl-worktrees/classifier_selector/src/tracer.jl
cd $P/mutant_tree
for mutant in m1_cap_128 m2_inputs_only m3_top_level_only; do
  cp $SRC src/tracer.jl
  python3 $P/mutate.py $mutant src/tracer.jl || { echo "$mutant: mutation failed"; continue; }
  JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --project=test test/runtests.jl build > $P/$mutant.log 2>&1
  echo "$mutant exit $?: $(rg -c 'Test Failed' $P/$mutant.log) failures"
done
cp $SRC src/tracer.jl
