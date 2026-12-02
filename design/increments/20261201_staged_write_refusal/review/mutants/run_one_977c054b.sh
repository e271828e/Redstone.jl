#!/bin/bash
# Run one mutant copy's routed pins under the gate's flags; r04 too for the race-arm mutants.
# Usage: run_one_977c054b.sh <mutant name> [test files...]
R=/Users/miguel/.julia/dev/Redstone.jl-worktrees/staged_write_refusal_review
name=$1; shift
files=${*:-dataplane roster diagnostics}
cd $R/mutants/$name || exit 1
JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes \
    --project=test test/runtests.jl $files > $R/logs/$name.log 2>&1
echo "exit $?" >> $R/logs/$name.log
case $name in d02*|d03*|d04*)
    julia --project=test --startup-file=no -L test/repl.jl ../../probes/r04_race_pin_977c054b.jl > $R/logs/$name.r04.log 2>&1
    echo "exit $?" >> $R/logs/$name.r04.log ;;
esac
