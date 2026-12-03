#!/bin/bash
# Runs w06 on the prototype, then w07 three times on the prototype and on the tip.
cd /Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals
P=../walk_refusals_probes
J() { julia --project=examples/test --startup-file=no "$@"; }
J $P/w06_cost.jl
echo "--- first build, prototype"
J -e 'using Redstone, RedstoneExamples'
for i in 1 2 3; do J $P/w07_firstbuild.jl; done
git stash -q
echo "--- first build, tip 8f757f2b"
J -e 'using Redstone, RedstoneExamples'
for i in 1 2 3; do J $P/w07_firstbuild.jl; done
git stash pop -q
git diff --stat | tail -1
