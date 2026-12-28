include("common.jl")
println("--- one state at rest, tick 0.1: does the uncapped ruling survive?")
for alg in (BS3(), DP5()), rule in (:now, :rawscale, :scalecap, :bounded, :elem_bound)
    r = try f = fly(rule, rig(Scalar((t, x) -> 0.0, 1.0); tick = 1//10), alg; h_max = 1, t_end = 60.0); "ok, $(f.acc) steps"
    catch e; "FAILED: " * first(replace(sprint(showerror, e), '\n' => ' '), 170) end
    println(rpad(alg isa BS3 ? "BS3" : "DP5", 4), rpad(rule, 12), r)
end
println("--- extra attempts over the uncut run per sliver, 40 slivers of the given length")
for alg in (BS3(reltol = 1e-5, abstol = 1e-8), DP5(reltol = 1e-6, abstol = 1e-9), DP5(reltol = 1e-10, abstol = 1e-12))
    free = fly(:now, rig(Osc(2.0)), alg; h_max = 5, t_end = 40.0); n0 = free.acc + free.rej
    println(alg, "  uncut ", n0)
    for gap in (1e-12, 1e-10, 1e-8, 1e-6, 1e-4, 1e-3, 1e-2)
        at = sort([0.5:1.0:39.5; (0.5:1.0:39.5) .+ gap]); print("  gap ", rpad(gap, 8))
        for rule in (:now, :rawscale, :bounded, :elem_clear, :elem_bound, :keepmax)
            f = fly(rule, rig(Osc(2.0)), alg; h_max = 5, t_end = 40.0, land_at = at)
            @printf("  %s %.2f", rule, (f.acc + f.rej - n0) / 40)
        end
        println()
    end
end
