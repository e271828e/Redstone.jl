# The two messages as built, rendered from real builds: `:scalar_bound` at an
# `AbstractFloat` bound and at a coupled handle, and the walk clause's other
# direction at an abstract entry.
module W10
const WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals/test"
include(joinpath(WT, "repl.jl"))
using Test
include(joinpath(WT, "utils.jl"))
import Redstone: message
abstract type AbstractBT{T} end
struct BT{T,A<:AbstractVector{T}} <: AbstractBT{T}
    data::A
end
struct FB{T<:AbstractFloat}
    v::T
end
struct Snk{P} <: AbstractComponent end
x_init(::Snk) = nothing
u_types(::Snk{P}) where {P} = (q = P,)
y_types(::Snk) = (s = Float64,)
y_feedthrough(::Snk, _) = (s = 1.0,)
struct Src <: AbstractComponent end
x_init(::Src) = nothing
y_types(::Src) = (o = Pinned{BT{Float64,Vector{Float64}}},)
y_feedthrough(::Src, _) = (o = BT{Float64,Vector{Float64}}([1.0]),)
for model in (fed(Snk{FB{Float64}}(), :q), fed(Snk{BT{Float64,Vector{Float64}}}(), :q),
              Group((; a = Src(), b = Snk{AbstractBT{Float64}}()); local_wires = ("a/o" => "b/q",)))
    err = try build(model); nothing catch e; e end
    println(message(only(diagnostics(err))), "\n")
end
end
