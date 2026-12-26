# The clock's formula with checked arithmetic against today's unchecked one, and how far a run
# gets before its integers overflow, for four origins.
# From the repo's root: julia --project=test <this file>
import Redstone: _instant, _nearest, _grid_integers
const mul, add = Base.Checked.checked_mul, Base.Checked.checked_add
@inline function checked(origin::Int128, unit::Int128, scale::Int128, position::Int, i::Int, units::Int, steps::Int)
    count = add(mul(Int128(position), Int128(steps)), mul(Int128(i), Int128(units)))
    _nearest(add(mul(origin, Int128(steps)), mul(unit, count)), mul(scale, Int128(steps)))
end
plain(o, u, s, p, i, n, st) = _instant(o, u, s, p, i, n, st)
function pass(f::F, g, n) where {F}
    acc = 0.0
    for k in 1:n; acc += f(g[1], g[2], g[3], k, k & 7, 5, 8); end
    acc
end
best(f, g, n) = minimum((t = time_ns(); r = pass(f, g, n); d = time_ns() - t; r == -1.0 && print(""); d / n) for _ in 1:15)
for (name, t0) in (("origin 0", 0//1), ("wall-clock origin", Rational{Int}(1.7980000001e9)))
    g = _grid_integers(t0, 1//1000)
    best(plain, g, 10^4); best(checked, g, 10^4)
    println(name, ": same values ", pass(plain, g, 10^5) == pass(checked, g, 10^5), "   plain ", round(best(plain, g, 10^6); digits = 2), " ns   checked ", round(best(checked, g, 10^6); digits = 2), " ns")
end
# how far a run gets before the clock's integers overflow, for awkward origins
for (t0, unit, steps) in ((0//1, 1//1000, 1), (Rational{Int}(0.1), 1//1000, 10^6), (Rational{Int}(1.7980000001e9), 1//10^6, 1000), (1//1000003, 1//999983, 1000))
    o, u, s = _grid_integers(t0, unit)
    println("t0 ", Float64(t0), " unit ", unit, " steps ", steps, ": overflow past ", round(Float64(typemax(Int128)) / Float64(s) / steps / 3.156e7; sigdigits = 2), " years, positions past Int at ",
            round(2.0^63 * Float64(unit) / 3.156e7; sigdigits = 2), " years")
end
