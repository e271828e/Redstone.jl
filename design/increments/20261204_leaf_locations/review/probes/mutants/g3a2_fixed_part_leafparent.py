import sys; sys.path.insert(0, "/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_review_probes/mutants"); from mut import sub
sub("src/linearize.jl", "    holder = k - 1\n", "    holder = length(chain) - 1\n")
