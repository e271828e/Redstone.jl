# Steady faults, the bounded step and a modified replay. From the repo's root:
#   TREE=$PWD JULIA_LOAD_PATH="@:@stdlib" julia --startup-file=no --project=test <this file>
include(joinpath(@__DIR__, "bits.jl"))
quiet(f) = Base.CoreLogging.with_logger(f, Base.CoreLogging.NullLogger())
totals(sim) = sum(w -> collect(w.totals), latest(sim).status.writers) .+ sum(w -> collect(w.totals), termination(sim).residue; init = 0)
named(sim) = [k => n for (k, n) in zip(keys(NO_COUNTS), totals(sim)) if n > 0]
quiet() do
    # steps of 1 s over a sawtooth of period 1/8: every step spends the budget
    sim = Simulation(Sawtooth(8.0); h_max = 1, localization_budget = 2); init!(sim); run!(sim; t_end = 50)
    println("50 steps, each past the localization budget: ", named(sim))
    # every step at the floor
    lag = Simulation(FirstOrderLag(τ = 1e-5); h_max = 1//10, h_min = 1//100, algorithm = BS3(reltol = 1e-9, abstol = 1e-12)); init!(lag, set(u = 1.0))
    try run!(lag; t_end = 0.2) catch err; println("  threw ", nameof(typeof(err.cause))); end
    println("20 steps at the floor: ", named(lag))
    # the relay of the design notes: t* every 1/8 s, h_max = 1 s
    for every in (0.6, 0.1, 0.02)
        saw8 = Simulation(Sawtooth(1 / every); h_max = 1, h_min = 1//10^6, algorithm = BS3(), localization_budget = 10^6); init!(saw8)
        n = step!(saw8; t_until = 10.0); s = status_series(saw8)
        println("a t* every $every s: steps $n, boundaries $(length(s.t) - 1), end $(saw8.model.exec.clock.t)")
    end
    # a recording of BS3 replayed on a model with another parameter
    rig(τ) = Group((; f = FirstOrderLag(τ = τ)); input_wires = ("in" => "f/u",))
    dep(τ) = Deployment(rig(τ); h_max = 1//2, h_min = 1//10^6, algorithm = BS3())
    live = Simulation(dep(0.3)); init!(live, set(u = (in = 0.0,)); land_at = 0:1:5)
    for k in 1:12; stage!(live, "in" => Float64(isodd(k))); step!(live; steps = 3, t_end = 7.3); end
    run!(live; t_end = 7.3); trc = trace(live)
    what = Simulation(dep(0.05)); replay!(what, trc); run!(what); re = trace(what)
    late = [re.batches[i].t - trc.batches[i].t for i in 1:min(length(re.batches), length(trc.batches))]
    println("modified replay: ended at $(what.model.exec.clock.t), $(lifecycle(what)), mode $(mode(what)), batches $(length(re.batches)) of $(length(trc.batches)), latest by $(maximum(late)) s, earliest $(minimum(late))")
end
