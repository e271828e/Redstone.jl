include("cap_defs.jl")
for cap in (false, true)
    CAP[] = cap; println(cap ? "\n=== PROTOTYPE + 1/L CAP" : "=== PROTOTYPE")
    println("T5 rest beside a fast pole, T3 slow manifold (h_max 100, to 1 s)")
    for A in (BS3, DP5); show("T5 $A", go(rest, A(), 100, 1.0)); show("T3 $A", go(fast, A(), 100, 1.0)); end
    println("T6 spring, estimate and first step against h_min (h_max 1, to 0.05 s)")
    for A in (BS3, DP5), hm in (1//10^6, 1//10^12, 1//10^13, 1//10^14); show("T6 $A h_min $(Float64(hm))", go(spring, A(), 1, 0.05; hmin = hm)); end
end
println("\nwhole runs, steps/evals: prototype -> capped")
for (an, alg) in (("BS3 1e-3", BS3()), ("DP5 1e-7", DP5(reltol=1e-7, abstol=1e-9))), hm in (1, 100), (name, f, x0, hor) in PROBLEMS
    a, b = map(c -> (CAP[] = c; go(ODE(f, x0), alg, hm, hor)), (false, true))
    @printf "  %-9s h_max %3d %-21s %4d/%5d -> %4d/%5d   est %8.2g -> %8.2g\n" an hm name a.steps a.n b.steps b.n a.est b.est
end
println("\naircraft from trim, to 20 s, theta and one ulp either side")
sol = trim!(Simulation(Longitudinal(); h_max = 1//100), level_flight(); baseline = set(u = (δe = 0.0, δt = 0.5))).solution
for A in (BS3, DP5), hm in (1, 100), cap in (false, true)
    CAP[] = cap
    rs = map(θ -> go(Longitudinal(), A(), hm, 20.0; cond = set(x = (θ = θ,), u = (δe = sol.δe, δt = sol.δt))), (sol.θ, nextfloat(sol.θ), prevfloat(sol.θ)))
    @printf "  %s h_max %3d cap %-5s est %s  steps %s\n" A hm cap join([@sprintf("%.4g", r.est) for r in rs], " / ") join([r.steps for r in rs], " / ")
end
