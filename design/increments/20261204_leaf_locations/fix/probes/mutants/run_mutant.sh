#!/bin/bash
# run_mutant.sh NAME TESTFILE... : apply NAME.patch or NAME.py to the fix
# worktree on top of the fixes, run the named test files under the gate's flags,
# record the red lines in results.log, restore the fixed files, and check that
# `git diff` is the fixes' diff again.
W=/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_fix
M=/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_fix_probes/mutants
name=$1; shift
cd $W
out=$M/results.log
git diff > $M/fixes_before_$name.diff
B=$M/backup_$name; rm -rf $B; mkdir -p $B; cp -R src test $B/
if [ -f $M/$name.patch ]; then patch -s -p0 --no-backup-if-mismatch < $M/$name.patch || { echo "== $name: patch failed" >> $out; cp -R $B/src/. src/; cp -R $B/test/. test/; exit 1; }
else python3 $M/$name.py || { echo "== $name: script failed" >> $out; cp -R $B/src/. src/; cp -R $B/test/. test/; exit 1; }; fi
git diff > $M/after_$name.diff
diff -q $M/fixes_before_$name.diff $M/after_$name.diff > /dev/null && { echo "== $name: NOT APPLIED" >> $out; exit 1; }
diff $M/fixes_before_$name.diff $M/after_$name.diff > $M/$name.applied.diff
JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl "$@" > $M/$name.log 2>&1
echo "== $name ($*) exit $?" >> $out
rg -n 'Test Failed at|Error During Test at|Some tests did not pass|LoadError|^Redstone ' $M/$name.log | cut -c1-240 | head -14 >> $out
tail -3 $M/$name.log | cut -c1-200 >> $out
cp -R $B/src/. src/; cp -R $B/test/. test/
git diff > $M/restored_$name.diff
if diff -q $M/fixes_before_$name.diff $M/restored_$name.diff > /dev/null; then echo "   fixes restored" >> $out; rm -rf $B; else echo "   NOT RESTORED, backup kept at $B" >> $out; fi
