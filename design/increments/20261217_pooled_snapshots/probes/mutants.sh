#!/bin/bash
# Run each mutant on a scratch copy of wt, against the named test files.
#   bash mutants.sh <files...>    output: mutants.out, logs/mutant_<name>.log
S=/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots
rsync -a --delete --exclude .git $S/wt/ $S/mut/
for m in scan_ignores_hazards scan_picks_latest hold_no_reload hold_names_nothing take_keeps_slot take_lends copy_shares_writers sim_take_unlocked sim_take_always_copies sim_take_lends attach_no_slot pool_short fill_keeps_shape status_allocates stop_hit_public; do
  rsync -a --delete $S/wt/src/ $S/mut/src/
  python3 $S/probes/mutant.py $S/mut $m > /dev/null
  (cd $S/mut && JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --project=test test/runtests.jl "$@" > $S/logs/mutant_$m.log 2>&1)
  echo "$m: $(grep '^Redstone:' $S/logs/mutant_$m.log)" >> $S/probes/mutants.out
done
