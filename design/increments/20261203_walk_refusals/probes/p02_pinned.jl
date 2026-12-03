using Test
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff
const WT = "/Users/miguel/.julia/dev/Redstone.jl/test"
include(joinpath(WT, "imports.jl")); include(joinpath(WT, "utils.jl")); include(joinpath(WT, "fixtures.jl"))
import Redstone: message
struct Table{T,A<:AbstractVector{T}}
    data::A
end
const TB = Table{Float64,Vector{Float64}}
struct Src <: AbstractComponent end
x_init(::Src) = nothing
y_types(::Src) = (o = Pinned{TB},)
y_feedthrough(::Src, _) = (o = Table{Float64,Vector{Float64}}([1.0, 2.0]),)
struct Snk <: AbstractComponent end
x_init(::Snk) = nothing
u_types(::Snk) = (q = Pinned{TB},)
y_types(::Snk) = (s = Float64,)
y_feedthrough(::Snk, (; u)) = (s = u.q.data[1],)
m = Group((; a = Src(), b = Snk()); local_wires = ("a/o" => "b/q",))
try
    build(m; activations = (Float64, ProbeDual)); println("Pinned handle: builds at both")
catch err
    println("threw ", typeof(err)); println(first(sprint(showerror, err), 500))
end
const SZ = SizedVector{2,Float64,Vector{Float64}}
struct PV <: AbstractComponent end
x_init(::PV) = nothing
u_types(::PV) = (q = Pinned{SZ},)
y_types(::PV) = (s = Float64,)
y_feedthrough(::PV, _) = (s = 1.0,)
try
    b = build(fed(PV(), :q); activations = (Float64, ProbeDual)); println("Pinned SizedVector root input: builds, ", activation(b, Float64).layout.root_inputs)
catch err
    println("threw ", typeof(err))
    println(err isa DiagnosticError ? join(message.(err.carried isa Vector ? err.carried : [err.carried]), "\n") : first(sprint(showerror, err), 500))
end
