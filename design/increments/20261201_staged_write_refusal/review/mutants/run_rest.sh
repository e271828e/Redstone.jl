#!/bin/bash
# The survivors over the full routed subset, then the gate, the examples and the docs build on ../tip.
R=/Users/miguel/.julia/dev/Redstone.jl-worktrees/staged_write_refusal_review
cd $R/mutants
for m in m10_index_rule m11_race_arm_silent m12_race_arm_refused m17_claimed_drops_batch; do
  (cd $m && JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes \
     --project=test test/runtests.jl dataplane roster bindings devices trace lifecycle log diagnostics \
     > $R/logs/$m.routed.log 2>&1; echo "exit $?" >> $R/logs/$m.routed.log) &
  [ $m = m11_race_arm_silent ] && wait
done
wait
cd $R/tip
start=$(date +%s)
JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes \
    --project=test test/runtests.jl > $R/logs/gate.log 2>&1
echo "exit $? wall $(( $(date +%s) - start )) s" >> $R/logs/gate.log
start=$(date +%s)
julia --project=examples -e 'using Pkg; Pkg.test()' > $R/logs/examples.log 2>&1
echo "exit $? wall $(( $(date +%s) - start )) s" >> $R/logs/examples.log
start=$(date +%s)
JULIA_LOAD_PATH="@" julia --startup-file=no --project=docs docs/make.jl > $R/logs/docs.log 2>&1
echo "exit $? wall $(( $(date +%s) - start )) s" >> $R/logs/docs.log
