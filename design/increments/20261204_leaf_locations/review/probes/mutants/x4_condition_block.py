import sys; sys.path.insert(0, "/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_review_probes/mutants"); from mut import sub
sub("src/conditions.jl", "last(_state_location(decl, layout, ci, (entry.field,)))", "first(layout.xblocks[ci]) - 1")
