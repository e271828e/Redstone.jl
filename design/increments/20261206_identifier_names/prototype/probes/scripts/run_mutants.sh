#!/bin/bash
# Apply each mutant, run its test file, record the summary and the first failures, restore.
cd /Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names
P=/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names_probes
S=$P/scripts/mutants.py
OUT=$P/mutants.log
: > $OUT
run() {
  name=$1; shift
  python3 $S apply $name || { echo "== $name: APPLY FAILED" >> $OUT; return; }
  JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --project=test test/runtests.jl "$@" > $P/mutant_$name.log 2>&1
  code=$?
  python3 $S restore $name
  echo "== $name (files: $*) exit $code" >> $OUT
  rg -n 'Test Failed at|Error During Test at' $P/mutant_$name.log | head -6 >> $OUT
  rg -A1 'Test Failed at' $P/mutant_$name.log | rg 'Expression' | head -3 >> $OUT
  rg '^  (assembly|build|readers) ' $P/mutant_$name.log | tail -1 >> $OUT
}
run child_names assembly
run faces assembly
run contract_keys assembly
run store_keys assembly
run transparent_tuple assembly
run sep_dot assembly
run predicate_loosened assembly
run port_fields build
run root_input_fields build
run s_fields build
run m_fields build
run walker_first_level build
run walker_opens_opaque build
run symbol_whole readers
git status --short src/ >> $OUT
echo DONE >> $OUT
