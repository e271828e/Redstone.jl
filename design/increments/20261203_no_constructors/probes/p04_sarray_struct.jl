# An `SArray` walked as the struct it is, with no array arm: its leaves, their
# order and the rebuild through `Expr(:new)`. Loads no Redstone. Run with
# `--project=test` for the packages.
using StaticArrays, ForwardDiff
const D = ForwardDiff.Dual{Nothing,Float64,2}
atom(P) = P <: Real || P <: Enum
# One struct arm for everything that is no atom and no tuple: an SArray included.
function rexpr(P, base)
    atom(P) && return :(@inbounds buffer[offset + $(base + 1)]), base + 1
    args = Any[]
    for F in fieldtypes(P)
        e, base = rexpr(F, base); push!(args, e)
    end
    P <: Tuple && return Expr(:tuple, args...), base
    Expr(:new, P, args...), base
end
@generated function rebuild(::Type{P}, buffer::AbstractVector, offset::Int) where {P}
    e, _ = rexpr(P, 0); :($(Expr(:meta, :inline)); $e)
end
nl(P) = atom(P) ? 1 : sum(nl, fieldtypes(P); init = 0)

println("fieldtypes(SVector{3,Float64}) = ", fieldtypes(SVector{3,Float64}))
for P in (SVector{3,Float64}, SMatrix{2,3,Float64,6}, SVector{2,SVector{2,Float64}}, SVector{3,D})
    buf = P <: SVector{3,D} ? D.(1.0:3.0) : collect(1.0:nl(P))
    v = rebuild(P, buf, 0)
    println(rpad(string(P), 62), " leaves=", nl(P), " == length*: ", nl(P) == length(P) * nl(eltype(P)),
            "  order as Tuple: ", v isa P && collect(Iterators.flatten(Tuple(v) isa Tuple{Vararg{Real}} ? (Tuple(v),) : map(Tuple, Tuple(v)))) == buf)
end
struct Pose{T}; r::SVector{3,T}; m::SMatrix{2,2,T,4}; end
buf = collect(1.0:7.0)
f(b) = rebuild(Pose{Float64}, b, 0)
g(b) = Pose{Float64}(SVector{3,Float64}(b[1], b[2], b[3]), SMatrix{2,2,Float64,4}(b[4], b[5], b[6], b[7]))
f(buf); g(buf)
println("struct arm == constructor arm: ", f(buf) === g(buf), "  allocs=", @allocated(f(buf)), "  inferred=", Base.return_types(f, (Vector{Float64},)))
bad = SArray{Tuple{3},Float64,1,4}
println("malformed ", bad, ": isconcrete=", isconcretetype(bad), " length=", try length(bad) catch e; typeof(e) end, " fields say ", nl(bad))
println("StaticArrays ", pkgversion(StaticArrays))
