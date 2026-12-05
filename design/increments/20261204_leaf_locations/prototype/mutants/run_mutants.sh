#!/bin/bash
# Applies each mutant in mutant_tree, runs its test files, records the red
# testsets, and reverts it. Log: mutants/results.log
cd /Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_probes/mutant_tree
out=../mutants/results.log; : > $out
run() { name=$1; shift
  patch -s -p0 < ../mutants/$name.patch || { echo "$name: patch failed" >> $out; return; }
  JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --project=test test/runtests.jl "$@" > ../mutants/$name.log 2>&1
  echo "== $name ($*)" >> $out
  rg -n 'Test Failed at|Error During Test at|Some tests did not pass|LoadError' ../mutants/$name.log | cut -c1-260 | head -12 >> $out
  patch -s -R -p0 < ../mutants/$name.patch
}
run m1_walk_order readers
run m2_rebuild_seed linearize
run m3_no_scalar_check linearize
run m4_tuple_refused readers linearize
run m5_key_spelling linearize
run m6_whole_gather readers log
git diff --no-index --quiet ../../leaf_locations/src src && echo "tree restored" >> $out || echo "TREE NOT RESTORED" >> $out
echo ALL-DONE >> $out
