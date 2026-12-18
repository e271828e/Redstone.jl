#!/bin/bash
R=/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots/review
cd $R/../wt_review && JULIA_LOAD_PATH="@" perl -e 'alarm 1200; exec @ARGV' julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl dataplane roster bindings devices trace lifecycle log > $R/delta_routed.log 2>&1
echo "routed exit $?" >> $R/delta_routed.log
: > $R/delta_mutants.out
bash $R/delta_mutants.sh "sim_take_by_boundary take_keeps_frame take_keeps_pacer install_no_fallback sim_take_unlocked sim_slot_unscanned" dataplane
bash $R/delta_mutants.sh "binding_no_safepoint" devices
