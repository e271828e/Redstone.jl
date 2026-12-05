import sys; sys.path.insert(0, "/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_review_probes/mutants"); from mut import sub
sub("src/linearize.jl", "    while holder > 0 && landed(P, holder) <: Union{Tuple,NamedTuple,SArray}\n", "    while false && holder > 0 && landed(P, holder) <: Union{Tuple,NamedTuple,SArray}\n")
