# Test 2b, written after the numbers of test 2: H is Fable's kernel with a skip of a zero factor, against Fable's. Rule (Fable's, accepted before any number): under 10% is a tie; a kernel that wins on the chain and loses
# less than 10% on the full matrix is taken. One factorization and eight solves, median over blocks, the two in turns.
include("kernels3_src.jl")
using Statistics, Random
const N8 = 8
function both!(k, W, W0, p, U0); copyto!(W, W0); for s in 1:N8, i in eachindex(k[s]); @inbounds k[s][i] = U0[i, s]; end; H._factorize!(W, p); for s in 1:N8; H._solve!(k[s], W, p); end; nothing; end
function fable!(k, W, W0, p, U0); copyto!(W, W0); for s in 1:N8, i in eachindex(k[s]); @inbounds k[s][i] = U0[i, s]; end; F._factorize!(W, p); for s in 1:N8; F._solve!(k[s], W, p); end; nothing; end
rep(f::G, n, a...) where {G} = (t = time_ns(); for _ in 1:n; f(a...); end; (time_ns() - t) / n)
rng = Xoshiro(1)
for kind in (:chain, :full), n in (4, 12, 48, 100)
    J = zeros(n, n)
    kind === :chain ? (for i in 1:n; J[i,i] = -4000.0; i > 1 && (J[i,i-1] = 2000.0); i < n && (J[i,i+1] = 2000.0); end) :
                      (J .= 200 .* randn(rng, n, n); for i in 1:n; J[i,i] -= 4000; end)
    W0 = -J; for i in 1:n; W0[i,i] += 1 / (1e-2 * 0.2119); end
    U0 = randn(rng, n, N8); U = copy(U0); k = ntuple(_ -> zeros(n), N8); W = copy(W0); p = zeros(Int, n)
    both!(k, W, W0, p, U0); U .= reduce(hcat, k); fable!(k, W, W0, p, U0)
    gap = maximum(abs, U .- reduce(hcat, k)) / maximum(abs, U)
    m = max(1, round(Int, 2e6 / rep(both!, 20, k, W, W0, p, U0)))
    a, b = Float64[], Float64[]
    for r in 1:300
        isodd(r) ? (push!(a, rep(both!, m, k, W, W0, p, U0)); push!(b, rep(fable!, m, k, W, W0, p, U0))) :
                   (push!(b, rep(fable!, m, k, W, W0, p, U0)); push!(a, rep(both!, m, k, W, W0, p, U0)))
    end
    println(rpad(kind, 6), lpad(n, 4), "  both ", round(median(a) / 1e3; digits = 3), " µs  fable ", round(median(b) / 1e3; digits = 3),
            " µs  fable/both ", round(median(b) / median(a); digits = 3), "  quartiles ", round.(quantile(b ./ a, (0.25, 0.75)); digits = 3), "  solutions differ by ", round(gap; sigdigits = 2))
end
