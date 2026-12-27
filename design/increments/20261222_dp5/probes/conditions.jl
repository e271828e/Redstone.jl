# Rooted-tree order conditions of DP5's solution, embedded solution and extension, in rationals.
const c = [0, 1//5, 3//10, 4//5, 8//9, 1, 1] .// 1
A = zeros(Rational{BigInt}, 7, 7)
rows = [[], [1//5], [3//40, 9//40], [44//45, -56//15, 32//9], [19372//6561, -25360//2187, 64448//6561, -212//729],
  [9017//3168, -355//33, 46732//5247, 49//176, -5103//18656], [35//384, 0, 500//1113, 125//192, -2187//6784, 11//84]]
for (i, r) in enumerate(rows), (j, v) in enumerate(r); A[i, j] = v; end
@assert vec(sum(A; dims = 2)) == c
b = A[7, :]; e = big.([71//57600, 0, -71//16695, 71//1920, -17253//339200, 22//525, -1//40])
d = big.([-12715105075//11282082432, 0, 87487479700//32700410799, -10690763975//1880347072, 701980252875//199316789632, -1453857185//822651844, 69997945//29380423])
o = ones(Rational{BigInt}, 7)
# (order, elementary weights, density γ)
trees = [(1, o, 1), (2, c, 2), (3, c.^2, 3), (3, A*c, 6), (4, c.^3, 4), (4, c .* (A*c), 8), (4, A*c.^2, 12), (4, A*(A*c), 24),
 (5, c.^4, 5), (5, c.^2 .* (A*c), 10), (5, c .* (A*c.^2), 15), (5, c .* (A*(A*c)), 30), (5, (A*c).^2, 20),
 (5, A*c.^3, 20), (5, A*(c .* (A*c)), 40), (5, A*(A*c.^2), 60), (5, A*(A*(A*c)), 120)]
order(f) = (p = 0; for q in 1:5; all(f(v, γ, r) for (r, v, γ) in trees if r == q) || break; p = q; end; p)
println("solution order ", order((v, γ, r) -> sum(b .* v) == 1//γ))
println("embedded order ", order((v, γ, r) -> sum((b - e) .* v) == 1//γ))
ext(θ) = begin # weights of x̂(θ) = x₀ + h Σ wᵢ kᵢ, Hermite plus the quartic term
  θ = big(θ); w = (3θ^2 - 2θ^3) .* b + θ^2 * (1 - θ)^2 .* d; w[1] += θ^3 - 2θ^2 + θ; w[7] += θ^3 - θ^2; w end
herm(θ) = (θ = big(θ); ext(θ) - θ^2 * (1 - θ)^2 .* d)
for θ in (1//3, 1//2, 7//9)
  println("θ = $θ: extension order ", order((v, γ, r) -> sum(ext(θ) .* v) == big(θ)^r//γ), ", cubic Hermite order ", order((v, γ, r) -> sum(herm(θ) .* v) == big(θ)^r//γ))
end
