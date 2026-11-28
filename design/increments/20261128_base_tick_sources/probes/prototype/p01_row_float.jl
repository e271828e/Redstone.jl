# Part A: the float a row's Δt takes, old formula against the nearest float.
const M = Int128(2)^53
nearest(n::Int128, d::Int128) = Float64(big(n) // big(d))   # oracle, correctly rounded
for (D, base) in ((3, 1//10), (1, 1//10), (7, 1//1000), (10, 1//100), (5, 1//200),
                  (50, 1//1000), (20, 1//1000), (2, 1//100), (1001, 1//7000),
                  (typemax(Int), 1//3), (3, typemax(Int)//7))
    old = D * Float64(base)
    exact = Int128(D) * numerator(base)
    new = nearest(exact, Int128(denominator(base)))
    println(rpad("D=$D base=$base", 40), " old=", repr(old), " new=", repr(new), old == new ? "" : "  MOVES")
end
println("Float64(3//10) = ", repr(Float64(3//10)))
