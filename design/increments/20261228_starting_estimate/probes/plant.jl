using Printf
import RedstoneExamples: Longitudinal
include("est.jl"); import Redstone: set, state, state as st
mutable struct Reach <: StepHooks; end
for (an, alg) in (("BS3", BS3()), ("DP5 1e-7", DP5(reltol=1e-7, abstol=1e-9))), bound in (1//1, 10//1, 100//1), (cn, c) in pairs((; current, ode23, hairer, adapted))
    m = Model(Longitudinal(); h_max = bound, algorithm = alg)
    cond = set(x = (V = 50.0, γ = 0.05, θ = 0.02, q = 0.0, h = 1000.0), u = (δe = 0.025058167737049112, δt = 0.37233719527321874))
    init!(m, cond); (h, _) = c(ctx(m, alg, Float64(bound))); init!(m, cond)
    isfinite(h) && restore_stepper!(m.stepper, (h, 0.0))
    # the far end of the first attempt, in units of the state's own size
    r = try
        a = m.stepper; step!(m); t1 = m.exec.clock.t; k = 1; floor = m.floor_step > 0
        while m.exec.clock.t < 20; step!(m; land_at = 20.0); k += 1; end
        @sprintf("first step %.1e  floor %-5s steps to 20 s %d", t1, floor, k)
    catch e; "THROWS " * first(sprint(showerror, e), 160); end
    @printf "%-9s h_max=%-4g %-8s estimate %.1e  %s\n" an Float64(bound) cn h r
end
