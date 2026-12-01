#!/bin/zsh
# Runs `dataplane roster diagnostics` under the gate's flags in each mutant.
cd /Users/miguel/.julia/dev/Redstone.jl-worktrees/staged_write_refusal_probes/mutants
for m in m*_*(/); do
  m=${m%/}
  (cd $m && JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl dataplane roster diagnostics > ../$m.log 2>&1)
  rc=$?
  verdict=$(rg -m1 -o 'Some tests did not pass.*' $m.log || rg -m1 '^selected' $m.log | tr -s ' ')
  red=$(rg -o '(Test Failed|Error During Test) at \S+' $m.log | sed -E 's#^Test Failed at .*/test/#fail #; s#^Error During Test at .*/test/#error #' | paste -sd ',' - | sed 's/,/, /g')
  echo "$m exit $rc :: $verdict :: red: ${red:-none}" >> summary.txt
done
