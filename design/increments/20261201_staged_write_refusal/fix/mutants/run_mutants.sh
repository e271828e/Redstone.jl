#!/bin/bash
# Each mutant's routed pins under the gate's flags, one at a time.
F=/Users/miguel/.julia/dev/Redstone.jl-worktrees/staged_write_refusal_fix
mkdir -p $F/logs
for name in ${*:-f1_no_value_check m10_index_rule m11_race_arm_silent m12_race_arm_refused m17_claimed_drops_batch}; do
  (cd $F/mutants/$name && JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes \
     --depwarn=yes --project=test test/runtests.jl dataplane roster diagnostics > $F/logs/$name.log 2>&1
   echo "exit $?" >> $F/logs/$name.log)
done
