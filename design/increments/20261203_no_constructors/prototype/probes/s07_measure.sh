#!/bin/bash
# The first build of a fresh process, three runs each, on the prototype and on a
# `git archive` copy of 9681d307 (base/), both through examples/test.
P=/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_probes
for tree in /Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors $P/base; do
  cd $tree
  echo "--- $tree"
  julia --project=examples/test --startup-file=no -e 'using Pkg; Pkg.instantiate(); using Redstone, RedstoneExamples' > /dev/null 2>&1
  for i in 1 2 3; do julia --project=examples/test --startup-file=no $P/s07_firstbuild.jl; done
done
