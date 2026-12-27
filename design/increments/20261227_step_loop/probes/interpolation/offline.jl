# How well the logged signals alone, interpolated after the run, read between boundaries.
using Redstone, RedstoneExamples, LinearAlgebra
import Redstone: Simulation, trim!, init!, run!, series, reads, set, get_output, BS3, x_deriv
import RedstoneExamples: Longitudinal, level_flight
sim0 = Simulation(Longitudinal(); h_max = 1//100)
sol = trim!(sim0, level_flight(); baseline = set(u = (δe = 0.0, δt = 0.5))).solution
u = (δe = sol.δe, δt = sol.δt)
names = (:V, :γ, :θ, :q, :h)
function fly(; land_at = (), kw...)
    s = Simulation(Longitudinal(); kw...)
    init!(s, set(x = (V = 55.0, θ = sol.θ), u = u); land_at)
    run!(s; t_end = 120.0)
    series(s, reads(V = get_output("", :V), γ = get_output("", :γ), θ = get_output("", :θ), q = get_output("", :q), h = get_output("", :h)))
end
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
truth = fly(h_max = 1//100)
r(x) = round(x; sigdigits = 2)
for (tol, a) in ((1e-3, 1e-6), (1e-4, 1e-7), (1e-5, 1e-8))
    f = fly(h_max = 1, algorithm = BS3(reltol = tol, abstol = a), h_min = 1//10_000)
    ruler = fly(h_max = 1//100, land_at = f.t)
    ders = [x_deriv(Longitudinal(), (; x = (V = f.V[i], γ = f.γ[i], θ = f.θ[i], q = f.q[i], h = f.h[i]), u)) for i in eachindex(f.t)]
    println("reltol $tol, ", length(f.t) - 1, " steps, longest ", maximum(diff(f.t)))
    for n in names
        y = getproperty(f, n); Y = getproperty(truth, n); t = f.t
        own = maximum(i -> abs(y[i] - getproperty(ruler(t[i]), n)), eachindex(t))
        worst(g) = r(maximum(k -> abs(g(truth.t[k]) - Y[k]), eachindex(truth.t)))
        dp = pchip(t, y); ds = spline(t, y); de = [getproperty(d, n) for d in ders]
        println("   ", n, ": own error ", r(own), " | linear ", worst(s -> linear(t, y, s)), " | pchip ", worst(s -> hermite(t, y, dp, s)),
                " | spline ", worst(s -> hermite(t, y, ds, s)), " | true slopes ", worst(s -> hermite(t, y, de, s)))
    end
end
