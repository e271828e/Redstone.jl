# Starts δ away from a singular slope. Count of starts whose end error passes 10 tolerances, and the worst.
using Redstone, ForwardDiff, StaticArrays, LinearAlgebra, Logging, Printf
import Redstone: Simulation, init!, run!, state, Rodas5P, BS3, DP5, AbstractComponent, x_init, x_deriv, y_state, y_types
global_logger(NullLogger())
struct V{F,N} <: AbstractComponent; f::F; x0::SVector{N,Float64}; end
Redstone.x_init(c::V) = c.x0
Redstone.y_types(::V) = Float64
Redstone.y_state(::V, (; x)) = x[1]
Redstone.x_deriv(c::V, (; x, t)) = c.f(x, t)
go(f, x0, alg; kw...) = (s = Simulation(V(f, x0); h_max = 1, h_min = 1//10^12, algorithm = alg, kw...); init!(s); run!(s; t_end = 1.0); collect(state(s, "")))
q̄(x) = 0.6 * (x[1]^2 + x[2]^2)
uw(a, b) = δ -> SVector(a * δ, b * δ)
MODELS = Any[
 ("force -0.1 atan(w, u), not scaled by speed", (x, t) -> SVector(1.0, -0.1atan(x[2], x[1])), δ -> SVector(δ, δ)),
 ("force -q̄ atan(w, u), pushed by 1 m/s²",      (x, t) -> SVector(1.0, -q̄(x) * atan(x[2], x[1])), δ -> SVector(δ, δ)),
 ("force -q̄ atan(w, u), pushed by 10, gust in w", (x, t) -> SVector(10.0, 0.5sin(3t) - 5q̄(x) * atan(x[2], x[1])), δ -> SVector(δ, -δ)),
 ("vane lag 1e-2 s, force by q̄ and the vane",     (x, t) -> SVector(5.0, 0.5sin(3t) - 5q̄(x) * x[3], (atan(x[2], x[1]) - x[3]) / 1e-2), δ -> SVector(δ, δ, 0.0)),
 ("drag norm(v) v and airspeed lag 1e-3 s",       (x, t) -> (n = sqrt(x[1]^2 + x[2]^2); SVector(1.0 - n * x[1], -n * x[2], (n - x[3]) / 1e-3)), δ -> SVector(δ, δ, 0.0)),
 ("orifice at nearly one pressure, K = 1",        (x, t) -> (d = x[1] - x[2]; q = sign(d) * sqrt(abs(d)); SVector(0.1cos(t) - q, q)), δ -> SVector(1.0 + δ, 1.0)),
]
(name, f, mk) = MODELS[1]
δs = [10.0^-e for e in 4:0.5:16]
refs = [go(f, mk(δ), DP5(1e-11, 1e-14)) for δ in δs]
for tol in (1e-3, 1e-6)
    println(tol, ": ", join([(x = go(f, mk(δ), Rodas5P(tol, 1e-3tol)); @sprintf("%.0e→%.2g", δ, maximum(abs.(x .- r) ./ (1e-3tol .+ tol .* abs.(r))))) for (δ, r) in zip(δs, refs)], "  "))
end
