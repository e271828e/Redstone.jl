#!/bin/bash
# Run each reviewer's mutant on a scratch copy of wt_review, against the named files.
#   bash mutants_review.sh "<mutants...>" <files...>
R=/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots/review
WT=/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots/wt_review
MUT=$R/mut_tree
mkdir -p $R/logs
rsync -a --delete --exclude .git $WT/ $MUT/
MUTANTS="$1"; shift
for m in $MUTANTS; do
  rsync -a --delete $WT/src/ $MUT/src/
  python3 $R/mutant_review.py $MUT $m > /dev/null || { echo "$m: APPLY FAILED" >> $R/delta2_mutants.out; continue; }
  (cd $MUT && JULIA_LOAD_PATH="@" perl -e 'alarm 900; exec @ARGV' julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl "$@" > $R/logs/delta2_mutant_$m.log 2>&1)
  echo "$m full (exit $?): $(grep '^Redstone:' $R/logs/delta2_mutant_$m.log)" >> $R/delta2_mutants.out
done
rsync -a --delete $WT/src/ $MUT/src/
echo done >> $R/delta2_mutants.out
