#!/bin/zsh
# usage: run_mutant.sh NAME file1 file2 ...
P=/Users/miguel/.julia/dev/Redstone.jl-worktrees/drop_cycle_classification_review_probes
W=/Users/miguel/.julia/dev/Redstone.jl-worktrees/drop_cycle_classification_review
cd $W
m=$1; shift
test -z "$(git status --short src)" || { echo "src dirty, abort"; exit 2; }
python3 $P/mutant.py apply $m || exit 3
git diff --stat src
JULIA_LOAD_PATH="@" julia +1.13 -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl $@ > $P/mutant_$m.log 2>&1
echo "exit $?" >> $P/mutant_$m.log
git checkout -- src
git status --short
tail -n 30 $P/mutant_$m.log | rg -n 'Test Summary|Pass|Fail|Error|exit' | tail -15
