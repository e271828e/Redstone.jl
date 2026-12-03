#!/bin/bash
P=/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value_x1_review_probes
cd $P
: > mutants_results.txt
for m in Z00 A1 A2 A3 A4 A5 A6 A7 A8 A9 B3 B4 B5; do
  echo "start $m $(date +%T)" >> run_all.progress
  ./run_mutant.sh $m src/declare.jl
done
for m in C1 C2; do
  echo "start $m $(date +%T)" >> run_all.progress
  ./run_mutant.sh $m src/diagnostics.jl
done
for m in B1 B2; do
  echo "start $m $(date +%T)" >> run_all.progress
  ./run_mutant.sh $m src/declare.jl
done
echo "done $(date +%T)" >> run_all.progress
