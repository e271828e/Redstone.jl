# Probe: does a tag-specific method of ForwardDiff's `dual_definition_retval` give the Jacobian's passes
# the per-partial rule of `nansafe_mode`, with the preference unset? Counts flow evaluations at Float64.
using Redstone, ForwardDiff, StaticArrays, LinearAlgebra, Logging
import Redstone: Simulation, init!, run!, state, Rodas5P, BS3, DP5, AbstractComponent, x_init, x_deriv, y_state, y_types
import ForwardDiff as FD
using ForwardDiff: Dual, Partials
global_logger(NullLogger())
const N64 = Ref(0)
struct V{F,N} <: AbstractComponent; f::F; x0::SVector{N,Float64}; end
Redstone.x_init(c::V) = c.x0
Redstone.y_types(::V{F,N}) where {F,N} = SVector{N,Float64}
Redstone.y_state(::V, (; x)) = x
Redstone.x_deriv(c::V, (; x, t)) = (eltype(x) === Float64 && (N64[] += 1); c.f(t, x))
function go(f, x0, alg)
    s = Simulation(V(f, x0); h_max = 1, h_min = 1//10^12, algorithm = alg)
    init!(s); N64[] = 0; run!(s; t_end = 1.0); (collect(state(s, "")), N64[])
end
err(x, ref, tol) = round(maximum(abs.(x .- ref) ./ (1e-3tol .+ tol .* abs.(ref))); sigdigits = 3)
k = 1e4
cases = (
 ("parked body, lag on norm(v)",        (t, x) -> SVector(-norm(x[SOneTo(2)]) * x[1], -norm(x[SOneTo(2)]) * x[2], -k * (x[3] - cos(t) - norm(x[SOneTo(2)]))), SVector(0.0, 0.0, 1.0)),
 ("parked body, lag on atan(w, u)",     (t, x) -> SVector(0.0, 0.0, -k * (x[3] - cos(t) - atan(x[2], x[1]))), SVector(0.0, 0.0, 1.0)),
 ("empty tank, lag on sqrt(level)",     (t, x) -> SVector(0.0, -k * (x[2] - cos(t) - sqrt(max(x[1], 0.0)))), SVector(0.0, 1.0)),
 ("tank filling from empty, same lag",  (t, x) -> SVector(1.0, -k * (x[2] - cos(t) - sqrt(max(x[1], 0.0)))), SVector(0.0, 1.0)),
 ("power law max(x,0)^0.7, same lag",   (t, x) -> SVector(0.0, -k * (x[2] - cos(t) - max(x[1], 0.0)^0.7)), SVector(0.0, 1.0)),
 ("acos(x) at 1, same lag",             (t, x) -> SVector(0.0, -k * (x[2] - cos(t) - acos(x[1]))), SVector(1.0, 1.0)),
)
function table(label)
    println("== ", label, "   (nansafe preference: ", FD.NANSAFE_MODE_ENABLED, ")")
    for (name, f, x0) in cases
        ref = try go(f, x0, DP5(1e-9, 1e-12))[1] catch e; nothing end
        out = String[]
        for tol in (1e-3, 1e-6), A in (Rodas5P, BS3)
            push!(out, try (x, n) = go(f, x0, A(tol, 1e-3tol)); "$(nameof(A)) $tol: $(ref === nothing ? "?" : err(x, ref, tol)) tol, $n f" catch e "$(nameof(A)) $tol THROWS " * first(sprint(showerror, e), 50) end)
        end
        println(rpad(name, 38), join(out, " | ")); flush(stdout)
    end
end
table("as built")
safe(p, d) = iszero(p) ? zero(p * d) : p * d
FD.dual_definition_retval(::Val{Redstone.ServiceTag}, val::Real, deriv::Real, partial::Partials) =
    Dual{Redstone.ServiceTag}(val, Partials(map(p -> safe(p, deriv), partial.values)))
FD.dual_definition_retval(::Val{Redstone.ServiceTag}, val::Real, d1::Real, p1::Partials, d2::Real, p2::Partials) =
    Dual{Redstone.ServiceTag}(val, Partials(map((a, b) -> safe(a, d1) + safe(b, d2), p1.values, p2.values)))
table("with the rule on the service tag")
