const TREE = get(ENV, "TREE", normpath(@__DIR__, "..", "..", "..", "..", ".."))
include(joinpath(TREE, "test", "repl.jl"))
using Test
include(joinpath(TREE, "test", "utils.jl"))
using Random, Printf
struct Vec{F,N} <: AbstractComponent
    f::F
    x₀::SVector{N,Float64}
end
import Redstone: x_init, y_types, y_state, x_deriv
x_init(c::Vec) = c.x₀
y_types(::Vec{F,N}) where {F,N} = SVector{N,Float64}
y_state(::Vec, (; x)) = x
x_deriv(c::Vec, (; x, t)) = c.f(t, x)
