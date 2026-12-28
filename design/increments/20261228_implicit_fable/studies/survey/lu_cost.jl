# One LU factorization, one pair of triangular solves and one Jacobian against one f! call. Minimum over many samples.
include("models.jl"); using .StiffModels, LinearAlgebra, ForwardDiff, Printf
BLAS.set_num_threads(1)
# Plain unblocked in-place LU with partial pivoting, as a small framework would write it
@noinline function lu!!(A, piv)
    n = size(A, 1)
    @inbounds for k in 1:n
        p = k; a = abs(A[k,k]); for i in k+1:n; b = abs(A[i,k]); b > a && (a = b; p = i); end
        piv[k] = p; if p != k; for j in 1:n; A[k,j], A[p,j] = A[p,j], A[k,j]; end; end
        q = inv(A[k,k]); @simd for i in k+1:n; A[i,k] *= q; end
        for j in k+1:n; c = A[k,j]; @simd ivdep for i in k+1:n; A[i,j] -= A[i,k] * c; end; end
    end; end
@noinline function solve!!(A, piv, b)
    n = length(b)
    @inbounds for k in 1:n; p = piv[k]; b[k], b[p] = b[p], b[k]; c = b[k]; @simd ivdep for i in k+1:n; b[i] -= A[i,k] * c; end; end
    @inbounds for k in n:-1:1; b[k] /= A[k,k]; c = b[k]; @simd ivdep for i in 1:k-1; b[i] -= A[i,k] * c; end; end
end
@noinline cp!(A, W) = (copyto!(A, W); nothing)
@noinline callf(f!::F, dx, x, p, t) where {F} = (f!(dx, x, p, t); nothing)
@noinline function loop(g::G, k) where {G}; for _ in 1:k; g(); end; end
function best(g::G; t=0.4) where {G}
    loop(g, 2); @elapsed loop(g, 2)      # compile first; the clock ticks every 41 ns, so batch to 50 us
    k = 1; while (@elapsed loop(g, k)) < 5e-5; k *= 2; end
    m = Inf; t0 = time()
    while time() - t0 < t; e = @elapsed loop(g, k); m = min(m, e / k); end
    m * 1e9
end
@printf "%-14s %4s %8s | %9s %9s | %9s %9s | %9s %6s | ratios to f!: LU(own) LU(LAPACK) solve(own) solve(LAPACK) J\n" "scenario" "n" "f! ns" "LU own" "LU LAPACK" "sol own" "sol LAPACK" "J ns" "chunk"
function one(name, con)
    f!, x0, p, ts, tk = con(); n = length(x0); dx = similar(x0); x = x0 .+ 0.01
    tk === nothing || tk.tick!(p, x, 0.0)
    J = zeros(n, n); g!(d, z) = f!(d, z, p, 0.1); chunk = ForwardDiff.Chunk(min(n, 8)); cfg = ForwardDiff.JacobianConfig(g!, dx, x, chunk)
    ForwardDiff.jacobian!(J, g!, dx, x, cfg); W = I - 1e-3 * J; A = copy(W); piv = zeros(Int, n); b = copy(x); ip = zeros(LinearAlgebra.BlasInt, n)
    tf = best(() -> (x[1] += 1e-12; callf(f!, dx, x, p, 0.1))); c = best(() -> cp!(A, W))
    l1 = best(() -> (cp!(A, W); lu!!(A, piv))) - c; l2 = best(() -> (cp!(A, W); LAPACK.getrf!(A, ip))) - c
    cp!(A, W); lu!!(A, piv); s1 = best(() -> (cp!(b, x); solve!!(A, piv, b)))
    cp!(A, W); LAPACK.getrf!(A, ip); s2 = best(() -> (cp!(b, x); LAPACK.getrs!('N', A, ip, b)))
    tj = best(() -> ForwardDiff.jacobian!(J, g!, dx, x, cfg))
    @printf "%-14s %4d %8.1f | %9.0f %9.0f | %9.0f %9.0f | %9.0f %6d | %6.2f %6.2f %6.2f %6.2f %6.2f\n" name n tf l1 l2 s1 s2 tj min(n, 8) l1/tf l2/tf s1/tf s2/tf tj/tf
end
for (name, con) in SCENARIOS; name in ("H1_1e4_50Hz","H1_1e4_cont","H2_1e4","H3_1e4","H4_n20","H4_n50","H4_n100","H5_1e4","HIRES") && one(name, con); end
