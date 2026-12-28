include("est.jl")
for (alg, an) in ((BS3(), "BS3 1e-3"), (DP5(reltol=1e-7, abstol=1e-9), "DP5 1e-7")), bound in (1//50, 1//1, 100//1)
    println("\n### $an, h_max = $(Float64(bound))")
    @printf "%-22s %9s |" "problem" "ideal h"
    for c in keys(CAND); @printf " %-27s|" c; end; println()
    for (name, f, x0, hor) in PROBLEMS
        @printf "%-22s %9.2g |" name ideal(f, x0, alg, bound)
        for c in CAND
            r = trial(f, x0, alg, bound, hor, c)
            r.err == "" ? (@printf " %7.1e %3d %5.0e %4d %5d|" r.h1 r.first_n r.reach r.steps r.n) :
                          (@printf " %-27s|" "THROWS $(r.err)"[1:min(end,27)])
        end
        println()
    end
end
println("columns per candidate: first accepted step, evaluations to its end (estimate included), largest |x| any stage reached in it, steps, evaluations to the horizon")
