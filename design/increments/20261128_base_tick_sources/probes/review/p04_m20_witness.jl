# A deployable witness separating the row's nearest float from Float64(Rational{Int128}(D) * Δt_base).
reference(D, r) = Float64(big(D) * big(numerator(r)) // big(denominator(r)))
for r in (1//10, 3//10, 7//10, 1//3), D in (2^54 + 1):(2^54 + 400)
    m = Float64(Rational{Int128}(D) * r)
    if m !== reference(D, r)
        println("Relative($D) = Relative(2^54 + $(D - 2^54)) at Δt_base = $r: nearest ", reference(D, r), ", mutant ", m)
        break
    end
end
println("also D*Float64(r) for 2^54+1 at 1//10: ", (2^54 + 1) * Float64(1//10), " vs ", reference(2^54 + 1, 1//10))
