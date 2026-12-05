import sys; sys.path.insert(0, "/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_fix_probes/mutants"); from mut import sub
sub("src/readers.jl", "        elseif in_hand isa DataType && in_hand <: Tuple && isconcretetype(in_hand)\n            _opaque(in_hand) && return LeafRefusal(:opaque_leaf, _step_string(step), in_hand)\n",
    "        elseif in_hand isa DataType && in_hand <: Tuple && isconcretetype(in_hand)\n")
