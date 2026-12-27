# The settled behaviours that no bit comparison shows, one line each. From the repo's root:
#   TREE=$PWD JULIA_LOAD_PATH="@:@stdlib" julia --startup-file=no --project=test <this file>
include(joinpath(@__DIR__, "bits.jl"))
check(name, ok) = println(ok === true ? "ok    " : "FAIL  ", name, ok === true ? "" : "  got $ok")
quiet(f) = Base.CoreLogging.with_logger(f, Base.CoreLogging.NullLogger())
refusal(f) = try f(); :none catch err; err isa DiagnosticError ? (d = err.carried isa Vector ? first(err.carried) : err.carried; (nameof(typeof(d)), hasproperty(d, :parameter) ? d.parameter : hasproperty(d, :argument) ? d.argument : nothing)) : nameof(typeof(err)) end
count_of(sim, K) = sum(w -> w.totals[nameof(K)], (publish!(sim); latest(sim)).status.writers)
quiet() do
    check("h_max required", refusal(() -> Deployment(Integrator(; x0 = 0.0))) == (:DeploymentInvalid, :h_max))
    check("both tolerances refused", refusal(() -> Deployment(Integrator(; x0 = 0.0); h_max = 1, localization_reltol = 1e-6, localization_abstol = 1e-6)) == (:DeploymentInvalid, :localization_abstol))
    ticks = saw(1//10)
    check("Δt_base too fine", refusal(() -> Deployment(saw(1); h_max = 1, Δt_base = 1//(6 * 10^18))) == (:DeploymentInvalid, :Δt_base))
    check("h_max too fine", refusal(() -> Deployment(saw(10); h_max = 1//typemax(Int))) == (:DeploymentInvalid, :h_max))
    near = Simulation(ticks; h_max = 1//10); init!(near, land_at = [k * 0.1 for k in 1:600])
    check("land_at at k*0.1 adds no step", step!(near; t_until = 60.0) == 600)
    late = Simulation(ticks; h_max = 1//10); init!(late)
    check("t_until = 3*0.1 halts at the tick 0.3", (step!(late; t_until = 3 * 0.1), late.model.exec.clock.t) == (3, 0.3))
    check("t_until before the clock refused", refusal(() -> step!(late; t_until = 0.1)) == (:ArgumentInvalid, :t_until))
    check("t_until at the clock takes none", step!(late; t_until = 0.3) == 0)
    check("land_at refused", refusal(() -> init!(late; land_at = [1.0, NaN])) == (:ArgumentInvalid, :land_at))
    check("land_at of text refused", refusal(() -> init!(late; land_at = "ab")) == (:ArgumentInvalid, :land_at))
    # nothing due under BS3
    free = Simulation(Integrator(; x0 = 0.0); h_max = 1//2, h_min = 1//10^4, algorithm = BS3()); init!(free, set(u = 1.0))
    step!(free; steps = 5); check("adaptive with nothing due", free.model.exec.clock.t == 2.5)
    x = 1e15; far = Simulation(Integrator(; x0 = 0.0); h_max = 1//20); init!(far, set(u = 1.0); t0 = Int(x))
    err = try step!(far); nothing catch e; e end
    check("a tie is refused", err isa StepError && err.cause isa ClockLimit && err.cause.reason === :resolution && err.t_entry == x && lifecycle(far) === :errored)
    # ties of ticks, and a restore at the last clock before one
    tied = Simulation(ticks; h_max = 1//10); init!(tied; t0 = Int(x)); last_cp = checkpoint(tied); n = 0
    err = try while true; last_cp = checkpoint(tied); step!(tied); end catch e; e end
    back = Simulation(ticks; h_max = 1//10); restore!(back, last_cp)
    err2 = try step!(back); nothing catch e; e end
    check("a restore skips no tie", err isa StepError && err2 isa StepError && err.cause.instant == err2.cause.instant)
    # episodes: a chattering relay, budget 1 against many crossings
    for budget in (1, 100)
        sim = Simulation(stamps(1); h_max = 1//5, localization_budget = budget); init!(sim); run!(sim; t_end = 12)
        println("      ChatteringBudget over 12 s at budget $budget: ", sum(w -> w.totals[:chattering], latest(sim).status.writers) + sum(w -> w.totals[:chattering], termination(sim).residue; init = 0))
    end
    # a stop at a t*
    stop = Simulation(Group((; src = Sawtooth(1.0), s = Stamper(0.31)); local_wires = ("src/q" => "s/sig",)); h_max = 1//10); init!(stop)
    k = Int[]; m = stop.model
    struct_hook = @eval begin
        mutable struct AtTstar <: Rs.StepHooks; n::Int; end
        Rs.step_start!(::AtTstar) = false
        Rs.settled!(h::AtTstar) = (h.n += 1) == 4     # 0.1, 0.2, 0.3, t*
        AtTstar(0)
    end
    model = Model(stop.model.deployment); init!(model)
    hook = struct_hook; halted = false
    while !halted; halted = Base.invokelatest(step!, model, hook); end
    t = model.exec.clock.t
    state = checkpoint(model); twin = Model(model.deployment); restore!(twin, state); step!(model); step!(twin)
    check("a halt at a t* is checkpointed, restored and goes on", 0.3 < t < 0.4 && twin.exec.clock.t == model.exec.clock.t == 0.4 && twin.exec.xbuf == model.exec.xbuf)
    # allocations
    for (alg, kw) in ((RK4(), (;)), (Heun(), (;)), (BS3(), (; h_min = 1//10^6)))
        sim = Simulation(osc(1//50); h_max = 1//100, algorithm = alg, kw...); init!(sim, set(u = (in = 1.0,)); land_at = 0:7:1000, log_max = 64)
        step!(sim; steps = 1500); a = @allocated step!(sim; steps = 10); b = @allocated step!(sim; steps = 3010)
        mdl = Model(sim.model.deployment); init!(mdl, set(u = (in = 1.0,))); f(m, n) = (for _ in 1:n; step!(m); end); f(mdl, 1500); c = @allocated f(mdl, 3000)
        println("      ", alg, ": bytes of 10 steps $a, of 3010 steps $b, of 3000 bare steps $c")
    end
end
