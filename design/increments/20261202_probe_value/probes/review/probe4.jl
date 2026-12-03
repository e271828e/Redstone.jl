# Probe 4: a discrete consumer declaring a Pinned root input; NoFeedthrough root input.
using Test
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff
const WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value_review/test"
include(joinpath(WT, "imports.jl"))
include(joinpath(WT, "utils.jl"))
include(joinpath(WT, "fixtures.jl"))
import Redstone: message
struct DiscPinned <: AbstractComponent end
s_init(::DiscPinned) = (acc = 0.0,)
u_types(::DiscPinned) = (q = Pinned{Float64}, r = NoFeedthrough{Pinned{SVector{2,Float64}}})
y_types(::DiscPinned) = (s = Float64,)
y_state(::DiscPinned, (; s)) = (s = s.acc,)
s_update(::DiscPinned, (; s, u)) = (acc = s.acc + u.q + u.r[1],)
struct ContNF <: AbstractComponent end
x_init(::ContNF) = (x = 0.0,)
u_types(::ContNF) = (q = NoFeedthrough{Float64},)
y_types(::ContNF) = (s = Float64,)
y_state(::ContNF, (; x)) = (s = x.x,)
x_deriv(::ContNF, (; x, u)) = (x = u.q - x.x,)
for (label, model) in (
        "discrete Pinned and NoFeedthrough{Pinned}" => Group((; d = DiscPinned()); input_wires = ("q" => "d/q", "r" => "d/r"),
                                       sample_times = (; d = Relative(1))),
        "continuous NoFeedthrough" => Group((; c = ContNF()); input_wires = ("q" => "c/q",)))
    println("\n=== ", label)
    try
        b = build(model; activations = (Float64, ProbeDual))
        println("  root_types = ", b.structure.root_types)
        for T in (Float64, ProbeDual)
            for (face, v) in activation(b, T).layout.root_inputs
                println("  [$(T === Float64 ? T : T.parameters[1])] $face = ", repr(v), " :: ", typeof(v))
            end
        end
    catch err
        println("  threw ", typeof(err), ": ", first(sprint(showerror, err), 800))
    end
end
