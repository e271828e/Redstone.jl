# Is the root input's present test the same as `isbitstype`? Where do they differ?
using Test
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff
const WT = "/Users/miguel/.julia/dev/Redstone.jl/test"
include(joinpath(WT, "imports.jl")); include(joinpath(WT, "utils.jl")); include(joinpath(WT, "fixtures.jl"))
import Redstone: message, mutable_position, leaf_types, _opaque

struct HoldsVec; v::Vector{Float64}; end
struct HoldsAbs; v::Real; end
struct HoldsChar; c::Char; x::Float64; end
struct HoldsPtr; p::Ptr{Cvoid}; x::Float64; end
struct FV <: FieldVector{2,Float64}; a::Float64; b::Float64; end

# The root input's test as `cell_layout` has it today, placement included.
function passes_today(P)
    mutable_position(P) === nothing || return "refused :mutable"
    L = leaf_types(P)
    any(l -> !(l <: Real || l <: Enum), L) && return "refused :handle_at_root"
    isempty(L) && return "refused :no_leaves"
    "PASSES ($(length(L)) leaves)"
end

types = Any[Float64, Bool, Gear, SVector{3,Float64}, SMatrix{2,2,Float64,4}, FV, ComplexF64,
    Tuple{Float64,Int}, @NamedTuple{z::ComplexF64, gear::Gear}, SVector{2,ComplexF64},
    SizedVector{2,Float64,Vector{Float64}}, MVector{2,Float64}, Symbol, String,
    HoldsVec, HoldsAbs, SVector{2,Symbol}, BigFloat, Rational{BigInt}, HoldsChar, HoldsPtr, Char]
for P in types
    println(rpad(string(P), 46), " isbits=", rpad(isbitstype(P), 6), passes_today(P))
end

struct PV{P} <: AbstractComponent end
x_init(::PV) = nothing
u_types(::PV{P}) where {P} = (q = P,)
y_types(::PV) = (s = Float64,)
y_feedthrough(::PV, _) = (s = 1.0,)
for P in (HoldsChar, Rational{BigInt})
    println("\n=== build with root input ", P)
    try
        b = build(fed(PV{P}(), :q); activations = (Float64,))
        println("  builds: ", activation(b, Float64).layout.root_inputs)
    catch err
        println("  threw ", typeof(err))
        println("  ", err isa DiagnosticError ? join(message.(err.carried isa Vector ? err.carried : [err.carried]), "\n  ") : first(sprint(showerror, err), 300))
    end
end
