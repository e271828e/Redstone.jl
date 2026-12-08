#!/bin/zsh
# A spot check on the real tree: with the mutant of allocating stages applied,
# `executor`'s converted sites must go red; then the source is restored to the
# working tree's state and the gate runs.
cd /Users/miguel/.julia/dev/Redstone.jl
P=../Redstone.jl-worktrees/allocation_trial_probes
git apply $P/mutant_allocating_stages.patch
JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl executor store discrete > $P/landing_mutant_executor.log 2>&1
echo "mutant exit=$?"
git checkout -- src/library
git status --short
rg -n 'Redstone:' $P/landing_mutant_executor.log | cut -c1-160
rg -n 'Test Failed' -A 2 $P/landing_mutant_executor.log | rg 'Expression|Evaluated' | sort | uniq -c
JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl > $P/landing_gate_eleven_final.log 2>&1
echo "gate exit=$?"
rg -n 'Redstone:|Slowest' $P/landing_gate_eleven_final.log | cut -c1-200
