# What a step costs when its first stage sweeps the table again, and what a notice at every step
# does to `BS3`. A frame of one step stands for a step.
# From the repo's root: julia --project=test <this file>
include("models.jl")
import Redstone: RK4, Heun, NoHooks, run_frame!, discontinuity!, init!
chain(n) = Group(NamedTuple(Symbol("c", i) => VdP() for i in 1:n); local_wires = Tuple("c$i/p" => "c$(mod1(i + 1, n))/f" for i in 1:n))
function per_step(model, continued, n)
    init!(model); t = time_ns()
    for k in 1:n; run_frame!(model, k, NoHooks(), continued); end
    (time_ns() - t) / n, copy(model.exec.xbuf)
end
for (method, algorithm) in ("RK4" => RK4(), "Heun" => Heun()), (label, root) in ("1 oscillator" => osc(), "20 oscillators" => chain(20))
    model = Model(root; Δt_frame = 1//1000, algorithm)
    times = Dict(true => Inf, false => Inf); ends = Dict{Bool,Any}()
    for round in 1:12, c in (true, false); t, x = per_step(model, c, 5000); times[c] = min(times[c], t); ends[c] = x; end
    println(rpad(method, 5), rpad(label, 15), " table reused ", round(times[true]; digits = 1), " ns   swept again ", round(times[false]; digits = 1),
            " ns   +", round(100 * (times[false] / times[true] - 1); digits = 0), " %   same state ", ends[true] == ends[false])
end
rd(m) = state(m, "c").p
const NOTICE = Ref(false)
settled!(h::Rec) = (NOTICE[] && discontinuity!(h.model.stepper); t = h.model.exec.clock.t; push!(h.log, (t, h.read(h.model))); t ≥ h.stop)
kw = (; stop = 60.0, Δt_frame = 1000, h_max = 1, h_min = 1//10^6, localization_budget = 1000, localization_tol = 1e-9)
for notice in (false, true)
    NOTICE[] = notice; log = last(fly(osc, rd; kw..., algorithm = BS3()))
    println("BS3, a notice at every step ", notice, ": ", length(log) - 1, " steps")
end
