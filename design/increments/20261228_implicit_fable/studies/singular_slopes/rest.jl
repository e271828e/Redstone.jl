# What a spoiled row costs Rodas5P, and what is left of it under nansafe_mode. Counts only, no timing.
using Redstone, ForwardDiff, StaticArrays, LinearAlgebra, Logging, Printf
import Redstone: Simulation, init!, run!, state, Rodas5P, BS3, DP5, AbstractComponent, Group, x_init, x_deriv, y_state,
    y_types, u_types, s_init, s_update
global_logger(NullLogger())
println("nansafe_mode = ", ForwardDiff.NANSAFE_MODE_ENABLED)
const N = [0, 0]
struct F{G,K} <: AbstractComponent; g::G; x0::SVector{K,Float64}; end
Redstone.x_init(c::F) = c.x0
Redstone.u_types(::F) = Float64
Redstone.y_types(::F) = Float64
Redstone.y_state(::F, (; x)) = x[1]
Redstone.x_deriv(c::F, (; x, u, t)) = (N[eltype(x) === Float64 ? 1 : 2] += 1; c.g(x, u, t))
struct Cmd <: AbstractComponent; end
Redstone.s_init(::Cmd) = (n = 0,)
Redstone.y_types(::Cmd) = Float64
Redstone.y_state(::Cmd, (; s)) = isodd(s.n) ? -0.05 : 0.05
Redstone.s_update(::Cmd, (; s)) = (n = s.n + 1,)
rig(g, x0) = Group((; c = F(g, x0), cmd = Cmd()); local_wires = ("cmd/y" => "c/u",))
function go(g, x0, alg)
    N .= 0
    s = Simulation(rig(g, x0); h_max = 1//100, Δt_base = 1//100, h_min = 1//10^12, algorithm = alg)
    init!(s); run!(s; t_end = 1.0)
    (collect(state(s, "c")), N[1], N[2])
end
const τ = 1e-4
v3(x) = SVector(x[1], x[2], x[3])
drag(v) = -norm(v) * v
z4 = SVector(0.0, 0, 0, 0)
CASES = Any[
 ("airspeed lag, parked", (x,u,t) -> SVector(drag(v3(x))..., (norm(v3(x)) + u - x[4]) / τ), z4),
 ("  the same, smooth norm", (x,u,t) -> (V = sqrt(dot(v3(x), v3(x)) + 1e-12); SVector((-V * v3(x))..., (V + u - x[4]) / τ)), z4),
 ("relative speed, two bodies alike at 10 m/s", (x,u,t) -> SVector(zero(u), zero(u), (norm(SVector(x[1] - x[2], x[1] - x[2])) + u - x[3]) / τ), SVector(10.0, 10.0, 0.0)),
 ("incidence vane atan(w, u), parked", (x,u,t) -> SVector(-x[1], -x[2], (atan(x[2], x[1]) + u - x[3]) / τ), SVector(0.0, 0, 0)),
 ("flow sensor on an empty tank, sqrt(max(h, 0))", (x,u,t) -> (q = sqrt(max(x[1], 0)); SVector(-q, (q + u - x[2]) / τ)), SVector(0.0, 0)),
 ("flow sensor on an empty tank, sqrt(h)", (x,u,t) -> (q = sqrt(x[1]); SVector(-q, (q + u - x[2]) / τ)), SVector(0.0, 0)),
 ("sensor on sqrt of the clock from 0", (x,u,t) -> SVector((sqrt(t) + u - x[1]) / τ), SVector(0.0)),
 ("two vessels at one pressure, orifice, slow", (x,u,t) -> (d = x[1] - x[2]; q = sign(d) * sqrt(abs(d)); SVector(u - q, q)), SVector(1.0, 1.0)),
 ("two vessels at one pressure, orifice, K = 100", (x,u,t) -> (d = x[1] - x[2]; q = 100sign(d) * sqrt(abs(d)); SVector(u - q, q)), SVector(1.0, 1.0)),
]
for (name, g, x0) in CASES[parse(Int, ARGS[1]):3:end]
    ref = go(g, x0, DP5(1e-11, 1e-14))[1]
    println(name)
    for tol in (1e-3, 1e-6), A in (Rodas5P, BS3)
        out = try
            (x, n, d) = go(g, x0, A(tol, 1e-3tol))
            @sprintf("err %8.2g tol   flows %8d   dual passes %7d", maximum(abs.(x .- ref) ./ (1e-3tol .+ tol .* abs.(ref))), n, d)
        catch e; "THROWS " * first(sprint(showerror, e), 90) end
        @printf("   %.0e %-8s %s\n", tol, nameof(A), out)
    end
end
