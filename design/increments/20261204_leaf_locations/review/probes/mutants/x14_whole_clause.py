import sys; sys.path.insert(0, "/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_review_probes/mutants"); from mut import sub
sub("src/diagnostics.jl", "    isempty(d.pinning) && !(d.declared <: Real) &&\n", "    false &&\n")
