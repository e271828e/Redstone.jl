#!/bin/bash
P=/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_review_probes; W=/Users/miguel/.julia/dev/Redstone.jl-worktrees
out=$P/p07_latency.out; : > $out
for t in leaf_locations_review leaf_locations_review_parent; do
  (cd $W/$t && JULIA_LOAD_PATH="@" julia --startup-file=no --project=test -e 'using Redstone' > /dev/null 2>&1)
done
for i in 1 2 3 4 5 6; do
  for t in leaf_locations_review leaf_locations_review_parent; do
    label=$([ $t = leaf_locations_review ] && echo commit || echo parent)
    (cd $W/$t && JULIA_LOAD_PATH="@" julia --startup-file=no --project=test $P/p07_latency.jl $label >> $out 2>&1)
  done
done
uptime >> $out
echo DONE >> $out
