#!/bin/bash
# run_mutant.sh NAME TESTFILE... : apply mutants/NAME.patch or mutants/NAME.py to
# the review worktree, run the named test files under the gate's flags, record
# the red testsets in results.log, revert, and check the tree is clean.
W=/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_review
M=/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_review_probes/mutants
name=$1; shift
cd $W
out=$M/results.log
if [ -n "$(git diff --stat)" ]; then echo "== $name: TREE DIRTY BEFORE, skipped" >> $out; exit 1; fi
if [ -f $M/$name.patch ]; then patch -s -p0 < $M/$name.patch || { echo "== $name: patch failed" >> $out; git checkout -- src test; exit 1; }
else python3 $M/$name.py || { echo "== $name: script failed" >> $out; git checkout -- src test; exit 1; }; fi
if [ -z "$(git diff --stat)" ]; then echo "== $name: NOT APPLIED" >> $out; exit 1; fi
git diff > $M/$name.applied.diff
JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl "$@" > $M/$name.log 2>&1
echo "== $name ($*)" >> $out
rg -n 'Test Failed at|Error During Test at|Some tests did not pass|LoadError|Test Summary|^selected' $M/$name.log | cut -c1-240 | head -14 >> $out
tail -3 $M/$name.log | cut -c1-200 >> $out
git checkout -- src test
if [ -z "$(git diff --stat)" ]; then echo "   tree restored" >> $out; else echo "   TREE NOT RESTORED" >> $out; fi
