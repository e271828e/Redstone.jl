#!/bin/bash
M=/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_review_probes/mutants
R=$M/run_mutant.sh
: > $M/results.log
$R m1_walk_order readers linearize
$R m2_rebuild_seed linearize
$R m3_no_scalar_check linearize
$R m4_tuple_refused readers linearize leaves
$R m5_key_spelling linearize
$R m6_whole_gather readers log
$R g1_tuple_spelling leaves build readers
$R g2_meet_order linearize
$R g3a_fixed_part_leafparent linearize diagnostics
$R g3b_fixed_part_top linearize
$R g4a_y_nominal linearize
$R g4c_y_nominal_counts linearize
$R g5_message_wording diagnostics
$R g6_no_nospecialize readers linearize
$R x1_sarray_first_index readers linearize
$R x2_struct_offbyone readers linearize
$R x3_sub_eltype_index readers linearize
$R x4_condition_block conditions
$R x7_tuple_opaque readers linearize
$R x8_tuple_bounds readers
$R x9_tuple_arity readers
$R x10_column_eltype log readers
$R x11_store_no_walk readers
$R x13_index_arity_msg diagnostics
$R x14_whole_clause diagnostics
echo ALL-DONE >> $M/results.log
