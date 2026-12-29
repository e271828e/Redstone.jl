# D. Rows with a nonfinite partial, on either branch. Rule: Fable's J8 (5 times fewer attempts, error under 10 tolerances),
#    judged between the two branches; BS3 stands beside them. The reference is BS3 at 1e-9 with the explicit step.
using Redstone, ForwardDiff, StaticArrays, LinearAlgebra, Logging
import Redstone: Simulation, init!, run!, state, Rodas5P, BS3, AbstractComponent, x_init, x_deriv, y_state, y_types, latest
global_logger(ConsoleLogger(stderr, Logging.Error))
const NF = Ref(0)
struct V{F,N} <: AbstractComponent; f::F; x0::SVector{N,Float64}; end
Redstone.x_init(c::V) = c.x0
Redstone.y_types(::V{F,N}) where {F,N} = SVector{N,Float64}
Redstone.y_state(::V, (; x)) = x
Redstone.x_deriv(c::V, (; x, t)) = (eltype(x) === Float64 && (NF[] += 1); c.f(t, x))
λ = 1e4
cases = (
 "parked, airspeed lag" => ((t, x) -> (v = SVector(x[1], x[2]); a = norm(v) * v; SVector(-0.1a[1] - x[1], -0.1a[2] - x[2], -λ * (x[3] - norm(v)) + cos(t))), SVector(0.0, 0.0, 1.0)),
 "parked, released at 1" => ((t, x) -> (v = SVector(x[1], x[2]); p = max(0.0, t - 1); a = norm(v) * v; SVector(p - 0.1a[1], -0.1a[2] - x[2], -λ * (x[3] - norm(v)) + cos(t))), SVector(0.0, 0.0, 1.0)),
 "sqrt of a level" => ((t, x) -> SVector(-λ * (x[1] - cos(t)) + sqrt(max(x[2], 0.0)), -x[2]), SVector(1.0, 0.0)),
 "edge, unguarded sqrt" => ((t, x) -> SVector(-λ * (x[1] - cos(t)) + sqrt(x[2]), -x[2]), SVector(1.0, 0.0)),
 "acos at 1" => ((t, x) -> SVector(-λ * (x[1] - cos(t)) + acos(x[2]), 0.0 * x[2]), SVector(1.0, 1.0)),
 "equal states" => ((t, x) -> SVector(-λ * (x[1] - cos(t)) + sqrt((x[2] - x[3])^2), -x[2], -x[3]), SVector(1.0, 0.5, 0.5)),
 "friction from rest" => ((t, x) -> SVector(-λ * (x[1] - 5sin(t)), x[1] - 0.2x[2] / sqrt(sqrt(1e-9 + x[2]^2)) - 0.1x[2] * sqrt(x[2]^2), 0.0), SVector(0.0, 0.0, 0.0)))
go(f, x0, alg) = (s = Simulation(V(f, x0); h_max = 1, algorithm = alg); init!(s); NF[] = 0; run!(s; t_end = 3.0); (collect(state(s, "")), latest(s).boundary, NF[]))
for (name, (f, x0)) in cases
    ref = go(f, x0, BS3(1e-8, 1e-11))[1]
    for tol in (1e-3, 1e-6), A in (Rodas5P, BS3)
        r = try
            (x, n, e) = go(f, x0, A(tol, tol * 1e-3))
            "$(rpad(n, 7)) steps, $(rpad(e, 7)) evaluations, error $(round(maximum(abs.(x .- ref) ./ (tol .* (1e-3 .+ abs.(ref)))); sigdigits = 2)) tol"
        catch e
            "FAILS " * first(replace(sprint(showerror, e), "\n" => " "), 160)
        end
        println(rpad(name, 23), rpad(nameof(A), 8), tol, "  ", r)
    end
end
