#!/bin/bash
# First build of a fresh process, three runs on the commit and three on its parent, interleaved after a warm-up precompile.
P=/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_review_probes
C=/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_review
B=/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_review_parent
for W in $C $B; do
  (cd $W && julia --project=examples/test --startup-file=no -e 'using Pkg; Pkg.instantiate(); using Redstone, RedstoneExamples' > /dev/null 2>&1)
done
for i in 1 2 3; do
  for W in $C $B; do
    echo -n "$(basename $W) run $i: "
    (cd $W && julia --project=examples/test --startup-file=no $P/firstbuild.jl)
  done
done
