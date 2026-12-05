#!/bin/bash
M=/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_review_probes/mutants
$M/run_mutant.sh x4_condition_block readers conditions trim linearize
$M/run_mutant.sh g4d_y_nominal_offsets linearize
echo ALL-DONE-2 >> $M/results.log
