#!/bin/bash
# Run each fixer's mutant on mut_tree, a copy of the real tree, against the named files.
#   bash mutants_fix.sh <alarm-seconds> "<mutants...>" <files...>
F=/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots/fix
REAL=/Users/miguel/.julia/dev/Redstone.jl
MUT=$F/mut_tree
mkdir -p $F/logs
rsync -a --delete --exclude .git $REAL/ $MUT/
ALARM="$1"; shift
MUTANTS="$1"; shift
for m in $MUTANTS; do
  rsync -a --delete $REAL/src/ $MUT/src/
  rsync -a --delete $REAL/test/ $MUT/test/
  python3 $F/mutant_fix.py $MUT $m > /dev/null || { echo "$m: APPLY FAILED" >> $F/mutants_fix.out; continue; }
  start=$(date +%s)
  (cd $MUT && JULIA_LOAD_PATH="@" perl -e "alarm $ALARM; exec @ARGV" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl "$@" > $F/logs/mutant_$m.log 2>&1)
  code=$?
  echo "$m [$*] (exit $code, $(( $(date +%s) - start )) s): $(grep '^Redstone:' $F/logs/mutant_$m.log)" >> $F/mutants_fix.out
done
rsync -a --delete $REAL/src/ $MUT/src/
rsync -a --delete $REAL/test/ $MUT/test/
echo "done: $MUTANTS" >> $F/mutants_fix.out
