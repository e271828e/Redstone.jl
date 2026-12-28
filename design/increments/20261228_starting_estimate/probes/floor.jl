include("est.jl")
import Redstone: Simulation, run!, latest
# the default floor and budget: what the loop itself reports
struct Tally <: StepHooks; end
step_start!(::Tally) = false; settled!(::Tally) = false
for (alg, an) in ((BS3(), "BS3 1e-3"), (DP5(reltol=1e-7, abstol=1e-9), "DP5 1e-7")), bound in (10//1, 1000//1)
    for (name, f, x0) in (("rest, driven sin 3t", (x,t) -> SVector((sin(3t) - x[1])/0.3), SVector(0.0)),
                          ("rest, driven t^2",    (x,t) -> SVector((t^2 - x[1])/0.3), SVector(0.0)),
                          ("Kepler e=0.8", kep, SVector(0.2,0.0,0.0,3.0)))
        @printf "%-9s h_max=%-6g %-20s" an Float64(bound) name
        for (cn, c) in pairs((; current, hairer, adapted))
            m = Model(Group((; c = ODE(f, x0))); h_max = bound, algorithm = alg)
            init!(m); (h, _) = c(ctx(m, alg, Float64(bound)))
            isfinite(h) ? restore_stepper!(m.stepper, (h, 0.0)) : init!(m)
            r = try step!(m); @sprintf("h1=%.1e floor=%s", m.exec.clock.t, m.floor_step ≥ 0 && m.floor_step == m.steps) catch e; string(nameof(typeof(e.cause))) end
            @printf " | %s: %-26s" cn r
        end
        println()
    end
end
# false acceptance: x' = sin²(4πt), x(10) = 5; BS3's nodes 0, 1/2, 3/4, 1 all read 0 at h = 1
println("\naliasing, x(10) should be 5")
for bound in (1//1, 2//1), (cn, c) in pairs(CAND)
    m = Model(Group((; c = ODE((x,t) -> SVector(sinpi(4t)^2), SVector(0.0)))); h_max = bound, algorithm = BS3())
    init!(m); (h, _) = c(ctx(m, BS3(), Float64(bound)))
    isfinite(h) ? restore_stepper!(m.stepper, (h, 0.0)) : init!(m)
    while m.exec.clock.t < 10 - 1e-12; step!(m; land_at = 10.0); end
    @printf "h_max=%g %-8s x(10)=%.4f steps=%d\n" Float64(bound) cn m.exec.xbuf[1] m.steps
end
