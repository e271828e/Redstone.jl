using Redstone, ForwardDiff, StaticArrays, LinearAlgebra, Logging, Printf
import Redstone: Simulation, Model, init!, run!, step!, state, Rodas5P, BS3, DP5, AbstractComponent, Group, x_init, x_deriv, y_state,
    y_types, u_types, s_init, s_update, linearize, taps
global_logger(NullLogger())
const N = Ref(0)
struct F{G,K} <: AbstractComponent; g::G; x0::SVector{K,Float64}; end
Redstone.x_init(c::F) = c.x0
Redstone.u_types(::F) = Float64
Redstone.y_types(::F) = Float64
Redstone.y_state(::F, (; x)) = x[1]
Redstone.x_deriv(c::F, (; x, u, t)) = (eltype(x) === Float64 && (N[] += 1); c.g(x, u, t))
struct Cmd{H} <: AbstractComponent; h::H; end
Redstone.s_init(::Cmd) = (n = 0,)
Redstone.y_types(::Cmd) = Float64
Redstone.y_state(c::Cmd, (; s)) = c.h(s.n)
Redstone.s_update(::Cmd, (; s)) = (n = s.n + 1,)
rig(g, x0, h) = Group((; c = F(g, x0), cmd = Cmd(h)); local_wires = ("cmd/y" => "c/u",))
function go(g, x0, h, alg; t_end = 1.0, h_min = 1//10^12, period = 1//100, kw...)
    N[] = 0
    s = Simulation(rig(g, x0, h); h_max = period, Δt_base = period, h_min, algorithm = alg, kw...)
    init!(s); run!(s; t_end); (collect(state(s, "c")), N[])
end
dist(x, ref, tol) = maximum(abs.(x .- ref) ./ (1e-3tol .+ tol .* abs.(ref)))
