#!/bin/zsh
# Each mutant: restore the worktree's tracer.jl and diagnostics.jl, apply one change, run its files.
P=/Users/miguel/.julia/dev/Redstone.jl-worktrees/classifier_selector_probes
W=/Users/miguel/.julia/dev/Redstone.jl-worktrees/classifier_selector
cd $P/mutant_tree
for spec in "r1_cap_131072 build" "r1_cap_32768 build" "r2_inputs_only build" "r3_top_level_only build" \
            "r4_no_member_catch build descriptor" "r5_skip_throwing_combination build" \
            "w1_no_global_clause diagnostics" "w2_clause_on_real_chord diagnostics" \
            "w3_exactly_back diagnostics" "w4_sampled_takes_global_clause diagnostics"; do
  set -- ${=spec}; mutant=$1; shift
  cp $W/src/tracer.jl src/tracer.jl; cp $W/src/diagnostics.jl src/diagnostics.jl
  python3 $P/mutate2.py $mutant $P/mutant_tree || { echo "$mutant: mutation failed"; continue; }
  JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --project=test test/runtests.jl $@ > $P/$mutant.log 2>&1
  echo "$mutant exit $?: $(rg -c 'Test Failed at' $P/$mutant.log) failed at $(rg -o 'test_[a-z]+\.jl:[0-9]+' $P/$mutant.log | sort -u | tr '\n' ' ')"
done
cp $W/src/tracer.jl src/tracer.jl; cp $W/src/diagnostics.jl src/diagnostics.jl
