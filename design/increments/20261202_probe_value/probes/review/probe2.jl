# Probes 2: pinning, mixed-tier consumers, lift failure, declaration calling the chain, R6.
using Test
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff
const WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value_review/test"
include(joinpath(WT, "imports.jl"))
include(joinpath(WT, "utils.jl"))
include(joinpath(WT, "fixtures.jl"))
import Redstone: message

function show_err(err)
    println("  threw ", typeof(err))
    if err isa DiagnosticError
        ds = err.carried isa Vector ? err.carried : [err.carried]
        for d in ds
            println("  kind ", nameof(typeof(d)))
            for f in fieldnames(typeof(d))
                f === :cause && continue
                println("    ", f, " = ", repr(getfield(d, f)))
            end
            hasfield(typeof(d), :cause) && d.cause !== nothing &&
                println("    cause = ", typeof(d.cause), ": ", first(sprint(showerror, d.cause), 300))
            println("  MESSAGE: ", message(d))
        end
    else
        println("  ", first(sprint(showerror, err), 600))
        st = stacktrace(catch_backtrace())
    end
end

function try_build(label, model; acts = (Float64, ProbeDual))
    println("\n=== ", label)
    try
        b = build(model; activations = acts)
        for T in acts
            for (face, v) in activation(b, T).layout.root_inputs
                println("  [$T] $face = ", repr(v), " :: ", typeof(v))
            end
        end
    catch err
        show_err(err)
        err isa DiagnosticError || Base.show_backtrace(stdout, catch_backtrace()[1:min(end, 12)])
    end
end

struct PV{P} <: AbstractComponent end
x_init(::PV) = nothing
u_types(::PV{P}) where {P} = (q = P,)
y_types(::PV) = (s = Float64,)
y_feedthrough(::PV, _) = (s = 1.0,)

# SizedVector at the nominal activation alone, and at the Dual
try_build("SizedVector nominal only", fed(PV{SizedVector{2,Float64,Vector{Float64}}}(), :q); acts = (Float64,))

# Pinned root input
struct Ranged2{T}
    v::T
    Ranged2{T}(v) where {T} = 0.06 <= v <= 0.09 ? new{T}(v) : throw(ArgumentError("Ranged2 out of range: $v"))
end
Ranged2(v::T) where {T} = Ranged2{T}(v)
probe_value(::Type{Ranged2{Float64}}) = Ranged2(0.07)
struct PinnedUse <: AbstractComponent end
x_init(::PinnedUse) = nothing
u_types(::PinnedUse) = (q = Pinned{Ranged2{Float64}},)
y_types(::PinnedUse) = (s = Float64,)
y_feedthrough(::PinnedUse, (; u)) = (s = u.q.v,)
try_build("Pinned root input", fed(PinnedUse(), :q); acts = (Float64, LinearizeDual, ProbeDual))
try_build("walked Ranged2 root input", fed(PV{Ranged2{Float64}}(), :q); acts = (Float64, LinearizeDual))

# one continuous and one discrete consumer
struct DiscUse <: AbstractComponent end
s_init(::DiscUse) = (acc = 0.0,)
u_types(::DiscUse) = (q = Ranged2{Float64},)
y_types(::DiscUse) = (s = Float64,)
y_state(::DiscUse, (; s)) = (s = s.acc,)
s_update(::DiscUse, (; s, u)) = (acc = s.acc + u.q.v,)
struct ContUse <: AbstractComponent end
x_init(::ContUse) = (x = 0.0,)
u_types(::ContUse) = (q = Ranged2{Float64},)
y_types(::ContUse) = (s = Float64,)
y_state(::ContUse, (; x)) = (s = x.x,)
x_deriv(::ContUse, (; x, u)) = (x = u.q.v - x.x,)
mixed = Group((; c = ContUse(), d = DiscUse()); input_wires = ("in" => "c/q", "in" => "d/q"),
              sample_times = (; d = Relative(1)))
try_build("one continuous, one discrete consumer", mixed; acts = (Float64, LinearizeDual, ProbeDual))
contonly = Group((; c = ContUse(), e = ContUse()); input_wires = ("in" => "c/q", "in" => "e/q"))
try_build("two continuous consumers", contonly; acts = (Float64, LinearizeDual))

# A lift that fails: a constructor that refuses a Dual
struct FloatOnly{T}
    v::T
    FloatOnly{T}(v) where {T} = T === Float64 ? new{T}(v) : throw(ArgumentError("FloatOnly at Float64 alone"))
end
FloatOnly(v::T) where {T} = FloatOnly{T}(v)
try_build("lift that refuses the Dual", fed(PV{FloatOnly{Float64}}(), :q); acts = (Float64, ProbeDual))

# A declaration calling probe_value on a type whose P() throws
struct BadDefault
    a::Float64
end
BadDefault() = error("BadDefault() is broken")
struct CallsChain <: AbstractComponent end
x_init(::CallsChain) = (x = probe_value(BadDefault).a,)
y_types(::CallsChain) = (s = Float64,)
y_state(::CallsChain, (; x)) = (s = x.x,)
x_deriv(::CallsChain, (; x)) = (x = -x.x,)
try_build("declaration calling probe_value on a throwing P()", Group((; inner = Group((; c = CallsChain())))))

# R6: an inner type whose own constructor refuses the leaves of its override's value
struct Q4
    w::Float64; x::Float64; y::Float64; z::Float64
    Q4() = new(1.0, 0.0, 0.0, 0.0)
end
probe_value(::Type{Q4}) = Q4()
struct HoldsQ4
    q::Q4
    a::Float64
end
try_build("R6: Q4 alone (no 4-arg ctor, override)", fed(PV{Q4}(), :q))
try_build("R6: struct holding Q4", fed(PV{HoldsQ4}(), :q))
try_build("R6: tuple holding Q4", fed(PV{Tuple{Q4,Float64}}(), :q))
try_build("R6: SVector of Q4", fed(PV{SVector{2,Q4}}(), :q))

# A ranged scalar whose own inner ctor checks, and an override at depth that returns valid.
struct Above{T}
    v::T
    Above{T}(v) where {T} = v > 1 ? new{T}(v) : throw(ArgumentError("Above > 1"))
end
Above(v::T) where {T} = Above{T}(v)
probe_value(::Type{Above{Float64}}) = Above(2.0)
try_build("override at depth, inside a NamedTuple", fed(PV{@NamedTuple{a::Above{Float64}, b::Float64}}(), :q))

# A struct with an abstract field
struct AbsField
    a::Real
end
try_build("struct with an abstract Real field", fed(PV{AbsField}(), :q))

# A struct whose positional constructor is not field-wise (transforms)
struct Deg
    rad::Float64
    Deg(deg::Real) = new(deg2rad(deg))
end
Deg() = Deg(90)
struct HoldsDeg
    d::Deg
    k::Float64
end
try_build("transforming ctor inside a struct (P() defined on inner)", fed(PV{HoldsDeg}(), :q))

# A probe_value override that returns NaN-bearing values (no check)
# A Bool root input, and a Rational
try_build("Bool", fed(PV{Bool}(), :q))
try_build("Rational{Int}", fed(PV{Rational{Int}}(), :q))
try_build("Complex{Int}", fed(PV{Complex{Int}}(), :q))

# A `zero` that throws something other than a MethodError for a Real
struct ZThrows <: Real
    v::Float64
end
Base.zero(::Type{ZThrows}) = throw(DomainError(0, "no zero"))
try_build("Real whose zero throws", fed(PV{ZThrows}(), :q))
try_build("Real whose zero throws, inside a struct", fed(PV{Tuple{ZThrows,Float64}}(), :q))
