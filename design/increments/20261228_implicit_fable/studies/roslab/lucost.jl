# Prices of a factorization and a solve, in evaluations of the survey's H4, and of forward-mode Jacobians. Minimum over many samples.
include("common.jl")
best(f, N) = minimum(@elapsed(f()) for _ in 1:N)
for n in ("H1_1e4_50Hz", "H4_n20", "H4_n50", "H4_n100")
    P = theprob(n); m = length(P.x0); x = randn(m)*1e-3; dx = similar(x); J = zeros(m, m)
    M.jac_exact!(J, P, x, P.u0, 0.1); W = I/(1e-3*0.4) - J; b = randn(m); y = copy(b)
    tf = best(() -> (for _ in 1:100; P.f!(dx, x, P.u0, 0.1); end), 2000)/100
    A = Matrix(W); F = lu(A)
    tl = best(() -> (copyto!(A, W); lu!(A; check=false)), 5000); ts = best(() -> ldiv!(y, F, b), 5000)
    @printf("%-12s n=%3d  evaluation %7.3f us  factorization %8.2f us (%.1f evaluations)  solve %6.2f us (%.2f)\n", n, m, 1e6tf, 1e6tl, tl/tf, 1e6ts, ts/tf)
end
