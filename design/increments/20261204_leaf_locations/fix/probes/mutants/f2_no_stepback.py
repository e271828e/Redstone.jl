import sys; sys.path.insert(0, "/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_fix_probes/mutants"); from mut import sub
sub("src/linearize.jl", "    while holder > 0 && landed(P, holder) <: Union{Tuple,NamedTuple,SArray}\n        holder -= 1\n    end\n", "")
