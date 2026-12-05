import sys; sys.path.insert(0, "/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_review_probes/mutants"); from mut import sub
sub("src/linearize.jl", "    CellRead(_location(act.layout.addr[(selector.path, read.head)], Tuple(read.steps)))", "    entry")
