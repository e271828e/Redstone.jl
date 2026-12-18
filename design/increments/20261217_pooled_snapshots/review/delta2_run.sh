#!/bin/bash
R=/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots/review
cd $R/../wt_review && JULIA_LOAD_PATH="@" perl -e 'alarm 1200; exec @ARGV' julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl dataplane roster bindings devices trace lifecycle log > $R/delta2_routed.log 2>&1
echo "routed exit $?" >> $R/delta2_routed.log
: > $R/delta2_mutants.out
bash $R/delta2_mutants.sh "fill_keeps_shape" dataplane roster bindings devices trace lifecycle log
bash $R/delta2_mutants.sh "sim_take_unlocked" dataplane
