# Search: a count D and a base tick p//q where `D * Float64(p//q)` is not the
# nearest float to D·p/q and `D * (p//q)` overflows `Rational{Int}`.
nearest(D, b) = Float64(BigFloat(big(D) * numerator(b); precision = 512) / denominator(b))
overflows(D, b) = try; D * b; false; catch; true; end
found = 0
for p in (3, 5, 7, 11, 13), q in (7, 10, 9, 11, 3, 17), D in (2^62 - 1, 2^62 + 1, 2^61 + 3, 2^62 - 3, 3 * 2^60 + 1, 2^62 + 7)
    gcd(p, q) == 1 || continue
    b = p // q
    gcd(D, q) == 1 || continue
    if overflows(D, b) && D * Float64(b) != nearest(D, b)
        println("D=$D base=$b old=", repr(D * Float64(b)), " nearest=", repr(nearest(D, b)))
        global found += 1
        found ≥ 6 && break
    end
end
