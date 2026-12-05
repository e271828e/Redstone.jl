#!/bin/bash
M=/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_review_probes/mutants
echo "######## delta 8c65300a" >> $M/results.log
$M/run_mutant.sh m6_whole_gather readers log
$M/run_mutant.sh x7_tuple_opaque readers linearize
$M/run_mutant.sh g3a2_fixed_part_leafparent linearize diagnostics
$M/run_mutant.sh f2_no_stepback linearize diagnostics
rm -f /Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_review/src/*.orig
echo ALL-DONE-3 >> $M/results.log
