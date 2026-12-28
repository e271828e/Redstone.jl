#!/bin/zsh
L=/Users/miguel/.julia/dev/Redstone.jl-worktrees/machine.lock
until mkdir $L 2>/dev/null; do sleep 20; done
echo "implicit-sandbox-fable $$" > $L/holder
trap "rm -f $L/holder; rmdir $L" EXIT
cd /Users/miguel/.julia/dev/Redstone.jl-worktrees/implicit_fable_probes/jacobian
: > out/q10.csv
for rep in 1 2 3; do for m in longitudinal chain100 typed100; do for w in f64 dual addA addB; do
  julia --startup-file=no --project=env q10_first.jl $m $w >> out/q10.csv 2>>out/q10.err
done; done; done
echo done
