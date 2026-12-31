# The infinite slope inside the stiff row: a volume filled through an orifice from a tank, K = 1e4, dp = 0 at the start,
# the command moving the tank's level by 0.05 a tick. h_min = 1e-7 so that a chattering method ends. No pass rule: counts.
include("pre2.jl")
println("nansafe ", ForwardDiff.NANSAFE_MODE_ENABLED)
g(x, u, t) = (d = x[2] - x[1]; SVector(1e4 * sign(d) * sqrt(abs(d)), (1.0 + u - x[2]) / 1e-4))
gs(x, u, t) = (d = x[2] - x[1]; SVector(1e4 * d / (d^2 + 1e-6)^(1/4), (1.0 + u - x[2]) / 1e-4))
h(n) = isodd(n) ? 0.0 : 0.05
for (name, f) in (("orifice", g), ("orifice, smooth", gs)), tol in (1e-3, 1e-6), A in (Rodas5P, BS3)
    (x, n) = go(f, SVector(1.0, 1.0), h, A(tol, 1e-3tol); t_end = 0.05, h_min = 1//10^7)
    @printf("%-16s %.0e %-8s flows %8d  x1 %.9f x2 %.9f\n", name, tol, nameof(A), n, x...)
end
