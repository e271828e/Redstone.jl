# My own check of the two failures, written without their script. Explicit reference: BS3 at 1e-9. Errors in tolerances.
using Redstone, ForwardDiff, StaticArrays, Logging
import Redstone: Simulation, init!, run!, state, Rodas5P, BS3, DP5, AbstractComponent, x_init, x_deriv, y_state, y_types, latest
global_logger(NullLogger())
struct V{F,N} <: AbstractComponent; f::F; x0::SVector{N,Float64}; end
Redstone.x_init(c::V) = c.x0
Redstone.y_types(::V{F,N}) where {F,N} = SVector{N,Float64}
Redstone.y_state(::V, (; x)) = x
Redstone.x_deriv(c::V, (; x, t)) = c.f(t, x)
go(f, x0, alg) = (s = Simulation(V(f, x0); h_max = 1, algorithm = alg); init!(s); run!(s; t_end = 1.0); (collect(state(s, "")), latest(s).boundary))
for (name, f, x0) in (("angle of attack from rest", (t, x) -> SVector(1.0, 0.0, -0.1atan(x[3], x[1])), SVector(0.0, 0.0, 0.0)),
                      ("angle, w driven", (t, x) -> SVector(1.0, 0.0, 0.2t - 0.1atan(x[3], x[1])), SVector(0.0, 0.0, 0.0)),
                      ("1 - sqrt(level), empty", (t, x) -> SVector(1.0 - sqrt(x[1])), SVector(0.0)),
                      ("1 - sqrt(max(level,0))", (t, x) -> SVector(1.0 - sqrt(max(x[1], 0.0))), SVector(0.0)))
    ref = go(f, x0, BS3(1e-9, 1e-12))[1]
    for tol in (1e-3, 1e-6), A in (Rodas5P, BS3)
        r = try (x, n) = go(f, x0, A(tol, 1e-3tol)); "$n steps, error $(round(maximum(abs.(x .- ref) ./ (1e-3tol .+ tol .* abs.(ref))); sigdigits = 3)) tol" catch e "THROWS " * first(replace(sprint(showerror, e), "\n" => " "), 150) end
        println(rpad(name, 27), rpad(nameof(A), 8), tol, "  ", r)
    end
end
