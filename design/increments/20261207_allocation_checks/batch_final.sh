#!/bin/zsh
# The final form (R18): `library` and `executor` clean, then `library` under the
# mutant of allocating stages, then the source restored.
p=/Users/miguel/.julia/dev/Redstone.jl-worktrees/allocation_trial_probes
cd /Users/miguel/.julia/dev/Redstone.jl-worktrees/allocation_trial
$p/run_named.sh final1 kept - library executor
$p/run_named.sh final2 kept 1 library
git apply $p/mutant_allocating_stages.patch
$p/run_named.sh final_mutant kept 1 library
git checkout -- src
git status --short
