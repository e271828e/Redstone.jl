# The tree's DP5 tableau against OrdinaryDiffEq's literals (e = -btilde) and the order conditions.
using Redstone
import Redstone: _tableau, DP5, _control_constants
D = joinpath(homedir(), ".julia/packages/OrdinaryDiffEqLowOrderRK/Q09W3/src/low_order_rk_tableaus.jl")
lines = readlines(D)
first_line = findfirst(contains("@fold function DP5ConstantCacheActual("), lines)
last_line = findnext(contains("return d1, d3"), lines, first_line)
values = Dict{String,Float64}()
for l in lines[first_line:last_line]
    m = match(r"^\s+(\w+) = convert\(T2?, (-?[\d.]+)\)", l)
    m === nothing || (values[m[1]] = parse(Float64, m[2]))
end
(; c, a, b, scale, e, d) = _tableau(DP5)
gap = 0.0; n = 0
check(name, v) = (global gap, n; n += 1; r = abs(v - values[name]) / max(abs(values[name]), 1e-300); r > 4eps() && println("differs ", name, " ", v, " ", values[name]); gap = max(gap, r))
for s in 2:7, j in 1:s-1
    s == 7 && j == 2 && (@assert a[7][2] == 0; continue)
    check("a$s$j", a[s][j])
end
for s in 1:6; check("c$s", c[s+1]); end
for j in (1, 3:7...); check("btilde$j", -e[j]); check("d$j", d[j]); end
@assert e[2] == 0 && d[2] == 0 && a[7] == b && scale == 1
println(n, " coefficients compared of ", length(values), " parsed, largest relative gap ", gap)
A = zeros(7, 7); for s in 1:7, j in 1:s-1; A[s, j] = a[s][j]; end
B = [b..., 0.0]; C = Float64[c...]; O = ones(7)
println("row sums gap ", maximum(abs.(vec(sum(A; dims = 2)) - C)), "  sum d ", sum(d), "  sum e ", sum(e))
trees = [(1, O, 1), (2, C, 2), (3, C.^2, 3), (3, A*C, 6), (4, C.^3, 4), (4, C .* (A*C), 8), (4, A*C.^2, 12), (4, A*(A*C), 24),
 (5, C.^4, 5), (5, C.^2 .* (A*C), 10), (5, C .* (A*C.^2), 15), (5, C .* (A*(A*C)), 30), (5, (A*C).^2, 20),
 (5, A*C.^3, 20), (5, A*(C .* (A*C)), 40), (5, A*(A*C.^2), 60), (5, A*(A*(A*C)), 120)]
order(f) = (p = 0; for q in 1:5; all(abs(f(v, r) - g) < 1e-13 for (v, r, g) in ((v, r, f === nothing ? 0 : target(r, γ)) for (r, v, γ) in trees if r == q)) || break; p = q; end; p)
θ = Ref(1.0); target(r, γ) = θ[]^r / γ
println("solution order ", order((v, r) -> sum(B .* v)), ", embedded ", order((v, r) -> sum((B .- [e...]) .* v)))
for x in (1/3, 1/2, 7/9)
    θ[] = x
    w = (3x^2 - 2x^3) .* B; w[1] += x^3 - 2x^2 + x; w[7] += x^3 - x^2
    println("θ = ", round(x; digits = 3), ": extension ", order((v, r) -> sum((w .+ (x * (1 - x))^2 .* [d...]) .* v)), ", cubic Hermite ", order((v, r) -> sum(w .* v)))
end
println(_control_constants(DP5))
