# --- run lifecycle and termination (§12.6, §13.5, §13.6; increment 16) ----------
# The five-state machine behind `lifecycle(sim)`, the stop policy each advance
# declares and binds, partial advance, the §13.5 termination record and
# §13.6's abnormal entry.

# A monitored ramp: the trigger fires at the first boundary whose sweep sees the
# ramp at its level, and the stop request publishes it from that boundary on —
# the non-localized request.
ramp_request(level, reason) =
    Group((; src = Ramp(0.0), trig = Trigger(level), stop = StopRequest(reason = reason));
          local_wires = ("src/out" => "trig/sig", "trig/on" => "stop/u"))
monitored() = ramp_request(0.35, "ramp at level")

# Two monitored ramps, `a` first in build order.
two_ramps(level_a, level_b) =
    Group((; a = ramp_request(level_a, "a at level"), b = ramp_request(level_b, "b at level")))
two_ramps_swapped(level_a, level_b) =
    Group((; b = ramp_request(level_b, "b at level"), a = ramp_request(level_a, "a at level")))

# Two requests on one component, both holding from boundary zero: one path
# owns two roster entries (§13.5, D-316).
struct TwoFlags <: AbstractComponent end
x_init(::TwoFlags) = nothing
y_types(::TwoFlags) = (fa = StopFlag, fb = StopFlag)
y_state(::TwoFlags, _) = (fa = STOP_REQUESTED, fb = STOP_REQUESTED)
stop_reason(::TwoFlags) = "two"

# A root-input-fed trigger feeding a stop request: the boundary-zero stop's model.
armed() = Group((; c = Trigger(0.5), stop = StopRequest(reason = "input at level"));
                input_wires = ("in" => "c/sig",), local_wires = ("c/on" => "stop/u",))

# The hooked ramp beside a request that never holds: a requester
# honoured, or ignored, while only a control-plane stop can end the run.
hooked_requested(c) = Group((; run = hooked_ramp(c), r = requested(false, "never")))

# The pendulum's torque held by a discrete integrator, and the condition D-273's
# probe authored: a sampled model, where a resume from the stores alone ran one
# tick ahead on the discrete tier.
resume_pend() = Group((; ctl = DiscreteAccumulator(1.0), c = Pendulum());
                      local_wires = ("ctl/u" => "c/u",), input_wires = ("in" => "ctl/e",))
resume_condition() = combine(at("ctl", set(s = (acc = 4.0,))),
                             at("c", condition(Pendulum(); θ = 0.2)),
                             set(u = (in = 0.5,)))

# Heun with two call-outs: `at_checkpoint[]` runs where a door takes its trace
# header, after the model's door, and `at_restore[]` inside a restore's copy.
# Each takes no argument.
struct Rigged <: AbstractAlgorithm
    at_checkpoint::Base.RefValue{Any}
    at_restore::Base.RefValue{Any}
end
Rigged() = Rigged(Ref{Any}(Returns(nothing)), Ref{Any}(Returns(nothing)))
struct RiggedStepper{S<:RKStepper{Heun}} <: AbstractStepper
    inner::S
    rig::Rigged
end
bind_stepper(rig::Rigged, deployment::Deployment, executor::Executor) =
    RiggedStepper(bind_stepper(Heun(), deployment, executor), rig)
proposes(::Rigged) = false
propose(stepper::RiggedStepper) = propose(stepper.inner)
open_substep!(stepper::RiggedStepper, executor::Executor) = open_substep!(stepper.inner, executor)
attempt!(stepper::RiggedStepper, executor::Executor, h, attempt::Int) = attempt!(stepper.inner, executor, h, attempt)
start_point(stepper::RiggedStepper) = start_point(stepper.inner)
end_point(stepper::RiggedStepper) = end_point(stepper.inner)
reset_stepper!(stepper::RiggedStepper) = reset_stepper!(stepper.inner)
discontinuity!(stepper::RiggedStepper) = discontinuity!(stepper.inner)
checkpoint_stepper(stepper::RiggedStepper) =
    (stepper.rig.at_checkpoint[](); checkpoint_stepper(stepper.inner))
restore_stepper!(stepper::RiggedStepper, carried) =
    (stepper.rig.at_restore[](); restore_stepper!(stepper.inner, carried))

# Two functions, since Julia 1.13 miscompiles one past 10,000 basic blocks
# (llvm/llvm-project#138208).
function test_lifecycle()
    lifecycle_origins_and_bounds()
    lifecycle_states_and_gates()
    lifecycle_run_ends()
    lifecycle_advisories()
    lifecycle_stepping()
    lifecycle_throws()
    lifecycle_doors()
    lifecycle_spawned_runs()
end

function lifecycle_origins_and_bounds()
    @testset "an origin that is not finite or not exact is refused before any write, and no finite one for its size (§10.5, §14.5, Appendix C, D-457)" begin
        point = set(u = (ref = 0.0,))
        # `1e-4` and `big"0.1"` are floats whose exact values `Rational{Int}`
        # cannot hold, which it would rationalize.
        for bad in (NaN, Inf, -Inf, 1//0, -1//0, 1e34, big"1e400", π, 1e-4, big"0.1")
            model = Model(feedback_model(); h_max = 1//10)
            d = carried(@test_throws DiagnosticError{ArgumentInvalid} init!(model, point; t0 = bad))
            @test d.call === :init! && d.reason === :range && d.argument === :t0 && d.value === bad
            @test !model.consistent

            # A simulation at rest keeps its run, its clock and its state.
            sim = Simulation(feedback_model(); h_max = 1//10)
            init!(sim, point; t0 = 3.0)
            step!(sim)
            before = latest(sim)
            x_before = copy(sim.model.executor.xbuf)
            run_before = sim.run
            stage!(sim, "ref" => 1.0)
            d = carried(@test_throws DiagnosticError{ArgumentInvalid} init!(sim, point; t0 = bad))
            @test d.call === :init! && d.reason === :range && d.argument === :t0
            @test latest(sim) === before && lifecycle(sim) === :initialized
            @test sim.run === run_before
            @test staged_batch(harness(sim)) !== nothing
            @test sim.model.executor.clock.t₀ == 3.0 && sim.model.executor.xbuf == x_before

            # A fresh simulation stays unopened, its trace unreadable as before.
            fresh = Simulation(feedback_model(); h_max = 1//10)
            @test_throws DiagnosticError{ArgumentInvalid} init!(fresh, point; t0 = bad)
            @test lifecycle(fresh) === :built && latest(fresh) === nothing
        end
        # The largest power of ten that `Int` holds is an origin like any other,
        # though its clock resolves no step.
        sim = Simulation(feedback_model(); h_max = 1//10)
        for t0 in (1e14, 1e18)
            init!(sim, point; t0)
            @test checkpoint(sim).state.t₀ == t0
        end
        # An integer past `Int` is refused.
        model = Model(feedback_model(); h_max = 1//10)
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} init!(model, point; t0 = big(2)^70))
        @test d.argument === :t0 && d.reason === :range
    end

    @testset "an origin that is an integer or a rational of any integer type, or a float, is held at its exact value (§14.5, D-457, D-459)" begin
        # `Bool` is an integer to Julia, so `true` is one second.
        point = set(u = (ref = 0.0,))
        for (t0, origin) in ((Float16(0.1), 819//8192), (big(1)//3, 1//3),
                             (Int32(1)//Int32(3), 1//3), (true, 1//1))
            model = Model(feedback_model(); h_max = 1//10)
            init!(model, point; t0)
            @test model.executor.clock.t₀ === origin && model.executor.clock.t === Float64(origin)
        end
    end

    @testset "an origin from which the clock's integers cannot count to the first due instant is refused at every door, and at a restore (§12.6, §14.5, D-457, D-572, D-578)" begin
        # Eight steps to a base tick of 2^62 s, from an origin over the largest
        # `Int` denominator: the grid integers fit `Int128`, but the clocks of the
        # first span's steps would not, and the loop's arithmetic is unchecked.
        point = set()
        origin = 1//typemax(Int)
        wide(steps) = Model(Group((; c = TickCounter())); h_max = 2^62 ÷ steps, Δt_base = 2^62)
        model, sim = wide(8), Simulation(wide(8))
        problem = TrimProblem(; guess = (;), lower = (;), upper = (;), condition = _ -> point,
                              reads = reads(), residuals = _ -> (;), tolerances = (;))
        for (call, door) in ((:init!, () -> init!(model, point; t0 = origin)),
                             (:init!, () -> init!(sim, point; t0 = origin)),
                             (:trim!, () -> trim!(model, problem; t0 = origin)),
                             (:trim!, () -> trim!(sim, problem; t0 = origin)),
                             (:linearize, () -> linearize(model, taps(); about = point, t0 = origin)))
            d = carried(@test_throws DiagnosticError{ArgumentInvalid} door())
            @test d.call === call && d.reason === :range && d.argument === :t0 && d.value === origin
        end
        @test !model.consistent && lifecycle(sim) === :built
        # Half as many steps leave room for the span, and the origin is taken.
        roomy = wide(4)
        init!(roomy, point; t0 = origin)
        @test roomy.executor.clock.t₀ === origin && roomy.executor.clock.last_position == 1
        # A state built by hand carries the origin past `init!`'s door, and the
        # restore refuses it the same way, the target left `built`.
        init!(model, point)
        taken = checkpoint(model)
        forged(t, t₀) = ModelState{Float64}(taken.x, taken.s, taken.m, taken.table, taken.prior,
                                            taken.stepper, t, t₀, taken.deployment)
        target = wide(8)
        d = only(diagnostics(failure(() -> restore!(target, forged(Float64(origin), origin)))))
        @test d isa ArgumentInvalid && d.call === :restore! && d.reason === :range &&
              d.argument === :t0 && d.value === origin
        @test !target.consistent
        # So does a clock past every instant that the integers can count.
        ticking = Model(Group((; c = TickCounter())); h_max = 2, Δt_base = 1)
        init!(ticking)
        taken = checkpoint(ticking)
        d = only(diagnostics(failure(() -> restore!(ticking, forged(1e300, 0//1)))))
        @test d isa ArgumentInvalid && d.call === :restore! && d.argument === :t && d.value === 1e300
    end

    @testset "a state built by hand inside a span whose end the clock's integers cannot count is refused by every door that takes one, before any write (§10.5, §12.6, D-572, D-581)" begin
        # The last position is 1000 s, and the last due instant 999 s.
        for method in ((; algorithm = RK4()), (; algorithm = BS3(), h_min = 1//10^6))
            sim = Simulation(long_period_rig(3); h_max = 1, Δt_base = 1, method...)
            init!(sim; log_signals = false, log_status = false)
            @test sim.model.executor.clock.last_position == 1000
            step!(sim)
            (; state, boundary, land_at, last_drain), trc, run = checkpoint(sim), trace(sim), sim.run
            covering = Trace(trc.header, trc.schemas, trc.batches, trc.end_times, trc.last_drain, 2000.0)
            forged(t) = ModelState(state.x, state.s, state.m, state.table, state.prior, state.stepper,
                                   t, state.t₀, state.deployment)
            model = Model(sim.model.deployment)
            restore!(model, forged(999.0))
            @test model.executor.clock.t === 999.0 && failure(() -> step!(model)) isa StepError{ClockLimit}
            model = Model(sim.model.deployment)
            for t in (nextfloat(999.0), 999.5, 1000.0)
                for (call, door) in ((:restore!, () -> restore!(model, forged(t))),
                                     (:restore!, () -> restore!(sim, forged(t))),
                                     (:replay!, () -> replay!(sim, covering;
                                                              from = Checkpoint(forged(t), boundary, land_at, last_drain))))
                    d = only(carried_diagnostics(failure(door)))
                    @test d isa ArgumentInvalid && d.call === call && d.reason === :range &&
                          d.argument === :t && d.value === t
                end
            end
            @test !model.consistent && sim.run === run && lifecycle(sim) === :initialized
        end
    end

    @testset "a keyword that names no value of its kind is refused as out of range before any write (§11.2, §12.6, §13.5)" begin
        point = set(u = (ref = 0.0,))
        big30 = big(10)^30
        fresh() = (sim = Simulation(feedback_model(); h_max = 1//10); init!(sim, point); step!(sim);
                   stage!(sim, "ref" => 1.0); sim)
        recorded = fresh()
        run!(recorded; t_end = 0.3)
        trc = trace(recorded)
        # Each refusal names the keyword, and the run, the latest snapshot and the
        # staged batch stand.
        function refused(sim, argument, f)
            before, run_before = latest(sim), sim.run
            staged = staged_batch(harness(sim))
            ds = carried_diagnostics(failure(f))
            @test length(ds) == 1 && ds[1] isa ArgumentInvalid && ds[1].reason === :range
            @test ds[1].argument === argument
            @test latest(sim) === before && sim.run === run_before && lifecycle(sim) === :initialized
            @test staged_batch(harness(sim)) === staged
        end
        sim = fresh()
        for t_end in (-1.0, -Inf, "1.0")
            refused(sim, :t_end, () -> run!(sim; t_end))
            refused(sim, :t_end, () -> step!(sim; t_end))
        end
        for t_plus in (NaN, 0.0, -1.0)
            refused(sim, :t_plus, () -> step!(sim; t_plus))
        end
        for t_until in (NaN, -1e300, 0.05)   # the last before the instant the simulation stands at
            refused(sim, :t_until, () -> step!(sim; t_until))
        end
        for steps in (0, -1, 1.5, -big(2)^70)
            refused(sim, :steps, () -> step!(sim; steps))
        end
        refused(sim, :ignore_stop_requests, () -> run!(sim; t_end = 0.3, ignore_stop_requests = :foo))
        refused(sim, :ignore_stop_requests, () -> step!(sim; ignore_stop_requests = "ctl"))
        refused(sim, :log_every, () -> init!(sim, point; log_every = big30))
        refused(sim, :log_max, () -> init!(sim, point; log_max = big30))
        refused(sim, :log_every, () -> overlay!(sim; log_every = big30))
        refused(sim, :log_max, () -> restore!(sim, checkpoint(sim); log_max = big30))
        # a `Bool` is no count
        refused(sim, :steps, () -> step!(sim; steps = true))
        refused(sim, :log_every, () -> init!(sim, point; log_every = true))
        refused(sim, :log_max, () -> init!(sim, point; log_max = true))
        # `replay!` refuses ahead of its restore, so the simulation keeps its own clock.
        rep = Simulation(recorded.model.deployment)
        init!(rep, point); step!(rep); stage!(rep, "ref" => 1.0)
        refused(rep, :log_max, () -> replay!(rep, trc; log_max = big30))
        @test latest(rep).t == 0.1
        # A count past `Int` is legal, and the bound ends it.
        sim = fresh()
        @test step!(sim; steps = big(2)^70, t_end = 0.3) == 2
        @test lifecycle(sim) === :stopped && termination(sim).source isa EndTimeReached
        # A bound at or before a far origin advances nothing, never a rounding failure.
        sim = Simulation(feedback_model(); h_max = 1//10)
        init!(sim, point; t0 = 1e14)
        run!(sim; t_end = 1.0)
        @test latest(sim).t === 1e14 && termination(sim).source isa EndTimeReached
    end

    @testset "a bound past what a count holds means until the clock's limit (§10.5, §12.6, §13.5, D-572)" begin
        # The clock's integers end this run after its thousandth step, and each call starts
        # past the first, where a sum with `typemax(Int)` would wrap.
        sim = Simulation(long_period_rig(); h_max = 1, Δt_base = 1)
        for advance in (() -> run!(sim; t_end = 1e300), () -> run!(sim; t_end = big"1e400"),
                        () -> run!(sim; t_end = 2.0^63), () -> run!(sim; t_end = big(2)^70),
                        () -> run!(sim; t_end = 1001), () -> step!(sim; t_plus = 1e300),
                        () -> step!(sim; t_plus = big"1e400"), () -> step!(sim; t_plus = 1000),
                        () -> step!(sim; t_until = 1e300), () -> step!(sim; t_until = big"1e400"),
                        () -> step!(sim; t_until = floatmax()), () -> step!(sim; steps = big(2)^70),
                        () -> step!(sim; steps = typemax(UInt128)),
                        () -> step!(sim; steps = typemax(Int)), () -> step!(sim; steps = 6))
            init!(sim; log_signals = false, log_status = false)
            @test step!(sim; steps = 995) == 995
            err = failure(advance)
            @test err isa StepError{ClockLimit} && err.cause.reason === :range
            @test sim.model.steps == 1000 && lifecycle(sim) === :errored
            sim = Simulation(sim.model.deployment)
        end
        # What is no number, and an infinite duration or instant, stay refused.
        init!(sim; log_signals = false, log_status = false)
        for (argument, advance) in ((:t_end, () -> run!(sim; t_end = NaN)),
                                    (:t_plus, () -> step!(sim; t_plus = Inf)),
                                    (:t_until, () -> step!(sim; t_until = Inf)))
            d = carried(@test_throws DiagnosticError{ArgumentInvalid} advance())
            @test d.argument === argument && sim.model.steps == 0
        end
    end
end

function lifecycle_states_and_gates()
    @testset "the five states, and the gates between them (§12.6)" begin
        sim = Simulation(feedback_model(); h_max = 1//50)
        @test lifecycle(sim) === :built
        @test termination(sim) === nothing && !closed(sim.run)
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} run!(sim; t_end = 1.0))
        @test d.op === :run! && d.status === :built
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} step!(sim; t_end = 1.0))
        @test d.op === :step!

        init!(sim, set(u = (ref = 0.0,)))
        @test lifecycle(sim) === :initialized
        init!(sim, set(u = (ref = 0.0,)))  # a warm restart from initialized is legal
        run!(sim; t_end = 1.0)
        @test lifecycle(sim) === :stopped && closed(sim.run)
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} run!(sim; t_end = 1.0))
        @test d.op === :run! && d.status === :stopped
        @test d.legal == [:initialized]               # §12.6: the advance entries' one state
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} step!(sim; t_end = 1.0))
        @test d.op === :step! && d.status === :stopped
        init!(sim, set(u = (ref = 0.0,)))  # the supported cycle reopens it
        @test lifecycle(sim) === :initialized
        @test termination(sim) === nothing && !closed(sim.run)   # a fresh run, not a cleared one
    end

    @testset "the placeholder run, and the object each door replaces (§12.6, D-255, D-261, D-527)" begin
        # Every accessor has a run to read before the first `init!`: the
        # placeholder carries an empty log, no trace, no feed and no
        # termination, and its `opened` says it never started. The origin, the
        # policy and the mode are not fields of it (D-260), and neither is any
        # configuration (D-261). Its counter and its
        # `land_at` instants are (D-317).
        @test fieldnames(Run) === (:log, :trace, :land_at, :feed, :termination, :boundary, :last_drain, :opened)
        sim = Simulation(feedback_model(); h_max = 1//50)
        placeholder = sim.run
        @test !(@atomic placeholder.opened)
        @test mode(sim) === :live && placeholder.feed === nothing && !closed(placeholder)
        @test isempty(series(sim, reads()).t) && termination(sim) === nothing
        @test placeholder.trace === nothing
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} trace(sim))
        @test d.op === :trace && d.status === :built

        # `init!` allocates a fresh run rather than clearing this one (§12.6), and
        # the loop's tail writes the termination onto the run it ran.
        init!(sim, set(u = (ref = 0.0,)))
        run = sim.run
        @test run !== placeholder && run.feed === nothing && !closed(run) && (@atomic run.opened)
        run!(sim; t_end = 0.1)
        @test sim.run === run && closed(run) && (@atomic run.opened)   # opened stays set
        @test termination(sim) === run.termination

        # Recording is per run (D-261): the door's keyword configures the run it
        # builds and the next door may declare otherwise.
        init!(sim, set(u = (ref = 0.0,)); trace = false)
        @test sim.run.trace === nothing
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} trace(sim))
        @test d.call === :trace && d.reason === :disabled
        init!(sim, set(u = (ref = 0.0,)))
        @test sim.run.trace !== nothing && trace(sim).last_drain === nothing
    end

    @testset "the freeze is the lifecycle's :running — init! and run! refuse it too (§12.6)" begin
        # Both ends of the run are test-controlled: the spin below waits for its
        # start, and the run cannot reach *its* end until the input arming its
        # stop request is staged,
        # so the mid-run probes race nothing — no step count and no JIT warming
        # stand between them. `t_end` is a loud safety net rather than the run's
        # expected end — 30M steps, twenty times what the probes' own compilation
        # costs — and reaching it fails the source assertion instead of hanging.
        sim = Simulation(armed(); h_max = 1//100)
        total = set(u = (in = 0.0,))           # below the trigger: the run holds
        attach!(sim, TailProbe(), NoClaim())   # a rostered device makes the loop yield every
                                               # 1 ms (§12.2), so the spin gets its turn on one thread
        init!(sim, total)
        task = Threads.@spawn run!(sim; t_end = 3.0e5)
        while lifecycle(sim) !== :running && !istaskdone(task)   # a missed start fails below, never hangs
            yield()
        end
        init_diagnostic = carried(@test_throws DiagnosticError{ServiceLifecycle} init!(
            sim, total))
        run_diagnostic = carried(@test_throws DiagnosticError{ServiceLifecycle} run!(sim; t_end = 2.0))
        stage!(sim, "in" => 1.0)                         # now, and only now, may the run end:
        wait(task)                                          # the next drain arms the trigger (§12.6)
        @test init_diagnostic.op === :init! &&
              init_diagnostic.status === :running
        @test run_diagnostic.op === :run! &&
              run_diagnostic.status === :running
        @test lifecycle(sim) === :stopped
        @test termination(sim).source === ModelRequestedStop("stop", :y, "input at level")
    end

    @testset "a simulation's `signal`, `state`, `gather` and `modes` are refused while it runs, and admitted in every other state (§11.3, §12.6, D-488)" begin
        # The four reads through a source, at a primitive `c` and its port `name`.
        four_reads(source, name) = (signal(source, "c", name), state(source, "c"),
                              gather(source, get_output("c", name)), modes(source, "c"))
        # The run holds until the input arming its stop request is staged, as in
        # the freeze's testset above, so the reads made while it runs race nothing.
        sim = Simulation(armed(); h_max = 1//100)
        @test lifecycle(sim) === :built && four_reads(sim, :on) == four_reads(sim.model, :on)
        attach!(sim, TailProbe(), NoClaim())   # the loop yields every 1 ms (§12.2)
        init!(sim, set(u = (in = 0.0,)))
        @test lifecycle(sim) === :initialized && four_reads(sim, :on) == (false, nothing, false, (state = ARMED, count = 0))
        task = Threads.@spawn run!(sim; t_end = 3.0e5)
        while lifecycle(sim) !== :running && !istaskdone(task)   # a missed start fails below, never hangs
            yield()
        end
        refusals = [failure(read) for read in (() -> signal(sim, "c", :on), () -> state(sim, "c"),
                                               () -> gather(sim, get_output("c", :on)), () -> modes(sim, "c"))]
        stage!(sim, "in" => 1.0)
        wait(task)
        @test all(err -> err isa DiagnosticError{ServiceLifecycle}, refusals)
        @test [(diagnostic(err).op, diagnostic(err).status) for err in refusals] ==
              [(:signal, :running), (:state, :running), (:gather, :running), (:modes, :running)]
        @test diagnostic(first(refusals)).legal == [:built, :initialized, :stopped, :errored]
        @test lifecycle(sim) === :stopped && four_reads(sim, :on) == four_reads(sim.model, :on)
        # A post-mortem read is admitted, and reads what the throw left.
        crashed = Simulation(fed(Exploder(), "arm"); h_max = 1//10)
        init!(crashed, set(u = (in = false,)))
        stage!(crashed, "in" => true)
        @test_throws StepError run!(crashed; t_end = 5.0)
        @test lifecycle(crashed) === :errored && isequal(four_reads(crashed, :q), four_reads(crashed.model, :q))
    end

    @testset "`lifecycle(sim)` is derived from the running flag, the run's `opened` and `termination`, and the model's `consistent` (§12.6, D-317, D-527)" begin
        sim = Simulation(feedback_model(); h_max = 1//50)
        @test lifecycle(sim) === :built && !sim.model.consistent
        init!(sim, set(u = (ref = 0.0,)))
        @test lifecycle(sim) === :initialized && sim.model.consistent
        @test !closed(sim.run)
        run!(sim; t_end = 0.1)
        @test lifecycle(sim) === :stopped && sim.model.consistent
        @test closed(sim.run)
        init!(sim, set(u = (ref = 0.0,)))
        @test step!(sim; steps = 2) == 2
        @test lifecycle(sim) === :initialized && sim.model.consistent
        @test !closed(sim.run) && !sim.control.running

        # A throw inside a step leaves the model inconsistent, which reads errored.
        tripped = Simulation(fed(Tripwire(0.05), "arm"); h_max = 1//10)
        init!(tripped, set(u = (in = true,)))
        @test failure(() -> run!(tripped; t_end = 5.0)) isa StepError{Tripped}
        @test lifecycle(tripped) === :errored && !tripped.model.consistent
        @test !tripped.control.running
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} init!(tripped))
        @test d.op === :init! && d.status === :errored
    end

    @testset "a `Simulation` claims its `Model`, and refuses a consistent one (§9.2, §12.6, D-318, D-527)" begin
        deployment = Deployment(build(feedback_model()); h_max = 1//50)
        model = Model(deployment)
        @test model.claimed === false
        sim = Simulation(model)
        @test model.claimed === true && sim.model === model
        # A claimed model is never shared: a second simulation over it is refused.
        d = only(diagnostics(failure(() -> Simulation(model))))
        @test d isa ArgumentInvalid && d.call === :Simulation
        @test d.reason === :claimed && d.argument === :model
        # A model initialized standalone is consistent, so no simulation takes
        # it, and the refusal leaves it unclaimed (D-527).
        standalone = Model(deployment)
        init!(standalone, set(u = (ref = 0.0,)))
        d = only(diagnostics(failure(() -> Simulation(standalone))))
        @test d isa ArgumentInvalid && d.reason === :consistent
        @test d.argument === :model && d.value === nothing
        @test standalone.claimed === false
        # The sugar form materializes a fresh model and claims it.
        composed = Simulation(deployment)
        @test lifecycle(composed) === :built && composed.model.claimed === true
        # A claimed model's doors are its simulation's: each direct call is
        # refused on its own call, and the simulation stays `built`.
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} init!(model, set(u = (ref = 0.0,))))
        @test d.reason === :claimed && d.call === :init! && lifecycle(sim) === :built
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} init!(model))   # the claim before the condition
        @test d.reason === :claimed && d.call === :init!
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} step!(model))
        @test d.reason === :claimed && d.call === :step! && lifecycle(sim) === :built
        plan = resolve_condition(set(u = (ref = 0.0,)), model.deployment.build)
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} apply!(model, plan))
        @test d.reason === :claimed && d.call === :apply! && lifecycle(sim) === :built
        other = Simulation(deployment)
        init!(other, set(u = (ref = 0.0,)))
        cp = checkpoint(other)
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} restore!(model, cp.state))
        @test d.reason === :claimed && d.call === :restore! && lifecycle(sim) === :built
        # The simulation's own doors pass the gate.
        init!(sim, set(u = (ref = 0.0,)))
        run!(sim; t_end = 0.1)
        @test lifecycle(sim) === :stopped && sim.model.steps == 5
        # A standalone model, claimed by nobody, keeps every door.
        unclaimed = Model(deployment)
        init!(unclaimed, set(u = (ref = 0.0,)))
        steps!(unclaimed, 2)
        @test unclaimed.consistent && unclaimed.executor.clock.t == 0.04
    end
end

function lifecycle_run_ends()
    @testset "t_end is the advance's own bound, validated per call (§13.5)" begin
        sim = Simulation(feedback_model(); h_max = 1//50)
        init!(sim, set(u = (ref = 0.0,)))
        run!(sim; t_end = 1.0)                           # this advance's bound
        record = termination(sim)
        @test record isa TerminationRecord && record.t isa Float64   # the nominal scalar (§9.4, D-203, D-317)
        @test record.source === EndTimeReached() && record.t == 1.0
        @test isempty(record.residue)                         # a quiet tail contributes no record
        @test sim.model.steps == 50

        # §12.4: the run ends at `t_end` itself, a bound between two steps'
        # ends cutting the last one. A bound at or before the origin advances
        # nothing, and at a large clock one typed on the grid is met by the
        # step that ends there, with no sliver after it.
        init!(sim, set(u = (ref = 0.0,)))
        run!(sim; t_end = 0.99)
        @test termination(sim).t === 0.99 && sim.model.steps == 50
        init!(sim, set(u = (ref = 0.0,)); t0 = 10.0)
        run!(sim; t_end = 12.0)
        @test termination(sim).t == 12.0 && sim.model.steps == 100
        init!(sim, set(u = (ref = 0.0,)); t0 = 10.0)
        run!(sim; t_end = 5.0)
        @test termination(sim).source === EndTimeReached() && sim.model.steps == 0
        late = Simulation(feedback_model(); h_max = 1//50)   # the advance below carries the bound:
                                                        # one before `t0` advances nothing
        init!(late, set(u = (ref = 0.0,)); t0 = 86400.0)
        @test step!(late; t_plus = 1.0) == 50
        run!(late; t_end = 86402.0)
        @test termination(late).t == 86402.0 && late.model.steps == 100
        # A duration inside the clock's round-off still runs a step.
        brief = Simulation(feedback_model(); h_max = 1//10)
        init!(brief, set(u = (ref = 0.0,)); t0 = 100)
        @test step!(brief; t_plus = 1e-14) == 1 && brief.model.steps == 1

        # An origin far from zero and a bound near it: from the float `t0 = -0.3`
        # the third step's end is the float nearest `-0.3 + 3//10`, about `1.1e-17`
        # (D-456, D-457), where `-3//10` would give `0.0`. That time
        # as the bound takes three steps, not 4; so does a `t_plus` of three steps,
        # and the next `t_plus` counts from there.
        shifted = Simulation(feedback_model(); h_max = 1//10)
        init!(shifted, set(u = (ref = 0.0,)); t0 = -0.3)
        step!(shifted; steps = 3)
        t_three = shifted.model.executor.clock.t
        init!(shifted, set(u = (ref = 0.0,)); t0 = -0.3)
        run!(shifted; t_end = t_three)
        @test termination(shifted).t == t_three && shifted.model.steps == 3
        init!(shifted, set(u = (ref = 0.0,)); t0 = -0.3)
        @test step!(shifted; t_plus = Float64(3 * shifted.model.deployment.h_max)) == 3
        @test shifted.model.executor.clock.t == t_three
        @test step!(shifted; t_plus = 0.3) == 3
        # A `Dual` model's clock is a `Dual`, from the same origin (D-260, D-317).
        dual_model = Model(feedback_model(), D8; h_max = 1//10)
        init!(dual_model, set(u = (ref = D8(0.0),)); t0 = -0.3)
        steps!(dual_model, 3)
        @test dual_model.executor.clock.t isa D8

        # The slack against the float grid `t₀ + k * h`, whose round-off it
        # covers: a typed instant and the clock nearest its exact value reach
        # each other, and no clock reaches the midpoint of the step after it.
        # The origins take both signs, and `k` runs through zero's
        # neighborhood where the origin is negative.
        grid = [(t₀, Float64(Rational{BigInt}(t₀) + k * h), t₀ + k * Float64(h), Float64(h))
                for h in (1//1000, 1//50, 1//10, 1//4, 1//3)
                for t₀ in (-86400.0, -1000.0, -3.0, -1.3, -0.7, -0.3, 0.0, 0.3, 1.3, 86400.0)
                for k in unique(vcat(0:100, max(0, round(Int, -t₀ / h)) .+ (-100:100))) if k ≥ 0]
        @test all(Redstone._reached(t, typed, t₀) && Redstone._reached(typed, t, t₀) for (t₀, t, typed, _) in grid)
        @test !any(Redstone._reached(t, typed + h / 2, t₀) for (t₀, t, typed, h) in grid)

        init!(sim, set(u = (ref = 0.0,)))
        run!(sim; t_end = 0.5)                           # this advance only
        @test termination(sim).t == 0.5
        init!(sim, set(u = (ref = 0.0,)))
        run!(sim; t_end = 1.0)                           # a different bound, no rebuild (§12.6)
        @test termination(sim).t == 1.0

        # `Inf` is the default and a value (Appendix B): an advance bounded by its
        # stop request alone, and one advance's `Inf` after another's finite bound.
        unbound = Simulation(monitored(); h_max = 1//10)
        init!(unbound)
        run!(unbound)
        @test termination(unbound).source === ModelRequestedStop("stop", :y, "ramp at level")
        lifted = Simulation(monitored(); h_max = 1//10)
        init!(lifted)
        run!(lifted; t_end = 0.2)
        @test termination(lifted).source === EndTimeReached() && termination(lifted).t == 0.2
        init!(lifted)
        run!(lifted; t_end = Inf)
        @test termination(lifted).t == Float64(4 * lifted.model.deployment.h_max)
        unbound = Simulation(feedback_model(); h_max = 1//50)
        init!(unbound, set(u = (ref = 0.0,)))
        # The bound is validated identically at the two binding sites: the same
        # payload — argument, reason and offending value — with the naming call the
        # one field that differs (§13.5, D-255, D-249).
        run_diagnostic = carried(@test_throws DiagnosticError{ArgumentInvalid} run!(unbound; t_end = -1.0))
        step_diagnostic = carried(@test_throws DiagnosticError{ArgumentInvalid} step!(unbound; t_end = -1.0))
        @test run_diagnostic.argument == step_diagnostic.argument == :t_end
        @test run_diagnostic.reason == step_diagnostic.reason == :range
        @test run_diagnostic.value == step_diagnostic.value == -1.0
        @test run_diagnostic.call === :run! && step_diagnostic.call === :step!
    end

    @testset "ignore_stop_requests names requester paths, validated at both sites (§13.5, D-316)" begin
        sim = Simulation(two_ramps(0.15, 0.35); h_max = 1//10)
        init!(sim)
        given = ("a/stop", "nope")                  # one requester, one path naming none
        run_err = failure(() -> run!(sim; t_end = 1.0, ignore_stop_requests = given))
        step_err = failure(() -> step!(sim; ignore_stop_requests = given))
        run_diagnostic, step_diagnostic = only(diagnostics(run_err)), only(diagnostics(step_err))
        @test run_err isa DiagnosticError && run_diagnostic isa StopRequestInvalid
        # identical at both sites: the path, and the roster's paths in roster order
        @test run_diagnostic.path == step_diagnostic.path == "nope"
        @test run_diagnostic.candidates == step_diagnostic.candidates == ["a/stop", "b/stop"]
        # The binding site is the one payload field that differs (§13.5, D-249).
        @test run_diagnostic.site === :run! && step_diagnostic.site === :step!
        # Collected over the given paths: an assembly's path names no requester.
        err = failure(() -> run!(sim; t_end = 1.0, ignore_stop_requests = ("nope", "a", "b/stop")))
        @test [d.path for d in diagnostics(err)] == ["nope", "a"]
        # One advance is one call, and the bound refuses first: `_t_bound` is
        # fail-fast and runs ahead of the paths, so a call naming both a bad bound
        # and a bad path is refused for the bound (§13.5, D-229).
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} run!(sim; t_end = -1.0,
                                                                       ignore_stop_requests = ("nope",)))
        @test d.argument === :t_end && d.call === :run!

        @test lifecycle(sim) === :initialized            # a rejected advance bound nothing
    end

    @testset "a request stops the run by default, and the record names the requester (§13.5, D-316)" begin
        sim = Simulation(monitored(); h_max = 1//10)
        init!(sim)
        run!(sim; t_end = 5.0)
        record = termination(sim)
        # kind + payload, one typed value (D-203)
        @test record.source === ModelRequestedStop("stop", :y, "ramp at level")
        @test record.t == Float64(4 * sim.model.deployment.h_max)                # the sweep at boundary 4 saw 0.4 ≥ 0.35
        @test sim.model.steps == 4                       # the run ended there, not at t_end
        # that snapshot is the final one
        @test latest(sim).t === record.t
    end

    @testset "an authored condition already terminal ends the run at t₀, integrating nothing (§13.5)" begin
        sim = Simulation(armed(); h_max = 1//10)
        init!(sim, set(u = (in = 1.0,)))        # holds in the authored state:
        #                                                boundary zero derives the firing (§10.6)
        run!(sim; t_end = 5.0)
        record = termination(sim)
        @test record.source === ModelRequestedStop("stop", :y, "input at level") && record.t == 0.0
        @test sim.model.steps == 0             # zero steps: the check precedes the first step
    end

    @testset "a request outranks a `t_end` or a control stop met at its boundary (§13.5, D-268)" begin
        sim = Simulation(monitored(); h_max = 1//10)
        init!(sim)
        run!(sim; t_end = 0.4)                           # the request first holds at 0.4
        @test termination(sim).source === ModelRequestedStop("stop", :y, "ramp at level")
        sim = Simulation(monitored(); h_max = 1//10)
        init!(sim)
        run!(sim; t_end = 0.4, ignore_stop_requests = :all)
        @test termination(sim).source === EndTimeReached()

        # An advance's entry reads the snapshot before the step's end reads the stop word.
        sim = Simulation(armed(); h_max = 1//10)
        init!(sim, set(u = (in = 1.0,)))
        stop!(sim)
        step!(sim)
        @test termination(sim).source === ModelRequestedStop("stop", :y, "input at level")
        sim = Simulation(armed(); h_max = 1//10)
        init!(sim, set(u = (in = 1.0,)))
        stop!(sim)
        step!(sim; ignore_stop_requests = :all)
        @test termination(sim).source === ControlRequestedStop(:code)
    end

    @testset "a localized stop ends the run at t*, the crossing state final (§13.5, §10.4)" begin
        sim = Simulation(overloaded(); h_max = 1//10)
        init!(sim)
        run!(sim; t_end = 5.0)
        record = termination(sim)
        @test record.source === ModelRequestedStop("stop", :y, "overload tripped")
        @test record.t ≈ 0.315 atol = 1e-6                    # the analytic crossing, not a planned end
        @test record.t == sim.model.executor.clock.t                         # the step's remainder was abandoned
        @test latest(sim).t === record.t
        cells = logged_cells(sim)                        # the log's terminal endpoint is the t* boundary
        @test cells.t[end] === latest(sim).t &&
              cells.boundary[end] == latest(sim).boundary
        @test cells_at(cells, length(cells.t)) == gather(latest(sim), every_cell(sim))
    end

    @testset "ignore_stop_requests binds per advance, like t_end (§13.5, D-316)" begin
        sim = Simulation(monitored(); h_max = 1//10)
        init!(sim)
        run!(sim; ignore_stop_requests = ("stop",), t_end = 1.0)
        @test termination(sim).source === EndTimeReached() && termination(sim).t == 1.0
        init!(sim)
        run!(sim; t_end = 1.0)                           # every request honoured: the default
        @test termination(sim).source isa ModelRequestedStop
    end

    @testset "the override is per requester, or all (§13.5, D-316)" begin
        # `a` holds from boundary 2, `b` from boundary 4.
        sim = Simulation(two_ramps(0.15, 0.35); h_max = 1//10)
        init!(sim)
        run!(sim; t_end = 1.0)
        @test termination(sim).source === ModelRequestedStop("a/stop", :y, "a at level")
        @test sim.model.steps == 2
        init!(sim)
        run!(sim; t_end = 1.0, ignore_stop_requests = ("a/stop",))
        @test termination(sim).source === ModelRequestedStop("b/stop", :y, "b at level")
        @test sim.model.steps == 4
        # the ignored request is still a cell in the snapshot
        @test signal(latest(sim), "a/stop") === STOP_REQUESTED
        init!(sim)
        run!(sim; t_end = 1.0, ignore_stop_requests = ("b/stop", "a/stop"))
        @test termination(sim).source === EndTimeReached() && termination(sim).t == 1.0
        @test termination(sim).policy.ignored == ["b/stop", "a/stop"]   # in the order given
        init!(sim)
        run!(sim; t_end = 1.0, ignore_stop_requests = :all)
        @test termination(sim).source === EndTimeReached() && termination(sim).t == 1.0
        @test termination(sim).policy.ignored == ["a/stop", "b/stop"]   # the roster, expanded
    end

    @testset "two requests at one boundary resolve to the first in build order (D-316)" begin
        sim = Simulation(two_ramps(0.35, 0.35); h_max = 1//10)
        init!(sim)
        run!(sim; t_end = 1.0)
        @test termination(sim).source === ModelRequestedStop("a/stop", :y, "a at level")
        @test sim.model.steps == 4
        @test signal(latest(sim), "b/stop") === STOP_REQUESTED     # both hold there
        # The declaration order swapped, the roster and the record follow it.
        swapped = Simulation(two_ramps_swapped(0.35, 0.35); h_max = 1//10)
        init!(swapped)
        run!(swapped; t_end = 1.0)
        @test [r.path for r in swapped.model.executor.act.layout.requesters] == ["b/stop", "a/stop"]
        @test termination(swapped).source === ModelRequestedStop("b/stop", :y, "b at level")
        @test swapped.model.steps == 4
    end

    @testset "two requests on one component share its path, named once (§13.5, D-316)" begin
        sim = Simulation(Group((; tf = TwoFlags())); h_max = 1//10)
        init!(sim)
        run!(sim; t_end = 0.5, ignore_stop_requests = :all)
        @test termination(sim).source === EndTimeReached()
        @test termination(sim).policy.ignored == ["tf"]                 # the path once, not per port
        init!(sim)
        run!(sim; t_end = 0.5, ignore_stop_requests = ("tf",))
        @test termination(sim).source === EndTimeReached() && termination(sim).t == 0.5
        @test signal(latest(sim), "tf", :fa) === STOP_REQUESTED &&
              signal(latest(sim), "tf", :fb) === STOP_REQUESTED
        init!(sim)
        d = only(diagnostics(failure(() -> run!(sim; t_end = 0.5, ignore_stop_requests = ("nope",)))))
        @test d isa StopRequestInvalid && d.candidates == ["tf"]
        run!(sim; t_end = 0.5)                          # the first port in roster order names it
        @test termination(sim).source === ModelRequestedStop("tf", :fa, "two")
        @test termination(sim).t == 0.0
    end

    @testset "a tick-detected request stops at the tick's own boundary (§6.3, D-316)" begin
        # Ignored, the run shows where the detector first holds: the third tick
        # at `Relative(3)`, 0.9 s, with the request already publishing there.
        free = Simulation(tick_alarmed(); h_max = 1//10, Δt_base = 1//10)
        init!(free)
        step!(free; steps = 12, ignore_stop_requests = :all)
        history = series(free, reads(alarm = get_output("counter", :alarm), stop = get_output("stop")))
        first_alarm = findfirst(history.alarm)
        @test history.t[first_alarm] === 0.9
        @test history.stop[first_alarm] === STOP_REQUESTED
        @test history.stop[first_alarm - 1] === NO_STOP
        # Honoured, the run ends at that boundary, not one later.
        sim = Simulation(tick_alarmed(); h_max = 1//10, Δt_base = 1//10)
        init!(sim)
        run!(sim; t_end = 5.0)
        record = termination(sim)
        @test record.source === ModelRequestedStop("stop", :y, "three ticks counted")
        @test record.t === history.t[first_alarm] && sim.model.steps == 9
    end

    @testset "the record carries the terminating advance's policy (§13.5, D-255)" begin
        sim = Simulation(monitored(); h_max = 1//10)
        init!(sim)
        run!(sim; t_end = 1.0, ignore_stop_requests = ("stop", "stop"))
        policy = termination(sim).policy
        # the advance that ended the run, its duplicates collapsed
        @test policy.t_end == 1.0 && policy.ignored == ["stop"]
        # A `step!` that stops carries its own policy, which is where
        # `EndTimeReached`'s bound is read off now that no constructor holds one.
        init!(sim)
        @test step!(sim; steps = 10, t_end = 0.3) == 3
        @test termination(sim).source === EndTimeReached()
        @test termination(sim).policy.t_end == 0.3 && isempty(termination(sim).policy.ignored)
        # A record's paths are its own, so a write there reaches no later run.
        push!(termination(sim).policy.ignored, "stop")
        init!(sim)
        run!(sim; t_end = 0.1)
        @test isempty(termination(sim).policy.ignored)
    end
end

function lifecycle_advisories()
    @testset "an unbounded run raises the advisory into the loop's cell (§13.5, §11.8)" begin
        # `t_end = Inf` with no honoured stop request is allowed and is the
        # interactive shape: nothing but a control-plane stop can end it, so the
        # loop says so once (D-255, D-316). The model stops itself from its own
        # RHS, `:code` the issuer. This one has no requester.
        comp = HookedRamp()
        sim = Simulation(hooked_ramp(comp); h_max = 1//10)
        comp.hook[] = () -> stop!(sim)
        init!(sim)
        run!(sim)
        @test termination(sim).source === ControlRequestedStop(:code)
        @test writer_status(latest(sim), "loop").totals.unbounded == 1
        advisory = only(d for status in status_series(sim).status
                          for d in writer_status(status, "loop").recent if d isa UnboundedRun)
        @test advisory.t_end == Inf && isempty(advisory.ignored)

        # A requester honoured bounds the run, though it never holds.
        comp_honoured = HookedRamp()
        honoured = Simulation(hooked_requested(comp_honoured); h_max = 1//10)
        comp_honoured.hook[] = () -> stop!(honoured)
        init!(honoured)
        run!(honoured)
        @test termination(honoured).source === ControlRequestedStop(:code)
        @test writer_status(latest(honoured), "loop").totals.unbounded == 0
        # Every requester ignored, the run is unbounded again, and the advisory
        # names what was ignored.
        comp_ignored = HookedRamp()
        all_ignored = Simulation(hooked_requested(comp_ignored); h_max = 1//10)
        comp_ignored.hook[] = () -> stop!(all_ignored)
        init!(all_ignored)
        run!(all_ignored; ignore_stop_requests = :all)
        @test writer_status(latest(all_ignored), "loop").totals.unbounded == 1
        advisory = only(d for status in status_series(all_ignored).status
                          for d in writer_status(status, "loop").recent if d isa UnboundedRun)
        @test advisory.t_end == Inf && advisory.ignored == ["r/stop"]

        # A bound of either kind is the advisory's absence.
        comp2 = HookedRamp()
        bounded = Simulation(hooked_ramp(comp2); h_max = 1//10)
        comp2.hook[] = () -> stop!(bounded)
        init!(bounded)
        run!(bounded; t_end = 5.0)
        @test writer_status(latest(bounded), "loop").totals.unbounded == 0

        # `step!` is bounded by its own count, so its defaults raise nothing.
        stepped = Simulation(monitored(); h_max = 1//10)
        init!(stepped)
        @test step!(stepped) == 1
        @test writer_status(latest(stepped), "loop").totals.unbounded == 0
    end

    @testset "the thread-budget check reports below the roster plus one (§12.2)" begin
        # The thread count is the check's argument, so the test drives it below
        # the machine's count: one device and the loop need two threads.
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        attach!(sim, Pad("p"), Enumerated())
        report_thread_budget!(sim.data_plane, 1)
        @test only(_take!(last(sim.data_plane.writers).diag).ring) == ThreadBudget(1, 1)
        report_thread_budget!(sim.data_plane, 2)
        @test _take!(last(sim.data_plane.writers).diag) === EMPTY_DIAG
        # A deviceless run occupies the loop's task alone, which any thread hosts.
        bare = Simulation(two_root_inputs(); h_max = 1//10)
        report_thread_budget!(bare.data_plane, 1)
        @test _take!(last(bare.data_plane.writers).diag) === EMPTY_DIAG
    end

    @testset "a run checks once, at its start, and the delta rides the first step's snapshot (§12.2, §11.8)" begin
        # One claimless probe per thread of the default pool, where the spawn puts
        # the loop too, makes the run tight on every layout.
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        for _ in 1:Threads.nthreads()
            attach!(sim, TailProbe(), NoClaim())
        end
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        wait(Threads.@spawn run!(sim; t_end = 0.5))
        records = [writer_status(status, "loop") for status in status_series(sim).status[2:end]]
        @test length(records) == 5                   # steps 1..5 after boundary zero
        @test all(record.totals.thread_budget == 1 for record in records)
        @test [length(record.recent) for record in records] == [1, 0, 0, 0, 0]
        @test only(records[1].recent) == ThreadBudget(Threads.nthreads(), Threads.nthreads())
    end

    @testset "the thread budget counts the loop's own thread where the loop is in the interactive pool (§12.2, D-593)" begin
        # The reports of a run of one step, on the task that `run_in_pool!` spawns.
        function budget_reports(run_in_pool!, devices)
            sim = Simulation(two_root_inputs(); h_max = 1//10)
            for _ in 1:devices
                attach!(sim, TailProbe(), NoClaim())
            end
            init!(sim, set(u = (a = 0.0, b = 0.0)))
            wait(run_in_pool!(sim))
            writer_status(latest(sim), "loop").recent
        end
        in_default(sim) = Threads.@spawn :default run!(sim; t_end = 0.1)
        in_interactive(sim) = Threads.@spawn :interactive run!(sim; t_end = 0.1)
        n = Threads.nthreads()
        own = Int(Threads.nthreads(:interactive) > 0)   # without interactive threads both spawn in one pool
        @test budget_reports(in_default, n) == [ThreadBudget(n, n)]
        @test budget_reports(in_interactive, n) == (own == 1 ? [] : [ThreadBudget(n, n)])
        # one device more is tight from either pool, however many interactive threads there are
        @test budget_reports(in_interactive, n + 1) == [ThreadBudget(n + own, n + 1)]
    end

    @testset "a deviceless run never warns of the thread budget (§12.2)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        run!(sim; t_end = 0.3)
        @test writer_status(latest(sim), "loop").totals.thread_budget == 0
    end
end

function lifecycle_stepping()
    @testset "step! advances whole steps and returns the count actually advanced (§12.6, D-580)" begin
        sim = Simulation(feedback_model(); h_max = 1//50)
        init!(sim, set(u = (ref = 0.0,)))
        @test step!(sim; t_end = 1.0) == 1               # the steps = 1 default
        @test step!(sim; steps = 4, t_end = 1.0) == 4
        @test step!(sim; t_plus = 0.5, t_end = 1.0) == 25   # the duration spelling
        @test lifecycle(sim) === :initialized            # between calls: ready to advance
        @test step!(sim; steps = 100, t_end = 1.0) == 20   # t_end truncates at step 50
        @test lifecycle(sim) === :stopped
        @test termination(sim).source === EndTimeReached()

        # A stepped trajectory is bit-identical to the same steps under run!.
        reference = Simulation(feedback_model(); h_max = 1//50)
        init!(reference, set(u = (ref = 0.0,)))
        run!(reference; t_end = 1.0)
        @test signal(sim, "plant", :y) === signal(reference, "plant", :y)
        @test state(sim, "plant").q === state(reference, "plant").q

        sim2 = Simulation(feedback_model(); h_max = 1//50)
        init!(sim2, set(u = (ref = 0.0,)))
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} step!(sim2; steps = 1, t_plus = 0.1))
        @test d.call === :step! && d.reason === :both_given
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} step!(sim2; steps = 0))
        @test d.call === :step! && d.argument === :steps && d.value == 0
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} step!(sim2; t_plus = 0.0))
        @test d.call === :step! && d.argument === :t_plus && d.value == 0.0
        # `step!` reads its own keywords before the policy: a call naming both a
        # bad pair and a bad path is refused for the pair.
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} step!(
            sim2; steps = 1, t_plus = 0.1, ignore_stop_requests = ("nope",)))
        @test d.call === :step! && d.reason === :both_given
        for pair in ((steps = 1, t_until = 0.1), (t_plus = 0.1, t_until = 0.1))
            d = carried(@test_throws DiagnosticError{ArgumentInvalid} step!(sim2; pair...))
            @test d.call === :step! && d.reason === :both_given
        end
    end

    @testset "`t_until` and `t_plus` halt at the first step's end at or past their instant, cut no step and keep the run open (§12.6, D-561, D-580)" begin
        point = set(u = (ref = 0.0,))
        sim = Simulation(feedback_model(); h_max = 1//10)
        init!(sim, point)
        # A typed instant an ulp past a step's end is reached there.
        @test 3 * 0.1 > 0.3
        @test step!(sim; t_until = 3 * 0.1) == 3 && latest(sim).t === 0.3
        # The clock itself advances nothing, typed an ulp to either side too.
        for t_until in (0.3, 3 * 0.1, prevfloat(0.3))
            @test step!(sim; t_until) == 0 && latest(sim).t === 0.3
        end
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} step!(sim; t_until = 0.3 - 1e-9))
        @test d.argument === :t_until && d.reason === :range && d.value == 0.3 - 1e-9
        @test step!(sim; t_until = 1//2) == 2 && latest(sim).t === 0.5
        # An instant between two steps' ends is passed, and so is a duration's.
        @test step!(sim; t_until = 0.75) == 3 && latest(sim).t === 0.8
        @test step!(sim; t_plus = 0.15) == 2 && latest(sim).t === 1.0
        @test lifecycle(sim) === :initialized
        @test step!(sim; t_until = 2.0, t_end = 1.2) == 2   # `t_end` still ends the run
        @test termination(sim).source === EndTimeReached()
        # No halt moved a step.
        whole = Simulation(feedback_model(); h_max = 1//10)
        init!(whole, point)
        run!(whole; t_end = 1.2)
        @test same_snapshots(logged_cells(sim), logged_cells(whole))
        # The call stops at the instant where a `land_at` cut a step there, and
        # that step counts twice.
        landed = Simulation(feedback_model(); h_max = 1//10)
        init!(landed, point; land_at = 0.25)
        @test step!(landed; t_until = 0.25) == 3 && latest(landed).t === 0.25
        @test step!(landed; steps = 2) == 2 && latest(landed).t === 0.4
    end

    @testset "the `land_at` instants come from the door: the keyword at `init!`, a checkpoint's unless the keyword replaces them, the run's own at `overlay!` and the recording's at `replay!` (§10.5, §12.6, §12.7, D-579)" begin
        deployed() = Simulation(feedback_model(); h_max = 1//10)
        point = set(u = (ref = 0.7,))
        # The run's instants, the header's, and the ends to 0.7 s that are no whole step's.
        function lands(sim, instants)
            @test sim.run.land_at == trace(sim).header.land_at == instants
            run!(sim; t_end = 0.7)
            times = series(sim, reads()).t
            @test filter(t -> !(t in 0:0.1:0.7), times) == filter(>(first(times)), instants)
        end
        sim = deployed()
        init!(sim, point; land_at = [0.25, 0.65])
        step!(sim; t_until = 0.3)
        cp, trc = checkpoint(sim), trace(sim)
        @test cp.land_at == [0.25, 0.65]
        overlay!(sim, set(u = (ref = 0.5,)))
        lands(sim, [0.25, 0.65])
        for (source, keyword, instants) in ((cp, (;), [0.25, 0.65]), (cp, (; land_at = 0.45), [0.45]),
                                            (cp, (; land_at = ()), []), (cp.state, (;), []),
                                            (cp.state, (; land_at = 0.45), [0.45]))
            restored = deployed()
            init!(restored, point; land_at = 0.05)      # the last run's never stay
            restore!(restored, source; keyword...)
            lands(restored, instants)
        end
        # A replay lands on the recording's, whatever its `from` carries, and so
        # does the live continuation in the same run.
        elsewhere = deployed()
        init!(elsewhere, point; land_at = 0.45)
        for from in (trc.header, checkpoint(elsewhere))
            replaying = deployed()
            replay!(replaying, trc; from)
            run!(replaying)
            @test series(replaying, reads()).t == [0.0, 0.1, 0.2, 0.25, 0.3] && mode(replaying) === :live
            lands(replaying, [0.25, 0.65])
        end
        # A run opened with none has none.
        init!(sim, point)
        lands(sim, [])
        # The doors whose instants are fixed take no keyword (§14.8).
        @test_throws MethodError replay!(deployed(), trc; land_at = 0.4)
        @test_throws MethodError overlay!(sim, set(); land_at = 0.4)
        problem = TrimProblem(; guess = (;), lower = (;), upper = (;), condition = _ -> point,
                              reads = reads(), residuals = _ -> (;), tolerances = (;))
        @test_throws MethodError trim!(sim, problem; land_at = 0.4)
    end

    @testset "`land_at` takes a finite real or any iterable of them, kept sorted and without repeats, and anything else is refused before any write (§10.5, §12.6, D-579)" begin
        sim = Simulation(feedback_model(); h_max = 1//10)
        point = set(u = (ref = 0.7,))
        for (given, kept) in ((0.25, [0.25]), (1//4, [0.25]), (3, [3.0]), (0:0.5:1, [0.0, 0.5, 1.0]),
                              ([0.5, 0.25, 0.5, 1//4], [0.25, 0.5]), ((0.5, 1), [0.5, 1.0]),
                              (Set([0.5]), [0.5]), ((k / 4 for k in 2:-1:1), [0.25, 0.5]),
                              ([0.5 0.25], [0.25, 0.5]), (fill(0.5), [0.5]),
                              ((), []), (Any[0.5, 1], [0.5, 1.0]), (-1.0, [-1.0]))
            init!(sim, point; land_at = given)
            @test sim.run.land_at isa Vector{Float64} && sim.run.land_at == kept
        end
        # The run's own copy, so the caller's vector stays the caller's.
        mine = [0.5, 0.25]
        init!(sim, point; land_at = mine)
        push!(mine, 9.0)
        @test mine == [0.5, 0.25, 9.0] && sim.run.land_at == [0.25, 0.5]

        cp, run = checkpoint(sim), sim.run
        for bad in (NaN, Inf, -Inf, [0.1, NaN], (0.1, Inf), "0.5", 'a', [0.1, "a"], :all, [0.1, nothing],
                    1.0 + 2.0im, [1.0 + 2.0im])
            for (call, door) in ((:init!, () -> init!(sim, point; land_at = bad)),
                                 (:restore!, () -> restore!(sim, cp; land_at = bad)),
                                 (:restore!, () -> restore!(sim, cp.state; land_at = bad)))
                d = carried(@test_throws DiagnosticError{ArgumentInvalid} door())
                @test d.call === call && d.argument === :land_at && d.reason === :range && d.value === bad
            end
        end
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} init!(sim, point; land_at = nothing))
        @test d.argument === :land_at && sim.run === run && lifecycle(sim) === :initialized
    end

    @testset "a checkpoint, a trace and a run each hold their own `land_at` instants, and a checkpoint's are checked as a keyword's are (§10.5, §12.6, §12.7, D-579)" begin
        point = set(u = (ref = 0.7,))
        sim, twin = (Simulation(feedback_model(); h_max = 1//10) for _ in 1:2)
        init!(sim, point; land_at = [0.25, 0.65])
        step!(sim)
        cp, trc = checkpoint(sim), trace(sim)
        for (instants, open!) in ((cp.land_at, () -> restore!(twin, cp)),
                                  (trc.header.land_at, () -> replay!(twin, trc)))
            open!()
            push!(instants, 0.45)
            @test sim.run.land_at == trace(sim).header.land_at == checkpoint(sim).land_at == [0.25, 0.65]
            @test twin.run.land_at == trace(twin).header.land_at == [0.25, 0.65]
        end
        # One built by hand, through each door that takes one.
        built(instants) = Checkpoint(trc.header.state, trc.header.boundary, instants, nothing)
        headed(header) = Trace(header, trc.schemas, trc.batches, trc.end_times, trc.last_drain, trc.last_boundary)
        for (call, open!) in ((:restore!, instants -> restore!(twin, built(instants))),
                              (:replay!, instants -> replay!(twin, headed(built(instants)))))
            open!([0.65, 0.25, 0.65])
            @test twin.run.land_at == [0.25, 0.65]
            run = twin.run
            for bad in ([0.25, NaN], [Inf])
                d = carried(@test_throws DiagnosticError{ArgumentInvalid} open!(bad))
                @test d.call === call && d.argument === :land_at && d.reason === :range && d.value === bad
                @test twin.run === run && lifecycle(twin) === :initialized
            end
        end
    end

    @testset "a spent firing budget's episode is its event's, outlives a call of `step!` and ends at a clean step or at any door, where boundary zero is step 0 (§10.6, §11.8, §12.6, D-583)" begin
        model = Group((; a = Relapser(), b = Relapser()); input_wires = ("a" => "a/on", "b" => "b/on"))
        deployed() = Simulation(model; h_max = 1//10, firing_budget = 1)
        both_on = set(u = (a = true, b = true))
        # Each report's component and time, of the boundary that filed it.
        reports(sim) = [(d.path, d.t) for status in status_series(sim).status
                        for d in writer_status(status, "loop").recent if d isa FiringBudget]
        firings(sim) = writer_status(latest(sim), "loop").totals.firing
        faults(sim, path) = modes(sim, path).last       # the last boundary it was spent at

        sim = deployed()
        init!(sim, set(u = (a = true, b = false)))
        @test faults(sim, "a") == 0.0 && faults(sim, "b") == -1.0
        for (a, b) in ((true, false), (true, true), (false, true), (true, true), (true, true), (true, true))
            stage!(sim, "a" => a, "b" => b)
            step!(sim)
        end
        @test faults(sim, "a") ≈ 0.6 && faults(sim, "b") ≈ 0.6
        step!(sim)                                      # the drain that takes the last step's
        # `a` at boundary zero and steps 1 and 2, then from step 4 on. `b` from step 2 on.
        @test [path for (path, _) in reports(sim)] == ["a", "b", "a"]
        @test [t for (_, t) in reports(sim)] ≈ [0.0, 0.2, 0.4]
        @test all(d.event === :hit for status in status_series(sim).status
                  for d in writer_status(status, "loop").recent)

        # Every door starts afresh, so the run it opens files its own reports.
        cp, trc = checkpoint(sim), trace(sim)
        for (door, expected) in ((() -> init!(sim, both_on), 2), (() -> restore!(sim, cp), 2),
                                 (() -> restore!(sim, cp.state), 2), (() -> overlay!(sim), 2),
                                 (() -> replay!(sim, trc), 3))
            door()
            step!(sim; steps = 6)
            @test firings(sim) == expected
        end
    end

    @testset "a step! that leaves the run open allocates nothing (§9.8, §12.6)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        init!(sim, set(u = (a = 0.0, b = 0.0)); log_max = 4)
        step!(sim; steps = 1000)                # the log's pool filled
        step!(sim)
        @test allocated_bytes(step!, sim) == 0
        @test lifecycle(sim) === :initialized
    end

    @testset "a stop request inside step! truncates it through the deviceless tail (§12.6, §13.5)" begin
        sim = Simulation(monitored(); h_max = 1//10)
        init!(sim)
        # short of the trigger: an ordinary advance
        @test step!(sim; steps = 2, t_end = 5.0) == 2
        @test lifecycle(sim) === :initialized
        # the request holds at boundary 4
        @test step!(sim; steps = 10, t_end = 5.0) == 2
        @test lifecycle(sim) === :stopped
        @test termination(sim).source === ModelRequestedStop("stop", :y, "ramp at level")
    end
end

function lifecycle_throws()
    @testset "§13.6: a loop-side throw discards the failed boundary and promotes the last one" begin
        sim = Simulation(fed(Exploder(), "arm"); h_max = 1//10)
        probe = TailProbe()
        attach!(sim, probe, NoClaim())
        init!(sim, set(u = (in = 0.0,)))
        stage!(sim, "in" => true)                        # armed: step 1's drain applies it,
        # step 1's integration throws; the rostered probe makes the session
        # interactive, so `run!` logs the rendered error and returns (§13.4, D-268)
        logs, _ = Test.collect_test_logs() do
            run!(sim; t_end = 5.0)
        end
        @test count(l -> l.level == Base.CoreLogging.Error, logs) == 1
        @test lifecycle(sim) === :errored && closed(sim.run)
        record = termination(sim)
        # the loop's one catch site wrapped it, and the cause is one level down
        @test record.source isa LoopError && record.source.exception isa StepError
        @test record.source.exception.cause isa Exploded
        # The failed boundary published nothing: boundary zero is the promoted
        # final snapshot, and the published record ends at it.
        @test record.t == 0.0 && latest(sim).t == 0.0
        @test series(sim, reads()).t == [0.0]      # a post-mortem read, admitted (§13.6)
        @test probe.log == [:init, :shutdown]            # the device took the ordinary tail
        # The stores may hold mid-boundary values — retained for inspection,
        # readable, and worth nothing more than inspection.
        @test state(sim, "c").q isa Float64

        # Errored is terminal: never advanced, never re-initialized.
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} run!(sim; t_end = 5.0))
        @test d.status === :errored
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} step!(sim; t_end = 5.0))
        @test d.status === :errored
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} init!(sim))
        @test d.status === :errored && d.legal == [:built, :initialized, :stopped]
        # The roster operations refuse it too (D-232): they configure the next
        # run, and there is none. The post-mortem read above stays admitted.
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} attach!(sim, TailProbe(), NoClaim()))
        @test d.op === :attach! && d.status === :errored
        @test d.legal == [:built, :stopped]   # §11.3, D-232: no next run
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} detach!(sim, probe))
        @test d.op === :detach! && d.status === :errored
    end

    @testset "run! reads §13.4's disposition off the roster, and step! always rethrows (§13.4, D-268)" begin
        # Interactive: a rostered device, spawned beside the loop on the
        # calling task (§11.1).
        for dev in (TailProbe(), Pad("p"))
            sim = Simulation(fed(Exploder(), "arm"); h_max = 1//10)
            attach!(sim, dev, NoClaim(); required = false)
            init!(sim, set(u = (in = false,)))
            stage!(sim, "in" => true)                    # armed: step 1 throws
            logs, _ = Test.collect_test_logs() do
                run!(sim; t_end = 5.0)                   # logged, and returned
            end
            @test lifecycle(sim) === :errored
            source = termination(sim).source
            @test source isa LoopError && source.exception isa StepError{Exploded}
            @test count(l -> l.level == Base.CoreLogging.Error, logs) == 1
        end
        # Unattended: nothing rostered, so the failure reaches the caller and CI
        # fails honestly.
        sim = Simulation(fed(Exploder(), "arm"); h_max = 1//10)
        init!(sim, set(u = (in = false,)))
        stage!(sim, "in" => true)
        @test_throws StepError{Exploded} run!(sim; t_end = 5.0)
        @test lifecycle(sim) === :errored
        # `step!` is deviceless by construction, a rostered device or not (§12.6).
        stepped = Simulation(fed(Exploder(), "arm"); h_max = 1//10)
        attach!(stepped, TailProbe(), NoClaim())
        init!(stepped, set(u = (in = false,)))
        stage!(stepped, "in" => true)
        @test_throws StepError{Exploded} step!(stepped; t_end = 5.0)
        @test lifecycle(stepped) === :errored
    end

    @testset "a replayed failure takes §13.4's disposition off the roster (§13.4, §12.7, D-268)" begin
        # The recording: step 1's drain applies the armed batch, and the step throws.
        recorded = Simulation(fed(Exploder(), "arm"); h_max = 1//10)
        init!(recorded, set(u = (in = false,)))
        stage!(recorded, "in" => true)
        @test_throws StepError{Exploded} run!(recorded; t_end = 5.0)
        recording = trace(recorded)                      # a copy, the failed step's batch in it
        # Interactive: a rostered reader makes the replay's failure logged, and returned.
        sim = Simulation(fed(Exploder(), "arm"); h_max = 1//10)
        attach!(sim, TailProbe(), NoClaim())
        logs, _ = Test.collect_test_logs() do
            replay!(sim, recording)
            run!(sim)
        end
        @test lifecycle(sim) === :errored
        source = termination(sim).source
        @test source isa LoopError && source.exception isa StepError{Exploded}
        @test count(l -> l.level == Base.CoreLogging.Error, logs) == 1
        # Unattended: the deviceless reproduction still reaches the caller.
        unattended = Simulation(fed(Exploder(), "arm"); h_max = 1//10)
        replay!(unattended, recording)
        @test_throws StepError{Exploded} run!(unattended)
        @test lifecycle(unattended) === :errored
    end
end

function lifecycle_doors()
    @testset "the resume identity: `restore!` continues a sampled trajectory bitwise (§12.6, D-274)" begin
        sim = Simulation(resume_pend(); h_max = 1//10, Δt_base = 1//10)
        init!(sim, resume_condition())
        step!(sim; steps = 3)
        # at rest the store holds the state the next tick decodes, the cell the
        # sample the last tick published (D-273)
        @test signal(sim, "ctl", :u) ≈ 4.15 && state(sim, "ctl").acc ≈ 4.20
        cp = checkpoint(sim)

        twin = Simulation(resume_pend(); h_max = 1//10, Δt_base = 1//10)
        restore!(twin, cp)
        run!(sim; t_end = 0.6)
        run!(twin; t_end = 0.6)
        @test termination(twin).t === termination(sim).t && termination(sim).t ≈ 0.6
        @test state(twin, "c") === state(sim, "c") && state(twin, "ctl") === state(sim, "ctl")
        @test snap_cells(latest(twin)) == snap_cells(latest(sim))
        # the logged trajectory from 0.3, ordinals included
        cells = logged_cells(sim)
        from_checkpoint = retained_part(cells, cells.boundary .≥ cp.boundary - 1)
        @test same_trajectory(logged_cells(twin), from_checkpoint)
        @test series(twin, reads()).boundary == from_checkpoint.boundary
        @test signal(sim, "ctl", :u) ≈ 4.30 && signal(twin, "ctl", :u) === signal(sim, "ctl", :u)
    end

    @testset "a throw inside boundary zero returns a warm simulation to `built` (§12.6, D-223)" begin
        sim = Simulation(fed(Mine(), "sig"); h_max = 1//10)
        init!(sim, set(u = (in = false,)))
        @test step!(sim; steps = 2, t_end = 5.0) == 2
        @test latest(sim).t == 0.2

        # The re-`init!` throws at boundary zero: the word moves before the throw
        # leaves, so no advance runs on the half-transitioned stores.
        @test failure(() -> init!(sim, set(u = (in = true,)))) isa StepError
        @test lifecycle(sim) === :built
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} step!(sim; t_end = 5.0))
        @test d.op === :step! && d.status === :built
        @test termination(sim) === nothing
        @test latest(sim).t == 0.2                       # the last published snapshot stands
        # the header is taken after boundary zero publishes, so the throw left none
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} trace(sim))
        @test d.op === :trace && d.status === :built

        init!(sim, set(u = (in = false,)))     # `built` is re-initializable
        @test lifecycle(sim) === :initialized
        @test step!(sim; t_end = 5.0) == 1
    end

    @testset "`overlay!` is legal where `checkpoint` is, and refuses before any write (§12.6, §14, D-429)" begin
        built = Simulation(resume_pend(); h_max = 1//10, Δt_base = 1//10)
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} overlay!(built, set()))
        @test d.op === :overlay! && d.status === :built && d.legal == [:initialized, :stopped]

        sim = Simulation(resume_pend(); h_max = 1//10, Δt_base = 1//10)
        init!(sim, resume_condition())
        before = checkpoint(sim)
        d = only(diagnostics(failure(() -> overlay!(sim, set(); log_every = 0))))
        @test d isa ArgumentInvalid && d.call === :overlay! && d.argument === :log_every
        d = only(diagnostics(failure(() -> overlay!(sim, at("ctl", set(s = (nope = 1.0,)))))))
        @test d isa ConditionResolution && d.reason === :undeclared_field
        @test diagnostic(failure(() -> overlay!(sim, (; s = 1)))) isa ConditionNodeMisuse
        @test lifecycle(sim) === :initialized && length(series(sim, reads()).t) == 1
        @test checkpoint(sim).state.s == before.state.s && checkpoint(sim).state.x == before.state.x

        # After a `t*` stop it is legal, and the clock stands there (D-274).
        halted = Simulation(overloaded(); h_max = 1//10)
        init!(halted)
        run!(halted; t_end = 5.0)
        t★ = latest(halted).t
        overlay!(halted, set())
        @test lifecycle(halted) === :initialized && 0.3 < t★ < 0.4 && latest(halted).t === t★

        # An errored simulation is terminal (§13.6).
        boom = Simulation(fed(Exploder(), "arm"); h_max = 1//10)
        init!(boom, set(u = (in = false,)))
        stage!(boom, "in" => true)
        @test_throws StepError step!(boom; steps = 2)
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} overlay!(boom, set()))
        @test d.op === :overlay! && d.status === :errored
    end

    @testset "a throw inside the settling returns the simulation to `built` (§12.6, §13.4, D-223, D-429)" begin
        # The root-input entry arms the mine: the guard moves into holding, the
        # handler throws in the overlay boundary's first event round.
        sim = Simulation(fed(Mine(), "sig"); h_max = 1//10)
        init!(sim, set(u = (in = false,)))
        step!(sim; steps = 2)
        err = failure(() -> overlay!(sim, set(u = (in = true,))))
        @test err isa StepError{Detonated}
        @test err.host === :overlay && err.t_entry == 0.2 && err.t == 0.2
        @test err.cursor.path == "c" && err.cursor.phase === :round
        @test lifecycle(sim) === :built && termination(sim) === nothing
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} trace(sim))
        @test d.op === :trace && d.status === :built
        @test carried(@test_throws DiagnosticError{ServiceLifecycle} overlay!(sim, set())).status === :built
        init!(sim, set(u = (in = false,)))         # `built` is re-initializable
        @test lifecycle(sim) === :initialized
    end

    @testset "a throw after the model's door and before the trace header leaves the simulation `built` (§12.6, §13.4, D-527)" begin
        # The header is the door's last write but one: the model is consistent
        # there, and only the unopened run says the door did not complete.
        rig = Rigged()
        deployment = Deployment(build(feedback_model()); h_max = 1//50, algorithm = rig)
        point = set(u = (ref = 0.0,))
        for door in (:init!, :overlay!), from in (:initialized, :stopped)
            sim = Simulation(deployment)
            init!(sim, point)
            step!(sim; steps = 2)
            from === :stopped && (stop!(sim); step!(sim))
            @test lifecycle(sim) === from
            rig.at_checkpoint[] = () -> error("cut before the header")
            err = failure(() -> door === :init! ? init!(sim, point) : overlay!(sim))
            rig.at_checkpoint[] = Returns(nothing)
            @test err isa ErrorException && sim.model.consistent
            @test lifecycle(sim) === :built && !(@atomic sim.run.opened)
            d = carried(@test_throws DiagnosticError{ServiceLifecycle} step!(sim))
            @test d.op === :step! && d.status === :built
            d = carried(@test_throws DiagnosticError{ServiceLifecycle} trace(sim))
            @test d.op === :trace && d.status === :built
            init!(sim, point)                      # the next door replaces the unopened run
            @test step!(sim) == 1 && lifecycle(sim) === :initialized && trace(sim).last_drain === 0.0
        end
    end

    @testset "a door's model writes run under its new, unopened run, after the reset, and `replay!` places the feed first (§12.6, §12.7, D-527)" begin
        rig = Rigged()
        deployment = Deployment(build(feedback_model()); h_max = 1//50, algorithm = rig)
        point = set(u = (ref = 0.0,))
        recorder = Simulation(deployment)
        init!(recorder, point)
        for k in 1:6
            stage!(recorder, "ref" => Float64(k))
            step!(recorder)
        end
        recording = trace(recorder)

        # Inside the copy, read as another task would read it.
        seen = Ref{Any}(nothing)
        sim = Simulation(deployment)
        init!(sim, point)
        step!(sim; steps = 3)
        cp = checkpoint(sim)
        rig.at_restore[] = () -> (seen[] = (sim.run, lifecycle(sim), @atomic(sim.run.opened),
                                             staged_batch(harness(sim))))
        for door in (() -> restore!(sim, cp), () -> replay!(sim, recording; from = checkpoint(sim)))
            old = sim.run
            stage!(sim, "ref" => 9.0)
            door()
            (installed, read_state, opened, pending) = seen[]
            @test installed === sim.run && installed !== old
            @test read_state === :built && !opened && pending === nothing
            @test lifecycle(sim) === :initialized && @atomic(sim.run.opened)
        end
        # `replay!` placed the feed at the fourth step's record before the copy, so
        # the next step applies the recording.
        rig.at_restore[] = () -> (seen[] = sim.run.feed.records[sim.run.feed.next].t)
        replay!(sim, recording; from = checkpoint(sim))
        rig.at_restore[] = Returns(nothing)
        @test seen[] === 0.06 && mode(sim) === :replay
        step!(sim)
        @test gather(sim, get_input("", :ref)) == 4.0
    end

    @testset "a `Simulation` takes a model a throw cut, and its first door writes the model's whole state (§9.2, §12.6, D-527)" begin
        deployment = Deployment(build(fed(Tripwire(0.05), "arm")); h_max = 1//10)
        cut = Model(deployment)
        init!(cut, set(u = (in = true,)))
        @test failure(() -> step!(cut)) isa StepError{Tripped}
        @test !cut.consistent
        sim = Simulation(cut)
        @test lifecycle(sim) === :built && cut.claimed
        fresh = Simulation(deployment)
        for each in (sim, fresh)
            init!(each, set(u = (in = false,)))
            step!(each; steps = 3)
        end
        @test checkpoint(sim).state.x == checkpoint(fresh).state.x
        @test checkpoint(sim).state.t == checkpoint(fresh).state.t == 0.3
        @test latest(sim).t == 0.3 && lifecycle(sim) === :initialized
    end

    @testset "the model's `overlay!`: the state alone, and a claimed model refuses it (§12.6, §14, D-318, D-429)" begin
        model = Model(single(TickCounter()); h_max = 1//10, Δt_base = 1//10)
        init!(model)
        steps!(model, 3)
        @test state(model, "c").n == 4 && signal(model, "c", :n) == 3
        overlay!(model, at("c", set(s = (n = 10,))))
        @test (@atomic model.consistent)
        @test state(model, "c").n == 10 && signal(model, "c", :n) == 3
        steps!(model, 1)
        @test signal(model, "c", :n) == 10
        plan = resolve_condition(at("c", set(s = (n = 20,))), model.deployment.build, Float64)
        overlay!(model, plan)
        @test state(model, "c").n == 20

        cold = Model(single(TickCounter()); h_max = 1//10, Δt_base = 1//10)
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} overlay!(cold, set()))
        @test d.op === :overlay! && d.status === :inconsistent && d.legal == [:consistent]
        sim = Simulation(Model(single(TickCounter()); h_max = 1//10, Δt_base = 1//10))
        init!(sim)
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} overlay!(sim.model, set()))
        @test d.reason === :claimed && d.call === :overlay!
    end
end

function lifecycle_spawned_runs()
    # In processes of their own, since the layout is the claim: one default
    # thread, without an interactive one and beside one. A caller that never
    # comes back, or an `exit` that never returns, is killed and fails.
    @testset "a spawned run without devices, unpaced or paced and never sleeping, leaves one default thread to its caller's `stop!` and to `exit` (§12.2, D-535)" begin
        script = """
            using Redstone
            import Redstone: Simulation, init!, set, run!, stop!, lifecycle, latest
            sim = Simulation(Redstone.workload_loop(); h_max = 1//1000)
            for pacing in ((;), (pace = 1, margin = Inf))
                init!(sim, set(u = (disturbance = 0.0,)))
                global task = Threads.@spawn run!(sim; t_end = Inf, pacing...)
                while lifecycle(sim) !== :running || latest(sim).boundary < 100
                    sleep(0.001)
                end
                pacing === (;) && (stop!(sim); wait(task))
            end
            # Windows unmaps the log at exit, under a run that goes on (§11.2).
            Sys.iswindows() && (stop!(sim); wait(task))
            exit(0)
            """
        julia = filter(flag -> !startswith(flag, "--code-coverage"), Base.julia_cmd().exec)
        for threads in ("1", "1,1")
            child = run(`$julia --threads=$threads --project=$(Base.active_project()) -e $script`; wait = false)
            returned = timedwait(() -> process_exited(child), 120.0) === :ok
            returned || kill(child, Base.SIGKILL)
            wait(child)
            @test returned && success(child)
        end
    end

    # In processes of their own, as above. A spin inside a function, since a
    # top-level one over a global dispatches through safepoints. The collector
    # waits on the spin's count, never on `sleep`, which a spinning thread 1 holds.
    @testset "a function that polls `latest` or `lifecycle` beside a run lets a collection in (§12.6, D-541)" begin
        script = """
            using Redstone
            import Redstone: Simulation, init!, set, run!, stop!, lifecycle, latest
            sim = Simulation(Redstone.workload_loop(); h_max = 1//1000)
            init!(sim, set(u = (disturbance = 0.0,)))
            polls, done = Threads.Atomic{Int}(0), Threads.Atomic{Bool}(false)
            function spin_latest(sim, polls, done)
                while !done[]
                    latest(sim)
                    Threads.atomic_add!(polls, 1)
                end
            end
            function spin_lifecycle(sim, polls)
                while lifecycle(sim) === :running
                    Threads.atomic_add!(polls, 1)
                end
            end
            task = Threads.@spawn run!(sim; t_end = Inf)
            while lifecycle(sim) !== :running
                sleep(0.001)
            end
            collector = Threads.@spawn begin
                while polls[] < 1000
                    GC.safepoint()
                end
                GC.gc()
                stop!(sim)
                done[] = true
            end
            ARGS[1] == "latest" ? spin_latest(sim, polls, done) : spin_lifecycle(sim, polls)
            wait(task)
            wait(collector)
            exit(0)
            """
        julia = filter(flag -> !startswith(flag, "--code-coverage"), Base.julia_cmd().exec)
        for polled in ("latest", "lifecycle")
            child = run(`$julia --threads=3,1 --project=$(Base.active_project()) -e $script $polled`; wait = false)
            returned = timedwait(() -> process_exited(child), 120.0) === :ok
            returned || kill(child, Base.SIGKILL)
            wait(child)
            @test returned && success(child)
        end
    end
end
