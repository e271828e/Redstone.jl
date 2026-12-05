import sys; sys.path.insert(0, "/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_review_probes/mutants"); from mut import sub
sub("src/diagnostics.jl", "(d.declared <: Tuple || ndims(d.declared) == 1 ? \"one\" :", "(ndims(d.declared) == 1 ? \"one\" :")
