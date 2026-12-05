# p01: the location agrees with the generated gather. For each type, a value of
# distinct leaves is scattered into a fresh bundle at nonzero offsets, then each
# name `leaf_names` prints is parsed, resolved and read at its location, and the
# read is compared with the whole cell's gather walked by the chain.
# Run from the worktree root: julia --project=test --startup-file=no ../leaf_locations_probes/p01_location.jl
using Redstone, StaticArrays
import Redstone: CellAddr, CellStore, StoreBundle, _cell_key, leaf_eltypes, leaf_types, leaf_names,
                 scatter_cell!, gather_cell, parse_steps, resolve_leaf, _location, _walk_data, LeafRefusal

@enum Gear2 P1 P2
struct Mixed{T}
    n::Int
    a::T
    flag::Bool
    t::Tuple{Int,T,NamedTuple{(:g, :z),Tuple{Gear2,T}}}
    b::SVector{2,T}
end
struct Inner{T}; p::T; q::Tuple{T,Bool}; end
struct Outer{T}; i::Inner{T}; m::SMatrix{2,2,T,4}; k::Int; e::Tuple{}; end

function bundle_for(::Type{P}, pad) where {P}
    E = leaf_eltypes(P)
    keys_ = Tuple(_cell_key(L) for L in E)
    stores = Tuple(CellStore(Vector{L}(undef, pad + count(==(L), leaf_types(P)) + length(E) + 2)) for L in E)
    StoreBundle(NamedTuple{keys_}(stores)), CellAddr{P,length(E)}(ntuple(k -> pad + k - 1, length(E)))
end

function check(v)
    P = typeof(v)
    bundle, addr = bundle_for(P, 5)
    scatter_cell!(bundle, addr, v)
    whole = gather_cell(bundle, addr)
    ok = whole === v
    for name in leaf_names(P)
        steps = isempty(name) ? Redstone.AccessStep[] : parse_steps(startswith(name, "[") ? name : "." * name, 1)
        steps isa LeafRefusal && (println("  ", name, " => ", steps); ok = false; continue)
        resolved = resolve_leaf(P, steps)
        resolved isa LeafRefusal && (println("  ", name, " => ", resolved); ok = false; continue)
        chain = first(resolved)
        direct = gather_cell(bundle, _location(addr, chain))
        walked = _walk_data(whole, chain)
        direct === walked || (println("  ", name, ": direct ", direct, " walked ", walked); ok = false)
    end
    println(P, ": ", ok ? "agree" : "DISAGREE", " over ", length(leaf_names(P)), " names")
    ok
end

values = Any[
    Mixed(7, 1.5, true, (9, 2.5, (g = P2, z = 3.5)), SVector(4.5, 5.5)),
    Outer(Inner(1.0, (2.0, false)), SMatrix{2,2}(3.0, 4.0, 5.0, 6.0), 8, ()),
    (1.0, (2, 3.0), SVector(4.0, 5.0)),
    (a = 1, b = (c = 2.0, d = true)),
    SVector((1.0, 2), (3.0, 4)),
]
all(check, values) || exit(1)

# Sub-values, not only leaves: every prefix of every chain.
v = values[1]
bundle, addr = bundle_for(typeof(v), 3)
scatter_cell!(bundle, addr, v)
for chain in ((:t,), (:t, (3,)), (:t, (3,), :z), (:b,), ())
    @assert gather_cell(bundle, _location(addr, chain)) === _walk_data(v, chain)
end
println("sub-values agree; zero-leaf: ", gather_cell(bundle_for(Outer{Float64}, 2)[1], _location(bundle_for(Outer{Float64}, 2)[2], (:e,))))
