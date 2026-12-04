#!/bin/bash
# The first build of a fresh process through the real entry point, --startup-file=no,
# six runs per tree, alternating the commit and its parent.
P=/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_review_probes
C=/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_review
B=/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_review_parent
for tree in $C $B; do (cd $tree && julia +1.13 --project=examples/test --startup-file=no -e 'using Redstone, RedstoneExamples' >/dev/null 2>&1); done
for i in 1 2 3 4 5 6; do
  for tree in $C $B; do
    cd $tree; echo "$(basename $tree) $(julia +1.13 --project=examples/test --startup-file=no $P/r10_firstbuild.jl)"
  done
done
