# Probe 5, on the fixed tree copy fixP: the delta's messages at their raisers.
using Test
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff
const WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value_review_probes/fixP/test"
include(joinpath(WT, "imports.jl"))
include(joinpath(WT, "utils.jl"))
include(joinpath(WT, "fixtures.jl"))
import Redstone: message, _diagnostic
struct PV{P} <: AbstractComponent end
x_init(::PV) = nothing
u_types(::PV{P}) where {P} = (q = P,)
y_types(::PV) = (s = Float64,)
y_feedthrough(::PV, _) = (s = 1.0,)
function report(label, model; acts = (Float64, ProbeDual))
    println("\n=== ", label)
    err = failure(() -> build(model; activations = acts))
    err === nothing && return println("  built")
    if err isa DiagnosticError
        for d in (err.carried isa Vector ? err.carried : [err.carried])
            println("  ", nameof(typeof(d)), " path=", repr(path(d)))
            println("  MESSAGE: ", message(d))
            println("  DESCRIPTOR: ", _diagnostic(d))
        end
    else
        println("  raw ", typeof(err), ": ", first(sprint(showerror, err), 300))
    end
end
struct QuietOnly{T}
    v::T
    QuietOnly{T}(v) where {T} = T === Float64 ? new{T}(v) : throw(ArgumentError("Float64 alone"))
end
Base.show(io::IO, ::QuietOnly) = nothing
report("lift refusal, value with an empty show", fed(PV{QuietOnly{Float64}}(), :q))
struct LoudOnly{T}
    v::T
    LoudOnly{T}(v) where {T} = T === Float64 ? new{T}(v) : throw(ArgumentError("Float64 alone"))
end
report("lift refusal, ordinary show", fed(PV{LoudOnly{Float64}}(), :q))
report("lift refusal, nested in an SVector of 3", fed(PV{SVector{3,LoudOnly{Float64}}}(), :q))
struct VA
    a::Float64
    b::Float64
end
VA(xs::Float64...) = VA(sum(xs), 1.0)
report("vararg ctor", fed(PV{VA}(), :q))
struct Fixed <: Real
    v::Float64
end
Base.zero(::Type{Fixed}) = 0.0
report("Real whose zero returns Float64", fed(PV{Fixed}(), :q))
struct OtherP{T}
    a::T
end
OtherP{Float64}() = OtherP{Int}(1)
report("P() returning another type", fed(PV{OtherP{Float64}}(), :q))
struct Q4
    w::Float64; x::Float64; y::Float64; z::Float64
    Q4() = new(1.0, 0.0, 0.0, 0.0)
end
probe_value(::Type{Q4}) = Q4()
struct HoldsQ4
    q::Q4
end
report("R6 Tuple", fed(PV{Tuple{Q4,Float64}}(), :q))
report("R6 NamedTuple", fed(PV{@NamedTuple{q::Q4}}(), :q))
report("R6 struct (X2)", fed(PV{HoldsQ4}(), :q))
# Tuple holding a struct whose ctor refuses zero, no override: the miss is the part's.
struct Pos
    a::Float64
    Pos(a) = a > 0 ? new(a) : throw(ArgumentError("positive"))
end
report("Tuple holding a refusing struct", fed(PV{Tuple{Pos,Float64}}(), :q))
# A declaration calling the chain, at depth, on an author's throwing probe_value
struct Thrower
    a::Float64
end
probe_value(::Type{Thrower}) = error("thrower broken")
struct HoldsThrower
    t::Thrower
end
struct CallsChain2 <: AbstractComponent end
x_init(::CallsChain2) = (x = probe_value(HoldsThrower).t.a,)
y_types(::CallsChain2) = (y = Float64,)
y_state(::CallsChain2, (; x)) = (y = x.x,)
x_deriv(::CallsChain2, (; x)) = (x = -x.x,)
report("declaration calls the chain, a nested author method throws", Group((; g = Group((; c = CallsChain2())))))
# A stage calling the chain at the probe
struct StageCalls <: AbstractComponent end
x_init(::StageCalls) = nothing
y_types(::StageCalls) = (y = Float64,)
y_state(::StageCalls, _) = (y = probe_value(HoldsThrower).t.a,)
report("a stage calls the chain at the probe", Group((; c = StageCalls())))
