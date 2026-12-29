# F. A start near a singular slope, at a finite partial, so no treatment acts. Rule, before the numbers: a shared fault if
#    Rodas5P's end error passes 10 tolerances where BS3's does not. Reference: DP5 at 1e-12, checked against BS3 at 1e-10.
using Redstone, ForwardDiff, StaticArrays, Logging
import Redstone: Simulation, init!, run!, state, Rodas5P, BS3, DP5, AbstractComponent, x_init, x_deriv, y_state, y_types, latest
global_logger(NullLogger())
struct V{F,N} <: AbstractComponent; f::F; x0::SVector{N,Float64}; end
Redstone.x_init(c::V) = c.x0
Redstone.y_types(::V{F,N}) where {F,N} = SVector{N,Float64}
Redstone.y_state(::V, (; x)) = x
Redstone.x_deriv(c::V, (; x, t)) = c.f(t, x)
go(f, x0, alg; kw...) = (s = Simulation(V(f, x0); h_max = 1, h_min = 1//10^12, algorithm = alg, kw...); init!(s); run!(s; t_end = 1.0); (collect(state(s, "")), latest(s).boundary))
err(x, ref, tol) = round(maximum(abs.(x .- ref) ./ (1e-3tol .+ tol .* abs.(ref))); sigdigits = 3)
aoa = (t, x) -> SVector(1.0, 0.0, -0.1atan(x[3], x[1]))
aoaq = (t, x) -> SVector(1.0, 0.0, 0.2t - 0.1atan(x[3], x[1]))
tank = (t, x) -> SVector(1.0 - sqrt(max(x[1], 0.0)))
tanh_ = (t, x) -> SVector(1.0 - 0.5tanh(x[1] / 1e-8))
for (name, f, mk) in (("angle, near rest in u and w", aoa, δ -> SVector(δ, 0.0, δ)), ("angle, near rest in w", aoa, δ -> SVector(0.0, 0.0, δ)),
                      ("angle, near rest in u", aoa, δ -> SVector(δ, 0.0, 0.0)), ("angle driven, near rest", aoaq, δ -> SVector(δ, 0.0, δ)),
                      ("nearly empty tank", tank, δ -> SVector(δ))), δ in (1e-4, 1e-7, 1e-10, 1e-14)
    x0 = mk(δ); ref = go(f, x0, DP5(1e-12, 1e-15))[1]; chk = go(f, x0, BS3(1e-9, 1e-12))[1]
    out = String[]
    for tol in (1e-3, 1e-6), A in (Rodas5P, BS3)
        push!(out, try (x, n) = go(f, x0, A(tol, 1e-3tol)); e = err(x, ref, tol); "$(nameof(A)) $tol: $e tol, $n steps$(e > 10 ? " <<<" : "")" catch e "$(nameof(A)) $tol THROWS " * first(sprint(showerror, e), 60) end)
    end
    println(rpad(name, 29), "δ ", rpad(δ, 8), " ref ", err(chk, ref, 1e-9), " | ", join(out, " | "))
end
