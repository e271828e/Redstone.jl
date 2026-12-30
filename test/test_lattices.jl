# --- the due instants, the step bound and the clock's limit (§2.1, §10.5, D-445, D-449) ---
# A span runs from one due instant to the next, and a fixed-step method takes it
# in the fewest equal steps `h_max` allows. Every step's end is a boundary, and
# every clock is written from an index.

# Hooks that keep, at every settled boundary, the clock and the two tick
# counters of the lattice rig, and report nothing written at a step's start.
mutable struct TickHooks{M} <: StepHooks
    model::M
    boundaries::Vector{Tuple{Float64,Int,Int}}
end
step_start!(::TickHooks) = false
settled!(hooks::TickHooks) =
    (push!(hooks.boundaries, (hooks.model.executor.clock.t, state(hooks.model, "a").n,
                              state(hooks.model, "b").n)); false)

# A recording backend (§10.2, D-452): forward Euler through the seam's
# protocol, proposing nothing and accepting every attempt, that keeps every step
# length the loop hands it, the scalar's value.
struct Recorder <: AbstractAlgorithm end
struct RecorderStepper{T} <: AbstractStepper
    x₀::Vector{T}
    k₁::Vector{T}
    xnext::Vector{T}
    lengths::Vector{Float64}
end
bind_stepper(::Recorder, ::Deployment, (; xbuf)::Executor) =
    RecorderStepper(zero(xbuf), zero(xbuf), zero(xbuf), Float64[])
propose(::RecorderStepper) = nothing
checkpoint_stepper(::RecorderStepper) = nothing
restore_stepper!(::RecorderStepper, ::Nothing) = nothing
reset_stepper!(::RecorderStepper) = nothing
open_substep!(stepper::RecorderStepper, executor::Executor) =
    (copyto!(stepper.x₀, executor.xbuf); copyto!(stepper.k₁, executor.ẋbuf); nothing)
function attempt!(stepper::RecorderStepper, ::Executor, h, ::Int)
    push!(stepper.lengths, ForwardDiff.value(h))
    stepper.xnext .= stepper.x₀ .+ h .* stepper.k₁
    true
end
start_point(stepper::RecorderStepper) = (stepper.x₀, stepper.k₁)
end_point(stepper::RecorderStepper) = stepper.xnext
proposes(::Recorder) = false

# The R2 rig: a continuous plant beside two counters at 0.1 s and 0.1001 s.
lattice_rig() = Group((; c = Plant(), a = TickCounter(), b = TickCounter());
                      input_wires = ("in" => "c/u",),
                      sample_times = (; a = Absolute(1//10),
                                        b = Absolute(1001//10000)))

# One counter at 0.07 s beside the plant, the split rig, and beside a sawtooth,
# whose sign-form guard makes the model's events localized.
split_rig() = Group((; c = Plant(), a = TickCounter()); input_wires = ("in" => "c/u",),
                    sample_times = (; a = Absolute(7//100)))
localized_split_rig() = Group((; c = Sawtooth(1.0), a = TickCounter());
                              sample_times = (; a = Absolute(7//100)))

# The split rig with a second counter, whose ticks cut the first one's spans.
two_tick_rig(period) = Group((; c = Plant(), a = TickCounter(), b = TickCounter());
                             input_wires = ("in" => "c/u",),
                             sample_times = (; a = Absolute(7//100), b = Absolute(period)))

# A root input sampled by a ZOH due at 0.07 s.
sampled_rig() = Group((; z = ZOH()); input_wires = ("in" => "z/in",),
                      sample_times = (; z = Absolute(7//100)))

# Three stampers on one sawtooth, crossing in the fourth step under
# `h_max = 1//10` and in three steps of their own under `h_max = 1//40`.
three_stampers() = Group((; src = Sawtooth(1.0), s1 = Stamper(0.31), s2 = Stamper(0.335),
                          s3 = Stamper(0.36));
                         local_wires = ("src/q" => "s1/sig", "src/q" => "s2/sig",
                                        "src/q" => "s3/sig"))

# One counter that ticks every `D` base ticks.
counter_rig(D) = Group((; c = TickCounter()); sample_times = (; c = Relative(D)))

# A counter whose period is a thousand base ticks short of `typemax(Int)`, beside
# one that ticks every `D` base ticks: only positions up to 1000 keep the
# first one's next due index inside `Int`, long before the clock's resolution
# ends at a base tick of one second.
long_period_rig(D = 2) = Group((; c = TickCounter(), d = TickCounter());
                               sample_times = (; c = Relative(typemax(Int) - 1000), d = Relative(D)))

function lattices_equal_steps()
    @testset "a span between two due instants takes the fewest equal steps the bound allows, whatever the bound's ratio to the base tick (§10.5, D-444, D-445, D-577)" begin
        model = Model(lattice_rig(); h_max = 1//50, Δt_base = 1//10000)
        init!(model, set(u = (in = 0.0,)))
        hooks = TickHooks(model, Tuple{Float64,Int,Int}[])
        # The oracle on the rationals: the two counters' instants to 100.1 s, where
        # they coincide, and each span between two of them divided equally.
        ticks_a, ticks_b = [m * (1//10) for m in 1:1001], [m * (1001//10000) for m in 1:1000]
        due = sort!(unique!([0//1; ticks_a; ticks_b]))
        ends = Rational{Int}[]
        for (from, to) in zip(due, due[2:end])
            n = Int(cld(to - from, 1//50))
            append!(ends, [from + i * (to - from) // n for i in 1:n])
        end
        steps!(model, length(ends), hooks)
        # Each clock is the float nearest its instant (D-445, D-456).
        @test first.(hooks.boundaries) == Float64.(ends)
        # Which boundaries ran which component.
        counts = [(0, 1, 1); [(0, a, b) for (_, a, b) in hooks.boundaries]]   # boundary zero ran both
        ran_a = [hooks.boundaries[i][1] for i in eachindex(hooks.boundaries)
                 if hooks.boundaries[i][2] > counts[i][2]]
        ran_b = [hooks.boundaries[i][1] for i in eachindex(hooks.boundaries)
                 if hooks.boundaries[i][3] > counts[i][3]]
        @test ran_a == Float64.(ticks_a)
        @test ran_b == Float64.(ticks_b)
        # the coincidence at 100.1 s is one boundary, running both
        @test last(ran_a) === last(ran_b) === 100.1
        @test count(b -> b[1] == 100.1, hooks.boundaries) == 1
    end

    @testset "a harmonic h_max takes equal steps of h_max, to the clock's round-off (§10.5, D-449, D-455)" begin
        # With nothing discrete, each step the distance between two clocks, each
        # the float nearest its instant, so `h_max` to an ulp.
        model = Model(fed(Plant(), "u"); h_max = 1//10, algorithm = Recorder())
        init!(model, set(u = (in = 0.0,)))
        steps!(model, 12)
        @test all(h -> abs(h - 0.1) ≤ eps(1.2), model.stepper.lengths)
        @test length(model.stepper.lengths) == 12
        # A due instant at every span's end, two steps a span.
        rig = Group((; c = Plant(), a = TickCounter()); input_wires = ("in" => "c/u",),
                    sample_times = (; a = Relative(1)))
        model = Model(rig; Δt_base = 1//100, h_max = 1//200, algorithm = Recorder())
        init!(model, set(u = (in = 0.0,)))
        steps!(model, 40)
        @test all(h -> abs(h - 1//200) ≤ eps(0.2), model.stepper.lengths)
        @test length(model.stepper.lengths) == 40
        @test state(model, "a").n == 1 + 20
    end

    @testset "a due instant ends a step short of the bound, each step the distance between its clocks (§10.5, D-444, D-445, D-455)" begin
        # The bare path integrates each step by the float distance between the
        # clocks it joins, each the float nearest its instant.
        model = Model(split_rig(); h_max = 1//10, Δt_base = 1//100, algorithm = Recorder())
        init!(model, set(u = (in = 0.0,)); t0 = 0.25)
        clocks = Float64[]
        steps!(model, 3, RecordingHooks(model, 0, clocks, false))
        @test clocks == [0.32, 0.39, 0.46]
        @test model.stepper.lengths == diff([0.25; clocks])
        @test state(model, "a").n == 1 + 3
        # A model with localized events integrates each step by the same float
        # distance (D-455).
        localized = Model(localized_split_rig(); h_max = 1//10, Δt_base = 1//100,
                          algorithm = Recorder())
        init!(localized)
        steps!(localized, 2)
        @test localized.stepper.lengths == diff([0.0, 0.07, 0.14])
        # The steps follow the schedule, not the state: at a `Dual` the frozen
        # discrete tier still ends the same steps (D-444).
        dual = Model(split_rig(), D8; h_max = 1//10, Δt_base = 1//100, algorithm = Recorder())
        init!(dual, set(u = (in = D8(0.0),)); t0 = 0.25)
        steps!(dual, 3)
        @test dual.stepper.lengths == model.stepper.lengths
    end

    @testset "each span takes its own equal steps, written from the span's start (§10.5, D-449)" begin
        # Due instants at 7, 10, 14 and 20 units under a 5-unit bound: the spans
        # of 7, 3, 4 and 6 units take 2, 1, 1 and 2 steps.
        model = Model(two_tick_rig(1//10); Δt_base = 1//100, h_max = 1//20, algorithm = Recorder())
        init!(model, set(u = (in = 0.0,)); t0 = 0.25)
        clocks = Float64[]
        steps!(model, 6, RecordingHooks(model, 0, clocks, false))
        @test state(model, "a").n == state(model, "b").n == 1 + 2
        # An interior step's end is the float nearest its span's exact start plus
        # its exact steps, a due instant from its own index, and each length the
        # difference of two clocks (D-445, D-449, D-455, D-456).
        @test clocks == [0.285, 0.32, 0.35, 0.39, 0.42, 0.45]
        @test model.stepper.lengths == diff([0.25; clocks])
    end

    @testset "a bound that divides no span still takes each in equal steps no longer than it, to the clock's round-off (§10.5, D-449, D-455)" begin
        # `h_max = 1//35` is 20/7 units: spans of 7 and 3 units take 3 and 2
        # steps, of 4 and 6 units 2 and 3, each longer than half the bound.
        h_max = 1//35
        model = Model(two_tick_rig(1//10); Δt_base = 1//100, h_max, algorithm = Recorder())
        init!(model, set(u = (in = 0.0,)))
        steps!(model, 10)
        lengths = model.stepper.lengths
        @test all(abs.(lengths .- Float64[7//300, 7//300, 7//300, 3//200, 3//200,
                                          1//50, 1//50, 1//50, 1//50, 1//50]) .≤ eps(0.2))
        @test all(h -> h / 2 < h_max && h ≤ Float64(h_max) + eps(0.2), lengths)
        # The steps follow the schedule, not the state: at a `Dual` the frozen
        # discrete tier takes the same ones (D-444).
        dual = Model(two_tick_rig(1//10), D8; Δt_base = 1//100, h_max, algorithm = Recorder())
        init!(dual, set(u = (in = D8(0.0),)))
        steps!(dual, 10)
        @test dual.stepper.lengths == lengths
    end

    @testset "a bound at or above the longest span bounds nothing, one step a span (§10.5, D-449, D-578)" begin
        lengths = map((7//100, 1//10, 10^6)) do h_max
            model = Model(two_tick_rig(1//10); Δt_base = 1//100, h_max, algorithm = Recorder())
            init!(model, set(u = (in = 0.0,)))
            steps!(model, 4)
            model.stepper.lengths
        end
        @test lengths[1] == lengths[2] == lengths[3] == diff([0.0, 0.07, 0.1, 0.14, 0.2])
    end

    @testset "a due instant is written from its base-tick index (§10.5, D-445)" begin
        rig = Group((; c = Plant(), a = TickCounter()); input_wires = ("in" => "c/u",),
                    sample_times = (; a = Relative(1)))
        model = Model(rig; Δt_base = 1//30, h_max = 1//30)
        init!(model, set(u = (in = 0.0,)))
        clocks = Float64[]
        steps!(model, 12, RecordingHooks(model, 0, clocks, false))
        @test clocks == [Float64(n//30) for n in 1:12]
        @test clocks != accumulate(+, fill(1/30, 12))      # the two part by an ulp
        @test state(model, "a").n == 1 + 12
    end
end

function lattices_ticks_and_boundaries()
    @testset "ticks that line up with the steps leave the trajectory, bitwise and on the analytic solution (§2.2, §10.2, §10.5, D-449, D-577)" begin
        ω, ζ, k, r = 2.0, 0.1, 4.0, 0.7
        A = SMatrix{2,2}(0.0, -ω^2, 1.0, -2ζ * ω)
        B = SVector(0.0, 1.0)
        Acl = A - B * k * SVector(1.0, 0.0)'
        exact(t) = exp(Acl * t) * (Acl \ (B * k * r)) - Acl \ (B * k * r)
        ticked = Model(Group((; loop = feedback_model(; k, ω, ζ), a = TickCounter());
                             input_wires = ("ref" => "loop/ref",),
                             sample_times = (; a = Absolute(1//100))); h_max = 1//400)
        bare = Model(feedback_model(; k, ω, ζ); h_max = 1//400)
        init!(ticked, set(u = (ref = r,)))
        init!(bare, set(u = (ref = r,)))
        clocks = Float64[]
        hooks = RecordingHooks(ticked, 0, clocks, false)
        agree = true
        for _ in 1:800
            step!(ticked, hooks)
            step!(bare)
            agree &= state(ticked, "loop/plant").q === state(bare, "plant").q
        end
        @test agree
        @test norm(state(ticked, "loop/plant").q - exact(2.0)) < 1e-9
        # Each step's end from its span's start and its count in the span (D-449).
        @test clocks == [Float64(j//400) for j in 1:800]
        @test state(ticked, "a").n == 1 + 200
    end

    @testset "a tick samples the inputs that the drain of its own step applied (§2.2, §11.4, D-445, D-577)" begin
        sim = Simulation(sampled_rig(); h_max = 1//20, Δt_base = 1//100)
        init!(sim, set(u = (in = 1.0,)))
        stage!(sim, "in" => 2.0)                  # the first step's drain
        step!(sim)
        stage!(sim, "in" => 3.0)                  # the second's, which ends on the tick
        step!(sim)
        history = series(sim, reads(in = get_input("", :in), out = get_output("z", :out)))
        @test collect(zip(history.t, history.in, history.out)) ==
              [(0.0, 1.0, 1.0), (0.035, 2.0, 1.0), (0.07, 3.0, 3.0)]
    end

    @testset "every step's end publishes, under the next ordinal (§11.2, §12.3, D-445, D-577)" begin
        sim = Simulation(two_tick_rig(1//10); Δt_base = 1//100, h_max = 1//20)
        init!(sim, set(u = (in = 0.0,)))
        @test step!(sim; steps = 10) == 10
        history = series(sim, reads(n = get_output("a", :n)))
        @test history.boundary == collect(0:10)
        @test history.t ==
              [0.0, 0.035, 0.07, 0.1, 0.14, 0.17, 0.2, 0.21, 0.245, 0.28, 0.3]
        @test history.n == [0, 0, 1, 1, 2, 2, 2, 3, 3, 4, 4]
    end

    @testset "a first stage over a fresh table is the sweep's, bitwise, and a continued step whose drain wrote nothing arms it (§10.3, D-447, D-452, D-577)" begin
        # A continued step whose start wrote nothing skips its first sweep; the
        # trajectory is the one that sweeps. `step!` on a model never continues.
        swept = Model(feedback_model(); h_max = 1//50)
        fresh = Model(feedback_model(); h_max = 1//50)
        init!(swept, set(u = (ref = 0.7,)))
        init!(fresh, set(u = (ref = 0.7,)))
        agree = true
        for _ in 1:100
            step!(swept)
            run_step!(fresh, NoHooks(), Inf, true)
            agree &= state(swept, "plant").q === state(fresh, "plant").q
        end
        @test agree
        @test step_start!(NoHooks()) === false     # a bare step's start writes nothing

        # Under the loop's hooks a step is fresh unless its drain applied a batch
        # or it opens an advance. A method of `n` stages then sweeps `n - 1` times.
        flags = [false, true, true, true, true, true,     # steps 1 to 6, one advance
                 false, true, true, true,                 # steps 7 to 10, the batch at 7
                 false, true, true, true]                 # steps 11 to 14, the batch at 11
        for (algorithm, n_stages) in ((Recorder(), 1), (Heun(), 2), (RK4(), 4))
            counters = (SweepCounter(), SweepCounter())
            (sim, twin) = map(counters) do counter
                observed = Simulation(Group((; c = Plant(), n = counter); input_wires = ("in" => "c/u",));
                                      h_max = 1//20, algorithm)
                init!(observed, set(u = (in = 0.0,)))
                observe!(counter, observed.model)
                observed
            end
            step!(sim; steps = 6)
            stage!(sim, "in" => 1.0)
            step!(sim; steps = 4)
            # the loop's hooks under steps continued by hand, so only the drain reports
            hooks = LoopHooks(sim, nothing, String[])
            stage!(sim, "in" => 2.0)
            for _ in 1:4
                run_step!(sim.model, hooks, Inf, true)
            end
            @test substep_sweeps(counters[1], n_stages) == n_stages .- flags
            # A replay's drain reports the recorded batches it applies.
            replay!(twin, trace(sim))
            run!(twin)
            @test substep_sweeps(counters[2], n_stages) == n_stages .- flags
            @test state(twin, "c") == state(sim, "c")
        end
    end

    @testset "the localization budget is the step's: it spans the substeps its events cut, and the next step has it whole (§10.4, D-446, D-582)" begin
        # All three cross in the fourth step. The budget of 2 is spent on the
        # first two, so the third fires at the step's end.
        sim = Simulation(three_stampers(); h_max = 1//10, localization_budget = 2)
        init!(sim)
        run!(sim; t_end = 0.5)
        @test modes(sim, "s1").t_fired ≈ 0.31 atol = 1e-6
        @test modes(sim, "s2").t_fired ≈ 0.335 atol = 1e-6
        @test modes(sim, "s3").t_fired === 0.4
        # The step's report folds at the next step's start, so the first
        # publication after it carries it.
        @test writer_status(latest(sim), "loop").totals.chattering == 1
        history = status_series(sim)
        i = only(k for k in eachindex(history.status)
                 if !isempty(writer_status(history.status[k], "loop").recent))
        @test history.t[i] === 0.5
        d = only(writer_status(history.status[i], "loop").recent)
        @test d isa ChatteringBudget && d.path == "s3" && d.budget == 2 && d.count == 2 &&
              d.t === 0.4
        # In three successive steps of their own, a budget of 1 localizes each.
        sim = Simulation(three_stampers(); h_max = 1//40, localization_budget = 1)
        init!(sim)
        run!(sim; t_end = 0.5)
        @test [modes(sim, s).t_fired for s in ("s1", "s2", "s3")] ≈ [0.31, 0.335, 0.36] atol = 1e-6
        @test writer_status(latest(sim), "loop").totals.chattering == 0
    end

    @testset "a stop request holding at a step's end ends the run there, at a state to take (§12.6, §13.5, D-445)" begin
        sim = Simulation(ramp_request(0.33, "ramp at level"); h_max = 1//40)
        init!(sim)
        run!(sim; t_end = 1.0)
        @test termination(sim).source isa ModelRequestedStop
        @test sim.model.executor.clock.t === 0.35 && sim.model.steps == 14
        @test latest(sim).t === 0.35 && checkpoint(sim).state.t === 0.35
    end
end

function lattices_clock_limits()
    @testset "the integers' last position ends a run: a step toward an instant past it throws `ClockLimit`, and nothing refuses it in advance (§10.5, §12.6, §13.4, D-572, D-578)" begin
        deployment = Deployment(build(long_period_rig()); h_max = 2, Δt_base = 1)
        model = Model(deployment)
        init!(model)
        # The next due index past a position stays inside `Int` up to 1000.
        @test model.executor.clock.last_position == 1000
        # The last step runs, its due index next to `typemax(Int)`.
        steps!(model, 499)
        @test step!(model) === false
        @test model.executor.clock.t === 1000.0 && state(model, "c").n == 1 && state(model, "d").n == 501
        # The next throws ahead of its drain, which applies no input.
        hooks = RecordingHooks(model, 0, Float64[], false)
        err = failure(() -> step!(model, hooks))
        @test err isa StepError{ClockLimit} && err.host === :loop && hooks.starts == 0
        @test err.cause.reason === :range && err.cause.t === 1000.0 && err.cause.instant == 1002
        @test err.t === err.t_entry === 1000.0
        @test err.cursor == CursorFrame(nothing, :none, :integrate, 0, 0)
        # It is a failure like any other: the state is no longer one to take.
        @test !model.consistent
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} checkpoint(model))
        @test d.op === :checkpoint
        # An unbounded run reaches the last position, and the step after it
        # throws, so the run's last boundary stays there.
        sim = Simulation(deployment)
        init!(sim; log_signals = false, log_status = false)
        err = failure(() -> run!(sim))
        @test err isa StepError{ClockLimit} && err.cause.reason === :range
        @test lifecycle(sim) === :errored && !sim.model.consistent
        @test latest(sim).t === 1000.0 && latest(sim).boundary == 500
        @test termination(sim).source isa LoopError && termination(sim).source.exception === err
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} step!(sim))
        @test d.op === :step! && d.status === :errored
        # With a device the run returns under the error log, the device shut down.
        sim = Simulation(deployment)
        probe = TailProbe()
        attach!(sim, probe, NoClaim())
        init!(sim; log_signals = false, log_status = false)
        @test_logs (:error, r"the run ended on a loop error") match_mode = :any run!(sim)
        @test probe.log == [:init, :shutdown] && lifecycle(sim) === :errored
        @test termination(sim).source.exception isa StepError{ClockLimit}
        # An end time at the last position is met first.
        sim = Simulation(deployment)
        init!(sim; log_signals = false, log_status = false)
        run!(sim; t_end = 1000.0)
        @test termination(sim).source === EndTimeReached()
        @test sim.model.steps == 500 && checkpoint(sim).state.t === 1000.0
        # A state restored at the limit meets it at its next step.
        restored = Model(deployment)
        restore!(restored, checkpoint(sim).state)
        @test restored.executor.clock.last_position == 1000
        @test failure(() -> step!(restored)) isa StepError{ClockLimit}
        # An adaptive method counts the due instants alone, and meets the same limit.
        model = Model(deployment.build; h_max = 2, Δt_base = 1, h_min = 1//10^6, algorithm = BS3())
        init!(model)
        while model.executor.clock.t < 1000.0
            step!(model)
        end
        hooks = RecordingHooks(model, 0, Float64[], false)
        err = failure(() -> step!(model, hooks))
        @test err isa StepError{ClockLimit} && err.cause.reason === :range && err.cause.instant == 1002
        @test err.t === err.t_entry === 1000.0 && hooks.starts == 0
    end

    @testset "a step at the limit of the clock's `Int128` arithmetic writes the nearest float, and the span after it throws `ClockLimit` (§10.5, D-457, D-458, D-572)" begin
        # Four steps to a span of 2^62 s, from an origin over the largest
        # denominator `Int` holds: the arithmetic fits one span and not two.
        t₀ = 1//typemax(Int)
        model = Model(counter_rig(1); Δt_base = 2^62, h_max = 2^60)
        init!(model; t0 = t₀)
        @test model.executor.clock.last_position == 1
        clocks = Float64[]
        steps!(model, 4, RecordingHooks(model, 0, clocks, false))
        @test clocks == [Float64(big(t₀) + big(i) * 2^60) for i in 1:4]
        cause = failure(() -> step!(model)).cause
        @test cause isa ClockLimit && cause.reason === :range && cause.instant == big(t₀) + big(2)^63
        # The limit is the last position whose clock at the most steps fits, and
        # the clocks up to it are the nearest floats. The origin's own size counts
        # against the room above it, and never adds to it.
        for t₀ in (1//typemax(Int), typemax(Int)//3, -typemax(Int)//1, typemin(Int)//(2^61 - 1),
                   typemax(Int)//(2^40 + 1), -typemax(Int)//(2^40 + 1)),
            h_max in (100_000, 7//3, 1//1000)
            model = Model(counter_rig(1); Δt_base = 100_000, h_max)
            init!(model; t0 = t₀)
            clock = model.executor.clock
            steps = Int(cld(100_000, Rational{BigInt}(h_max)))
            most(position) = (max(big(clock.origin), 0) + clock.unit * big(position)) * steps
            @test most(clock.last_position) ≤ typemax(Int128)
            @test clock.last_position == typemax(Int) - 1 ||
                  most(big(clock.last_position) + 1) > typemax(Int128)
            start = clock.last_position - 1
            instant(i) = big(t₀) + (start + big(i) // steps) * big(100_000)
            @test all(i -> _instant(clock, start, i, 1, steps) === Float64(instant(i)),
                      unique((0, 1, steps ÷ 2, steps)))
        end
    end
end

function lattices_cut_steps()
    @testset "a `land_at` instant cuts a fixed step, which the next one finishes, and every later end keeps its place (§2.4, §10.5, D-449, D-579)" begin
        # Spans of 7, 3, 4 and 6 units in steps no longer than 5, and instants
        # inside a step, two in one step, at a step's end and before the origin.
        ends = [0.035, 0.07, 0.1, 0.14, 0.17, 0.2]
        instants = [-1.0, 0.0, 0.05, 0.1, 0.11, 0.13, 0.18]
        clocks = sort!(union(ends, instants[3:end]))
        landed(land_at, advance!) = begin
            sim = Simulation(two_tick_rig(1//10); Δt_base = 1//100, h_max = 1//20, algorithm = Recorder())
            init!(sim, set(u = (in = 1.0,)); land_at)
            advance!(sim)
            sim
        end
        whole = landed(instants, sim -> run!(sim; t_end = 0.2))
        @test series(whole, reads()).t == [0.0; clocks]
        # A step that an instant cuts counts as two, each as long as its clocks lie apart.
        @test whole.model.steps == length(clocks) == 10
        @test whole.model.stepper.lengths == diff([0.0; clocks])
        @test state(whole, "a").n == state(whole, "b").n == 1 + 2
        # One step a call meets the same instants.
        split = landed(instants, sim -> foreach(_ -> step!(sim), 1:10))
        @test same_snapshots(logged_cells(split), logged_cells(whole))
        # The bare model takes one instant a call.
        model = Model(whole.model.deployment)
        init!(model, set(u = (in = 1.0,)))
        step!(model; land_at = 0.02)
        @test model.executor.clock.t === 0.02
        step!(model; land_at = 0.02)
        @test model.executor.clock.t === 0.035
        # `Inf` and any instant the clock has reached cut nothing, `-Inf` with them,
        # under an adaptive method too. What is no instant is refused before the step.
        adaptive = Model(whole.model.deployment.build; Δt_base = 1//100, h_max = 1//20,
                         h_min = 1//10^6, algorithm = BS3())
        for stepped in (model, adaptive)
            ends = map((Inf, 0.0, -1.0, -Inf)) do land_at
                init!(stepped, set(u = (in = 1.0,)))
                step!(stepped; land_at)
                stepped.executor.clock.t
            end
            @test ends[1] > 0 && allequal(ends)
            before = checkpoint(stepped)
            for land_at in (NaN, NaN32, "0.02")
                d = carried(@test_throws DiagnosticError{ArgumentInvalid} step!(stepped; land_at))
                @test d.call === :step! && d.argument === :land_at && d.reason === :range &&
                      d.value === land_at
            end
            @test stepped.consistent && stepped.executor.clock.t === before.t && stepped.steps == 1
        end
    end

    @testset "an instant within 4 ulps of a step's end or of the clock is passed, and one 5 ulps off gets its step, the ulp the larger of the clock's and the origin's (§10.4, §10.5, D-579)" begin
        ulp = eps(0.3)
        for (t0, origin_ulp) in ((0, ulp), (-1000, eps(1000.0)))
            model = Model(fed(Plant(), "u"); h_max = 1//10)
            for k in (-5, -4, 0, 4, 5)
                init!(model, set(u = (in = 0.0,)); t0)
                steps!(model, 10 * -t0 + 2)
                @test model.executor.clock.t === 0.2
                instant = 0.3 + k * origin_ulp
                step!(model; land_at = instant)
                @test model.executor.clock.t === (k == -5 ? instant : 0.3)
                step!(model; land_at = instant)
                @test model.executor.clock.t === (k == -5 ? 0.3 : k == 5 ? instant : 0.4)
            end
        end
        # The halts of an advance count the same ulp.
        sim = Simulation(fed(Plant(), "u"); h_max = 1//10)
        for (advance!, source, past) in ((instant -> step!(sim; t_until = instant), nothing, 0.4),
                                         (instant -> run!(sim; t_end = instant), EndTimeReached(),
                                          0.3 + 5 * eps(1000.0))),
            (k, halt) in ((4, 0.3), (5, past))
            init!(sim, set(u = (in = 0.0,)); t0 = -1000)
            advance!(0.3 + k * eps(1000.0))
            record = termination(sim)
            @test latest(sim).t === halt && (record === nothing ? nothing : record.source) === source
        end
        # So `k * 0.1` adds no step to ticks at `k//10`, and moves nothing.
        landed(land_at) = begin
            sim = Simulation(fed(Plant(), "u"); h_max = 1//10)
            init!(sim, set(u = (in = 1.0,)); land_at)
            run!(sim; t_end = 60.0)
            logged_cells(sim)
        end
        near = [k * 0.1 for k in 1:600]
        @test count(near .!= (1:600) ./ 10) > 100
        @test same_snapshots(landed(near), landed(()))
    end

    @testset "a run ends at `t_end` itself, its step cut there, and an end within 4 ulps of it counts as it (§2.4, §10.5, §13.5, D-579)" begin
        ended(t_end; land_at = ()) = begin
            sim = Simulation(fed(Plant(), "u"); h_max = 1//10)
            init!(sim, set(u = (in = 1.0,)); land_at)
            run!(sim; t_end)
            @test termination(sim).source === EndTimeReached()
            sim
        end
        long, cut = ended(1.0), ended(0.25)
        @test series(cut, reads()).t == [0.0, 0.1, 0.2, 0.25] && latest(cut).t === 0.25
        # A prefix of the longer run but for its last point.
        @test same_snapshots(retained_part(logged_cells(cut), 1:3), retained_part(logged_cells(long), 1:3))
        # `0.1 + 0.2` is an ulp past the third step's end, which keeps its clock.
        @test 0.1 + 0.2 > 0.3
        for t_end in (0.1 + 0.2, 0.3 + 4eps(0.3), 0.3 - 4eps(0.3))
            @test series(ended(t_end), reads()).t == [0.0, 0.1, 0.2, 0.3]
        end
        @test latest(ended(0.3 - 5eps(0.3))).t === 0.3 - 5eps(0.3)
        # The nearer of the end and a `land_at` instant cuts first, and an instant
        # past the end none.
        @test series(ended(0.25; land_at = [0.22, 0.27]), reads()).t == [0.0, 0.1, 0.2, 0.22, 0.25]
        # A run whose end time the clock has reached takes no step.
        sim = Simulation(fed(Plant(), "u"); h_max = 1//10)
        init!(sim, set(u = (in = 1.0,)))
        @test step!(sim; t_end = 0.0) == 0 && lifecycle(sim) === :stopped
    end
end

function lattices_refused_steps()
    # An origin whose `Float64` moves in steps of 1/8 s.
    far = 1e15

    @testset "a step whose end would take the clock of its start is refused, a due tick among them, and none runs in silence (§10.5, §13.4, D-572)" begin
        # Steps to 0.1, 0.2 and 0.3 past the origin read 1/8, 1/4 and 1/4.
        model = Model(feedback_model(); h_max = 1//10)
        init!(model, set(u = (ref = 0.7,)); t0 = far)
        clocks = Float64[]
        hooks = RecordingHooks(model, 0, clocks, false)
        steps!(model, 2, hooks)
        @test clocks == far .+ [1/8, 1/4]
        err = failure(() -> step!(model, hooks))
        @test err isa StepError{ClockLimit} && err.host === :loop && err.t_entry === far + 1/4
        @test err.cause.reason === :resolution && err.cause.t === far + 1/4 &&
              err.cause.instant == 10^15 + 3//10
        @test err.cursor == CursorFrame(nothing, :none, :integrate, 0, 0)
        @test length(clocks) == 2 && !model.consistent
        # Ticks at the same instants: the third is refused, after boundary zero's
        # and two more.
        ticks = Model(counter_rig(1); h_max = 1, Δt_base = 1//10)
        init!(ticks; t0 = far)
        clocks = Float64[]
        err = failure(() -> steps!(ticks, 3, RecordingHooks(ticks, 0, clocks, false)))
        @test err isa StepError{ClockLimit}
        @test err.cause.reason === :resolution && err.cause.t === far + 1/4 &&
              err.cause.instant == 10^15 + 3//10
        @test clocks == far .+ [1/8, 1/4] && state(ticks, "c").n == 3
        # A proposing method toward the same ticks is refused there too, before an
        # attempt, which alone runs a stage. A state restored at the tie is as well.
        proposing = Model(Group((; r = BareRamp(), a = TickCounter()); sample_times = (; a = Relative(1)));
                          h_max = 1//10, h_min = 1//100, Δt_base = 1//10, algorithm = Scheduled(1.0))
        init!(proposing; t0 = far)
        steps!(proposing, 2)
        @test proposing.stepper.lengths == [1/8, 1/8]
        reopened = Model(proposing.deployment)
        restore!(reopened, checkpoint(proposing))
        for model in (proposing, reopened)
            err = failure(() -> step!(model))
            @test err isa StepError{ClockLimit} && err.cause.reason === :resolution
            @test err.cause.t === far + 1/4 && err.cause.instant == 10^15 + 3//10
            @test err.cursor == CursorFrame(nothing, :none, :integrate, 0, 0)
            @test model.stepper.attempts == 2
        end
        # A `Dual` model meets the tie at the same instant.
        dual = Model(feedback_model(), D8; h_max = 1//10)
        init!(dual, set(u = (ref = D8(0.7),)); t0 = far)
        steps!(dual, 2)
        cause = failure(() -> step!(dual)).cause
        @test cause isa ClockLimit && cause.t === far + 1/4
        # A state restored at the tie meets it at its next step, with no instant
        # skipped (§12.6).
        for (rig, condition) in ((feedback_model(), set(u = (ref = 0.7,))), (counter_rig(1), set()))
            original = Model(rig; h_max = 1//10, Δt_base = 1//10)
            init!(original, condition; t0 = far)
            steps!(original, 2)
            restored = Model(original.deployment)
            restore!(restored, checkpoint(original))
            cause = failure(() -> step!(restored)).cause
            @test cause isa ClockLimit && cause.reason === :resolution &&
                  cause.instant == 10^15 + 3//10
        end
        # A simulation reaches the tie from an unbounded run and is `:errored`,
        # its last boundary the final snapshot.
        sim = Simulation(feedback_model(); h_max = 1//10)
        init!(sim, set(u = (ref = 0.7,)); t0 = far)
        err = failure(() -> run!(sim))
        @test err isa StepError{ClockLimit} && err.cause.reason === :resolution
        @test lifecycle(sim) === :errored && latest(sim).t === far + 1/4
        @test termination(sim).source isa LoopError
        # Periods that the clock resolves run from the same origin.
        coarse = Model(counter_rig(1); h_max = 1, Δt_base = 1//8)
        init!(coarse; t0 = far)
        steps!(coarse, 160)
        @test state(coarse, "c").n == 161 && coarse.executor.clock.t === far + 20
    end

    @testset "a fixed step that would end at the clock of its start is refused, the last of its span included (§10.5, §13.4, D-572)" begin
        ticked() = Group((; c = Plant(), a = TickCounter()); input_wires = ("in" => "c/u",))
        # Ten steps of 0.1 s to a 1 s span: the third would end where the second did.
        model = Model(ticked(); Δt_base = 1, h_max = 1//10, algorithm = Recorder())
        init!(model, set(u = (in = 0.0,)); t0 = far)
        clocks = Float64[]
        err = failure(() -> steps!(model, 3, RecordingHooks(model, 0, clocks, false)))
        @test err isa StepError{ClockLimit}
        @test err.cause.reason === :resolution && err.cause.t === far + 1/4 &&
              err.cause.instant == 10^15 + 3//10
        @test err.cursor == CursorFrame(nothing, :none, :integrate, 0, 0)
        # Refused ahead of the step, which integrates nothing.
        @test clocks == far .+ [1/8, 1/4] && model.stepper.lengths == [1/8, 1/8]
        # Two steps of 0.075 s to a 0.15 s span: the first already reads the
        # tick's clock, and the second is refused, not skipped. The tick does
        # not run at the first.
        model = Model(ticked(); Δt_base = 3//20, h_max = 3//40)
        init!(model, set(u = (in = 0.0,)); t0 = far)
        clocks = Float64[]
        err = failure(() -> steps!(model, 2, RecordingHooks(model, 0, clocks, false)))
        @test err isa StepError{ClockLimit} && err.cause.t === far + 1/8 &&
              err.cause.instant == 10^15 + 3//20
        @test clocks == [far + 1/8] && state(model, "a").n == 1
        # A state restored there refuses the same step, and its tick is not lost (§12.6).
        original = Model(model.deployment)
        init!(original, set(u = (in = 0.0,)); t0 = far)
        step!(original)
        restored = Model(model.deployment)
        restore!(restored, checkpoint(original))
        cause = failure(() -> step!(restored)).cause
        @test cause isa ClockLimit && cause.instant == 10^15 + 3//20
        # A model with no continuous state takes the same steps and meets the same tie.
        ticks = Model(counter_rig(1); Δt_base = 1, h_max = 1//10)
        init!(ticks; t0 = far)
        clocks = Float64[]
        err = failure(() -> steps!(ticks, 3, RecordingHooks(ticks, 0, clocks, false)))
        @test err isa StepError{ClockLimit} && err.cause.instant == 10^15 + 3//10
        @test clocks == far .+ [1/8, 1/4] && state(ticks, "c").n == 1
        # A tie after a `t*`. The origin lies 0.05 s past the float its clock
        # reads, so the first step, to the tick at 0.15 s, moves the clock by two
        # floats and leaves one between them for the event. The second, to the
        # tick at 0.23 s, ends 0.28 s past `far`, which reads 1/4 again.
        rig = Group((; src = Sawtooth(1.0), s = Stamper(0.1), a = TickCounter(), b = TickCounter());
                    local_wires = ("src/q" => "s/sig",),
                    sample_times = (; a = Absolute(1, 15//100), b = Absolute(1, 23//100)))
        model = Model(rig; h_max = 3//20)
        init!(model; t0 = 10^15 + 1//20)
        clocks = Float64[]
        err = failure(() -> steps!(model, 2, RecordingHooks(model, 0, clocks, false)))
        @test clocks == far .+ [1/8, 1/4]
        @test modes(model, "s").t_fired === far + 1/8
        @test err isa StepError{ClockLimit} && err.cause.t === far + 1/4 &&
              err.cause.instant == 10^15 + 28//100
    end

    @testset "a proposed step that would end at the clock of its start is refused, and one as long as the clock resolves goes on (§10.2, §10.5, §13.4, D-572)" begin
        unix = 1.798e9                          # an ulp of 2^-22 s, about 0.24 µs
        proposing(h, rig = Group((; r = BareRamp())); kw...) =
            Model(rig; h_max = 1//100, h_min = 1//10^9, algorithm = Scheduled(h; kw...))
        model = proposing(1e-8)
        init!(model; t0 = unix)
        clocks = Float64[]
        err = failure(() -> step!(model, RecordingHooks(model, 0, clocks, false)))
        @test err isa StepError{ClockLimit} && isempty(clocks)
        @test err.cause.reason === :resolution && err.cause.t === unix
        # The instant is exact: the clock and the length of the attempt taken.
        @test model.stepper.attempts == 1
        @test err.cause.instant - big(Rational{Int}(unix)) == Rational{BigInt}(only(model.stepper.lengths))
        @test err.cursor == CursorFrame(nothing, :none, :integrate, 0, 0)
        @test !model.consistent
        # A tie after a `t*` in its step: the first substep localizes the event at
        # 2 ms, and the one after it is rejected down to one the clock cannot resolve.
        rig = Group((; src = Sawtooth(1.0), s = Stamper(0.002)); local_wires = ("src/q" => "s/sig",))
        model = proposing(5e-3, rig; rejected = (2,), factor = 1e-6)
        init!(model; t0 = unix)
        clocks = Float64[]
        err = failure(() -> step!(model, RecordingHooks(model, 0, clocks, false)))
        @test length(clocks) == 1 && modes(model, "s").t_fired === only(clocks)
        @test only(clocks) ≈ unix + 0.002 atol = 1e-6
        @test err isa StepError{ClockLimit} && err.cause.t === only(clocks)
        @test err.t_entry === unix && model.stepper.attempts == 3
        # The same floor under a proposal the clock resolves runs its steps.
        model = proposing(1e-3, Group((; r = BareRamp(), a = TickCounter());
                                      sample_times = (; a = Absolute(1//100))))
        init!(model; t0 = unix)
        steps!(model, 1000)
        @test model.executor.clock.t === unix + 1 && model.stepper.attempts == 1000
    end

    @testset "a schedule or a bound whose counts leave `Int` is refused at deployment, by the parameter too fine for it (§9.2, §10.5, D-445, D-449, D-578)" begin
        refused(rig, Δt_base; h_max = 1//1, kw...) =
            diagnostics(failure(() -> Deployment(build(rig); h_max, Δt_base, kw...)))
        # A period of `D` base ticks needs `2D` within `Int`, the first due instant
        # and the period past it.
        model = Model(Deployment(build(counter_rig(2^62 - 1)); h_max = 1, Δt_base = 1//2^62))
        init!(model)
        @test model.executor.clock.last_position == typemax(Int) - (2^62 - 1) == 2^62
        d = only(refused(counter_rig(2^62), 1//2^62))
        @test d isa DeploymentInvalid && d.parameter === :Δt_base && d.reason === :range &&
              d.value == 1//2^62
        # A bound whose steps of one span cannot be counted in an `Int`: a
        # thousand-unit span times the bound's denominator, 2^57.
        d = only(refused(counter_rig(1000), 1//1000; h_max = 1//2^60))
        @test d.parameter === :h_max && d.reason === :range && d.value == 1//2^60 &&
              d.related == 1//1000
        fine = Deployment(build(counter_rig(1000)); Δt_base = 1//1000, h_max = 1//2^52)
        @test _grid(fine.h_max, fine.Δt_base, fine.schedule.rows, false).steps == 2^52
        # A bound near half a unit over a denominator of 3^25: a span of 2^30
        # units takes 2^31 steps, but the count `units·q` would leave `Int`.
        h_max = (3^25 ÷ 2)//3^25
        d = only(refused(counter_rig(2^30), 1//1; h_max))
        @test d.parameter === :h_max && d.reason === :range && d.value == h_max
        # A bound whose count `units·q` fits, but whose step count times the
        # unit's denominator would not: a span of `1//(2^33 + 1)` taken in
        # about 2^30 steps.
        d = only(refused(counter_rig(1), 1//(2^33 + 1); h_max = 1//typemax(Int)))
        @test d.parameter === :h_max && d.reason === :range
        # A bound whose denominator in units, 2^124, times the span would wrap
        # `Int128`, to a negative count and to 0.
        for D in (8, 16)
            d = only(refused(counter_rig(D), 2^62//1; h_max = 1//2^62))
            @test d.parameter === :h_max && d.reason === :range
        end
        # The count is of the shortest period's spans, since no span is longer.
        mixed = Group((; c = TickCounter(), d = TickCounter());
                      sample_times = (; c = Relative(2^30), d = Relative(1)))
        @test Deployment(build(mixed); Δt_base = 1, h_max).h_max == h_max
        # A bound past the longest span bounds nothing, however many units it holds.
        coarse = Model(counter_rig(1); Δt_base = 1//10^18, h_max = 100)
        init!(coarse)
        steps!(coarse, 3)
        @test coarse.executor.clock.t === 3e-18
        # A proposing method counts nothing by the bound.
        @test Deployment(build(counter_rig(1000)); Δt_base = 1//1000, h_max = 1//2^60,
                         h_min = 1//2^62, algorithm = BS3()).h_max == 1//2^60
        # Collected with the event parameters' faults in the one throw (D-229).
        @test Set((d.parameter, d.reason)
                  for d in refused(counter_rig(2^62), 1//2^62; firing_budget = 0)) ==
              Set([(:Δt_base, :range), (:firing_budget, :range)])
    end
end

function lattices_exact_clocks()
    @testset "a step's length is the difference of its two clocks, under a bound that divides nothing and a due instant that cuts a span, and a remainder from a `t*` the distance to its step's end (§10.4, §10.5, D-455)" begin
        # Counters due every 0.07 s and 0.1 s, the bound 3/100 s, from the origin
        # 1/7: each span in equal steps whose clocks no float sum reproduces.
        model = Model(two_tick_rig(1//10); Δt_base = 1//100, h_max = 3//100, algorithm = Recorder())
        init!(model, set(u = (in = 0.0,)); t0 = 1//7)
        clocks = Float64[model.executor.clock.t]
        steps!(model, 100, RecordingHooks(model, 0, clocks, false))
        lengths = model.stepper.lengths
        @test length(lengths) == length(clocks) - 1
        @test lengths == diff(clocks)
        @test any(!=(Float64(3//100)), lengths)   # the float distances are not one length

        # Three crossings inside steps of 1/40: each step's first substep takes
        # its offer, and the remainder from its `t*`, a clock on no grid, the
        # distance from that clock to the step's end.
        model = Model(three_stampers(); h_max = 1//40, algorithm = Recorder())
        init!(model)
        clocks = Float64[model.executor.clock.t]
        steps!(model, 20, RecordingHooks(model, 0, clocks, false))
        lengths = model.stepper.lengths
        stars = findall(t -> t !== Float64(round(Int, 40t)//40), clocks)
        @test length(stars) == 3 && length(lengths) == length(clocks) - 1
        @test all(lengths[i] == clocks[i + 1] - clocks[i] for i in stars)
        @test all(lengths[i - 1] == clocks[i + 1] - clocks[i - 1] for i in stars)
        @test all(lengths[i] == clocks[i + 1] - clocks[i]
                  for i in eachindex(lengths) if i ∉ stars && i + 1 ∉ stars)
    end

    @testset "a time typed on the grid is its boundary's clock, from a zero origin and from an exact one (§2.1, §10.5, D-456, D-457)" begin
        # Due instants every 0.3 s and every 0.07 s: every clock is the float
        # nearest its instant, so it reads as the decimal typed.
        for (t0, typed) in ((0, [0.0, 0.3, 0.6, 0.9, 1.2, 0.07, 0.14, 0.21, 0.28, 0.35]),
                            (-3//10, [-0.3, 0.0, 0.3, 0.6, 0.9, -0.23, -0.16, -0.09, -0.02, 0.05]))
            model = Model(two_tick_rig(3//10); h_max = 3//10, Δt_base = 1//100, algorithm = Recorder())
            init!(model, set(u = (in = 0.0,)); t0)
            clocks = Float64[model.executor.clock.t]
            steps!(model, 21, RecordingHooks(model, 0, clocks, false))
            @test last(clocks) === Float64(t0 + 12//10)
            @test typed ⊆ clocks
        end
        # The float origin `-0.3` is its own value, and one step of 0.3 s from it is not `0.0`.
        model = Model(fed(Plant(), "u"); h_max = 3//10)
        init!(model, set(u = (in = 0.0,)); t0 = -0.3)
        step!(model)
        @test model.executor.clock.t === Float64(Rational(-0.3) + 3//10) != 0.0
    end

    @testset "ticks that line up with the steps leave every clock and length, bitwise, for a model that reads time, from an exact origin (§10.5, D-455, D-456, D-577)" begin
        # A lag driven by `sin(3t)`: its stages read the clock, so the two runs
        # agree only where every clock and every length agree.
        driven(others = (;)) = Group((; src = Source(t -> sin(3t)), lag = FirstOrderLag(τ = 0.3), others...);
                                     local_wires = ("src/y" => "lag/u",))
        ticked = Model(driven((; a = TickCounter())); Δt_base = 1//10, h_max = 1//100)
        bare = Model(driven(); h_max = 1//100)
        init!(ticked; t0 = 7//3)
        init!(bare; t0 = 7//3)
        agree = true
        for _ in 1:1000
            step!(ticked)
            step!(bare)
            agree &= ticked.executor.clock.t === bare.executor.clock.t &&
                     state(ticked, "lag") === state(bare, "lag")
        end
        @test agree
    end

    @testset "a state restored into a fresh model steps on the clocks of the model it was taken from, from any origin and anywhere in a span (§10.5, §12.6, D-456, D-457, D-581)" begin
        position(model) = Tuple(getfield(model.position, name) for name in (:start, :due, :steps, :i))
        for t0 in (-0.3, 7//3, 1e9 + 0.1),
            (rig, face, h_max, grid) in ((feedback_model(), :ref, 1//300, (;)),
                                         (two_tick_rig(1//10), :in, 3//100, (; Δt_base = 1//100)))
            taken = Model(rig; h_max, grid...)
            init!(taken, set(u = NamedTuple{(face,)}((0.7,))); t0)
            # from boundary zero, inside a span and at a due instant
            for _ in 1:12
                fresh = Model(taken.deployment)
                restore!(fresh, checkpoint(taken))
                step!(taken)
                step!(fresh)
                @test fresh.executor.clock.t === taken.executor.clock.t &&
                      fresh.executor.xbuf == taken.executor.xbuf && position(fresh) == position(taken)
            end
        end
    end

    @testset "the clock's division rounds once at every magnitude, the plain one below `2^53` (§10.5, D-456, D-458)" begin
        # Against the exact quotient, over the shapes the plain division
        # missed: a quotient just below 2, where an ulp is smallest against
        # it, one past 55 bits, a tiny one and near ties, each signed.
        nearest(dividend, divisor) = Float64(big(dividend) // big(divisor))
        spread(i, range) = first(range) + Int128(hash(i) % length(range))
        shapes = Tuple{Int128,Int128}[]
        for i in 1:4000
            divisor = spread(i, 2^60:2^62) * spread(-i, 2^20:2^40)
            push!(shapes, (2divisor - spread(2i, 1:2^50), divisor))
            push!(shapes, (spread(i, 2^55:2^62) * spread(-i, 1:2^60), spread(2i, 1:2^20)))
            push!(shapes, (spread(i, 1:2^20), spread(-i, 2^60:2^62) * spread(2i, 2^40:2^62)))
            half = spread(2i, 1:2^30)
            push!(shapes, (spread(i, 2^53:2^54 - 1) * half + i % 5 - 2, 2half))
        end
        @test all(_nearest(dividend, divisor) === nearest(dividend, divisor) &&
                  _nearest(-dividend, divisor) === -nearest(dividend, divisor)
                  for (dividend, divisor) in shapes)
        @test _rounded_quotient(Int128(0), Int128(3)) === _nearest(Int128(0), Int128(2)^100) === 0.0
        @test _nearest(typemax(Int128), Int128(1)) === nearest(typemax(Int128), 1)
        # Below `2^53` both integers convert exactly and the one division is
        # today's, so no trajectory there moves.
        small = [(spread(i, -2^53:2^53), spread(-i, 1:2^53)) for i in 1:4000]
        @test all(_nearest(dividend, divisor) === Float64(dividend) / Float64(divisor)
                  for (dividend, divisor) in small)
    end

    @testset "from a wall-clock origin every step's end is the float nearest its instant, boundary zero's the origin itself (§10.5, §12.6, D-456, D-457, D-458)" begin
        # A float near today's `time()` has an ulp of `2^-22`, so over a 0.1 s
        # step its integers pass `2^53` at the origin.
        t0 = 1.7631e9 + 0.123456
        exact(k) = Float64(big(numerator(Rational{Int}(t0))) // big(denominator(Rational{Int}(t0))) +
                           big(k) // 10)
        model = Model(feedback_model(); h_max = 1//10)
        init!(model, set(u = (ref = 0.0,)); t0)
        clocks = Float64[model.executor.clock.t]
        steps!(model, 200, RecordingHooks(model, 0, clocks, false))
        @test clocks == [exact(k) for k in 0:200]
        # A time typed as `t0 + s`, one rounding, is its step's end.
        @test clocks[11:10:end] == [t0 + s for s in 1:20]
        # Boundary zero takes its clock from the same formula, from any
        # wall-clock origin.
        for i in 1:40
            t0 = 1.7e9 + i * 2.5e6 + i / 7
            init!(model, set(u = (ref = 0.0,)); t0)
            @test model.executor.clock.t === t0
            @test checkpoint(model).t === t0
        end
        # A rational origin whose own parts pass `2^53`: `Float64(t₀)` divides
        # the two converted parts and lands an ulp off, the clock does not.
        t₀ = 684943219091290305//514823562239077262
        init!(model, set(u = (ref = 0.0,)); t0 = t₀)
        @test model.executor.clock.t === Float64(big(numerator(t₀)) // big(denominator(t₀))) ===
              1.330442639634298
        @test checkpoint(model).t₀ === t₀
    end

    @testset "a time typed on the step grid fires a `Step` at its boundary, in one snapshot, localized or not (§10.4, §10.5, D-456)" begin
        # At steps of 0.3 s, the third ends at 0.9 itself, where the `Step` is due.
        for localized in (true, false)
            sim = Simulation(Group((; s = Step(; t_step = 0.9, localized))); h_max = 3//10)
            init!(sim)
            run!(sim; t_end = 1.2)
            history = series(sim, reads(y = get_output("s")))
            @test history.t == [0.0, 0.3, 0.6, 0.9, 1.2]
            @test history.y == [0.0, 0.0, 0.0, 1.0, 1.0]
        end
    end
end

function test_lattices()
    lattices_equal_steps()
    lattices_ticks_and_boundaries()
    lattices_clock_limits()
    lattices_cut_steps()
    lattices_refused_steps()
    lattices_exact_clocks()
end
