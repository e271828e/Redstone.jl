# Four shapes of the same fleet.
#   wide    one root over n aircraft, every input passed through: 5n root inputs
#   shared  one root over n aircraft, five root inputs fanned out to all
#   deep    a chain, each level one aircraft and the rest: 5n root inputs, depth n
#   tree    a balanced binary tree of groups: 5n root inputs, depth log2(n)
include(joinpath(@__DIR__, "common.jl"))

passed(g, names) = Tuple(Iterators.flatten(
    input_passthrough(g, string(name); prefix = string(name, "_")) for name in names))

wide(n) = fleet_root(n)

function shared(n)
    names = Tuple(Symbol(:a, i) for i in 1:n)
    faces = ("h_ref", "V_ref", "δe_pilot", "δt_pilot", "mode")
    Group(NamedTuple{names}(Tuple(one_aircraft() for _ in 1:n));
          input_wires = Tuple(face => Tuple(string(name, "/", face) for name in names) for face in faces))
end

deep(n) = n == 1 ? one_aircraft() :
    Group((; a = one_aircraft(), rest = deep(n - 1)); input_wires = g -> passed(g, (:a, :rest)))

tree(n) = n == 1 ? one_aircraft() :
    Group((; l = tree(n ÷ 2), r = tree(n - n ÷ 2)); input_wires = g -> passed(g, (:l, :r)))

const SHAPES = (; wide, shared, deep, tree)

