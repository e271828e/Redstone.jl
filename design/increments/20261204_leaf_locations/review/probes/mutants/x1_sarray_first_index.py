import sys; sys.path.insert(0, "/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_review_probes/mutants"); from mut import sub
sub("src/readers.jl", "            k = LinearIndices(size(in_hand))[step...]", "            k = first(step)")
