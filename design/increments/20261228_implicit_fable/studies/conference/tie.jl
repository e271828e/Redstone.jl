# The branch a seeded clock takes where it stands exactly on a compared instant: julia --startup-file=no --project=<tree>/test tie.jl
# A `Dual` of value 0.5 and a partial of 1 is greater than 0.5, so the pass can take another side of `t > t_s` than the flow does.
# Rule, before the numbers: a defect if the plain comparison takes over 1.5 times the attempts of the one on `drop_partials(t)`,
# whose pass takes the flow's side, or an error past 10 tolerances where the other has none.
using Redstone, ForwardDiff, StaticArrays, LinearAlgebra, Logging
import Redstone: AbstractComponent, Model, Group, Absolute, Rodas5P, DP5, init!, step!, x_init, s_init, y_types, y_state, x_deriv, s_update, drop_partials
global_logger(NullLogger())
struct F{G,N} <: AbstractComponent; f::G; x0::SVector{N,Float64}; end
x_init(c::F) = c.x0
y_types(::F{G,N}) where {G,N} = SVector{N,Float64}
y_state(::F, (; x)) = x
x_deriv(c::F, (; x, t)) = c.f(x, t)
struct Tick <: AbstractComponent end
s_init(::Tick) = 0
y_types(::Tick) = Int
y_state(::Tick, (; s)) = s
s_update(::Tick, (; s)) = s + 1
const PROBED = Ref(0)
function go(f, x0, alg; h = 1//10, kw...)
    m = Model(Group((c = F(f, x0), k = Tick()); sample_times = (k = Absolute(1//10),)); h_max = h, algorithm = alg, kw...)
    init!(m); PROBED[] = 0; xs = Vector{Float64}[]
    for k in 1:10; while m.executor.clock.t < k / 10 - 1e-12; step!(m; land_at = k / 10); end; push!(xs, copy(m.executor.xbuf)); end
    xs, PROBED[]
end
seen(x) = eltype(x) === Float64 && (PROBED[] += 1)
drag(x) = norm(x[SVector(1, 2)]) * x[SVector(1, 2)]
models = (("rate -1e4 onto 1, then onto -1", l -> (x, t) -> (seen(x); SVector(-1e4 * (x[1] - (l(t) ? -1.0 : 1.0)), x[1] - x[2])), SVector(1.0, 0.0)),
          ("rate 1, then 1e4", l -> (x, t) -> (seen(x); SVector(-(l(t) ? 1e4 : 1.0) * (x[1] - cos(t)), x[1] - x[2])), SVector(0.0, 0.0)),
          ("rate 1e4, then 1", l -> (x, t) -> (seen(x); SVector(-(l(t) ? 1.0 : 1e4) * (x[1] - cos(t)), x[1] - x[2])), SVector(0.0, 0.0)),
          ("the coupling moves to the other state", l -> (x, t) -> (seen(x); SVector(-1e4 * (x[1] - (l(t) ? x[2] : x[3])), cos(t), -sin(t))), SVector(0.0, 0.0, 1.0)),
          ("P2, a parked body pushed off rest", l -> (x, t) -> (seen(x); v = drag(x); SVector((l(t) ? 1.0 : 0.0) - v[1], -v[2], 1e4 * (norm(x[SVector(1, 2)]) - x[3]))), SVector(0.0, 0.0, 0.0)))
for (name, make, x0) in models, tol in (1e-3, 1e-6)
    ref = go(make(t -> t ≥ 0.5), x0, DP5(1e-11, 1e-13); h = 1//1000)[1]
    row = map((("t > ts", t -> t > 0.5), ("dropped > ts", t -> drop_partials(t) > 0.5), ("t ≥ ts", t -> t ≥ 0.5))) do (label, l)
        xs, n = go(make(l), x0, Rodas5P(tol, 1e-3tol))
        "$label: $n evals, $(round(maximum(maximum(abs.(x .- r) ./ (1e-3tol .+ tol .* abs.(r))) for (x, r) in zip(xs, ref)); sigdigits = 3)) tol"
    end
    println(rpad(name, 40), tol, " | ", join(row, " | "))
end
