#!/bin/zsh
# Each cure reverted alone on the worktree, the two pins run, the file restored.
# Run from the worktree's root: zsh ../probes/mutants.sh
flags=(-t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test)
run() { JULIA_LOAD_PATH="@" julia $flags ../probes/run_pins.jl 2>&1 | rg "Test Failed|Evaluated|^pins" }
mutant() {   # name, file, the line to delete
  cp $2 $2.keep
  rg -v -F -x -- "$3" $2.keep > $2
  [[ $(wc -l < $2) -eq $(( $(wc -l < $2.keep) - 1 )) ]] || { echo "$1: the line did not match once"; mv $2.keep $2; return }
  echo "== $1"; run; mv $2.keep $2
}
mutant "no compile of a device writer's thunk" src/roster.jl '        precompile(thunk, ())'
mutant "no compile of the harness writer's thunk" src/roster.jl '    precompile(plane.harness_drain, ())'
mutant "no compile of the feed's thunks" src/sim.jl '    feed === nothing || _precompile_feed(feed, run_trace)'
git status --short
