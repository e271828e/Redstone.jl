# --- localization (§10.4, increment 7) ------------------------------------------
# The input epochs these tests rely on are the real ones since increment 9: a
# batch staged between runs is applied by the drain at the next frame top
# (§11.4) — so a root-input write is always epoch-aligned here, by construction.

# Hooks that record what the model calls them for (D-317): the steps' starts
# counted, the clock at every settled boundary, and `abandon` as `settled!`'s
# answer.
mutable struct RecordingHooks{M} <: StepHooks
    model::M
    starts::Int
    boundaries::Vector{Float64}
    abandon::Bool
end
step_start!(hooks::RecordingHooks) = (hooks.starts += 1; false)
settled!(hooks::RecordingHooks) =
    (push!(hooks.boundaries, hooks.model.exec.clock.t); hooks.abandon)

# Resets where `level` falls to its state. Its derivative is undefined past 0.2,
# which a Heun step from 0 ends beyond with neither stage there.
struct ShortDomain <: AbstractComponent end
x_init(::ShortDomain) = (q = 0.0,)
m_init(::ShortDomain) = (count = 0,)
u_types(::ShortDomain) = (level = Float64,)
y_types(::ShortDomain) = (q = Float64,)
y_state(::ShortDomain, (; x)) = (q = x.q,)
x_deriv(::ShortDomain, (; x, t)) = x.q > 0.2 ? throw(DomainError(x.q)) : (q = 1.0 + 40t,)
short_domain_guard(::ShortDomain, (; x, u)) = x.q - u.level
short_domain_handler(::ShortDomain, (; m)) = (x = (q = 0.0,), m = (count = m.count + 1,))
state_events(::ShortDomain) = (hit = StateEvent(short_domain_guard, short_domain_handler; localized = true),)

function test_localization()
    @testset "a localized event fires at t*, within tol of the true crossing (§10.4)" begin
        # Linear trajectory: RK4 and the cubic Hermite are both exact, so the stamp
        # isolates the localization machinery itself — t* within the bracket width.
        model = Group((; src = Sawtooth(1.0), s = Stamper(0.315));
                      local_wires = ("src/q" => "s/sig",))
        sim = Simulation(model; Δt_frame = 1//10)
        init!(sim)
        step!(sim; t_plus = 0.5)
        @test modes(sim, "s").count == 1
        @test modes(sim, "s").t_fired ≈ 0.315 atol = 1e-6
        @test modes(sim, "s").t_fired ≥ 0.315          # the holding endpoint
        @test signal(sim, "s", :armed) === false         # the t* re-sweep published it
        step!(sim; t_plus = 0.4)                                # sticky: no further edge
        @test modes(sim, "s").count == 1
    end

    @testset "the timing observable: a discarding reset needs t*, not the boundary" begin
        # Bouncer's handler discards the overshoot, so the trajectory itself moves
        # with the firing instant: localized resets give the exact period
        # level/rate at an h-incommensurate level, where boundary-resolution
        # firings would have accumulated a full overshoot per reset.
        sim = Simulation(single(Bouncer(1.0, 0.315)); Δt_frame = 1//10)
        init!(sim)
        run!(sim; t_end = 2.0)                                          # resets at 0.315·k, k = 1..6
        @test modes(sim, "c").count == 6
        @test state(sim, "c").q ≈ 2.0 - 6 * 0.315 atol = 1e-5
    end

    @testset "t* on a nonlinear trajectory is interpolant-accurate, O(h⁴) (§10.4)" begin
        # c(t) = -cos t under the renormalizing project: σ = -cos t + 0.5 crosses
        # at t = π/3, mid-frame. Trials run against the raw interpolated state;
        # the error budget is the Hermite's O(h⁴) plus RK4's own global error.
        model = Group((; src = Rotor(; ω = 1.0, r₀ = SVector(-1.0, 0.0)),
                       s = Stamper(-0.5));
                  local_wires = ("src/c" => "s/sig",))
        sim = Simulation(model; Δt_frame = 1//10)
        init!(sim)
        run!(sim; t_end = 1.5)
        @test modes(sim, "s").count == 1
        @test modes(sim, "s").t_fired ≈ π / 3 atol = 1e-5
    end

    @testset "the θ = 0 validation: an epoch-caused edge fires at the frame top, exactly" begin
        # The root-input write between runs is the epoch seam: the guard jumps at the
        # frame top without crossing anything, σ₀ re-measured under the frame's own
        # u holds, and not localizing is the action — the event falls through to
        # the frame top's ordinary iteration and stamps the indexed grid time.
        # A ramp beside it holds a continuous state, which the edge's step leaves
        # where the same run without the edge does.
        ramped(staged) = begin
            sim = Simulation(Group((; c = Stamper(0.5), r = BareRamp()); input_wires = ("in" => "c/sig",));
                             Δt_frame = 1//10)
            init!(sim, set(u = (in = 0.0,)))
            step!(sim; t_plus = 0.3)
            @test modes(sim, "c").count == 0
            stage!(sim, "in" => staged)              # staged, drained at the next frame top (§11.4)
            step!(sim; t_plus = 0.3)
            sim
        end
        sim, unfired = ramped(1.0), ramped(0.0)
        @test modes(sim, "c").count == 1
        @test modes(sim, "c").t_fired == Float64(4 * sim.model.deployment.Δt_frame)     # the grid point itself
        @test modes(unfired, "c").count == 0
        @test state(sim, "r") === state(unfired, "r")
    end

    @testset "a trigger the validation refuses evaluates no arrival derivative (§10.4, D-182)" begin
        sim = Simulation(fed(ShortDomain(), "level"); Δt_frame = 1//10, algorithm = Heun())
        init!(sim, set(u = (in = 10.0,)))
        stage!(sim, "in" => 0.0)
        step!(sim)
        @test modes(sim, "c").count == 1 && state(sim, "c").q == 0.0
    end

    @testset "t* = tₙ₊₁ exactly degenerates to the grid boundary (§10.4)" begin
        # The ramp reads t, so σ crosses exactly at the frame top: the trigger sees
        # σ₁ = 0, every interior trial is not-holding, and the localization result
        # is discarded — one boundary, one firing, stamping the indexed grid time.
        model = Group((; src = Ramp(0.0), s = Stamper(0.4));
                      local_wires = ("src/out" => "s/sig",))
        sim = Simulation(model; Δt_frame = 1//10)
        init!(sim)
        run!(sim; t_end = 0.6)
        @test modes(sim, "s").count == 1
        @test modes(sim, "s").t_fired == Float64(4 * sim.model.deployment.Δt_frame)
    end

    @testset "a t* clock lies strictly after its step's start, or is its end's boundary, late in a long run (§10.4)" begin
        # From `2^30` an ulp of the clock is about 2.4e-7 s, so a crossing a hair
        # after frame 3's top, or a hair before frame 4's, has a `t_seg + θ★·h`
        # that rounds onto that top. The sawtooth's ramp is read once, to place
        # each crossing.
        t0 = 2^30
        ramp = Simulation(Group((; src = Sawtooth(1.0))); Δt_frame = 1//10)
        init!(ramp; t0)
        step!(ramp; frames = 4)
        q = series(ramp, reads(q = get_output("src", :q))).q
        top_3, top_4 = Float64(t0 + 3//10), Float64(t0 + 4//10)
        for level in (q[4] + 1e-11, q[5] - 1e-7)
            sim = Simulation(Group((; src = Sawtooth(1.0), s = Stamper(level));
                                   local_wires = ("src/q" => "s/sig",)); Δt_frame = 1//10)
            init!(sim; t0)
            run!(sim; t_end = Float64(t0) + 0.5)
            @test modes(sim, "s").count == 1
            @test top_3 < modes(sim, "s").t_fired ≤ top_4
            times = series(sim, reads()).t
            @test allunique(times)
        end
        # A root exactly at the step's end folds into its boundary even where
        # `t_seg + h′` falls an ulp short of the end: here frame 3's top is
        # `1e-5`, the step starting from `-0.09999`. The non-localized run's
        # boundary count is the reference.
        t0 = -3//10 + 1//100_000
        base = Simulation(Group((; src = Sawtooth(1.0), s = Stamper(10.0));
                                local_wires = ("src/q" => "s/sig",)); Δt_frame = 1//10)
        init!(base; t0)
        run!(base; t_end = Float64(t0) + 0.5)
        history = series(base, reads(q = get_output("src", :q)))
        top_3 = (; t = history.t[only(findall(==(3), history.frame))],
                 q = history.q[only(findall(==(3), history.frame))])
        @test Float64(-1//10 + 1//100_000) + (top_3.t - Float64(-1//10 + 1//100_000)) < top_3.t
        sim = Simulation(Group((; src = Sawtooth(1.0), s = Stamper(top_3.q));
                               local_wires = ("src/q" => "s/sig",)); Δt_frame = 1//10)
        init!(sim; t0)
        run!(sim; t_end = Float64(t0) + 0.5)
        @test modes(sim, "s").t_fired == top_3.t
        @test length(series(sim, reads()).t) == length(series(base, reads()).t)
    end

    @testset "multiple crossings in one frame: earliest first, re-localized on the remainder" begin
        two_stamper_model() = Group(
                     (; src = Sawtooth(1.0), s1 = Stamper(0.31), s2 = Stamper(0.34));
                     local_wires = ("src/q" => "s1/sig",
                              "src/q" => "s2/sig"))
        sim = Simulation(two_stamper_model(); Δt_frame = 1//10)
        init!(sim)
        @test_logs run!(sim; t_end = 0.5)                               # both localize: no degradation
        @test modes(sim, "s1").t_fired ≈ 0.31 atol = 1e-6
        @test modes(sim, "s2").t_fired ≈ 0.34 atol = 1e-6
        @test modes(sim, "s1").t_fired < modes(sim, "s2").t_fired

        # A tie is one localization: both edges stand at the shared t* and fire
        # together inside that boundary's iteration — so a budget of 1 suffices,
        # and no ChatteringBudget degradation is seen.
        tied_model = Group(
                   (; src = Sawtooth(1.0), s1 = Stamper(0.315), s2 = Stamper(0.315));
                   local_wires = ("src/q" => "s1/sig",
                            "src/q" => "s2/sig"))
        tied_sim = Simulation(tied_model; Δt_frame = 1//10, localization_budget = 1)
        init!(tied_sim)
        @test_logs run!(tied_sim; t_end = 0.5)
        @test modes(tied_sim, "s1").t_fired == modes(tied_sim, "s2").t_fired
        @test modes(tied_sim, "s1").t_fired ≈ 0.315 atol = 1e-6
        @test writer_status(latest(tied_sim), "loop").totals.chattering == 0

        # Distinct crossings under budget 1: the earliest localizes, the second
        # spends nothing — it degrades to boundary granularity under the report,
        # stamping the frame top.
        distinct_sim = Simulation(two_stamper_model(); Δt_frame = 1//10, localization_budget = 1)
        init!(distinct_sim)
        run!(distinct_sim; t_end = 0.5)             # the degradation reports on the loop's cell (§11.8)
        @test modes(distinct_sim, "s1").t_fired ≈ 0.31 atol = 1e-6
        @test modes(distinct_sim, "s2").t_fired == Float64(4 * distinct_sim.model.deployment.Δt_frame)
        loop_status = writer_status(latest(distinct_sim), "loop")
        # frame 4's report, folded at frame 5's top
        d = only(loop_status.recent)
        @test d isa ChatteringBudget
        @test d.path == "s2" && d.event == :cross
        @test d.budget == 1 && d.count == 1 &&
              d.t == 0.4
        @test loop_status.totals.chattering == 1
    end

    @testset "the stop is tol·h in time, not tol·h′ over the remainder (§10.4, D-133)" begin
        # s1 crosses at 0.399, s2 at 0.39995, tol·h = 1e-4. s1 localizes on the
        # whole frame; the remainder s2 re-triggers on is ≈1 ms, and the bracket
        # ITP's first two trials leave, (0.937, 1] of it, is already narrower
        # than tol·h: the holding endpoint is the frame top, so the crossing
        # folds into its ordinary iteration, 5e-5 late and within tolerance. A
        # per-segment tol·h′ would have kept trying, to 0.39995.
        model = Group((; src = Sawtooth(1.0), s1 = Stamper(0.399), s2 = Stamper(0.39995));
                      local_wires = ("src/q" => "s1/sig", "src/q" => "s2/sig"))
        sim = Simulation(model; Δt_frame = 1//10, localization_tol = 1e-3)
        init!(sim)
        @test_logs run!(sim; t_end = 0.5)
        @test modes(sim, "s1").t_fired ≈ 0.399 atol = 1e-4
        @test modes(sim, "s1").t_fired < Float64(4 * sim.model.deployment.Δt_frame)
        @test modes(sim, "s2").t_fired == Float64(4 * sim.model.deployment.Δt_frame)
        @test modes(sim, "s1").count == 1 && modes(sim, "s2").count == 1
    end

    @testset "budget exhaustion degrades to boundary granularity, reported (§10.4, §11.8)" begin
        # The relaxer re-arms 1 ms below its level, so each remainder re-crosses
        # within the frame: 8 localizations at 50..57 ms spend the default budget,
        # the 9th trigger reports — naming the event and the count — and fires in
        # the frame top's ordinary iteration. The remainder had already completed,
        # so the run proceeds, at boundary granularity for that frame alone.
        sim = Simulation(single(Relaxer(1.0, 0.05, 0.001)); Δt_frame = 1//10)
        init!(sim)
        # The report lands in the run's only frame, past that frame's own top: no
        # later drain exists, so no snapshot can carry it — the run's-end sweep
        # presents it through the logging backend instead, the tail's renderer of
        # last resort (§11.8, D-201).
        @test_logs (:warn, r"ChatteringBudget from loop, past the final snapshot's " *
                           r"account: `c`\.") #=
            =# run!(sim; t_end = 0.1)
        @test modes(sim, "c").count == 9               # 8 at t*, 1 at the frame top
        @test state(sim, "c").q ≈ 0.049 atol = 1e-12   # the frame-top firing re-armed it

        # Every frame chatters. A replay's drain folds the frame's own cell as
        # the live drain does, so the replayed account carries the reports the
        # original's did (§11.8, D-317).
        relaxed = Simulation(single(Relaxer(1.0, 0.05, 0.001)); Δt_frame = 1//10)
        init!(relaxed)
        step!(relaxed; frames = 3)
        original_status = writer_status(latest(relaxed), "loop")
        @test original_status.totals.chattering == 2   # frames 1 and 2, folded at the next tops
        step!(relaxed; frames = 2)                     # the recording runs past the replay's end
        replayed_sim = Simulation(single(Relaxer(1.0, 0.05, 0.001)); Δt_frame = 1//10)
        init!(replayed_sim)
        replay!(replayed_sim, trace(relaxed))
        @test_logs (:warn, r"ChatteringBudget from loop") run!(replayed_sim; t_end = 0.3)
        @test mode(replayed_sim) === :replay           # every drain was the replay's
        @test writer_status(latest(replayed_sim), "loop").totals.chattering ==
              original_status.totals.chattering
    end

    @testset "the gate idiom localizes; a gate flip is an epoch edge (§10.4)" begin
        gated_model() = Group((; src = Sawtooth(1.0), s = GatedStamper(0.315));
                              local_wires = ("src/q" => "s/sig",),
                              input_wires = ("gate" => "s/gate",))
        b = build(gated_model())
        @test b.events.components[index_of(b.structure, "s")].policies === (cross = :localized,)

        # Gate true from the start: the Bool factor is constant over the bracket
        # and the continuous atom localizes as such.
        sim = Simulation(gated_model(); Δt_frame = 1//10)
        init!(sim, set(u = (gate = true,)))
        run!(sim; t_end = 0.5)
        @test modes(sim, "s").t_fired ≈ 0.315 atol = 1e-6

        # Gate flipped at a frame top, with σ already past the level: the edge is
        # the u seam's, σ₀ holds under the frame's own u, and the event fires at
        # the frame top exactly — epoch-caused, never root-found.
        sim2 = Simulation(gated_model(); Δt_frame = 1//10)
        init!(sim2, set(u = (gate = false,)))
        step!(sim2; t_plus = 0.5)
        @test modes(sim2, "s").count == 0              # gate down: -one(σ) throughout
        stage!(sim2, "gate" => true)                            # the u seam, through the drain (§11.4)
        step!(sim2; t_plus = 0.3)
        @test modes(sim2, "s").count == 1
        @test modes(sim2, "s").t_fired == Float64(6 * sim2.model.deployment.Δt_frame)
    end

    @testset "ticks are never due at t*: the discrete tier holds through it (§10.4)" begin
        # A sampled consumer beside a localized event: the t* boundary runs the
        # full event phase but no g update — a spurious tick there would add the
        # mid-frame sample 0.1·q(t*) to the accumulator.
        model = Group((; src = Sawtooth(1.0), s = Stamper(0.315), ctl = DiscreteAccumulator(1.0));
                      local_wires = ("src/q" => "s/sig",
                               "src/q" => "ctl/e"))
        sim = Simulation(model; Δt_frame = 1//10, Δt_base = 1//10)
        init!(sim)
        run!(sim; t_end = 0.5)
        @test modes(sim, "s").count == 1               # the event did localize
        @test state(sim, "ctl").acc ≈ 0.1 * (0.0 + 0.1 + 0.2 + 0.3 + 0.4 + 0.5) rtol = 1e-9
    end

    @testset "the two deployment keywords are validated with their siblings (§10.4)" begin
        model = single(Bouncer(1.0, 0.315))
        d = only(diagnostics(failure(() -> Simulation(model; Δt_frame = 1//10, localization_tol = 0.0))))
        @test d isa DeploymentInvalid && d.parameter === :localization_tol
        d = only(diagnostics(failure(() -> Simulation(model; Δt_frame = 1//10, localization_tol = -1e-3))))
        @test d isa DeploymentInvalid && d.parameter === :localization_tol
        d = only(diagnostics(failure(() -> Simulation(model; Δt_frame = 1//10, localization_tol = Inf))))
        @test d isa DeploymentInvalid && d.parameter === :localization_tol && d.reason === :range && d.value === Inf
        for bad in (0, true, big(2)^70)
            d = only(diagnostics(failure(() -> Simulation(model; Δt_frame = 1//10, localization_budget = bad))))
            @test d isa DeploymentInvalid && d.parameter === :localization_budget && d.value === bad
        end
    end

    @testset "localization compiles out at a non-nominal activation (§9.4, D-052)" begin
        # Events are outside every non-nominal executable set, so the frame loop's
        # fast-path key is off: the bare step, no arrival machinery, no reset.
        dual_model = Model(single(Bouncer(1.0, 0.315)), D8; Δt_frame = 1//10)
        @test !dual_model.exec.has_localized
        init!(dual_model)
        frames!(dual_model, 5)                 # `run!` to 0.5
        @test ForwardDiff.value(state(dual_model, "c").q) ≈ 0.5 rtol = 1e-12
    end

    @testset "gate 3: localized frames do not allocate (§9.8)" begin
        # A quiet frame pays the arrival sweep and the trigger scan, nothing else.
        quiet_model = Group((; src = Sawtooth(0.1), s = Stamper(100.0));
                            local_wires = ("src/q" => "s/sig",))
        quiet_sim = Simulation(quiet_model; Δt_frame = 1//10)
        init!(quiet_sim)
        run!(quiet_sim; t_end = 0.2)
        none_ignored = String[]             # the advance's argument (D-260, D-547)
        # The model's frame allocates nothing; the loop's hooks add the frame
        # top's publication, the carve-out (§9.8, §11.2, D-317). The no-hooks
        # frame runs on a standalone model, the simulation's being claimed (D-318).
        quiet_standalone = Model(quiet_sim.model.deployment)
        init!(quiet_standalone)
        frames!(quiet_standalone, 2)
        @test allocated_bytes(frame!, quiet_standalone, 3) == 0
        quiet_hooks = LoopHooks(quiet_sim, nothing, none_ignored)
        quiet_bytes = allocated_bytes(publish!, quiet_sim)
        @test allocated_bytes(frame!, quiet_sim.model, 3, quiet_hooks) == quiet_bytes

        # A localizing frame: one crossing, θ = 0 validation, ẋₙ₊₁, the bracketing
        # trials, the t* boundary and the remainder — all against preallocated
        # buffers, re-run from init! each sample. What it allocates is exactly the
        # two boundaries' own publications, the t* one's and the frame top's —
        # the framework-side carve-out (§9.8, §11.2) — and nothing of the
        # localization machinery's.
        localizing_sim = Simulation(single(Bouncer(1.0, 0.07)); Δt_frame = 1//10)
        init!(localizing_sim; log_signals = false, log_status = false)
        publish_bytes = allocated_bytes(publish!, localizing_sim)
        hooks = LoopHooks(localizing_sim, nothing, none_ignored)
        init!(localizing_sim; log_signals = false, log_status = false); frame!(localizing_sim.model, 1, hooks)   # warm the localizing frame
        init!(localizing_sim; log_signals = false, log_status = false)
        @test allocated_bytes(frame!, localizing_sim.model, 1, hooks) == 2 * publish_bytes
        localizing_standalone = Model(localizing_sim.model.deployment)
        init!(localizing_standalone); frame!(localizing_standalone, 1)
        init!(localizing_standalone)
        @test allocated_bytes(frame!, localizing_standalone, 1) == 0
    end

    @testset "a model steps its frame under no hooks, and the hooks see every settled boundary (§10.4, D-317)" begin
        # A t* in frame 4 and a base tick at every frame top: the model stepped
        # alone reaches the state the loop reaches, component by component.
        deployment = Deployment(build(Group((; src = Sawtooth(1.0), s = Stamper(0.315),
                                               ctl = DiscreteAccumulator(1.0));
                                            local_wires = ("src/q" => "s/sig",
                                                           "src/q" => "ctl/e")));
                                Δt_frame = 1//10, Δt_base = 1//10)
        model = Model(deployment)
        init!(model)
        frames!(model, 10)
        sim = Simulation(deployment)
        init!(sim)
        run!(sim; t_end = 1.0)
        @test sim.run.frame == 10
        for path in ("src", "s", "ctl")
            @test state(model, path) == state(sim, path)
        end
        @test modes(model, "s") == modes(sim, "s")
        @test checkpoint(model).t == 1.0
        # The model's restore settles the restored boundary through the hooks it
        # is handed, once (§12.6, D-319).
        twin = Model(deployment)
        hooks = RecordingHooks(twin, 0, Float64[], false)
        restore!(twin, checkpoint(model); hooks)
        @test hooks.starts == 0 && hooks.boundaries == [1.0]

        # Ten tops, and the frame with the t* settles twice: at t* and at its top.
        model = Model(deployment)
        init!(model)
        hooks = RecordingHooks(model, 0, Float64[], false)
        @test [frame!(model, k, hooks) for k in 1:10] == fill(false, 10)
        @test hooks.starts == 10
        @test length(hooks.boundaries) == 11
        t_star = modes(model, "s").t_fired
        @test t_star ≈ 0.315 atol = 1e-6
        @test hooks.boundaries[4:5] == [t_star, Float64(4 * deployment.Δt_frame)]

        # A `true` at the first t* abandons the frame there: the clock stays at
        # t*, the frame top is never reached, and the remainder never runs.
        model = Model(deployment)
        init!(model)
        frames!(model, 3)
        hooks = RecordingHooks(model, 0, Float64[], true)
        @test frame!(model, 4, hooks) === true
        @test hooks.boundaries == [t_star]
        @test model.exec.clock.t == t_star
        @test state(model, "src").q ≈ t_star atol = 1e-12
        @test modes(model, "s").count == 1
        # The clock inside the frame is no state to take (§12.6, D-319).
        d = carried(@test_throws DiagnosticError{CheckpointMidFrame} checkpoint(model))
        @test d.frame == 4 && d.t_frame == Float64(4 * deployment.Δt_frame) && d.t == model.exec.clock.t

        # A `true` at the frame top is `frame!`'s return too, in a frame with no t*.
        model = Model(deployment)
        init!(model)
        hooks = RecordingHooks(model, 0, Float64[], true)
        @test frame!(model, 1, hooks) === true
        @test hooks.boundaries == [Float64(deployment.Δt_frame)]

        # A `D8` model steps its frame too, its events compiled out (§9.4).
        dual_model = Model(deployment, D8)
        init!(dual_model)
        @test frame!(dual_model, 1) === false
        @test ForwardDiff.value(state(dual_model, "src").q) ≈ 0.1 rtol = 1e-12
    end

    @testset "the frame loop allocates its publications and nothing else per frame (§9.8, §11.2)" begin
        # The quiet model of gate 3, at a step where nothing fires in 2000
        # frames: each frame publishes one boundary and localizes nothing. The
        # difference of two advances cancels what a call pays once, and both
        # cross frame 512, where a boxed `Int` read would start to allocate.
        sim = Simulation(Group((; src = Sawtooth(0.1), s = Stamper(100.0));
                               local_wires = ("src/q" => "s/sig",)); Δt_frame = 1//1000)
        init!(sim; log_signals = false, log_status = false)
        step!(sim; frames = 10)
        publish_bytes = allocated_bytes(publish!, sim)
        advance(n) = (init!(sim; log_signals = false, log_status = false); allocated_bytes(step!, sim; frames = n))
        advance(1000)
        @test advance(2000) - advance(1000) == 1000 * publish_bytes
        @test modes(sim, "s").count == 0

        # An honoured requester that never holds: the stop check reads every
        # publication's flags, and adds nothing (§13.5, D-537).
        watched = Simulation(Group((; src = Sawtooth(0.1), mon = Overload(100.0),
                                      stop = StopRequest(reason = "never"));
                                   local_wires = ("src/q" => "mon/sig", "mon/tripped" => "stop/u"));
                             Δt_frame = 1//1000)
        init!(watched; log_signals = false, log_status = false)
        step!(watched; frames = 10)
        watched_bytes = allocated_bytes(publish!, watched)
        advance_watched(n) = (init!(watched; log_signals = false, log_status = false);
                              allocated_bytes(step!, watched; frames = n))
        advance_watched(1000)
        @test advance_watched(2000) - advance_watched(1000) == 1000 * watched_bytes
        @test latest(watched).frame == 1000                  # the last advance ran whole
    end

    @testset "a one-frame step! allocates nothing, a device rostered or not, a stop requester or not (§9.8, §12.6, D-547)" begin
        quiet() = Simulation(Group((; src = Sawtooth(0.1), s = Stamper(100.0));
                                   local_wires = ("src/q" => "s/sig",)); Δt_frame = 1//1000)
        rostered = quiet()
        attach!(rostered, Pad("a"), Enumerated())
        watched = Simulation(Group((; src = Sawtooth(0.1), mon = Overload(100.0),
                                      stop = StopRequest(reason = "never"));
                                   local_wires = ("src/q" => "mon/sig", "mon/tripped" => "stop/u"));
                             Δt_frame = 1//1000)
        for sim in (quiet(), rostered, watched)
            init!(sim)
            for _ in 1:1000                                  # past 511, where an `Int` boxes
                step!(sim)
            end
            @test allocated_bytes(step!, sim) == 0
            @test allocated_bytes(step!, sim; frames = 1) == 0
        end
    end
end
