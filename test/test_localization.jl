# --- localization (§10.4, increment 7) ------------------------------------------
# The input epochs these tests rely on are the real ones since increment 9: a
# batch staged between runs is applied by the drain at the next step's start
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
    (push!(hooks.boundaries, hooks.model.executor.clock.t); hooks.abandon)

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
        sim = Simulation(model; h_max = 1//10)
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
        sim = Simulation(single(Bouncer(1.0, 0.315)); h_max = 1//10)
        init!(sim)
        run!(sim; t_end = 2.0)                                          # resets at 0.315·k, k = 1..6
        @test modes(sim, "c").count == 6
        @test state(sim, "c").q ≈ 2.0 - 6 * 0.315 atol = 1e-5
    end

    @testset "t* on a nonlinear trajectory is interpolant-accurate, O(h⁴) (§10.4)" begin
        # c(t) = -cos t under the renormalizing project: σ = -cos t + 0.5 crosses
        # at t = π/3, inside a step. Trials run against the raw interpolated state;
        # the error budget is the Hermite's O(h⁴) plus RK4's own global error.
        model = Group((; src = Rotor(; ω = 1.0, r₀ = SVector(-1.0, 0.0)),
                       s = Stamper(-0.5));
                  local_wires = ("src/c" => "s/sig",))
        sim = Simulation(model; h_max = 1//10)
        init!(sim)
        run!(sim; t_end = 1.5)
        @test modes(sim, "s").count == 1
        @test modes(sim, "s").t_fired ≈ π / 3 atol = 1e-5
    end

    @testset "the θ = 0 validation: an epoch-caused edge fires at the step's end, exactly" begin
        # The root-input write between runs is the epoch seam: the guard jumps at the
        # step's start without crossing anything, σ₀ re-measured under the step's own
        # u holds, and not localizing is the action — the event falls through to
        # the step's end's ordinary iteration and stamps the indexed grid time.
        # A ramp beside it holds a continuous state, which the edge's step leaves
        # where the same run without the edge does.
        ramped(staged) = begin
            sim = Simulation(Group((; c = Stamper(0.5), r = BareRamp()); input_wires = ("in" => "c/sig",));
                             h_max = 1//10)
            init!(sim, set(u = (in = 0.0,)))
            step!(sim; t_plus = 0.3)
            @test modes(sim, "c").count == 0
            stage!(sim, "in" => staged)              # drained at the next step's start (§11.4)
            step!(sim; t_plus = 0.3)
            sim
        end
        sim, unfired = ramped(1.0), ramped(0.0)
        @test modes(sim, "c").count == 1
        @test modes(sim, "c").t_fired == 0.4     # the grid point itself
        @test modes(unfired, "c").count == 0
        @test state(sim, "r") === state(unfired, "r")
    end

    @testset "a trigger the validation refuses evaluates no arrival derivative (§10.4, D-182)" begin
        sim = Simulation(fed(ShortDomain(), "level"); h_max = 1//10, algorithm = Heun())
        init!(sim, set(u = (in = 10.0,)))
        stage!(sim, "in" => 0.0)
        step!(sim)
        @test modes(sim, "c").count == 1 && state(sim, "c").q == 0.0
    end

    @testset "t* = tₙ₊₁ exactly degenerates to the grid boundary (§10.4)" begin
        # The ramp reads t, so σ crosses exactly at a step's end: the trigger sees
        # σ₁ = 0, every interior trial is not-holding, and the localization result
        # is discarded — one boundary, one firing, stamping the indexed grid time.
        model = Group((; src = Ramp(0.0), s = Stamper(0.4));
                      local_wires = ("src/out" => "s/sig",))
        sim = Simulation(model; h_max = 1//10)
        init!(sim)
        run!(sim; t_end = 0.6)
        @test modes(sim, "s").count == 1
        @test modes(sim, "s").t_fired == 0.4
    end

    @testset "a t* clock lies strictly after its step's start, or is its end's boundary, late in a long run (§10.4)" begin
        # From `2^30` an ulp of the clock is about 2.4e-7 s, so a crossing a hair
        # after the third step's end, or a hair before the fourth's, has a
        # `t + θ★·h` that rounds onto that end. The sawtooth's ramp is read once, to place
        # each crossing.
        t0 = 2^30
        ramp = Simulation(Group((; src = Sawtooth(1.0))); h_max = 1//10)
        init!(ramp; t0)
        step!(ramp; steps = 4)
        q = series(ramp, reads(q = get_output("src", :q))).q
        end_3, end_4 = Float64(t0 + 3//10), Float64(t0 + 4//10)
        for level in (q[4] + 1e-11, q[5] - 1e-7)
            sim = Simulation(Group((; src = Sawtooth(1.0), s = Stamper(level));
                                   local_wires = ("src/q" => "s/sig",)); h_max = 1//10)
            init!(sim; t0)
            run!(sim; t_end = Float64(t0) + 0.5)
            @test modes(sim, "s").count == 1
            @test end_3 < modes(sim, "s").t_fired ≤ end_4
            times = series(sim, reads()).t
            @test allunique(times)
        end
        # A root exactly at the step's end folds into its boundary even where
        # `t + h` falls an ulp short of the end: here the third step's end is
        # `1e-5`, that step starting from `-0.09999`. The non-localized run's
        # boundary count is the reference.
        t0 = -3//10 + 1//100_000
        base = Simulation(Group((; src = Sawtooth(1.0), s = Stamper(10.0));
                                local_wires = ("src/q" => "s/sig",)); h_max = 1//10)
        init!(base; t0)
        run!(base; t_end = Float64(t0) + 0.5)
        history = series(base, reads(q = get_output("src", :q)))
        end_3 = (; t = history.t[4], q = history.q[4])
        @test Float64(-1//10 + 1//100_000) + (end_3.t - Float64(-1//10 + 1//100_000)) < end_3.t
        sim = Simulation(Group((; src = Sawtooth(1.0), s = Stamper(end_3.q));
                               local_wires = ("src/q" => "s/sig",)); h_max = 1//10)
        init!(sim; t0)
        run!(sim; t_end = Float64(t0) + 0.5)
        @test modes(sim, "s").t_fired == end_3.t
        @test length(series(sim, reads()).t) == length(series(base, reads()).t)
    end

    @testset "multiple crossings in one step: earliest first, re-localized on the remainder" begin
        two_stamper_model() = Group(
                     (; src = Sawtooth(1.0), s1 = Stamper(0.31), s2 = Stamper(0.34));
                     local_wires = ("src/q" => "s1/sig",
                              "src/q" => "s2/sig"))
        sim = Simulation(two_stamper_model(); h_max = 1//10)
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
        tied_sim = Simulation(tied_model; h_max = 1//10, localization_budget = 1)
        init!(tied_sim)
        @test_logs run!(tied_sim; t_end = 0.5)
        @test modes(tied_sim, "s1").t_fired == modes(tied_sim, "s2").t_fired
        @test modes(tied_sim, "s1").t_fired ≈ 0.315 atol = 1e-6
        @test writer_status(latest(tied_sim), "loop").totals.chattering == 0

        # Distinct crossings under budget 1: the earliest localizes, the second
        # spends nothing — it degrades to boundary granularity under the report,
        # stamping the step's end.
        distinct_sim = Simulation(two_stamper_model(); h_max = 1//10, localization_budget = 1)
        init!(distinct_sim)
        run!(distinct_sim; t_end = 0.5)             # the degradation reports on the loop's cell (§11.8)
        @test modes(distinct_sim, "s1").t_fired ≈ 0.31 atol = 1e-6
        @test modes(distinct_sim, "s2").t_fired == 0.4
        loop_status = writer_status(latest(distinct_sim), "loop")
        # the fourth step's report, folded at the fifth's start
        d = only(loop_status.recent)
        @test d isa ChatteringBudget
        @test d.path == "s2" && d.event == :cross
        @test d.budget == 1 && d.count == 1 &&
              d.t == 0.4
        @test loop_status.totals.chattering == 1
    end

    @testset "the bracket stops at a fraction of the length of the step the crossing lies in, whatever a t* leaves of it, or at a width in seconds (§10.4, D-133, D-582)" begin
        # s1 crosses at 0.399, s2 at 0.39995, in a step from 0.3 to 0.4. Under a
        # width of 1e-4 s, s1 localizes on the whole step. The remainder s2
        # re-triggers on is ≈1 ms, and the bracket ITP's first two trials leave,
        # (0.937, 1] of it, is already narrower than that: the holding endpoint is
        # the step's end, so the crossing folds into its ordinary iteration, 5e-5
        # late and within tolerance. A width that scaled with the remainder would
        # have kept trying, to 0.39995.
        rig(others = (;)) = Group((; src = Sawtooth(1.0), s1 = Stamper(0.399), s2 = Stamper(0.39995), others...);
                                  local_wires = ("src/q" => "s1/sig", "src/q" => "s2/sig"),
                                  sample_times = map(_ -> Absolute(1//10), others))
        ticked = rig((; a = TickCounter()))
        fired(root; kw...) = begin
            sim = Simulation(root; kw...)
            init!(sim)
            @test_logs run!(sim; t_end = 0.5)
            @test modes(sim, "s1").count == modes(sim, "s2").count == 1
            (modes(sim, "s1").t_fired, modes(sim, "s2").t_fired)
        end
        # A thousandth of the step is that width under a longer bound too, and
        # under a proposing method.
        adaptive = (; h_max = 1, h_min = 1//10^6, algorithm = BS3())
        for (root, kw) in ((rig(), (; h_max = 1//10, localization_reltol = 1e-3)),
                           (ticked, (; h_max = 1, localization_reltol = 1e-3)),
                           (ticked, (; adaptive..., localization_reltol = 1e-3)),
                           (rig(), (; h_max = 1//10, localization_abstol = 1e-4)),
                           (ticked, (; adaptive..., localization_abstol = 1e-4)))
            (first_fired, second_fired) = fired(root; kw...)
            @test first_fired ≈ 0.399 atol = 1e-4
            @test first_fired < 0.4 && second_fired === 0.4
        end
        # A tenth of the width localizes s2, by either keyword.
        for kw in ((; localization_reltol = 1e-4), (; localization_abstol = 1e-5))
            @test last(fired(rig(); h_max = 1//10, kw...)) ≈ 0.39995 atol = 1e-5
        end
        # The width in seconds is the same whatever the step, where the fraction
        # is not: from a step of 0.4 s the fraction stops at 4e-4.
        (absolute, relative) = map(((; localization_abstol = 1e-8), (; localization_reltol = 1e-1))) do kw
            sim = Simulation(Group((; src = Rotor(; ω = 1.0, r₀ = SVector(-1.0, 0.0)), s = Stamper(-0.95));
                                   local_wires = ("src/c" => "s/sig",)); h_max = 4//10, kw...)
            init!(sim)
            step!(sim)
            modes(sim, "s").t_fired
        end
        # The holding end of the bracket lies within the width past the crossing.
        @test 1e-8 < relative - absolute ≤ 0.1 * 0.4
        # The fraction is of the step and not of `h_max`: a tenth of a 4 s bound is
        # the whole step, which would leave the crossing at its end.
        bounded = Simulation(Group((; src = Rotor(; ω = 1.0, r₀ = SVector(-1.0, 0.0)), s = Stamper(-0.95),
                                    a = TickCounter()); local_wires = ("src/c" => "s/sig",),
                                   sample_times = (; a = Absolute(4//10))); h_max = 4, localization_reltol = 1e-1)
        init!(bounded)
        step!(bounded; t_until = 0.4)
        @test modes(bounded, "s").t_fired ≈ relative atol = 1e-12
    end

    @testset "a run restored at a `t*` localizes the step's next crossing as the run that went on, in a whole step and in one that `land_at` or `t_end` cuts (§10.4, §12.6, D-446, D-582)" begin
        # An underdamped response crosses both levels in its first step of 0.4 s, on
        # a curve, so that ITP takes other trials under another tolerance. The first
        # crossing asks for a stop.
        crossed((lower, upper)) = Simulation(
            Group((; f = TransferFunction(num = (1.0,), den = (0.02, 0.01, 1.0)), mon = Overload(lower),
                   stop = StopRequest(reason = "crossed"), s = Stamper(upper));
                  input_wires = ("in" => "f/u",),
                  local_wires = ("f/y" => "mon/sig", "mon/tripped" => "stop/u", "f/y" => "s/sig"));
            h_max = 4//10, localization_reltol = 1e-3)
        point = set(u = (in = 1.0,))
        for (levels, land_at, t_end) in (((0.2, 1.2), (), 0.4), ((0.1, 0.9), 0.35, 0.4),
                                         ((0.1, 0.9), (), 0.35))
            whole, halted, restored = crossed(levels), crossed(levels), crossed(levels)
            init!(whole, point; land_at)
            run!(whole; t_end, ignore_stop_requests = :all)
            init!(halted, point; land_at)
            run!(halted; t_end)
            restore!(restored, checkpoint(halted))
            run!(restored; t_end, ignore_stop_requests = :all)
            times = series(whole, reads()).t
            @test 0 < latest(halted).t === times[2] < times[3] < 0.35
            @test series(restored, reads()).t == times[2:end]
            @test restored.model.executor.xbuf == whole.model.executor.xbuf
        end
    end

    @testset "budget exhaustion degrades to boundary granularity, reported (§10.4, §11.8)" begin
        # The relaxer re-arms 1 ms below its level, so each remainder re-crosses
        # within the step: 8 localizations at 50..57 ms spend the default budget,
        # the 9th trigger reports — naming the event and the count — and fires in
        # the step's end's ordinary iteration. The remainder had already completed,
        # so the run proceeds, at boundary granularity for that step alone.
        sim = Simulation(single(Relaxer(1.0, 0.05, 0.001)); h_max = 1//10)
        init!(sim)
        # The report lands in the run's only step, past that step's own start: no
        # later drain exists, so no snapshot can carry it — the run's-end sweep
        # presents it through the logging backend instead, the tail's renderer of
        # last resort (§11.8, D-201).
        @test_logs (:warn, r"ChatteringBudget from loop, past the final snapshot's " *
                           r"account: `c`\.") #=
            =# run!(sim; t_end = 0.1)
        @test modes(sim, "c").count == 9               # 8 at t*, 1 at the step's end
        @test state(sim, "c").q ≈ 0.049 atol = 1e-12   # the last firing re-armed it

        # Every step chatters, one episode. A replay's drain folds the step's own
        # cell as the live drain does, so the replayed account carries the report
        # the original's did (§11.8, D-317).
        relaxed = Simulation(single(Relaxer(1.0, 0.05, 0.001)); h_max = 1//10)
        init!(relaxed)
        step!(relaxed; steps = 3)
        original_status = writer_status(latest(relaxed), "loop")
        @test original_status.totals.chattering == 1   # the first step's, folded at the second's start
        step!(relaxed; steps = 2)                      # the recording runs past the replay's end
        @test writer_status(latest(relaxed), "loop").totals.chattering == 1
        replayed_sim = Simulation(single(Relaxer(1.0, 0.05, 0.001)); h_max = 1//10)
        init!(replayed_sim)
        replay!(replayed_sim, trace(relaxed))
        @test_logs run!(replayed_sim; t_end = 0.3)
        @test mode(replayed_sim) === :replay           # every drain was the replay's
        @test writer_status(latest(replayed_sim), "loop").totals.chattering ==
              original_status.totals.chattering
    end

    @testset "a `ChatteringBudget` episode is one event's: it lasts through every following step with the fault, a second call too, and a clean step or a door ends it (§10.4, §11.8, §12.6, D-583)" begin
        # The bouncer crosses at 40 and 80 ms of every whole step, and a budget of
        # one leaves its second unlocalized. The instant at 0.35 cuts a step in
        # two with one crossing each. The stamper crosses in the third step.
        chattering() = Simulation(Group((; b = Bouncer(1.0, 0.04), src = Sawtooth(1.0), s = Stamper(0.25));
                                        local_wires = ("src/q" => "s/sig",));
                                  h_max = 1//10, localization_budget = 1)
        reported(sim) = [(d.path, d.t) for status in status_series(sim).status
                         for d in writer_status(status, "loop").recent if d isa ChatteringBudget]
        whole, split = chattering(), chattering()
        foreach(sim -> init!(sim; land_at = 0.35), (whole, split))
        step!(whole; steps = 8)
        foreach(_ -> step!(split), 1:8)
        @test series(whole, reads()).t[end] === 0.7
        @test reported(whole) == reported(split) == [("b", 0.1), ("s", 0.3), ("b", 0.5)]
        @test writer_status(latest(whole), "loop").totals.chattering == 3
        # A door in the middle of the first episode files the fault again.
        for reopen in (sim -> restore!(sim, checkpoint(sim)), sim -> overlay!(sim))
            sim = chattering()
            init!(sim; land_at = 0.35)
            step!(sim; steps = 2)
            reopen(sim)
            step!(sim; steps = 2)
            @test reported(sim) == [("b", 0.3), ("s", 0.3)]
        end
    end

    @testset "the gate idiom localizes; a gate flip is an epoch edge (§10.4)" begin
        gated_model() = Group((; src = Sawtooth(1.0), s = GatedStamper(0.315));
                              local_wires = ("src/q" => "s/sig",),
                              input_wires = ("gate" => "s/gate",))
        b = build(gated_model())
        @test b.events.components[index_of(b.structure, "s")].policies === (cross = :localized,)

        # Gate true from the start: the Bool factor is constant over the bracket
        # and the continuous atom localizes as such.
        sim = Simulation(gated_model(); h_max = 1//10)
        init!(sim, set(u = (gate = true,)))
        run!(sim; t_end = 0.5)
        @test modes(sim, "s").t_fired ≈ 0.315 atol = 1e-6

        # Gate flipped at a step's start, with σ already past the level: the edge is
        # the u seam's, σ₀ holds under the step's own u, and the event fires at
        # the step's end exactly — epoch-caused, never root-found.
        sim2 = Simulation(gated_model(); h_max = 1//10)
        init!(sim2, set(u = (gate = false,)))
        step!(sim2; t_plus = 0.5)
        @test modes(sim2, "s").count == 0              # gate down: -one(σ) throughout
        stage!(sim2, "gate" => true)                            # the u seam, through the drain (§11.4)
        step!(sim2; t_plus = 0.3)
        @test modes(sim2, "s").count == 1
        @test modes(sim2, "s").t_fired == 0.6
    end

    @testset "ticks are never due at t*: the discrete tier holds through it (§10.4)" begin
        # A sampled consumer beside a localized event: the t* boundary runs the
        # full event phase but no g update — a spurious tick there would add the
        # sample 0.1·q(t*) inside the step to the accumulator.
        model = Group((; src = Sawtooth(1.0), s = Stamper(0.315), ctl = DiscreteAccumulator(1.0));
                      local_wires = ("src/q" => "s/sig",
                               "src/q" => "ctl/e"))
        sim = Simulation(model; h_max = 1//10, Δt_base = 1//10)
        init!(sim)
        run!(sim; t_end = 0.5)
        @test modes(sim, "s").count == 1               # the event did localize
        @test state(sim, "ctl").acc ≈ 0.1 * (0.0 + 0.1 + 0.2 + 0.3 + 0.4 + 0.5) rtol = 1e-9
    end

    @testset "the localization keywords are validated with their siblings, and the two tolerances are never given together (§10.4, D-582)" begin
        model = single(Bouncer(1.0, 0.315))
        refused(; kw...) = diagnostics(failure(() -> Simulation(model; h_max = 1//10, kw...)))
        for keyword in (:localization_reltol, :localization_abstol), bad in (0.0, -1e-3, Inf, NaN, "1e-6")
            d = only(refused(; (keyword => bad,)...))
            @test d isa DeploymentInvalid && d.parameter === keyword && d.reason === :range &&
                  isequal(d.value, bad)
        end
        d = only(refused(localization_reltol = 1e-6, localization_abstol = 1e-9))
        @test d isa DeploymentInvalid && d.parameter === :localization_abstol &&
              d.reason === :both_given && d.value === 1e-9 && d.related === 1e-6
        # The deployment holds the one in force, the relative one by default.
        held(; kw...) = (deployment = Deployment(build(model); h_max = 1//10, kw...);
                         (deployment.localization_reltol, deployment.localization_abstol))
        @test held() === held(localization_reltol = 1e-6) === (1e-6, nothing)
        @test held(localization_abstol = 1//1000) === (nothing, 1e-3)
        for bad in (0, true, big(2)^70)
            d = only(diagnostics(failure(() -> Simulation(model; h_max = 1//10, localization_budget = bad))))
            @test d isa DeploymentInvalid && d.parameter === :localization_budget && d.value === bad
        end
    end

    @testset "localization compiles out at a non-nominal activation (§9.4, D-052)" begin
        # Events are outside every non-nominal executable set, so the step loop's
        # fast-path key is off: the bare step, no arrival machinery, no reset.
        dual_model = Model(single(Bouncer(1.0, 0.315)), D8; h_max = 1//10)
        @test !dual_model.executor.has_localized
        init!(dual_model)
        steps!(dual_model, 5)                 # `run!` to 0.5
        @test ForwardDiff.value(state(dual_model, "c").q) ≈ 0.5 rtol = 1e-12
    end

    @testset "gate 3: localized steps do not allocate (§9.8)" begin
        # A quiet step pays the arrival sweep and the trigger scan, nothing else.
        quiet_model = Group((; src = Sawtooth(0.1), s = Stamper(100.0));
                            local_wires = ("src/q" => "s/sig",))
        quiet_sim = Simulation(quiet_model; h_max = 1//10)
        init!(quiet_sim)
        run!(quiet_sim; t_end = 0.2)
        none_ignored = String[]             # the advance's argument (D-260, D-547)
        # The model's step allocates nothing; the loop's hooks add its end's
        # publication, the carve-out (§9.8, §11.2, D-317). The no-hooks
        # step runs on a standalone model, the simulation's being claimed (D-318).
        quiet_standalone = Model(quiet_sim.model.deployment)
        init!(quiet_standalone)
        steps!(quiet_standalone, 2)
        @test allocated_bytes(step!, quiet_standalone) == 0
        quiet_hooks = LoopHooks(quiet_sim, nothing, none_ignored)
        quiet_bytes = allocated_bytes(publish!, quiet_sim)
        @test allocated_bytes(step!, quiet_sim.model, quiet_hooks) == quiet_bytes

        # A localizing step: one crossing, θ = 0 validation, ẋₙ₊₁, the bracketing
        # trials, the t* boundary and the remainder — all against preallocated
        # buffers, re-run from init! each sample. What it allocates is exactly the
        # two boundaries' own publications, the t* one's and the step's end's —
        # the framework-side carve-out (§9.8, §11.2) — and nothing of the
        # localization machinery's.
        localizing_sim = Simulation(single(Bouncer(1.0, 0.07)); h_max = 1//10)
        init!(localizing_sim; log_signals = false, log_status = false)
        publish_bytes = allocated_bytes(publish!, localizing_sim)
        hooks = LoopHooks(localizing_sim, nothing, none_ignored)
        init!(localizing_sim; log_signals = false, log_status = false); step!(localizing_sim.model, hooks)   # warm the localizing step
        init!(localizing_sim; log_signals = false, log_status = false)
        @test allocated_bytes(step!, localizing_sim.model, hooks) == 2 * publish_bytes
        localizing_standalone = Model(localizing_sim.model.deployment)
        init!(localizing_standalone); step!(localizing_standalone)
        init!(localizing_standalone)
        @test allocated_bytes(step!, localizing_standalone) == 0
    end

    @testset "a model steps under no hooks, and the hooks see every settled boundary (§10.4, D-317, D-577)" begin
        # A t* in the fourth step and a base tick at every step's end: the model stepped
        # alone reaches the state the loop reaches, component by component.
        deployment = Deployment(build(Group((; src = Sawtooth(1.0), s = Stamper(0.315),
                                               ctl = DiscreteAccumulator(1.0));
                                            local_wires = ("src/q" => "s/sig",
                                                           "src/q" => "ctl/e")));
                                h_max = 1//10, Δt_base = 1//10)
        model = Model(deployment)
        init!(model)
        steps!(model, 10)
        sim = Simulation(deployment)
        init!(sim)
        run!(sim; t_end = 1.0)
        @test sim.model.steps == model.steps == 10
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

        # Ten starts, and the step with the t* settles twice: at t* and at its end.
        model = Model(deployment)
        init!(model)
        hooks = RecordingHooks(model, 0, Float64[], false)
        @test [step!(model, hooks) for _ in 1:10] == fill(false, 10)
        @test hooks.starts == 10
        @test length(hooks.boundaries) == 11
        t_star = modes(model, "s").t_fired
        @test t_star ≈ 0.315 atol = 1e-6
        @test hooks.boundaries[4:5] == [t_star, 0.4]

        # A `true` at the first t* leaves the step there: the clock stays at t*,
        # the step's end is not reached, and the remainder does not run.
        model = Model(deployment)
        init!(model)
        steps!(model, 3)
        hooks = RecordingHooks(model, 0, Float64[], true)
        @test step!(model, hooks) === true
        @test hooks.boundaries == [t_star]
        @test model.executor.clock.t == t_star
        @test state(model, "src").q ≈ t_star atol = 1e-12
        @test modes(model, "s").count == 1
        # The state there is one to take, and the next call opens a new step that
        # ends where the one it left would have (§12.6, D-274).
        @test checkpoint(model).t == t_star
        hooks = RecordingHooks(model, 0, Float64[], false)
        @test step!(model, hooks) === false
        @test hooks.starts == 1 && hooks.boundaries == [0.4]
        @test state(model, "ctl").acc ≈ 0.1 * (0.1 + 0.2 + 0.3 + 0.4) rtol = 1e-9

        # A `true` at the step's end is `step!`'s return too, in a step with no t*.
        model = Model(deployment)
        init!(model)
        hooks = RecordingHooks(model, 0, Float64[], true)
        @test step!(model, hooks) === true
        @test hooks.boundaries == [0.1]

        # A `D8` model steps too, its events compiled out (§9.4).
        dual_model = Model(deployment, D8)
        init!(dual_model)
        @test step!(dual_model) === false
        @test ForwardDiff.value(state(dual_model, "src").q) ≈ 0.1 rtol = 1e-12
    end

    @testset "the step loop allocates its publications and nothing else per step (§9.8, §11.2)" begin
        # The quiet model of gate 3, at a step where nothing fires in 2000
        # steps: each step publishes one boundary and localizes nothing. The
        # difference of two advances cancels what a call pays once, and both
        # cross step 512, where a boxed `Int` read would start to allocate.
        sim = Simulation(Group((; src = Sawtooth(0.1), s = Stamper(100.0));
                               local_wires = ("src/q" => "s/sig",)); h_max = 1//1000)
        init!(sim; log_signals = false, log_status = false)
        step!(sim; steps = 10)
        publish_bytes = allocated_bytes(publish!, sim)
        advance(n) = (init!(sim; log_signals = false, log_status = false); allocated_bytes(step!, sim; steps = n))
        advance(1000)
        @test advance(2000) - advance(1000) == 1000 * publish_bytes
        @test modes(sim, "s").count == 0

        # An honoured requester that never holds: the stop check reads every
        # publication's flags, and adds nothing (§13.5, D-537).
        watched = Simulation(Group((; src = Sawtooth(0.1), mon = Overload(100.0),
                                      stop = StopRequest(reason = "never"));
                                   local_wires = ("src/q" => "mon/sig", "mon/tripped" => "stop/u"));
                             h_max = 1//1000)
        init!(watched; log_signals = false, log_status = false)
        step!(watched; steps = 10)
        watched_bytes = allocated_bytes(publish!, watched)
        advance_watched(n) = (init!(watched; log_signals = false, log_status = false);
                              allocated_bytes(step!, watched; steps = n))
        advance_watched(1000)
        @test advance_watched(2000) - advance_watched(1000) == 1000 * watched_bytes
        @test latest(watched).boundary == 1000                  # the last advance ran whole
    end

    @testset "a one-step step! allocates nothing, a device rostered or not, a stop requester or not (§9.8, §12.6, D-547)" begin
        quiet() = Simulation(Group((; src = Sawtooth(0.1), s = Stamper(100.0));
                                   local_wires = ("src/q" => "s/sig",)); h_max = 1//1000)
        rostered = quiet()
        attach!(rostered, Pad("a"), Enumerated())
        watched = Simulation(Group((; src = Sawtooth(0.1), mon = Overload(100.0),
                                      stop = StopRequest(reason = "never"));
                                   local_wires = ("src/q" => "mon/sig", "mon/tripped" => "stop/u"));
                             h_max = 1//1000)
        for sim in (quiet(), rostered, watched)
            init!(sim)
            for _ in 1:1000                                  # past 511, where an `Int` boxes
                step!(sim)
            end
            @test allocated_bytes(step!, sim) == 0
            @test allocated_bytes(step!, sim; steps = 1) == 0
        end
    end
end
