# --- the library's discrete tier (§13.7) ---------------------------------------
# The delays, the discrete integrators, the rate limiter and the backlash, each
# built in a model and read off the snapshot. The models are built at top level,
# like the fixtures they reuse.

# A delay behind a tick counter: the counter's `n` is its tick index. The delay
# line's `V` is a float, so a junction converts the count.
delay_model(delay) = Group((; c = TickCounter(), d = delay); local_wires = ("c/n" => "d/u",))
delay_model(delay::Delay) = Group((; c = TickCounter(), f = Fn{Int, Float64}(float), d = delay);
                                  local_wires = ("c/n" => "f/u", "f/y" => "d/u"))

# The tick counter through a tapped delay line of `K`, with the mean over the
# taps beside it.
window_model(K) =
    Group((; c = TickCounter(), f = Fn{Int, Float64}(float), d = Delay(K = K, v0 = -1, taps = true),
             m = Fn{SVector{K, Float64}, Float64}(window -> sum(window) / K));
          local_wires = ("c/n" => "f/u", "f/y" => "d/u", "d/taps" => "m/u"))

# A discrete limited integrator fed by a step from `1` down to `-1` at 0.1.
discrete_limited_model() =
    fed_by(Step(t_step = 0.1, before = 1.0, after = -1.0), DiscreteLimitedIntegrator(lower = -0.03, upper = 0.05))

# A rate limiter rising at 2 and falling at 5, fed by a step at 0.1 and
# starting at the step's first value.
limiter_model(before, after) =
    fed_by(Step(t_step = 0.1, before = before, after = after),
           RateLimiter(rising = 2.0, falling = 5.0, s0 = before))

# A backlash of width 0.2 fed by a schedule that leaves, re-enters and
# leaves its deadband: 0, then 1 at 0.1, 0.95 at 0.2 and 0.5 at 0.3.
backlash_model() =
    fed_by(Sequence(times = (0.1, 0.2, 0.3), values = (0.0, 1.0, 0.95, 0.5)), Backlash(width = 0.2))

# A discrete integrator fed by `input`, its `reset` a comparator on two
# non-localized steps summed: high from `5h` to `7h`.
discrete_reset_model(integrator, h; input = 1.0) =
    Group((; rise = Step(t_step = 5h, localized = false), fall = Step(t_step = 7h, after = -1.0, localized = false),
             pulse = SumJunction{Float64, 2}(), c = Comparator(threshold = 0.5, localized = false),
             k = Constant(input), d = integrator);
          local_wires = ("rise/y" => "pulse/in1", "fall/y" => "pulse/in2", "pulse/y" => "c/u",
                         "c/y" => "d/reset", "k/y" => "d/u"))

function test_library_discrete()
    @testset "the discrete tier's phase bodies, at Float64 and at LinearizeDual, allocate nothing (§9.8)" begin
        for model in (fed_by(Constant(1.0), DiscreteIntegrator()), feedback_loop(DiscreteIntegrator()),
                      discrete_limited_model(), limiter_model(0.0, 1.0),
                      discrete_reset_model(DiscreteIntegrator(s0 = 0.5, reset = true), 1//100),
                      discrete_reset_model(DiscreteLimitedIntegrator(lower = 0, upper = 1, s0 = 0.5, reset = true), 1//100),
                      fed_by(Constant(SVector(1.0, -1.0)), UnitDelay(SVector(0.0, 0.0))),
                      fed_by(Constant(SVector(1.0, -1.0)), DiscreteIntegrator(s0 = SVector(0.0, 0.0))),
                      fed_by(Step(t_step = 0.1, before = SVector(1.0, 0.5), after = SVector(-1.0, -0.5)), DiscreteLimitedIntegrator(lower = SVector(-0.03, -0.03), upper = SVector(0.05, 0.05))),
                      fed_by(Step(t_step = 0.1, before = SVector(0.0, 1.0), after = SVector(1.0, 0.0)), RateLimiter(rising = 2.0, falling = 5.0, s0 = SVector(0.0, 1.0))),
                      fed_by(Step(t_step = 0.1, before = SVector(0.0, 1.0), after = SVector(1.0, 0.0)), RateLimiter(rising = SVector(2.0, 1.0), falling = SVector(5.0, 3.0), s0 = SVector(0.0, 1.0))),
                      backlash_model(),
                      fed_by(Step(t_step = 0.1, before = SVector(0.0, 1.0), after = SVector(1.0, 0.0)), Backlash(width = SVector(0.2, 0.4), s0 = SVector(0.0, 1.0))),
                      discrete_reset_model(DiscreteIntegrator(s0 = SVector(0.5, 0.5), reset = true), 1//100; input = SVector(1.0, -1.0)),
                      discrete_reset_model(DiscreteLimitedIntegrator(lower = SVector(0, 0), upper = SVector(1, 1), s0 = SVector(0.5, 0.5), reset = true), 1//100; input = SVector(1.0, -1.0)),
                      fed_by(Constant(1.0), Delay(K = 50, v0 = 0.0)),
                      fed_by(Constant(SVector(1.0, -1.0)), Delay(K = 50, v0 = SVector(0.0, 0.0))), window_model(50),
                      fed_by(Constant(SVector(1.0, -1.0)), Delay(K = 50, v0 = SVector(0.0, 0.0), taps = true)))
            @test build(model; activations = (Float64, LinearizeDual)) isa Build
            sim = Simulation(model; Δt_frame = 1//10, Δt_base = 1//10)
            bodies_allocate_nothing(sim)
            bodies_allocate_nothing(Model(sim.model.deployment, LinearizeDual))
            quiet_boundaries_allocate_nothing(sim, set())
        end
    end

    @testset "the delay publishes its input one tick late, and `v0` first (§13.7, D-312)" begin
        sim = Simulation(delay_model(UnitDelay(-1)); Δt_frame = 1//100, Δt_base = 1//100)
        init!(sim, set())
        @test signal(sim, "c", :n) == 0 && signal(sim, "d") == -1
        for k in 1:4
            step!(sim; t_plus = 1//100)
            @test signal(sim, "c", :n) == k && signal(sim, "d") == k - 1
        end
        # The store is isbits by rule (D-231), which bounds `V`.
        err = failure(() -> build(delay_model(UnitDelay([1.0]))))
        @test err isa DiagnosticError && only(diagnostics(err)) isa IllegalStoreField
    end

    @testset "the delay line publishes its input `K` ticks late, `v0` before, from a ring (§7.3, §13.7, D-313)" begin
        sim = Simulation(delay_model(Delay(K = 3, v0 = -1)); Δt_frame = 1//100, Δt_base = 1//100)
        init!(sim, set())
        @test signal(sim, "c", :n) == 0 && signal(sim, "d") == -1
        # Past tick 5 the cursor has turned the three slots twice.
        for k in 1:8
            step!(sim; t_plus = 1//100)
            @test signal(sim, "c", :n) == k && signal(sim, "d") == (k < 3 ? -1 : k - 3)
        end
        # `K = 1` is `UnitDelay` in keyword spelling.
        line_sim = Simulation(delay_model(Delay(K = 1, v0 = -1)); Δt_frame = 1//100, Δt_base = 1//100)
        unit_sim = Simulation(delay_model(UnitDelay(-1)); Δt_frame = 1//100, Δt_base = 1//100)
        init!(line_sim, set()); init!(unit_sim, set())
        @test signal(line_sim, "d") == signal(unit_sim, "d")
        for _ in 1:4
            step!(line_sim; t_plus = 1//100); step!(unit_sim; t_plus = 1//100)
            @test signal(line_sim, "d") == signal(unit_sim, "d")
        end
        vector_sim = Simulation(fed_by(Constant(SVector(1.0, -2.0)), Delay(K = 2, v0 = SVector(0.0, 0.0)));
                                Δt_frame = 1//100, Δt_base = 1//100)
        init!(vector_sim, set())
        @test signal(vector_sim, "c") == SVector(0.0, 0.0)
        for k in 1:4
            step!(vector_sim; t_plus = 1//100)
            @test signal(vector_sim, "c") == (k < 2 ? SVector(0.0, 0.0) : SVector(1.0, -2.0))
        end
        # The store is isbits by rule (D-231), so an array `v0` is converted to an `SArray`.
        @test Delay(K = 2, v0 = [1.0]).v0 === SVector(1.0)
        @test_throws ArgumentError Delay(K = 0)
        # `out` is the store's, from stage 1, so a loop through the line builds.
        @test build(feedback_loop(Delay(K = 2, v0 = 0.0))) isa Build
    end

    @testset "the tapped delay line publishes the last `K` inputs newest first, `y` the oldest, from stage 1 (§7.3, §13.7, D-313, D-437)" begin
        sim = Simulation(window_model(3); Δt_frame = 1//100, Δt_base = 1//100)
        init!(sim, set())
        @test signal(sim, "d", :y) == -1 && signal(sim, "d", :taps) == SVector(-1.0, -1.0, -1.0)
        for k in 1:8
            step!(sim; t_plus = 1//100)
            window = SVector{3}(max(k - i, -1) for i in 1:3)    # `k - 1` first, `v0` before the line fills
            @test signal(sim, "d", :taps) == window
            @test signal(sim, "d", :y) == window[end]
            @test signal(sim, "m") ≈ sum(window) / 3 rtol = 1e-12
        end
        # The named output side keeps the face `y`, so a headless read refuses.
        @test diagnostic(failure(() -> signal(sim, "d"))).reason === :port_shape
        vector_sim = Simulation(fed_by(Constant(SVector(1.0, -2.0)), Delay(K = 2, v0 = SVector(0.0, 0.0), taps = true));
                                Δt_frame = 1//100, Δt_base = 1//100)
        init!(vector_sim, set())
        step!(vector_sim; t_plus = 1//100)
        @test signal(vector_sim, "c", :taps) == SVector(SVector(1.0, -2.0), SVector(0.0, 0.0))
        @test signal(vector_sim, "c", :y) == SVector(0.0, 0.0)
        step!(vector_sim; t_plus = 1//100)
        @test signal(vector_sim, "c", :taps) == SVector(SVector(1.0, -2.0), SVector(1.0, -2.0))
        @test signal(vector_sim, "c", :y) == SVector(1.0, -2.0)
        # The taps are the store's, from stage 1, so a loop through the line still builds,
        # closed through `y` or through the taps.
        @test build(feedback_loop(Delay(K = 2, v0 = 0.0, taps = true))) isa Build
        @test build(Group((; d = Delay(K = 2, taps = true), f = Fn{SVector{2, Float64}, Float64}(window -> window[1] + 1));
                          local_wires = ("d/taps" => "f/u", "f/y" => "d/u"))) isa Build
        @test Delay(K = 2).v0 === 0.0 && Delay(K = 2) isa Delay{Float64, 2, false}
    end

    @testset "the discrete integrator accumulates `Δt in` per tick from `s0`, at its own period, and breaks a loop from stage 1 (§7.3, §6.3, §5.5, D-313)" begin
        sim = Simulation(fed_by(Constant(1.0), DiscreteIntegrator()); Δt_frame = 1//100, Δt_base = 1//100)
        init!(sim, set())
        @test signal(sim, "c") == 0.0
        step!(sim; t_plus = 1//10)
        @test signal(sim, "c") ≈ 0.1 atol = 1e-12    # ten additions of 0.01
        # `Δt` is the component's own period, so half the rate reaches the same value.
        halved = Simulation(fed_by(Constant(1.0), DiscreteIntegrator(); sample_times = (c = Relative(2),));
                            Δt_frame = 1//100, Δt_base = 1//100)
        init!(halved, set())
        step!(halved; t_plus = 1//10)
        @test signal(halved, "c") ≈ 0.1 atol = 1e-12
        vector_model = fed_by(Constant(SVector(1.0, -2.0)), DiscreteIntegrator(s0 = SVector(0.0, 1.0)))
        vector_sim = Simulation(vector_model; Δt_frame = 1//100, Δt_base = 1//100)
        init!(vector_sim, set())
        step!(vector_sim; t_plus = 1//10)
        @test isapprox(signal(vector_sim, "c"), SVector(0.1, 0.8); atol = 1e-12)
        @test build(vector_model; activations = (Float64, LinearizeDual)) isa Build
        @test !Redstone.has_stage(y_feedthrough, DiscreteIntegrator())
        @test Redstone.has_stage(y_state, DiscreteIntegrator())
        # Forward Euler around unit feedback: the error decays by `1 - Δt` per tick.
        loop_sim = Simulation(feedback_loop(DiscreteIntegrator()); Δt_frame = 1//100, Δt_base = 1//100)
        init!(loop_sim, set())
        step!(loop_sim; t_plus = 1)
        @test signal(loop_sim, "p") ≈ 1 - 0.99^100 rtol = 1e-12
    end

    @testset "the discrete limited integrator clamps in one line and publishes its code off the state (§7.3, §13.7, D-313)" begin
        sim = Simulation(discrete_limited_model(); Δt_frame = 1//100, Δt_base = 1//100)
        init!(sim, set())
        @test signal(sim, "c", :out) == 0.0 && signal(sim, "c", :saturation) === Int8(0)
        # Up at 1 to the upper limit by tick 5; the step flips at tick 10, where
        # the code still reads the state on the limit; down at 1 from tick 11.
        for k in 1:16
            step!(sim; t_plus = 1//100)
            out, code = signal(sim, "c", :out), signal(sim, "c", :saturation)
            if 5 <= k <= 10
                @test out == 0.05 && code === Int8(1)
            else
                @test out ≈ (k < 5 ? 0.01k : 0.05 - 0.01(k - 10)) atol = 1e-12
                @test code === Int8(0)
            end
        end
        vector_integrator = DiscreteLimitedIntegrator(lower = SVector(-0.02, -0.02), upper = SVector(0.03, 0.03))
        vector_model = fed_by(Constant(SVector(1.0, -1.0)), vector_integrator)
        vector_sim = Simulation(vector_model; Δt_frame = 1//100, Δt_base = 1//100)
        init!(vector_sim, set())
        step!(vector_sim; t_plus = 1//10)
        @test signal(vector_sim, "c", :out) == SVector(0.03, -0.02)
        @test signal(vector_sim, "c", :saturation) === SVector{2, Int8}(1, -1)
        @test y_types(vector_integrator) == (out = SVector{2, Float64}, saturation = SVector{2, Int8})
        @test build(vector_model; activations = (Float64, LinearizeDual)) isa Build
        @test !Redstone.has_stage(y_feedthrough, vector_integrator)
    end

    @testset "the limited discrete integrator publishes `s0` clamped into its limits at `t₀`, as a reset lands it (§5.3, D-313)" begin
        at_t₀(integrator) = (sim = Simulation(Group((; k = Constant(integrator.s0 .* 0.0), d = integrator);
                                               local_wires = ("k/y" => "d/u",)); Δt_frame = 1//10, Δt_base = 1//10);
                        init!(sim, set()); sim)
        above = at_t₀(DiscreteLimitedIntegrator(lower = -1, upper = 0.5, s0 = 5.0))
        @test signal(above, "d", :out) === 0.5 && signal(above, "d", :saturation) === Int8(1)
        @test state(above, "d") === 0.5
        below = at_t₀(DiscreteLimitedIntegrator(lower = -1, upper = 0.5, s0 = -3.0))
        @test signal(below, "d", :out) === -1.0 && signal(below, "d", :saturation) === Int8(-1)
        # The default `s0` is zero, which these limits leave out.
        default_s0 = at_t₀(DiscreteLimitedIntegrator(lower = 0.5, upper = 1.0))
        @test signal(default_s0, "d", :out) === 0.5 && signal(default_s0, "d", :saturation) === Int8(-1)
        # Inside the limits, and componentwise over an `SArray`.
        inside = at_t₀(DiscreteLimitedIntegrator(lower = -1, upper = 0.5, s0 = 0.25))
        @test signal(inside, "d", :out) === 0.25 && signal(inside, "d", :saturation) === Int8(0)
        vector_integrator = at_t₀(DiscreteLimitedIntegrator(lower = SVector(-1, -1), upper = SVector(0.5, 0.5),
                                                       s0 = SVector(5.0, 0.25)))
        @test signal(vector_integrator, "d", :out) === SVector(0.5, 0.25)
        @test signal(vector_integrator, "d", :saturation) === SVector(Int8(1), Int8(0))
    end

    @testset "the discrete integrators' reset is a level: the state lands at the next tick, the output at the reset tick stale (§5.3, D-313)" begin
        h = 1//100
        for integrator in (DiscreteIntegrator(s0 = 0.5, reset = true), DiscreteLimitedIntegrator(lower = 0, upper = 1, s0 = 0.5, reset = true))
            @test u_types(integrator) == (u = Float64, reset = Bool)
            sim = Simulation(discrete_reset_model(integrator, h); Δt_frame = h, Δt_base = h)
            init!(sim, set())
            out = integrator isa DiscreteLimitedIntegrator ? (sim -> signal(sim, "d", :out)) : (sim -> signal(sim, "d"))
            # The flag rises at `5h`, where the output is still the integral, and
            # falls at `7h`, where the update first sums from `s0` again.
            for (t_plus, reset, value) in ((4h, false, 0.54), (h, true, 0.55), (h, true, 0.5), (h, false, 0.5),
                                           (h, false, 0.51), (h, false, 0.52))
                step!(sim; t_plus = t_plus)
                @test signal(sim, "c") === reset
                @test out(sim) ≈ value atol = 1e-12
            end
            @test build(discrete_reset_model(integrator, h); activations = (Float64, LinearizeDual, ProbeDual)) isa Build
        end
        # The limited integrator's reset lands `s0` clamped.
        clamped = Simulation(held_reset_model(DiscreteLimitedIntegrator(lower = 0, upper = 1, s0 = 2, reset = true), 1.0); Δt_frame = h, Δt_base = h)
        init!(clamped, set())
        step!(clamped; t_plus = h)
        @test signal(clamped, "i", :out) === 1.0 && signal(clamped, "i", :saturation) === Int8(1)
        vector_models = (held_reset_model(DiscreteIntegrator(s0 = SVector(0.0, 1.0), reset = true), SVector(1.0, -1.0)),
                         held_reset_model(DiscreteLimitedIntegrator(lower = SVector(0, 0), upper = SVector(1, 1), reset = true), SVector(1.0, -1.0)))
        for model in vector_models
            @test build(model; activations = (Float64, LinearizeDual, ProbeDual)) isa Build
        end
    end

    @testset "the rate limiter follows its input within two slews per tick and is feedthrough (§7.3, §5.3, D-313)" begin
        rising_sim = Simulation(limiter_model(0.0, 1.0); Δt_frame = 1//100, Δt_base = 1//100)
        init!(rising_sim, set())
        step!(rising_sim; t_plus = 1//10)
        @test signal(rising_sim, "c") == 0.02
        step!(rising_sim; t_plus = 1//100)
        @test signal(rising_sim, "c") == 0.04
        step!(rising_sim; t_plus = 1//4)
        @test signal(rising_sim, "c") ≈ 0.54 atol = 1e-12
        step!(rising_sim; t_plus = 1//4)
        @test signal(rising_sim, "c") == 1.0
        falling_sim = Simulation(limiter_model(1.0, 0.0); Δt_frame = 1//100, Δt_base = 1//100)
        init!(falling_sim, set())
        step!(falling_sim; t_plus = 1//10)
        @test signal(falling_sim, "c") == 0.95
        step!(falling_sim; t_plus = 1//10)
        @test signal(falling_sim, "c") ≈ 0.45 atol = 1e-12
        step!(falling_sim; t_plus = 1//10)
        @test signal(falling_sim, "c") == 0.0
        # `s0` is the previous output at the first tick, so `t₀` is one slew in.
        startup_sim = Simulation(fed_by(Constant(10.0), RateLimiter(rising = 2.0)); Δt_frame = 1//100, Δt_base = 1//100)
        init!(startup_sim, set())
        @test signal(startup_sim, "c") == 0.02
        step!(startup_sim; t_plus = 1//100)
        @test signal(startup_sim, "c") == 0.04
        @test Redstone.has_stage(y_feedthrough, RateLimiter(rising = 1.0))
        @test !Redstone.has_stage(y_state, RateLimiter(rising = 1.0))
        err = failure(() -> build(feedback_loop(RateLimiter(rising = 1.0))))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa AlgebraicCycle
        vector_model = fed_by(Constant(SVector(1.0, -1.0)),
                              RateLimiter(rising = 2.0, falling = 5.0, s0 = SVector(0.0, 0.0)))
        vector_sim = Simulation(vector_model; Δt_frame = 1//100, Δt_base = 1//100)
        init!(vector_sim, set())
        step!(vector_sim; t_plus = 1//10)
        @test isapprox(signal(vector_sim, "c"), SVector(0.22, -0.55); atol = 1e-12)
        @test build(vector_model; activations = (Float64, LinearizeDual)) isa Build
        # The rates broadcast with `s0`, so each component slews at its own.
        rates_sim = Simulation(fed_by(Constant(SVector(1.0, -1.0)),
                                      RateLimiter(rising = SVector(2.0, 1.0), falling = SVector(5.0, 3.0))); Δt_frame = 1//100, Δt_base = 1//100)
        init!(rates_sim, set())
        step!(rates_sim; t_plus = 1//10)
        @test isapprox(signal(rates_sim, "c"), SVector(0.22, -0.33); atol = 1e-12)
    end

    @testset "the backlash holds its output inside its deadband, follows the input at half a width outside it, and is feedthrough (§7.3, §5.3, D-313)" begin
        sim = Simulation(backlash_model(); Δt_frame = 1//100, Δt_base = 1//100)
        init!(sim, set())
        @test signal(sim, "c") == 0.0
        step!(sim; t_plus = 1//10)
        @test signal(sim, "c") ≈ 0.9 atol = 1e-12
        # 0.95 sits within 0.1 of 0.9, so the output holds.
        step!(sim; t_plus = 1//10)
        @test signal(sim, "c") ≈ 0.9 atol = 1e-12
        step!(sim; t_plus = 1//10)
        @test signal(sim, "c") ≈ 0.6 atol = 1e-12
        step!(sim; t_plus = 1//10)
        @test signal(sim, "c") ≈ 0.6 atol = 1e-12
        # `s0` is the previous output at the first tick, so `t₀` already reads
        # within half a width of the input, or holds if it sat there.
        outside_sim = Simulation(fed_by(Constant(0.0), Backlash(width = 0.2, s0 = 0.5)); Δt_frame = 1//100, Δt_base = 1//100)
        init!(outside_sim, set())
        @test signal(outside_sim, "c") ≈ 0.1 atol = 1e-12
        step!(outside_sim; t_plus = 1//100)
        @test signal(outside_sim, "c") ≈ 0.1 atol = 1e-12
        inside_sim = Simulation(fed_by(Constant(0.0), Backlash(width = 0.2, s0 = 0.05)); Δt_frame = 1//100, Δt_base = 1//100)
        init!(inside_sim, set())
        @test signal(inside_sim, "c") == 0.05
        @test Redstone.has_stage(y_feedthrough, Backlash(width = 1.0))
        @test !Redstone.has_stage(y_state, Backlash(width = 1.0))
        err = failure(() -> build(feedback_loop(Backlash(width = 1.0))))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa AlgebraicCycle
        # The deadband is componentwise, and a scalar width broadcasts with `s0`.
        vector_model = fed_by(Constant(SVector(1.0, -1.0)),
                              Backlash(width = SVector(0.2, 0.4), s0 = SVector(0.0, 0.0)))
        vector_sim = Simulation(vector_model; Δt_frame = 1//100, Δt_base = 1//100)
        init!(vector_sim, set())
        @test isapprox(signal(vector_sim, "c"), SVector(0.9, -0.8); atol = 1e-12)
        @test build(vector_model; activations = (Float64, LinearizeDual)) isa Build
        width_sim = Simulation(fed_by(Constant(SVector(1.0, -1.0)),
                                      Backlash(width = 0.2, s0 = SVector(0.0, 0.0))); Δt_frame = 1//100, Δt_base = 1//100)
        init!(width_sim, set())
        @test isapprox(signal(width_sim, "c"), SVector(0.9, -0.9); atol = 1e-12)
    end
end
