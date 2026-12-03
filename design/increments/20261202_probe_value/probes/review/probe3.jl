# Probes 3: one root input with one continuous and one discrete consumer; two continuous.
using Test
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff
const WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value_review/test"
include(joinpath(WT, "imports.jl"))
include(joinpath(WT, "utils.jl"))
include(joinpath(WT, "fixtures.jl"))
import Redstone: message
struct Ranged2{T}
    v::T
    Ranged2{T}(v) where {T} = 0.06 <= v <= 0.09 ? new{T}(v) : throw(ArgumentError("Ranged2 out of range: $v"))
end
Ranged2(v::T) where {T} = Ranged2{T}(v)
probe_value(::Type{Ranged2{Float64}}) = Ranged2(0.07)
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
for (label, model) in (
        "one continuous, one discrete" => Group((; c = ContUse(), d = DiscUse()); input_wires = ("in" => ("c/q", "d/q"),),
                                                sample_times = (; d = Relative(1))),
        "two continuous" => Group((; c = ContUse(), e = ContUse()); input_wires = ("in" => ("c/q", "e/q"),)))
    println("\n=== ", label)
    try
        b = build(model; activations = (Float64, LinearizeDual, ProbeDual))
        for T in (Float64, LinearizeDual, ProbeDual)
            for (face, v) in activation(b, T).layout.root_inputs
                println("  [$(T === Float64 ? T : T.parameters[1])] $face = ", repr(v), " :: ", typeof(v))
            end
        end
        # Run it: a sim, a step, and linearize at the nominal
        m = Model(model; Δt_frame = 0.01) 
        println("  model built")
    catch err
        println("  threw ", typeof(err), ": ", first(sprint(showerror, err), 800))
    end
end
