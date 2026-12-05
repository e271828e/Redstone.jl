import sys; sys.path.insert(0, "/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_review_probes/mutants"); from mut import sub
sub("src/linearize.jl", "    k == 0 ? (declared = P,) :", "    true ? (declared = P,) :")
