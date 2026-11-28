# Is Float64(Rational{Int128}(D) * Δt) the float nearest D·Δt, as store.jl's _nearest is?
# Standalone copy of _nearest (store.jl, 7137d984), so no package load.
const MAX_EXACT_INTEGER = Int128(2)^53
@noinline function _rounded_quotient(dividend::Int128, divisor::Int128)
    quotient, remainder = divrem(unsigned(abs(dividend)), unsigned(divisor))
    exponent = 0
    while quotient < UInt128(1) << 54 && remainder != 0
        shift = min(leading_zeros(remainder), leading_zeros(quotient) - 73)
        next_bits, remainder = divrem(remainder << shift, unsigned(divisor))
        quotient = quotient << shift | next_bits
        exponent -= shift
    end
    magnitude = ldexp(Float64(quotient | (remainder != 0)), exponent)
    dividend < 0 ? -magnitude : magnitude
end
_nearest(dividend::Int128, divisor::Int128) =
    -MAX_EXACT_INTEGER ≤ dividend ≤ MAX_EXACT_INTEGER && divisor ≤ MAX_EXACT_INTEGER ?
    Float64(dividend) / Float64(divisor) : _rounded_quotient(dividend, divisor)
reference(D, r) = Float64(big(D) * big(numerator(r)) // big(denominator(r)))   # BigFloat-free exact rounding
using Random
rng = Xoshiro(7); mismatches_mutant = 0; mismatches_nearest = 0; n = 200_000
for _ in 1:n
    D = rand(rng, 1:typemax(Int)>>rand(rng, 0:62))
    r = rand(rng, 1:typemax(Int)>>rand(rng, 0:62)) // rand(rng, 1:typemax(Int)>>rand(rng, 0:62))
    exact = reference(D, r)
    global mismatches_mutant += Float64(Rational{Int128}(D) * r) !== exact
    global mismatches_nearest += _nearest(Int128(D) * numerator(r), Int128(denominator(r))) !== exact
end
println("samples $n; mutant mismatches $mismatches_mutant; _nearest mismatches $mismatches_nearest")
