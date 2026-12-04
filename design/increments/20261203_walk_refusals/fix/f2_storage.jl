# F2: the storage predicate. Tabulates the present `_stored_mutable` against the
# formulation A (mutable, or a mutable field, or isbits elements and not itself
# isbits) and a candidate B (mutable, or not isbits with a field that is not
# made of its elements), with what the walk does under each. Each predicate is
# swapped into `Redstone` in this process only; the tree is untouched.
module F2
include(joinpath(@__DIR__, "common.jl"))

struct FV{T} <: FieldVector{2,T}; x::T; y::T; end
mutable struct MFV{T} <: FieldVector{2,T}; x::T; y::T; end
struct FVA <: FieldVector{2,Float64}; x; y; end        # extra: abstract fields
struct H; v::Vector{Float64}; end                     # a non-isbits immutable handle

const SUB = SubArray{Float64,1,Vector{Float64},Tuple{UnitRange{Int64}},true}
const SVV = SizedVector{2,Float64,Vector{Float64}}
const SYMSUB = SubArray{Symbol,1,Vector{Symbol},Tuple{UnitRange{Int64}},true}

cases = Any[
    ("SVector{2,Float64}", SVector{2,Float64}, () -> SVector(1.0, 2.0)),
    ("SMatrix{2,2,Float64,4}", SMatrix{2,2,Float64,4}, () -> SMatrix{2,2}(1.0, 2.0, 3.0, 4.0)),
    ("isbits FieldVector FV{Float64}", FV{Float64}, () -> FV(1.0, 2.0)),
    ("mutable FieldVector MFV{Float64}", MFV{Float64}, () -> MFV(1.0, 2.0)),
    ("MVector{2,Float64}", MVector{2,Float64}, () -> MVector(1.0, 2.0)),
    ("SizedVector over Vector", SVV, () -> SVV([1.0, 2.0])),
    ("SizedVector over SVector", SizedVector{2,Float64,SVector{2,Float64}},
     () -> SizedVector{2,Float64,SVector{2,Float64}}(SVector(1.0, 2.0))),
    ("SizedVector over MVector", SizedVector{2,Float64,MVector{2,Float64}},
     () -> SizedVector{2,Float64,MVector{2,Float64}}(MVector(1.0, 2.0))),
    ("SizedVector over SubArray of Vector", SizedVector{2,Float64,SUB},
     () -> SizedVector{2,Float64,SUB}(view([1.0, 2.0, 3.0], 1:2))),
    ("SizedVector over SizedVector over Vector", SizedVector{2,Float64,SVV},
     () -> SizedVector{2,Float64,SVV}(SVV([1.0, 2.0]))),
    ("SizedMatrix over Matrix", SizedMatrix{2,2,Float64,2,Matrix{Float64}},
     () -> SizedMatrix{2,2,Float64,2,Matrix{Float64}}([1.0 2.0; 3.0 4.0])),
    ("SVector{2,Symbol}", SVector{2,Symbol}, () -> SVector(:a, :b)),
    ("SVector{2,H} (non-isbits handle)", SVector{2,H}, () -> SVector(H([1.0]), H([2.0]))),
    ("SVector{2,Real} (abstract eltype)", SVector{2,Real}, () -> SVector{2,Real}(1.0, 2.0)),
    ("SizedVector, storage AbstractVector{Float64}", SizedVector{2,Float64,AbstractVector{Float64}},
     () -> SizedVector{2,Float64,AbstractVector{Float64}}([1.0, 2.0])),
    ("extra: FieldVector with Any fields", FVA, () -> FVA(1.0, 2.0)),
    ("extra: SizedVector{Symbol} over SubArray", SizedVector{2,Symbol,SYMSUB},
     () -> SizedVector{2,Symbol,SYMSUB}(view([:a, :b, :c], 1:2))),
    ("extra: SizedVector{H} over SizedVector{H} over Vector", SizedVector{2,H,SizedVector{2,H,Vector{H}}},
     () -> SizedVector{2,H,SizedVector{2,H,Vector{H}}}(SizedVector{2,H,Vector{H}}([H([1.0]), H([2.0])]))),
]
for (_, P, mk) in cases
    @eval val(::Type{$P}) = $mk()
end
val(::Type{Float64}) = 1.0

pred_now(P) = ismutabletype(P) || P <: StaticArray && isconcretetype(P) && any(ismutabletype, fieldtypes(P))
pred_A(P) = ismutabletype(P) || P <: StaticArray && isconcretetype(P) &&
            (any(ismutabletype, fieldtypes(P)) || isbitstype(eltype(P)) && !isbitstype(P))
# B: storage made of the elements alone — the element type, a tuple of it, or
# a static array of it so stored, through any depth of static arrays.
_of_elements(F, E) = F === E || F <: Tuple && isconcretetype(F) && all(==(E), fieldtypes(F)) ||
    F <: StaticArray && isconcretetype(F) && !ismutabletype(F) && eltype(F) === E &&
    all(G -> _of_elements(G, E), fieldtypes(F))
pred_B(P) = ismutabletype(P) || P <: StaticArray && isconcretetype(P) && !isbitstype(P) &&
            !all(F -> _of_elements(F, eltype(P)), fieldtypes(P))

struct Rec{P} <: AbstractComponent end
const SEEN = Ref{Any}(nothing)
x_init(::Rec) = nothing
u_types(::Rec{P}) where {P} = (q = P,)
y_types(::Rec) = (s = Float64,)
y_feedthrough(::Rec, (; u)) = (SEEN[] = u.q; (s = 1.0,))

function per100(P)
    sim = Simulation(pair(PE{P}(), Rec{P}()); Δt_frame = 1//10)
    init!(sim); step!(sim; frames = 3)
    a = @allocated step!(sim; frames = 100)
    (typeof(SEEN[]) === P ? "same type" : "ARRIVES AS $(typeof(SEEN[]))", a)
end

both = (Float64, ProbeDual)
function row(P)
    (w0 = outcome(() -> build(pair(PE{P}(), PC{P}()))),
     w2 = outcome(() -> build(pair(PE{P}(), PC{P}()); activations = both)),
     p2 = outcome(() -> build(pair(PE{Pinned{P}}(), PC{Pinned{P}}()); activations = both)),
     r2 = outcome(() -> build(fed(PC{P}(), :q); activations = both)),
     d2 = outcome(() -> build(pair(DE{P}(), DC{P}()); activations = both)))
end

println("Julia ", VERSION)
println("control Float64 alloc per 100 frames: ", per100(Float64))
for (pname, pred) in (("present", pred_now), ("A", pred_A), ("B", pred_B))
    Core.eval(Redstone, :(_stored_mutable(::Type{P}) where {P} = $pred(P)))
    println("\n================ predicate ", pname, " ================")
    for (label, P, _) in cases
        println("\n-- ", label, "   isbits=", isbitstype(P), " concrete=", isconcretetype(P))
        println("   now=", pred_now(P), " A=", pred_A(P), " B=", pred_B(P))
        println("   mutable_position: ", repr(mutable_position(P)))
        println("   _walked_type(Marker): ", repr(_walked_type(Marker, P)))
        r = row(P)
        for k in keys(r)
            println("   ", rpad(string(k), 3), " ", r[k])
        end
        if startswith(r.w0, "OK")
            println("   run: ", outcome(() -> per100(P)))
        end
    end
end
end
