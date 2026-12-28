#!/bin/zsh
# The performance comparison: the tool's first run and step time, then BS3's step over 8 processes a tree, in turns.
# Rule, set before any figure: a row counts as slower where at most 4 of the 64 pairs go the other way, as the tool's
# `step` part has it, and a repeat on fresh installs marks it again in the same direction.
OLD=$1 NEW=$2 P=${0:A:h} R=/Users/miguel/.julia/dev/Redstone.jl-worktrees/dp5
pmset displaysleepnow
cd $R && python3 design/tools/bench/compare.py $OLD $NEW first_run step > $P/bench.log 2>&1; echo "exit $?" >> $P/bench.log
for t in old new; do
  rm -rf $P/tree_$t; mkdir -p $P/tree_$t; rev=$OLD; [ $t = new ] && rev=$NEW
  git archive $rev | tar -x -C $P/tree_$t; cp $R/Manifest.toml $P/tree_$t/
  julia --startup-file=no --project=$P/tree_$t -e 'using Redstone' 2>/dev/null
done
: > $P/bs3.log
for i in 1 2 3 4 5 6 7 8; do
  order=(old new); (( i % 2 )) || order=(new old)
  for t in $order; do julia --startup-file=no --project=$P/tree_$t $P/bs3_step.jl 2>&1 | sed "s/^DATA/$t/" >> $P/bs3.log; done
done
caffeinate -u -t 2
