include("cap_defs.jl")
println("T5 uncut: one first step, h_max 100")
for A in (BS3, DP5), cap in (false, true)
    CAP[] = cap; m = Model(rest; h_max = 100, algorithm = A()); init!(m)
    P.n = 0; P.reach = 0.0; P.on = true; step!(m); P.on = false
    @printf "  %s cap %-5s est %8.3g  first step %8.3g  evals %2d  reach %.3g\n" A cap EST[] m.exec.clock.t P.n P.reach
end
println("aircraft from trim to 20 s: steps and largest departure of (V, γ, θ, q, h) from trim over its scale")
sol = trim!(Simulation(Longitudinal(); h_max = 1//100), level_flight(); baseline = set(u = (δe = 0.0, δt = 0.5))).solution
cond = set(x = (θ = sol.θ,), u = (δe = sol.δe, δt = sol.δt))
for A in (BS3, DP5), hm in (1, 100), rule in (:prototype, :capped, :published)
    alg = A(); m = Model(Longitudinal(); h_max = hm, algorithm = alg); init!(m, cond); x0 = copy(m.exec.xbuf)
    CAP[] = rule === :capped
    if rule === :published
        h, _ = hairer(ctx(m, alg, Float64(hm))); restore_stepper!(m.stepper, (h, 0.0)); EST[] = h
    end
    lens = Float64[]; dev = 0.0
    while m.exec.clock.t < 20 - 1e-9
        t = m.exec.clock.t; step!(m; land_at = 20.0); push!(lens, m.exec.clock.t - t)
        dev = max(dev, maximum(abs.(m.exec.xbuf .- x0) ./ max.(abs.(x0), 1e-3)))
    end
    @printf "  %s h_max %3d %-10s est %8.3g steps %3d dev %.1e  lengths %s\n" A hm rule EST[] m.steps dev join([@sprintf("%.2g", l) for l in lens[1:min(end,9)]], " ")
end
