import sys; sys.path.insert(0, "/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_review_probes/mutants"); from mut import sub
sub("src/readers.jl", "    _walk_data(S <: NamedTuple ? getfield(stored, F) : stored, C)", "    S <: NamedTuple ? getfield(stored, F) : stored")
