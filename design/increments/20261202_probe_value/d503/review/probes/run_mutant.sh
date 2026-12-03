#!/bin/bash
# usage: run_mutant.sh ID FILE PYEXPR-file
# Applies the replacement in mutants/ID.py to mtree/FILE, runs build diagnostics, restores.
set -u
P=/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value_x1_review_probes
ID=$1; FILE=$2
cd $P/mtree
cp $FILE $FILE.orig
python3 $P/mutants/$ID.py $FILE || { echo "MUTANT $ID: edit did not apply" >> $P/mutants_results.txt; mv $FILE.orig $FILE; exit 1; }
diff -u $FILE.orig $FILE > $P/mlogs/$ID.diff
JULIA_DEPOT_PATH="$P/depot:$HOME/.julia" JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl build diagnostics > $P/mlogs/$ID.log 2>&1
code=$?
mv $FILE.orig $FILE
summary=$(rg -n "^Test Summary|^RedstoneTests|Pass +Fail|Pass +Error|Pass +Total" $P/mlogs/$ID.log | head -3 | tr '\n' ' ')
tailline=$(tail -n 3 $P/mlogs/$ID.log | tr '\n' ' ' | cut -c1-300)
echo "MUTANT $ID exit=$code :: $tailline" >> $P/mutants_results.txt
