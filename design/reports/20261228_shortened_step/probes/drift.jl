include("common.jl")
import Redstone: STEP_GROWTH
summed(d, stop) = (v = Float64[]; t = 0.0; while t < stop - d / 2; t += d; push!(v, t); end; v)
for alg in (BS3(), BS3(reltol = 1e-6, abstol = 1e-9), DP5(reltol = 1e-6, abstol = 1e-9))
    for (what, at) in (("no land_at", ()), ("0:0.1:60", 0:0.1:60), ("t += 0.1", summed(0.1, 60.0)), ("one event-like gap, 1e-7 after each second", (1:59) .+ 1e-7))
        println(rpad(alg isa BS3 ? "BS3" : "DP5", 4), rpad(alg.reltol, 8), rpad(what, 44), join(("$r $(f.acc + f.rej)" for (r, f) in ((r, fly(r, rig(Osc(1.0); tick = 1//10), alg; h_max = 1, t_end = 60.0, land_at = at)) for r in (:now, :sliver))), "   "))
    end
end
# the proposals after one sliver, no tick
for rule in (:now, :sliver)
    f = fly(rule, rig(Osc(1.0)), BS3(reltol = 1e-5, abstol = 1e-8); h_max = 1, t_end = 5.6, land_at = [5.0, 5.0 + 1e-7])
    i = findfirst(==(5.0), f.t); println(rule, " steps around the sliver: ", join((round(d, sigdigits = 2) for d in diff(f.t[i-2:min(end - 1, i + 14)])), "  "))
end
