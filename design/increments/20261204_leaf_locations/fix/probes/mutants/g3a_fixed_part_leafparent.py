import sys; sys.path.insert(0, "/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_fix_probes/mutants"); from mut import sub
sub("src/linearize.jl", "    (declared = landed(P, holder), step = join(_step_string(step) for step in chain[holder+1:k]))",
    "    (declared = landed(P, length(chain) - 1), step = _step_string(chain[end]))")
