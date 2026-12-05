import sys; sys.path.insert(0, "/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_review_probes/mutants"); from mut import sub
sub("src/readers.jl", "            length(step) == 1 || return LeafRefusal(:index_arity, _step_string(step), in_hand)\n            only(step)", "            only(step)")
