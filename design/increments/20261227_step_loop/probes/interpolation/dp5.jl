# Dormand-Prince 5(4) standing alone, its accepted points interpolated afterwards at three orders.
using Redstone, RedstoneExamples, LinearAlgebra
import Redstone: Simulation, trim!, set, x_deriv
import RedstoneExamples: Longitudinal, level_flight
const A = ((1/5,), (3/40, 9/40), (44/45, -56/15, 32/9), (19372/6561, -25360/2187, 64448/6561, -212/729),
           (9017/3168, -355/33, 46732/5247, 49/176, -5103/18656), (35/384, 0.0, 500/1113, 125/192, -2187/6784, 11/84))
const E = (71/57600, 0.0, -71/16695, 71/1920, -17253/339200, 22/525, -1/40)
const D = (-12715105075/11282082432, 0.0, 87487479700/32700410799, -10690763975/1880347072, 701980252875/199316789632, -1453857185/822651844, 69997945/29380423)
function attempt(f, x, k1, h)
    k = [k1]
    for a in A; push!(k, f(x + h * sum(a[j] * k[j] for j in eachindex(a)))); end
    x1 = x + h * sum(A[6][j] * k[j] for j in 1:6)
    x1, k, h * sum(E[j] * k[j] for j in 1:7)
end
function dp5(f, x0, T; rtol, atol, hmax, h = 1e-3)
    t = 0.0; x = x0; k1 = f(x); ts = [t]; xs = [x]; ks = Any[]
    while t < T
        h = min(h, hmax, T - t); x1, k, e = attempt(f, x, k1, h)
        err = maximum(abs.(e) ./ (atol .+ rtol .* max.(abs.(x), abs.(x1))))
        if err <= 1; t = T - t - h < 1e-12 ? T : t + h; x = x1; k1 = k[7]; push!(ts, t); push!(xs, x); push!(ks, k); end
        h *= clamp(0.9 * max(err, 1e-10)^(-1/5), 0.2, 5.0)
    end
    ts, xs, ks
end
function own(ts, xs, ks, s)                 # the method's own fourth-order interpolant (Hairer's dopri5)
    i = clamp(searchsortedlast(ts, s), 1, length(ts) - 1); h = ts[i+1] - ts[i]; θ = (s - ts[i]) / h; k = ks[i]
    d = xs[i+1] - xs[i]; b = h * k[1] - d; c = d - h * k[7] - b; q = h * sum(D[j] * k[j] for j in 1:7)
    xs[i] + θ * (d + (1 - θ) * (b + θ * (c + (1 - θ) * q)))
end
function hermite(ts, xs, ks, s)
    i = clamp(searchsortedlast(ts, s), 1, length(ts) - 1); h = ts[i+1] - ts[i]; θ = (s - ts[i]) / h; k = ks[i]
    d = xs[i+1] - xs[i]; b = h * k[1] - d; c = d - h * k[7] - b
    xs[i] + θ * (d + (1 - θ) * (b + θ * c))
end
# an interpolating spline of odd degree p with not-a-knot ends, from the points alone
function basis(knots, p, s, n)
    i = clamp(searchsortedlast(knots, s), p + 1, n); N = zeros(p + 1); N[1] = 1.0; L = zeros(p + 1); R = zeros(p + 1)
    for j in 1:p
        L[j+1] = s - knots[i+1-j]; R[j+1] = knots[i+j] - s; saved = 0.0
        for r in 0:j-1; tmp = N[r+1] / (R[r+2] + L[j-r+1]); N[r+1] = saved + R[r+2] * tmp; saved = L[j-r+1] * tmp; end
        N[j+1] = saved
    end
    i, N
end
function spline(ts, ys, p)
    n = length(ts); m = (p + 1) ÷ 2; knots = [fill(ts[1], p + 1); ts[m+1:n-m]; fill(ts[n], p + 1)]
    M = zeros(n, n); for r in 1:n; i, N = basis(knots, p, ts[r], n); M[r, i-p:i] = N; end
    c = M \ ys
    s -> ((i, N) = basis(knots, p, s, n); dot(N, c[i-p:i]))
end
r(x) = round(x; sigdigits = 2)
function study(name, f, x0, T, truth, comp, hmax, tols)
    grid = range(0, T; length = 12001)
    for (rtol, atol) in tols
        ts, xs, ks = dp5(f, x0, T; rtol, atol, hmax); ys = [x[comp] for x in xs]; Y = [truth(s) for s in grid]
        worst(g) = r(maximum(i -> abs(g(grid[i]) - Y[i]), eachindex(grid)))
        s3, s5, s7 = spline(ts, ys, 3), spline(ts, ys, 5), spline(ts, ys, 7)
        println(name, " rtol ", rtol, ": ", length(ts) - 1, " steps, longest ", r(maximum(diff(ts))), " | own error ", r(maximum(i -> abs(ys[i] - truth(ts[i])), eachindex(ts))),
            " | cubic ", worst(s3), " | quintic ", worst(s5), " | septic ", worst(s7),
            " | with stages: Hermite ", worst(s -> hermite(ts, xs, ks, s)[comp]), ", dopri5 ", worst(s -> own(ts, xs, ks, s)[comp]))
    end
end
sim0 = Simulation(Longitudinal(); h_max = 1//100)
sol = trim!(sim0, level_flight(); baseline = set(u = (δe = 0.0, δt = 0.5))).solution
u = (δe = sol.δe, δt = sol.δt)
fa(x) = collect(values(x_deriv(Longitudinal(), (; x = (V = x[1], γ = x[2], θ = x[3], q = x[4], h = x[5]), u))))
xa = [55.0, 0.0, sol.θ, 0.0, 1000.0]
fine = [xa]; let x = xa; for _ in 1:12000; x = attempt(fa, x, fa(x), 0.01)[1]; push!(fine, x); end; end
at(c) = s -> (i = clamp(floor(Int, s / 0.01 + 1e-9), 0, 12000); h = s - 0.01i; (h < 1e-12 ? fine[i+1] : attempt(fa, fine[i+1], fa(fine[i+1]), h)[1])[c])
tols = ((1e-3, 1e-6), (1e-5, 1e-8), (1e-7, 1e-10), (1e-9, 1e-12))
study("aircraft V", fa, xa, 120.0, at(1), 1, 1.0, tols)
study("aircraft q", fa, xa, 120.0, at(4), 4, 1.0, tols)
study("oscillator", x -> [x[2], -x[1]], [1.0, 0.0], 60.0, cos, 1, 10.0, tols)
