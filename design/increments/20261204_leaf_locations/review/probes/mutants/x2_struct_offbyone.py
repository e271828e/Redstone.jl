import sys; sys.path.insert(0, "/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_review_probes/mutants"); from mut import sub
sub("src/readers.jl", "fieldtypes(in_hand)[1:k-1]", "fieldtypes(in_hand)[1:k]")
