import sys; sys.path.insert(0, "/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_review_probes/mutants"); from mut import sub
sub("src/linearize.jl", "(declared = landed(P, k - 1), step = _step_string(chain[k]))", "(declared = landed(P, length(chain) - 1), step = _step_string(chain[end]))")
