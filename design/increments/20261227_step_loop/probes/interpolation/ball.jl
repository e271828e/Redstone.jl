# A bouncing ball: the logged velocity interpolated offline, against the exact solution.
using Redstone, RedstoneExamples, LinearAlgebra
import Redstone: Simulation, init!, run!, series, reads, set, get_output, BS3, AbstractComponent, StateEvent, x_init, x_deriv, y_types, y_state, state_events, m_init
struct Ball <: AbstractComponent end
x_init(::Ball) = (h = 1.0, v = 0.0)
m_init(::Ball) = (bounces = 0,)
y_types(::Ball) = (h = Float64, v = Float64, bounces = Int)
y_state(::Ball, (; x, m)) = (h = x.h, v = x.v, bounces = m.bounces)
x_deriv(::Ball, (; x)) = (h = x.v, v = -9.81 - 0.3 * x.v)
state_events(::Ball) = (bounce = StateEvent((c, (; x)) -> -x.h, (c, (; x, m)) -> (x = (h = 0.0, v = -0.8 * x.v), m = (bounces = m.bounces + 1,)); localized = true),)
hermite(t, y, d, s) = (i = clamp(searchsortedlast(t, s), 1, length(t) - 1); h = t[i+1] - t[i]; θ = (s - t[i]) / h;
    (2θ^3 - 3θ^2 + 1) * y[i] + (θ^3 - 2θ^2 + θ) * h * d[i] + (3θ^2 - 2θ^3) * y[i+1] + (θ^3 - θ^2) * h * d[i+1])
linear(t, y, s) = (i = clamp(searchsortedlast(t, s), 1, length(t) - 1); y[i] + (s - t[i]) / (t[i+1] - t[i]) * (y[i+1] - y[i]))
function pchip(t, y)
    n = length(t); h = diff(t); δ = diff(y) ./ h; d = zeros(n)
    for i in 2:n-1
        δ[i-1] * δ[i] > 0 || continue
        w1 = 2h[i] + h[i-1]; w2 = h[i] + 2h[i-1]; d[i] = (w1 + w2) / (w1 / δ[i-1] + w2 / δ[i])
    end
    d[1] = δ[1]; d[n] = δ[end]; d
end
function spline(t, y)          # the C² cubic spline, not-a-knot ends
    n = length(t); h = diff(t); δ = diff(y) ./ h; A = zeros(n, n); b = zeros(n)
    for i in 2:n-1
        A[i, i-1] = h[i]; A[i, i] = 2(h[i-1] + h[i]); A[i, i+1] = h[i-1]; b[i] = 3(h[i] * δ[i-1] + h[i-1] * δ[i])
    end
    A[1, 1] = h[2]; A[1, 2] = h[1] + h[2]; b[1] = ((h[1] + 2(h[1] + h[2])) * h[2] * δ[1] + h[1]^2 * δ[2]) / (h[1] + h[2])
    A[n, n] = h[n-2]; A[n, n-1] = h[n-1] + h[n-2]; b[n] = (h[n-1]^2 * δ[n-2] + (2(h[n-1] + h[n-2]) + h[n-1]) * h[n-2] * δ[n-1]) / (h[n-1] + h[n-2])
    A \ b
end

function drop(; land_at = (), kw...)
    s = Simulation(Ball(); kw...); init!(s, set(); land_at); run!(s; t_end = 2.0)
    series(s, reads(h = get_output("", :h), v = get_output("", :v), b = get_output("", :bounces)))
end
truth = drop(h_max = 1//10000, localization_abstol = 1e-13)
f = drop(h_max = 1//5, algorithm = BS3(reltol = 1e-6, abstol = 1e-9), h_min = 1//10^6)
t, v = f.t, f.v
hits = [i for i in 2:length(t) if f.b[i] != f.b[i-1]]
println(length(t) - 1, " steps, longest ", maximum(diff(t)), ", impacts at ", t[hits], ", truth ", [truth.t[i] for i in 2:length(truth.t) if truth.b[i] != truth.b[i-1]])
println("last logged before the first impact: t = ", t[hits[1]-1], ", v = ", v[hits[1]-1], "; at it: v = ", v[hits[1]])
ds = spline(t, v); dp = pchip(t, v)
# segments: each from an impact to the last boundary before the next, its spline extrapolated up to it
edges = [1; hits; length(t) + 1]
segs = [(edges[k], edges[k+1] - 1) for k in 1:length(edges)-1]
fits = [(t[a:b], v[a:b], b - a ≥ 3 ? spline(t[a:b], v[a:b]) : pchip(t[a:b], v[a:b])) for (a, b) in segs if b > a]
println("segments' points ", [b - a + 1 for (a, b) in segs])
cut(s) = (k = findlast(g -> g[1][1] ≤ s, fits); g = fits[k]; hermite(g[1], g[2], g[3], s))
near = [i for i in eachindex(truth.t) if all(h -> abs(truth.t[i] - t[h]) > 1e-3, hits)]
smooth = [i for i in near if (j = searchsortedlast(t, truth.t[i]); !((j + 1) in hits))]
for (name, g) in (("linear", s -> linear(t, v, s)), ("pchip", s -> hermite(t, v, dp, s)), ("spline over all", s -> hermite(t, v, ds, s)), ("spline between impacts, extrapolated", cut))
    e(idx) = round(maximum(i -> abs(g(truth.t[i]) - truth.v[i]), idx); sigdigits = 2)
    println(rpad(name, 40), "all ", e(near), "   away from the substeps that end at an impact ", e(smooth))
end
