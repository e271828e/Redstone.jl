import sys; sys.path.insert(0, "/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_review_probes/mutants"); from mut import sub
sub("src/readers.jl", "addr.offsets[findfirst(==(L), cell_eltypes)]", "addr.offsets[findfirst(==(L), leaf_eltypes(sub_type))]")
