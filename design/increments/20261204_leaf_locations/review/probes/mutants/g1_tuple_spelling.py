import sys; sys.path.insert(0, "/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_review_probes/mutants"); from mut import sub
sub("src/leaves.jl", "((string(\"[\", i, \"]\"), field_type) for (i, field_type) in enumerate(fieldtypes(P))) :", "((string(i), field_type) for (i, field_type) in enumerate(fieldtypes(P))) :")
