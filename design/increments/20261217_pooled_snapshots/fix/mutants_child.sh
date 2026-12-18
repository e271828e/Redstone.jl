#!/bin/bash
# Run the spin child alone under each safepoint mutant, on mut_child, a second copy.
#   bash mutants_child.sh <alarm-seconds> "<mutants...>"
F=/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots/fix
REAL=/Users/miguel/.julia/dev/Redstone.jl
MUT=$F/mut_child
rsync -a --delete --exclude .git $REAL/ $MUT/
ALARM="$1"; MUTANTS="$2"
for m in $MUTANTS; do
  rsync -a --delete $REAL/src/ $MUT/src/
  python3 $F/mutant_fix.py $MUT $m > /dev/null || { echo "$m: APPLY FAILED" >> $F/mutants_child.out; continue; }
  (cd $MUT && JULIA_LOAD_PATH="@" julia --startup-file=no --project=test -e 'using Redstone' > $F/logs/child_precompile_$m.log 2>&1)
  for c in binding stop! peek; do
    start=$(date +%s)
    (cd $MUT && JULIA_LOAD_PATH="@" perl -e "alarm $ALARM; exec @ARGV" julia --startup-file=no --threads=3,1 --project=test $F/probes/spin_child.jl $c > $F/logs/child_${m}_$c.log 2>&1)
    echo "$m, child spinning on $c: exit $?, $(( $(date +%s) - start )) s" >> $F/mutants_child.out
  done
done
rsync -a --delete $REAL/src/ $MUT/src/
echo "done: $MUTANTS" >> $F/mutants_child.out
