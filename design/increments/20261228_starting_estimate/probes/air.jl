using Printf
import Redstone; include(joinpath(pkgdir(Redstone), "design/tools/bench/aircraft.jl"))
import RedstoneExamples: cascade
import Redstone: Model, BS3, DP5, set, init!, step!, evaluate!, restore_stepper!, attempt!, warnings
include("est.jl")
import Redstone: Deployment
v = Val(:aircraft)
for (an, alg) in (("BS3", BS3()), ("DP5 1e-7", DP5(reltol=1e-7, abstol=1e-9))), (cn, c) in pairs(CAND)
    m = Model(model(v); h_max = 1//200, Δt_base = 1//200, algorithm = alg)
    init!(m, start(v))
    (h, n) = c(ctx(m, alg, 0.005)); init!(m, start(v))
    isfinite(h) && restore_stepper!(m.stepper, (h, 0.0))
    step!(m); t1 = m.exec.clock.t; k = 1
    while m.exec.clock.t < 0.05 - 1e-9; step!(m); k += 1; end
    @printf "%-9s %-8s estimate %.2e  first step %.2e  steps to 0.05 s %d\n" an cn h t1 k
end
# the price of one estimate against one fixed step, in the same model
m = Model(model(v); h_max = 1//200, Δt_base = 1//200, algorithm = BS3()); init!(m, start(v))
f(m) = (evaluate!(m.exec); evaluate!(m.exec)); f(m)
g(m) = attempt!(m.stepper, m, 1e-6); g(m)
best(f, m) = minimum(@elapsed(f(m)) for _ in 1:2000)
@printf "two evaluations %.2f µs, one BS3 attempt %.2f µs\n" 1e6best(f, m) 1e6best(g, m)
