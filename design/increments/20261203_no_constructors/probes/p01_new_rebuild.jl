# A rebuild through `Expr(:new)`, with no constructor call, of the walk refusals'
# corner cases. Loads no Redstone. Run with `--project=test` for the packages.
using StaticArrays, ForwardDiff
const D = ForwardDiff.Dual{Nothing,Float64,2}

# The corner cases of notes_walk_refusals.md, section 1.
struct Q4; a::Float64; b::Float64; Q4() = new(1.0, 0.0); end            # no positional constructor
struct WR{T}; v::T; WR(v::T) where {T} = (v ≥ 0 || error("neg"); new{T}(v)); end  # constructor on the name alone
struct RQ{T}; q::SVector{4,T}; RQ{T}(q) where {T} = new{T}(q / sqrt(sum(abs2, q))); end  # normalizing
struct Pose{T}; r::SVector{3,T}; q::RQ{T}; n::Int; w::WR{T}; end

atom(P) = P <: Real || P <: Enum
function rexpr(P, base)
    atom(P) && return :(@inbounds buffer[offset + $(base + 1)]), base + 1
    args = Any[]
    for F in (P <: SArray ? ntuple(_ -> eltype(P), length(P)) : fieldtypes(P))
        e, base = rexpr(F, base); push!(args, e)
    end
    P <: SArray && return Expr(:call, P, Expr(:tuple, args...)), base
    P <: Tuple && return Expr(:tuple, args...), base
    Expr(:new, P, args...), base                      # no constructor call
end
@generated function rebuild(::Type{P}, buffer::AbstractVector, offset::Int) where {P}
    e, _ = rexpr(P, 0)
    :($(Expr(:meta, :inline)); $e)
end

println("Q4        ", rebuild(Q4, [3.0, 4.0], 0))
println("WR, -1    ", rebuild(WR{Float64}, [-1.0], 0))
println("RQ, raw   ", rebuild(RQ{Float64}, [0.0, 0.0, 0.0, 2.0], 0))
println("RQ, Dual  ", typeof(rebuild(RQ{D}, D.([0.0, 0.0, 0.0, 2.0]), 0)))
buf = collect(1.0:9.0)
# Pose mixes Float64 and Int leaves; a homogeneous buffer is enough to time the shape.
struct Pose2{T}; r::SVector{3,T}; q::RQ{T}; w::WR{T}; end
f(buf) = rebuild(Pose2{Float64}, buf, 0)
f(buf); println("Pose2     ", f(buf), "  allocs=", @allocated f(buf))
println("isbits    ", isbitstype(Pose2{Float64}), "  inferred=", Base.return_types(f, (Vector{Float64},)))
