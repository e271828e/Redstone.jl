#!/bin/bash
M=/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_fix_probes/mutants
$M/run_mutant.sh m6_whole_gather readers
$M/run_mutant.sh g3a_fixed_part_leafparent linearize diagnostics
$M/run_mutant.sh f2_no_stepback linearize diagnostics
$M/run_mutant.sh x7_tuple_opaque readers linearize
$M/run_mutant.sh g4d_y_nominal_offsets linearize
echo ALL-DONE >> $M/results.log
