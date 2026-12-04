# Item 3: can one pinning test serve a root input that walks and one with no
# walked type? The walking test, `!_accepts_wire(E_T, W, T)`, is read on an
# unbounded twin of each root type (the same shape, so a walked type exists),
# and set against candidate tests at the bounded root, entry by entry.
module F3B
include(joinpath(@__DIR__, "common.jl"))
import Redstone: retype_entry, _unmarked, _walked_type, _accepts_wire
struct BP{T<:AbstractFloat} <: FieldVector{2,T}; v::T; w::T; end
struct BPU{T} <: FieldVector{2,T}; v::T; w::T; end
struct FBd{T<:AbstractFloat}; v::T; end
struct FBU{T}; v::T; end
const T = ProbeDual
CONT, DISC = Redstone.CONTINUOUS, Redstone.DISCRETE
entry_at(E, tier) = tier === DISC ? _unmarked(E) : retype_entry(T, E)
# Present arm: concrete pins, abstract does not.
present(E, tier, R) = isconcretetype(entry_at(E, tier))
# R: the entry refuses its own walk to `T` (or has none).
function own_walk(E, tier, R)
    E_T = entry_at(E, tier)
    own = _walked_type(T, _unmarked(E isa Type && E <: Pinned ? E.parameters[1] : E))
    own === nothing || !_accepts_wire(E_T, own, T)
end
# S: the nearest supertype of the root type that walks stands for the walked type.
function supertype_walk(E, tier, R)
    S = R
    while _walked_type(T, S) === nothing; S = supertype(S); end
    !_accepts_wire(entry_at(E, tier), _walked_type(T, S), T)
end
walking(E, tier, R) = !_accepts_wire(entry_at(E, tier), _walked_type(T, R), T)

families = [
    ("BP (FieldVector)", BP, BPU, BP{Float64}, BPU{Float64}, [
        (X -> Pinned{X{Float64}}, CONT, "Pinned{X{Float64}}"),
        (X -> X{Float64}, DISC, "discrete X{Float64}"),
        (X -> Pinned{AbstractVector{Float64}}, CONT, "Pinned{AbstractVector{Float64}}"),
        (X -> AbstractVector{Float64}, DISC, "discrete AbstractVector{Float64}"),
        (X -> AbstractVector{<:Real}, CONT, "AbstractVector{<:Real}"),
        (X -> Pinned{AbstractVector{<:Real}}, CONT, "Pinned{AbstractVector{<:Real}}"),
        (X -> AbstractVector{<:Real}, DISC, "discrete AbstractVector{<:Real}"),
        (X -> AbstractVector{<:AbstractFloat}, CONT, "AbstractVector{<:AbstractFloat}"),
        (X -> Pinned{AbstractVector{<:AbstractFloat}}, CONT, "Pinned{AbstractVector{<:AbstractFloat}}"),
        (X -> X, CONT, "X (the UnionAll)"),
        (X -> Pinned{X}, CONT, "Pinned{X}"),
        (X -> AbstractVector, DISC, "discrete AbstractVector"),
    ]),
    ("FB (struct, supertype Any)", FBd, FBU, FBd{Float64}, FBU{Float64}, [
        (X -> Pinned{X{Float64}}, CONT, "Pinned{X{Float64}}"),
        (X -> X, CONT, "X (the UnionAll)"),
        (X -> Pinned{X}, CONT, "Pinned{X}"),
        (X -> X, DISC, "discrete X"),
        (X -> Any, CONT, "Any"),
    ]),
]
println(rpad("entry", 44), rpad("walking (twin)", 16), rpad("present", 10), rpad("R own walk", 12), "S supertype")
for (fname, X, XU, R, RU, entries) in families
    println("-- ", fname, ": root ", R, ", twin ", RU)
    for (mk, tier, label) in entries
        cell(f, E, root) = try string(f(E, tier, root)) catch err; "ERR " * string(nameof(typeof(err))) end
        println(rpad(label, 44), rpad(cell(walking, mk(XU), RU), 16), rpad(cell(present, mk(X), R), 10),
                rpad(cell(own_walk, mk(X), R), 12), cell(supertype_walk, mk(X), R))
    end
end
end
