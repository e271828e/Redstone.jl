# Probes of the probe-value chain with types the tests do not hold.
# Run from the worktree root: julia +1.13 --project=test probe1.jl
using Test
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff
const WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value_review/test"
include(joinpath(WT, "imports.jl"))
include(joinpath(WT, "utils.jl"))
include(joinpath(WT, "fixtures.jl"))
import Redstone: synthesize_probe_value, ProbeValueMiss, message, _embed

struct NoDef{T}
    a::T
    b::T
end
struct WD
    a::Float64
    g::Gear
end
WD() = WD(0.5, down)
struct PV{P} <: AbstractComponent end
x_init(::PV) = nothing
u_types(::PV{P}) where {P} = (q = P,)
y_types(::PV) = (s = Float64,)
y_feedthrough(::PV, _) = (s = 1.0,)

function probe(label, P; acts = (Float64, ProbeDual))
    println("\n=== ", label, " :: ", P)
    err = try
        b = build(fed(PV{P}(), :q); activations = acts)
        for T in acts
            v = last(only(activation(b, T).layout.root_inputs))
            println("  [$T] value = ", repr(v), " :: ", typeof(v))
        end
        return
    catch e
        e
    end
    println("  threw ", typeof(err))
    if err isa DiagnosticError
        ds = err.carried isa Vector ? err.carried : [err.carried]
        for d in ds
            println("  kind ", nameof(typeof(d)))
            for f in fieldnames(typeof(d))
                f in (:cause,) && continue
                println("    ", f, " = ", repr(getfield(d, f)))
            end
            hasfield(typeof(d), :cause) && println("    cause = ", typeof(d.cause), ": ",
                                                  first(sprint(showerror, d.cause), 160))
            println("  MESSAGE: ", message(d))
        end
    else
        println("  ", first(sprint(showerror, err), 400))
    end
end

# a. vararg outer constructor
struct VA
    a::Float64
    b::Float64
end
VA(xs::Float64...) = VA(sum(xs), 1.0)
probe("vararg outer ctor", VA)

# a2. vararg ctor that works at zero args
struct VA2
    a::Float64
    b::Float64
end
VA2(xs::Real...) = VA2(sum(xs; init = 0.0), 1.0)
probe("vararg outer ctor, total", VA2)

# b. parametric, zero-arg ctor at one parameter alone, refusing inner ctor
struct PZ{T}
    a::T
    PZ{T}(a) where {T} = a > 0 ? new{T}(a) : throw(ArgumentError("PZ positive"))
end
PZ(a::T) where {T} = PZ{T}(a)
PZ{Float32}() = PZ{Float32}(1.0f0)
probe("parametric zero-arg at Float32 alone, declared Float64", PZ{Float64})
probe("parametric zero-arg at Float32, declared Float32", PZ{Float32})
struct PU{T}
    a::T
    PU{T}(a) where {T} = a > 0 ? new{T}(a) : throw(ArgumentError("PU positive"))
end
PU() = PU{Float64}(1.0)
probe("parametric zero-arg on the UnionAll alone", PU{Float64})

# c. nested static arrays of structs
probe("nested SVector of structs", SVector{2,SVector{2,NoDef{Float64}}})
probe("SMatrix of structs", SMatrix{2,2,WD,4})

# d. static array subtypes
struct Pt <: FieldVector{3,Float64}
    x::Float64
    y::Float64
    z::Float64
end
probe("FieldVector", Pt)
struct PtP{T} <: FieldVector{2,T}
    x::T
    y::T
end
probe("parametric FieldVector", PtP{Float64})
struct UnitPt <: FieldVector{2,Float64}
    x::Float64
    y::Float64
    UnitPt(x, y) = abs(hypot(x, y) - 1) < 1e-9 ? new(x, y) : throw(ArgumentError("unit"))
end
UnitPt() = UnitPt(1.0, 0.0)
probe("FieldVector with invariant and a P()", UnitPt)
probe("MVector", MVector{2,Float64})
probe("SizedVector", SizedVector{2,Float64,Vector{Float64}})

# e. enum with one instance
@enum Lonely only_one = 7
probe("one-instance enum", Lonely)
probe("SVector of one-instance enum", SVector{2,Lonely})

# f. Real subtype whose zero returns another type
struct Fixed <: Real
    v::Float64
end
Base.zero(::Type{Fixed}) = 0.0
probe("Real whose zero returns Float64", Fixed)
struct NoZero <: Real
    v::Float64
end
probe("Real with no zero", NoZero)

# g. constructor that mutates and allocates
const CALLS = Ref(0)
struct Counted{T}
    a::T
    Counted{T}(a) where {T} = (CALLS[] += 1; new{T}(sum([a])))
end
Counted(a::T) where {T} = Counted{T}(a)
probe("ctor mutating a global and allocating", Counted{Float64})
println("  constructor calls: ", CALLS[])

# h. tuple of tuples
probe("tuple of tuples", Tuple{Tuple{Float64,Int},Tuple{Gear,Tuple{Float32}}})
probe("NamedTuple of tuple", @NamedTuple{a::Tuple{Float64,Float64}, b::Int})

# i. probe_value for an abstract supertype
abstract type AbsQ end
struct Q1 <: AbsQ
    w::Float64
    Q1(w) = w == 1 ? new(w) : throw(ArgumentError("Q1 unit"))
end
probe_value(::Type{T}) where {T<:AbsQ} = T(1.0)
probe("override on abstract supertype", Q1)
probe("SVector of override on abstract supertype", SVector{2,Q1})
abstract type MyReal <: Real end
struct R1 <: MyReal
    v::Float64
    R1(v::Real) = v >= 1 ? new(v) : throw(ArgumentError("R1 >= 1"))
end
probe_value(::Type{T}) where {T<:MyReal} = T(1.0)
probe("override on abstract Real supertype", R1)
# ambiguity with the framework's static-array arm
probe_value(::Type{T}) where {T<:AbstractVector{Gear}} = T(fill(down, length(T))...)
probe("override on AbstractVector{Gear}, ambiguous with StaticArray arm?", SVector{2,Gear})

# hasmethod for Base types reached by the struct arm
for P in (Tuple{Float64,Float64}, @NamedTuple{a::Float64}, ComplexF64, Pair{Float64,Float64},
          Tuple{NoDef{Float64},Float64}, Some{Float64})
    println("hasmethod(", P, ", Tuple{}) = ", hasmethod(P, Tuple{}))
end
probe("Some{Float64}", Some{Float64})

# p. a P() that returns another type
struct OtherP{T}
    a::T
end
OtherP{Float64}() = OtherP{Int}(1)
probe("P() returning another type", OtherP{Float64})

# RQuat-like: parametric, normalizing constructor, `RQuat()` on the UnionAll
struct RQ{T}
    w::T; x::T; y::T; z::T
    function RQ{T}(w, x, y, z) where {T}
        n = sqrt(w^2 + x^2 + y^2 + z^2)
        new{T}(w / n, x / n, y / n, z / n)
    end
end
RQ(w::T, x::T, y::T, z::T) where {T} = RQ{T}(w, x, y, z)
RQ() = RQ(1.0, 0.0, 0.0, 0.0)
probe("normalizing quaternion, RQ() on the UnionAll", RQ{Float64})
