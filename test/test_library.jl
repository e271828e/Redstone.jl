# --- the standard component library as a whole (§13.7) -------------------------
# The allocation checks over every group's models and the library-wide sweeps:
# the keyword constructors, the shadowing check and the rig. Each group's own
# tests are in `test_library_<group>.jl`, and the models built there are used
# here by name, as is test_build.jl's `requested`. The helpers below serve more
# than one group's tests, or the allocation checks alone.

# A component fed by a source, under the given rates.
fed_by(src, c; sample_times = (;)) =
    Group((; k = src, c = c); local_wires = ("k/y" => "c/u",), sample_times = sample_times)

# An integrator under a held `reset` and a constant input.
held_reset_model(integrator, value) =
    Group((; k = Constant(value), r = Constant(true), i = integrator); local_wires = ("k/y" => "i/u", "r/y" => "i/reset"))

# Its discrete counterpart, a state space in `z`.
two_state_discrete(; kwargs...) = DiscreteStateSpace(A = [0.5 0.1; 0 0.8], B = [1 0.5; 0 1], C = [1 2; 0 1]; kwargs...)

# A direct term for either, every entry apart from the others.
two_state_direct() = [1 0.5; 0.25 2]

# A scalar state space's arguments, with a direct term.
scalar_direct() = (A = [-0.5;;], B = [1.0;;], C = [1.0;;], D = [1.0;;])

# A unit-feedback loop through a difference junction around a scalar linear
# system, or around a scalar state space whose direct term is `D`.
feedback_loop(plant) =
    Group((; r = Constant(1.0), e = Junction{Float64, Float64, 2}(-), p = plant);
          local_wires = ("r/y" => "e/in1", "p/y" => "e/in2", "e/y" => "p/u"))
feedback_loop(D::Real) = feedback_loop(StateSpace(A = [-1.0;;], B = [1.0;;], C = [1.0;;], D = [D;;]))

# The lead-lag driving a lag plant in a unit-feedback loop.
lead_lag_loop() =
    Group((; r = Constant(1.0), e = Junction{Float64, Float64, 2}(-), controller = lead_lag(),
             plant = FirstOrderLag(τ = 1.0));
          local_wires = ("r/y" => "e/in1", "plant/y" => "e/in2", "e/y" => "controller/u",
                         "controller/y" => "plant/u"))

# `vector_pid_loop` with hold and tracking: `v` is the plant's output, both codes
# are zero, and channel 1 is engaged while channel 2 is not.
vector_standby_loop(component_type = PID; plant = Integrator(x0 = SVector(0.0, 0.0))) = Group((
        reference = Step(t_step = 0.5, before = SVector(0.0, 0.0), after = SVector(5.0, 3.0)),
        controller = component_type(; map(SVector, pid_gain_sets()...)..., hold = true, tracking = true),
        free = Constant(SVector{2, Int8}(0, 0)), engaged = Constant(SVector(true, false)), plant = plant);
      local_wires = ("reference/y" => "controller/r", "plant/y" => "controller/y", "plant/y" => "controller/v",
                     "free/y" => "controller/saturation", "engaged/y" => "controller/engaged",
                     "controller/u" => "plant/u"))

function test_library()
    @testset "the stateless components' phase bodies and their quiet boundaries allocate nothing (§9.8)" begin
        for (model, inputs) in
                (map(model -> (model, (;)),
                     (gate_model(Or{3}(), (true, false, true)), gate_model(And{3}(), (true, false, true)),
                      pack_model(Pack{Float64, 2}()), unpack_model(), round_trip_model(),
                      vector_switch_model(), fed_by(Source(sin), Integrator()),
                      fed_by(Source(t -> 2 * sin(t)), Integrator()), vector_source_model(), flip_model(),
                      fed_by(Constant(1.0), Freeze{Float64}()),
                      fed_by(Constant(SVector(1.0, -1.0)), Freeze{SVector{2, Float64}}()),
                      requested(true, "x"), fed_by(Constant(2.0), Fn{Float64}(v -> 3v - 1)),
                      fed_by(Constant(2), Fn{Int, Float64}(Float64)),
                      Group((; k = Constant(2), j = Junction{Int, Float64, 1}(Float64)); local_wires = ("k/y" => "j/in1",)),
                      vector_select_model()))...,
                 (switch_root(), (in1 = 1.0, in2 = -1.0, select = true)),
                 (named_round_trip_root(), (h = 1.0, V = 2.0)),
                 (select_root(), (climb = 1.0, cruise = 2.0, descent = 3.0, leg = DESCENT)),
                 (course_model(), (a = 1.5,)),
                 (course_model(Fn{Course{Float64}, Pinned{Course{Float64}}}(strip_partials)), (a = 1.5,)),
                 (nested_course_model(), (a = 1.5,)))
            sim = Simulation(model; Δt_frame = 1//10)
            bodies = phase_bodies(sim)
            for name in (:sweep_1, :sweep_2, :rhs, :ticks)
                body = bodies[name]
                body(); body(0)
                @test @ballocated($body()) == 0
                @test @ballocated($body(1)) == 0
            end
            init!(sim, set(u = inputs))
            boundary!(sim, 1); offtick_boundary!(sim)
            @test @ballocated(boundary!($sim, 1)) == 0
            @test @ballocated(offtick_boundary!($sim)) == 0
        end
    end

    @testset "the discrete tier's phase bodies allocate nothing (§9.8)" begin
        standby_pid = DiscretePID(Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1, Tt = 0.1, hold = true, tracking = true)
        for (model, inputs) in
                (map(model -> (model, (;)),
                     (fed_by(Constant(1.0), DiscreteIntegrator()), feedback_loop(DiscreteIntegrator()),
                      discrete_limited_model(), limiter_model(0.0, 1.0),
                      discrete_reset_model(DiscreteIntegrator(s0 = 0.5, reset = true), 1//100),
                      discrete_reset_model(DiscreteLimitedIntegrator(lower = 0, upper = 1, s0 = 0.5, reset = true), 1//100),
                      fed_by(Constant(SVector(1.0, -1.0)), UnitDelay(SVector(0.0, 0.0))),
                      fed_by(Constant(SVector(1.0, -1.0)), DiscreteIntegrator(s0 = SVector(0.0, 0.0))),
                      fed_by(Step(t_step = 0.1, before = SVector(1.0, 0.5), after = SVector(-1.0, -0.5)),
                             DiscreteLimitedIntegrator(lower = SVector(-0.03, -0.03), upper = SVector(0.05, 0.05))),
                      fed_by(Step(t_step = 0.1, before = SVector(0.0, 1.0), after = SVector(1.0, 0.0)),
                             RateLimiter(rising = 2.0, falling = 5.0, s0 = SVector(0.0, 1.0))),
                      fed_by(Step(t_step = 0.1, before = SVector(0.0, 1.0), after = SVector(1.0, 0.0)),
                             RateLimiter(rising = SVector(2.0, 1.0), falling = SVector(5.0, 3.0), s0 = SVector(0.0, 1.0))),
                      backlash_model(),
                      fed_by(Step(t_step = 0.1, before = SVector(0.0, 1.0), after = SVector(1.0, 0.0)),
                             Backlash(width = SVector(0.2, 0.4), s0 = SVector(0.0, 1.0))),
                      discrete_reset_model(DiscreteIntegrator(s0 = SVector(0.5, 0.5), reset = true), 1//100;
                                           input = SVector(1.0, -1.0)),
                      discrete_reset_model(DiscreteLimitedIntegrator(lower = SVector(0, 0), upper = SVector(1, 1),
                                                                     s0 = SVector(0.5, 0.5), reset = true), 1//100;
                                           input = SVector(1.0, -1.0)),
                      fed_by(Constant(1.0), Delay(K = 50, v0 = 0.0)),
                      fed_by(Constant(SVector(1.0, -1.0)), Delay(K = 50, v0 = SVector(0.0, 0.0))),
                      window_model(50),
                      fed_by(Constant(SVector(1.0, -1.0)), Delay(K = 50, v0 = SVector(0.0, 0.0), taps = true)),
                      fed_by(Constant(1.0), scalar_hold()),
                      fed_by(Constant(1.0), DiscretizedStateSpace(; scalar_direct()...)),
                      fed_by(Constant(SVector(1.0, -1.0)), DiscretizedStateSpace(two_state_system())),
                      fed_by(Constant(SVector(1.0, -1.0)), DiscretizedStateSpace(two_state_system(D = two_state_direct()))),
                      hold_pair_model((1,), (0.5, 1), FirstOrderLag(τ = 0.5)),
                      hold_pair_model((4,), (1, 1.2, 4), second_order()),
                      hold_pair_model((1, 2), (1, 5), FirstOrderLag(τ = 0.5)),
                      fed_by(Constant(1.0), DiscreteStateSpace(A = [0.5;;], B = [1.0;;], C = [1.0;;])),
                      fed_by(Constant(1.0), DiscreteStateSpace(A = [0.5;;], B = [1.0;;], C = [1.0;;], D = [1.0;;])),
                      fed_by(Constant(SVector(1.0, -1.0)), two_state_discrete()),
                      fed_by(Constant(SVector(1.0, -1.0)), two_state_discrete(D = two_state_direct())),
                      fed_by(Constant(1.0), DiscreteTransferFunction(num = (0.5,), den = (1, -0.5))),
                      fed_by(Constant(1.0), DiscreteTransferFunction(num = (1, -0.9), den = (1, -0.5))),
                      pid_single_loop(DiscretePID(Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1, Tt = 1.0,
                                                  u_min = -1.0, u_max = 1.0)),
                      vector_pid_loop(DiscretePID; plant = DiscreteIntegrator(s0 = SVector(0.0, 0.0))),
                      vector_standby_loop(DiscretePID; plant = DiscreteIntegrator(s0 = SVector(0.0, 0.0))),
                      pid_cascade(DiscretePID(Kp = 0.5, Ki = 0.1, Tt = 2.0, hold = true, tracking = true);
                                  hold = true, tracking = true),
                      discrete_pid_cascade(hold = true),
                      tracker_loop(DiscreteLQRTracker(; tracker_loop_gains()...)),
                      noise_model(GaussianWhiteNoise(seed = 42, σ = 1.0)),
                      noise_model(GaussianWhiteNoise(seed = 7, μ = SVector(1.0, -1.0), σ = SVector(1.0, 2.0)))))...,
                 (standby_siblings(standby_pid, standby_pid, DiscreteIntegrator(); delay = true), (mode = false,)),
                 (tracker_cascade(), (mode = false,)))
            @test build(model; activations = (Float64, LinearizeDual)) isa Build
            sim = Simulation(model; Δt_frame = 1//10, Δt_base = 1//10)
            bodies = phase_bodies(sim)
            for name in (:sweep_1, :sweep_2, :rhs, :ticks)
                body = bodies[name]
                body(); body(0)
                @test @ballocated($body()) == 0
                @test @ballocated($body(1)) == 0
            end
            init!(sim, set(u = inputs))
            boundary!(sim, 1); offtick_boundary!(sim)
            @test @ballocated(boundary!($sim, 1)) == 0
            @test @ballocated(offtick_boundary!($sim)) == 0
        end
    end

    @testset "the sum model's phase bodies allocate nothing (§9.8)" begin
        sim = Simulation(sum_model(); Δt_frame = 1//100, Δt_base = 1//100)
        bodies = phase_bodies(sim)
        for name in (:sweep_1, :sweep_2, :rhs, :ticks)
            body = bodies[name]
            body(); body(0)
            @test @ballocated($body()) == 0
            @test @ballocated($body(1)) == 0
        end
    end

    @testset "the reset model's phase bodies and its quiet boundary allocate nothing (§9.8)" begin
        vector_limits = (lower = SVector(0, 0), upper = SVector(1, 1), x0 = SVector(0.5, 0.5))
        for localized in (true, false),
            (integrator, input) in ((Integrator(x0 = 0.5, reset = true), 1.0),
                               (LimitedIntegrator(lower = 0, upper = 1, x0 = 0.5, reset = true), 1.0),
                               (LimitedIntegrator(lower = 0, upper = 1, x0 = 0.5, reset = true, localized = false), 1.0),
                               (Integrator(x0 = SVector(0.5, 0.5), reset = true), SVector(1.0, -1.0)),
                               (LimitedIntegrator(; vector_limits..., reset = true), SVector(1.0, -1.0)),
                               (LimitedIntegrator(; vector_limits..., reset = true, localized = false), SVector(1.0, -1.0)))
            sim = Simulation(pulse_reset_model(localized; integrator = integrator, input = input); Δt_frame = 1//10)
            bodies = phase_bodies(sim)
            for name in (:sweep_1, :sweep_2, :rhs, :ticks)
                body = bodies[name]
                body(); body(0)
                @test @ballocated($body()) == 0
                @test @ballocated($body(1)) == 0
            end
            init!(sim, set())
            boundary!(sim, 1); offtick_boundary!(sim)
            @test @ballocated(boundary!($sim, 1)) == 0
            @test @ballocated(offtick_boundary!($sim)) == 0
        end
    end

    @testset "the linear systems' phase bodies and their quiet boundaries allocate nothing (§9.8)" begin
        for model in (fed_by(Constant(SVector(1.0, -1.0)), two_state_system()),
                      fed_by(Constant(SVector(1.0, -1.0)), two_state_system(D = two_state_direct())),
                      feedback_loop(0.0), fed_by(Constant(1.0), StateSpace(; scalar_direct()...)),
                      fed_by(Constant(1.0), lag_form()), lead_lag_loop(), lag_model(SVector(1.0, -1.0)),
                      vector_lag_model())
            @test build(model; activations = (Float64, LinearizeDual)) isa Build
            sim = Simulation(model; Δt_frame = 1//100)
            bodies = phase_bodies(sim)
            for name in (:sweep_1, :sweep_2, :rhs, :ticks)
                body = bodies[name]
                body(); body(0)
                @test @ballocated($body()) == 0
                @test @ballocated($body(1)) == 0
            end
            init!(sim, set())
            boundary!(sim, 1); offtick_boundary!(sim)
            @test @ballocated(boundary!($sim, 1)) == 0
            @test @ballocated(offtick_boundary!($sim)) == 0
        end
    end

    @testset "the step model's phase bodies and its quiet boundary allocate nothing (§9.8)" begin
        for localized in (true, false), (before, after) in ((0.0, 1.0), (SVector(0.0, 0.0), SVector(1.0, -1.0)))
            source = Step(t_step = 0.25, before = before, after = after, localized = localized)
            sim = Simulation(step_model(source; x0 = zero(before)); Δt_frame = 1//10)
            bodies = phase_bodies(sim)
            for name in (:sweep_1, :sweep_2, :rhs, :ticks)
                body = bodies[name]
                body(); body(0)
                @test @ballocated($body()) == 0
                @test @ballocated($body(1)) == 0
            end
            init!(sim, set())
            boundary!(sim, 1); offtick_boundary!(sim)
            @test @ballocated(boundary!($sim, 1)) == 0
            @test @ballocated(offtick_boundary!($sim)) == 0
        end
    end

    @testset "the sequence model's phase bodies and its quiet boundary allocate nothing (§9.8)" begin
        for localized in (true, false),
            levels in ((0.0, 1.0, -1.0, 2.0), (SVector(0.0, 0.0), SVector(1.0, -1.0), SVector(-1.0, 1.0), SVector(2.0, 0.0)))
            sequence = Sequence(times = (0.25, 0.45, 0.75), values = levels, localized = localized)
            sim = Simulation(step_model(sequence; x0 = zero(first(levels))); Δt_frame = 1//10)
            bodies = phase_bodies(sim)
            for name in (:sweep_1, :sweep_2, :rhs, :ticks)
                body = bodies[name]
                body(); body(0)
                @test @ballocated($body()) == 0
                @test @ballocated($body(1)) == 0
            end
            init!(sim, set())
            boundary!(sim, 1); offtick_boundary!(sim)
            @test @ballocated(boundary!($sim, 1)) == 0
            @test @ballocated(offtick_boundary!($sim)) == 0
        end
    end

    @testset "the comparator models' phase bodies and their quiet boundaries allocate nothing (§9.8)" begin
        for model in (comparator_switch_model(true), comparator_switch_model(false),
                      vector_comparator_model(true), vector_comparator_model(false))
            sim = Simulation(model; Δt_frame = 1//10)
            bodies = phase_bodies(sim)
            for name in (:sweep_1, :sweep_2, :rhs, :ticks)
                body = bodies[name]
                body(); body(0)
                @test @ballocated($body()) == 0
                @test @ballocated($body(1)) == 0
            end
            init!(sim, set())
            boundary!(sim, 1); offtick_boundary!(sim)
            @test @ballocated(boundary!($sim, 1)) == 0
            @test @ballocated(offtick_boundary!($sim)) == 0
        end
    end

    @testset "every keyword constructor builds a `Float64` component from integer keywords, and a flag keyword or a misfit shape refuses one (§7.2)" begin
        @test Integrator(x0 = 1) isa Integrator{Float64}
        @test Integrator(x0 = 1) isa Integrator{Float64, false}
        @test Integrator(x0 = SVector(1, 2), reset = true) isa Integrator{SVector{2, Float64}, true}
        @test FirstOrderLag(τ = 1, x0 = 1) isa FirstOrderLag{Float64}
        @test Step(t_step = 0.25, before = 0, after = 2) isa Step{Float64, true}
        @test Sequence(times = (1,), values = (0, 2)) isa Sequence{Float64, true}
        @test Sequence(times = [0, 1], values = [SVector(0, 1), SVector(1.0, 2), SVector(3, 4)], localized = false) isa
              Sequence{SVector{2, Float64}, false}
        @test LimitedIntegrator(lower = -1, upper = 1) isa LimitedIntegrator{Float64}
        @test LimitedIntegrator(lower = -1, upper = 1, localized = false) isa LimitedIntegrator{Float64, false}
        @test LimitedDoubleIntegrator(lower = -1, upper = 1) isa LimitedDoubleIntegrator{Float64, true}
        @test LimitedDoubleIntegrator(lower = -1, upper = 1, localized = false) isa LimitedDoubleIntegrator{Float64, false}
        @test LimitedDoubleIntegrator(lower = -1, upper = 1, q0 = 0, v0 = 2).v0 === 2.0
        @test LimitedDoubleIntegrator(lower = -1, upper = 1).q0 === 0.0
        @test LimitedDoubleIntegrator(lower = SVector(-1, -1), upper = SVector(1, 1)) isa
              LimitedDoubleIntegrator{SVector{2, Float64}, true}
        @test LimitedDoubleIntegrator(lower = SVector(-1, -1), upper = SVector(1, 1), q0 = SVector(0, 1)).q0 === SVector(0.0, 1.0)
        @test Relay(lower = 0, upper = 1) isa Relay{Float64}
        @test Comparator(threshold = 0) isa Comparator{Float64, true}
        @test Comparator(lower = 0, upper = 1.0, localized = false) isa Comparator{Float64, false}
        @test Comparator(lower = 0, upper = 1).upper === 1.0
        @test Comparator(threshold = SVector(0, 1)) isa Comparator{SVector{2, Float64}, true}
        @test LimitedIntegrator(lower = SVector(-1, -1), upper = SVector(1, 1)) isa
              LimitedIntegrator{SVector{2, Float64}, true}
        @test Delay(K = 2, v0 = 1) isa Delay{Float64, 2}
        @test DiscreteIntegrator(s0 = 1) isa DiscreteIntegrator{Float64}
        @test DiscreteIntegrator(s0 = 1, reset = true) isa DiscreteIntegrator{Float64, true}
        @test DiscreteLimitedIntegrator(lower = -1, upper = 1, reset = true) isa DiscreteLimitedIntegrator{Float64, true}
        @test LimitedIntegrator(lower = -1, upper = 1, reset = true) isa LimitedIntegrator{Float64, true, true}
        @test_throws TypeError LimitedIntegrator(lower = -1, upper = 1, reset = 1)
        @test_throws TypeError DiscreteIntegrator(reset = 1)
        @test DiscreteLimitedIntegrator(lower = -1, upper = 1) isa DiscreteLimitedIntegrator{Float64}
        @test DiscreteLimitedIntegrator(lower = SVector(-1, -1), upper = SVector(1, 1)) isa
              DiscreteLimitedIntegrator{SVector{2, Float64}}
        @test RateLimiter(rising = 1) isa RateLimiter{Float64}
        @test RateLimiter(rising = 3).falling == 3.0
        @test Backlash(width = 1) isa Backlash{Float64}
        @test Backlash(width = 1, s0 = SVector(0, 0)).width === SVector(1.0, 1.0)
        @test Backlash(width = SVector(1, 2)) isa Backlash{SVector{2, Float64}}
        @test PID(Kp = 1) isa PID{Float64, false, false}
        @test DiscretePID(Kp = 1) isa DiscretePID{Float64, false, false}
        @test PID(Kp = 1, Tt = 1, tracking = true) isa PID{Float64, false, true}
        @test DiscretePID(Kp = 1, Tt = 1, tracking = true) isa DiscretePID{Float64, false, true}
        @test PID(Kp = 1, Ki = 1, Kd = 1, τd = 1, Tt = 1, u_min = -1, u_max = 1) isa PID{Float64, false, false}
        @test PID(Kp = SVector(1, 2)) isa PID{SVector{2, Float64}, false, false}
        @test PID(Kp = SVector(1, 2)).fixed.Ki === SVector(0.0, 0.0)
        @test DiscretePID(Kp = 1, u_max = SVector(1.0, 2.0)) isa DiscretePID{SVector{2, Float64}, false, false}
        @test DiscretePID(Kp = 1, u_max = SVector(1.0, 2.0)).fixed.Kp === SVector(1.0, 1.0)
        @test u_types(PID(Kp = SVector(1.0, 2.0), hold = true)).saturation === NoFeedthrough{SVector{2, Int8}}
        @test PID(Kp = 1, Ki = AsPort()) isa PID{Float64, false, false, <:NamedTuple}
        @test PID(Kp = AsPort(), Ki = AsPort(), Kd = AsPort(), τd = AsPort(), Tt = AsPort(), u_min = AsPort(),
                  u_max = AsPort(), b = AsPort(), c = AsPort()) isa PID{Float64}
        @test PID(Kp = AsPort(), Ki = AsPort(), Kd = AsPort(), τd = AsPort(), Tt = AsPort(), u_min = AsPort(),
                  u_max = AsPort(), b = AsPort(), c = AsPort()).fixed === (;)
        @test u_types(PID(Kp = SVector(1.0, 2.0), Ki = AsPort())).Ki === NoFeedthrough{SVector{2, Float64}}
        @test LQRTracker(K_fbk = [1 0; 0 1], K_fwd = [1 -1; 2 4]) isa LQRTracker{2, 2, 2, false, false}
        @test DiscreteLQRTracker(K_fbk = [1 0; 0 1], K_fwd = [1 -1; 2 4]) isa DiscreteLQRTracker{2, 2, 2, false, false}
        @test all(v -> eltype(v) === Float64, values(LQRTracker(K_fbk = [1 0; 0 1], K_fwd = [1 -1; 2 4]).fixed))
        @test LQRTracker(K_fbk = [1 0; 0 1], K_fwd = [1 -1; 2 4], u_max = 1).fixed.u_max === SVector(1.0, 1.0)
        @test StateSpace(A = [-1;;], B = [1;;], C = [1;;]) isa StateSpace{1, 1, 1, false}
        @test StateSpace(A = [-1;;], B = [1;;], C = [1;;], x0 = 1).x0 === SVector(1.0)
        @test TransferFunction(num = (1,), den = (1, 2)) isa TransferFunction{1, false}
        @test TransferFunction(num = [1], den = [1, 2]) isa TransferFunction{1, false}
        @test DiscreteStateSpace(A = [1;;], B = [1;;], C = [1;;]) isa DiscreteStateSpace{1, 1, 1, false}
        @test DiscreteTransferFunction(num = (1,), den = (2, -1)) isa DiscreteTransferFunction{1, false}
        @test DiscretizedStateSpace(A = [-1;;], B = [1;;], C = [1;;]) isa DiscretizedStateSpace{1, 1, 1, false}
        @test DiscretizedTransferFunction(num = (1,), den = (1, 2)) isa DiscretizedTransferFunction{1, false}
        @test all(v -> v isa Float64, values(PID(Kp = 1).fixed))
        @test all(v -> v isa Float64, values(DiscretePID(Kp = 1).fixed))
        @test_throws TypeError Step(t_step = 0.25, localized = 1)
        @test_throws TypeError LimitedIntegrator(lower = -1, upper = 1, localized = 1)
        @test_throws TypeError LimitedDoubleIntegrator(lower = -1, upper = 1, localized = 1)
        @test_throws TypeError Integrator(reset = 1)
        @test_throws TypeError Sequence(times = (1,), values = (0, 1), localized = 1)
        @test_throws ArgumentError Sequence(times = (0.5, 0.25), values = (0, 1, 2))
        @test_throws ArgumentError Sequence(times = (0.25, 0.25), values = (0, 1, 2))
        @test_throws ArgumentError Sequence(times = (0.25, 0.5), values = (0, 1))
        @test_throws ArgumentError Sequence(times = (0.25,), values = (0, 1, 2))
        # Keywords sharing `V` broadcast to one shape, so a scalar pairs with a
        # vector; two lengths are Julia's `DimensionMismatch`, as on the PID.
        for integrator_type in (LimitedIntegrator, LimitedDoubleIntegrator, DiscreteLimitedIntegrator)
            @test integrator_type(lower = -1, upper = SVector(1, 2)).lower === SVector(-1.0, -1.0)
            @test_throws DimensionMismatch integrator_type(lower = SVector(-1, -1), upper = SVector(1, 1, 1))
        end
        @test LimitedIntegrator(lower = SVector(-1, -1), upper = SVector(1, 1), x0 = 0.5).x0 === SVector(0.5, 0.5)
        @test LimitedDoubleIntegrator(lower = SVector(-1, -1), upper = SVector(1, 1), q0 = 0.5, v0 = 1).v0 === SVector(1.0, 1.0)
        @test Step(t_step = 0.25, after = SVector(1, 2)).before === SVector(0.0, 0.0)
        @test Sequence(times = (1,), values = (0, SVector(1, 2))) isa Sequence{SVector{2, Float64}, true}
        @test Relay(lower = 0, upper = SVector(1, 2)).on === SVector(1.0, 1.0)
        @test Comparator(lower = 0, upper = SVector(1, 2)).lower === SVector(0.0, 0.0)
        @test GaussianWhiteNoise(seed = 1, μ = 1, σ = SVector(1, 2)).μ === SVector(1.0, 1.0)
        @test_throws DimensionMismatch Relay(lower = SVector(0, 0), upper = SVector(1, 1, 1))
        @test_throws DimensionMismatch Step(t_step = 0.25, before = SVector(0, 0), after = SVector(1, 1, 1))
        @test_throws DimensionMismatch Sequence(times = (1,), values = (SVector(0, 0), SVector(1, 1, 1)))
        for integrator_type in (LimitedIntegrator, LimitedDoubleIntegrator, DiscreteLimitedIntegrator)
            @test_throws ArgumentError integrator_type(lower = 1, upper = -1)
            @test_throws ArgumentError integrator_type(lower = 1, upper = 1)
            @test_throws ArgumentError integrator_type(lower = SVector(-1, 1), upper = SVector(1, 0))
            @test integrator_type(lower = SVector(-1, -1), upper = SVector(1, 1)) isa integrator_type
        end
        @test_throws ArgumentError RateLimiter(rising = 0)
        @test_throws ArgumentError RateLimiter(rising = 1, falling = -1)
        @test RateLimiter(rising = 1, falling = Inf).falling == Inf
        # The rates and `τ` broadcast with the state's keyword and are checked
        # in every component.
        @test RateLimiter(rising = SVector(1, 2)) isa RateLimiter{SVector{2, Float64}}
        @test RateLimiter(rising = 1, s0 = SVector(0, 0)).falling === SVector(1.0, 1.0)
        @test_throws ArgumentError RateLimiter(rising = SVector(1, 0))
        @test_throws ArgumentError RateLimiter(rising = 1, falling = SVector(1, -1))
        @test_throws DimensionMismatch RateLimiter(rising = SVector(1, 2), falling = SVector(1, 2, 3))
        @test_throws ArgumentError Backlash(width = 0)
        @test_throws ArgumentError Backlash(width = -1)
        @test_throws ArgumentError Backlash(width = SVector(1, 0))
        @test_throws DimensionMismatch Backlash(width = SVector(1, 2), s0 = SVector(1, 2, 3))
        @test FirstOrderLag(τ = SVector(1, 2)) isa FirstOrderLag{SVector{2, Float64}}
        @test FirstOrderLag(τ = 1, x0 = SVector(0, 0)).τ === SVector(1.0, 1.0)
        @test_throws ArgumentError FirstOrderLag(τ = 0)
        @test_throws ArgumentError FirstOrderLag(τ = -1)
        @test_throws ArgumentError FirstOrderLag(τ = SVector(1, 0))
        @test_throws DimensionMismatch FirstOrderLag(τ = SVector(1, 2), x0 = SVector(0, 0, 0))
        # A continuous controller refuses a non-positive time constant, and a
        # discrete one a negative, since its zero is a legal limit; a port is
        # the model's to keep so.
        for pid in (PID, DiscretePID)
            @test_throws ArgumentError pid(Kp = 1.0, u_min = 1, u_max = -1)
            @test_throws ArgumentError pid(Kp = SVector(1.0, 1.0), u_min = SVector(-1, 1), u_max = SVector(1, 0))
            @test pid(Kp = 1.0, u_min = 1, u_max = 1) isa pid
            @test pid(Kp = 1.0, u_min = AsPort(), u_max = -1) isa pid
            @test_throws ArgumentError pid(Kp = 1.0, τd = -0.1)
            @test_throws ArgumentError pid(Kp = 1.0, Tt = -1.0)
            @test_throws ArgumentError pid(Kp = SVector(1.0, 1.0), τd = SVector(0.1, -0.1))
            @test_throws ArgumentError pid(Kp = SVector(1.0, 1.0), Tt = SVector(1.0, -1.0))
            @test pid(Kp = 1.0, τd = AsPort(), Tt = AsPort()) isa pid
        end
        @test_throws ArgumentError PID(Kp = 1.0, τd = 0)
        @test_throws ArgumentError PID(Kp = 1.0, Tt = 0)
        @test_throws ArgumentError PID(Kp = SVector(1.0, 1.0), Tt = SVector(1.0, 0.0))
        @test DiscretePID(Kp = 1.0, τd = 0, Tt = 0) isa DiscretePID
        for tracker in (LQRTracker, DiscreteLQRTracker)
            @test_throws ArgumentError tracker(; tracker_gains()..., u_min = 1.0, u_max = -1.0)
            @test_throws ArgumentError tracker(; tracker_gains()..., u_min = SVector(-1.0, 1.0), u_max = SVector(1.0, 0.0))
            @test tracker(; tracker_gains()..., u_min = AsPort(), u_max = -1.0) isa tracker
            @test_throws ArgumentError tracker(; tracker_gains()..., Tt = -1.0)
            @test_throws ArgumentError tracker(; tracker_gains()..., Tt = SVector(1.0, -1.0))
            @test tracker(; tracker_gains()..., Tt = AsPort()) isa tracker
        end
        @test_throws ArgumentError LQRTracker(; tracker_gains()..., Tt = 0.0)
        @test_throws ArgumentError LQRTracker(; tracker_gains()..., Tt = SVector(1.0, 0.0))
        @test DiscreteLQRTracker(; tracker_gains()..., Tt = 0.0) isa DiscreteLQRTracker
        @test_throws ArgumentError Relay(lower = 1, upper = 0)
        @test_throws ArgumentError Relay(lower = SVector(0, 1), upper = SVector(1, 0))
        @test_throws TypeError Comparator(threshold = 0, localized = 1)
        @test_throws ArgumentError Comparator()
        @test_throws ArgumentError Comparator(lower = 0)
        @test_throws ArgumentError Comparator(upper = 1)
        @test_throws ArgumentError Comparator(threshold = 0, lower = -1)
        @test_throws ArgumentError Comparator(threshold = 0, upper = 1)
        @test_throws ArgumentError Comparator(threshold = 0, lower = -1, upper = 1)
        @test_throws ArgumentError Comparator(lower = 1, upper = 0)
        @test_throws ArgumentError Comparator(lower = SVector(0, 0), upper = SVector(-1, 1))
        @test_throws TypeError PID(Kp = 1, hold = 1)
        @test_throws TypeError PID(Kp = 1, tracking = 1)
        @test_throws TypeError PID(Kp = 1, Tt = 1, tracking = 1)
        @test_throws ArgumentError StateSpace(A = [-1 0.5; 0 -2], B = [1 0.5], C = [1 2; 0 1])
        @test_throws ArgumentError StateSpace(A = [-1 0.5; 0 -2], B = [1 0.5; 0 1], C = [1 2; 0 1], x0 = [1, 2, 3])
        @test_throws ArgumentError StateSpace(A = zeros(0, 0), B = zeros(0, 1), C = zeros(1, 0), D = [2.0;;])
        @test_throws ArgumentError GaussianWhiteNoise(seed = 1)
        @test_throws ArgumentError GaussianWhiteNoise(seed = 1, σ = 1.0, psd = 1.0)
    end

    @testset "a keyword is made `Float64`, and an array keyword an `SArray`, on either tier (§7.1, §13.7, D-320)" begin
        # The build admits `Float64` and `SArray`s of it alone, so an array
        # keyword of any kind becomes the `SArray` of its size, one keyword,
        # several, or the PID's shape.
        @test Integrator(x0 = [1.0, 2.0]).x0 === SVector(1.0, 2.0)
        @test DiscreteIntegrator(s0 = zeros(2, 2, 2)) isa DiscreteIntegrator{SArray{Tuple{2, 2, 2}, Float64, 3, 8}}
        @test Delay(K = 1, v0 = MVector(1, 2)).v0 === SVector(1.0, 2.0)
        @test Relay(lower = [0.0, 0.0], upper = MVector(1.0, 1.0)) isa Relay{SVector{2, Float64}}
        @test GaussianWhiteNoise(seed = 1, σ = [1.0, 2.0]) isa GaussianWhiteNoise{SVector{2, Float64}}
        @test PID(Kp = [1.0, 2.0]) isa PID{SVector{2, Float64}}
        @test DiscretePID(Kp = ones(2, 2)).fixed.Ki === zero(SMatrix{2, 2, Float64})
        # A spelled type parameter has no value to convert.
        @test_throws TypeError Freeze{MVector{2, Float64}}
        # Past `STATIC_WARN_LENGTH` elements the conversion warns, once per session.
        @test_logs Integrator(x0 = zeros(Redstone.Library.STATIC_WARN_LENGTH))
        @test_logs (:warn, r"513 elements becomes an `SArray`") Integrator(x0 = zeros(Redstone.Library.STATIC_WARN_LENGTH + 1))
        # A `Float32` converts as an `Int` does, one keyword or several.
        @test Integrator(x0 = 1.5f0).x0 === 1.5
        @test Integrator(x0 = SVector(1.5f0, 2f0)).x0 === SVector(1.5, 2.0)
        @test DiscreteIntegrator(s0 = 1.5f0).s0 === 1.5
        @test Delay(K = 1, v0 = 1.5f0).v0 === 1.5
        @test Relay(lower = 0f0, upper = 1f0) isa Relay{Float64}
    end

    @testset "the loops' phase bodies and their quiet boundaries allocate nothing (§9.8)" begin
        for model in (servo_loop(true), servo_loop(false), bang_bang_loop(),
                      vector_limited_model(true), vector_limited_model(false), vector_relay_model(),
                      double_limited_model(true), double_limited_model(false),
                      vector_double_limited_model(true), vector_double_limited_model(false),
                      lower_double_limited_model(true), lower_double_limited_model(false),
                      vector_lower_double_limited_model(true), vector_lower_double_limited_model(false),
                      pid_single_loop(pid_controller(false, false)), vector_pid_loop(), vector_standby_loop(),
                      scheduled_pid_loop(), pid_single_loop(pid_assembly(Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1, Tt = 1.0,
                                                   u_min = -1.0, u_max = 1.0)),
                      pid_servo_loop(PID(Kp = 1.0, Ki = 0.5, Kd = 0.2, τd = 0.1, Tt = 1.0, tracking = true)),
                      pid_cascade(PID(Kp = 0.5, Ki = 0.1, Tt = 2.0, hold = true, tracking = true);
                                  hold = true, tracking = true),
                      tracker_loop(LQRTracker(; tracker_loop_gains()...)))
            sim = Simulation(model; Δt_frame = 1//10)
            bodies = phase_bodies(sim)
            for name in (:sweep_1, :sweep_2, :rhs, :ticks)
                body = bodies[name]
                body(); body(0)
                @test @ballocated($body()) == 0
                @test @ballocated($body(1)) == 0
            end
            init!(sim, set())
            boundary!(sim, 1); offtick_boundary!(sim)
            @test @ballocated(boundary!($sim, 1)) == 0
            @test @ballocated(offtick_boundary!($sim)) == 0
        end
    end

    @testset "every library component passes the shadowing check from its own module (§8.1, D-246, D-313)" begin
        # The reason `Library` is a submodule: its parent module is `Library`,
        # which reaches the declarations by import alone, as a user's component
        # file does, so a missing import here would surface as
        # `DeclarationShadowed`.
        for comp in (Or{3}(), And{2}(), SumJunction{Float64,2}(), Junction{Float64,Float64,2}(max),
                     Pack{Float64, 2}(), Unpack{Float64, 2}(), Switch{Float64}(),
                     Source(sin), Source{Bool}(t -> t >= 0.5),
                     Constant(1.0), UnitDelay(0.0), Freeze{Float64}(), StopRequest(reason = "x"),
                     Delay(K = 3, v0 = 0.0), Delay(K = 2, v0 = SVector(0.0, 0.0)),
                     DiscreteIntegrator(), DiscreteLimitedIntegrator(lower = -1.0, upper = 1.0),
                     DiscreteLimitedIntegrator(lower = SVector(-1.0, -1.0), upper = SVector(1.0, 1.0)),
                     RateLimiter(rising = 1.0), Backlash(width = 1.0),
                     Integrator(), Integrator(reset = true), LimitedIntegrator(lower = 0, upper = 1, reset = true),
                     DiscreteIntegrator(reset = true), DiscreteLimitedIntegrator(lower = 0, upper = 1, reset = true),
                     FirstOrderLag(τ = 1.0), Step(t_step = 1.0),
                     Step(t_step = 1.0, localized = false), Sequence(times = (1.0,), values = (0.0, 1.0)),
                     Sequence(times = (0.0, 1.0), values = (SVector(0.0), SVector(1.0), SVector(2.0)), localized = false),
                     LimitedIntegrator(lower = -1.0, upper = 1.0),
                     LimitedIntegrator(lower = -1.0, upper = 1.0, localized = false),
                     Relay(lower = 0.2, upper = 0.8),
                     LimitedIntegrator(lower = SVector(-1.0, -1.0), upper = SVector(1.0, 1.0)),
                     LimitedIntegrator(lower = SVector(-1.0, -1.0), upper = SVector(1.0, 1.0), localized = false),
                     LimitedDoubleIntegrator(lower = -1.0, upper = 1.0),
                     LimitedDoubleIntegrator(lower = -1.0, upper = 1.0, localized = false),
                     LimitedDoubleIntegrator(lower = SVector(-1.0, -1.0), upper = SVector(1.0, 1.0)),
                     LimitedDoubleIntegrator(lower = SVector(-1.0, -1.0), upper = SVector(1.0, 1.0), localized = false),
                     Relay(lower = SVector(0.2, 0.2), upper = SVector(0.8, 0.8)),
                     Comparator(threshold = 0.0), Comparator(lower = -1.0, upper = 0.0, localized = false),
                     Comparator(threshold = SVector(0.0, 1.0)), Comparator(threshold = SVector(0.0, 1.0), localized = false),
                     PID(Kp = 1.0), PID(Kp = 1.0, hold = true), PID(Kp = 1.0, Tt = 1.0, tracking = true),
                     PID(Kp = 1.0, Tt = 1.0, hold = true, tracking = true),
                     StateSpace(A = [-1.0;;], B = [1.0;;], C = [1.0;;], D = [0.0;;]),
                     StateSpace(A = [-1.0;;], B = [1.0;;], C = [1.0;;], D = [1.0;;]), two_state_system(),
                     lag_form(), lead_lag(), second_order(),
                     DiscreteStateSpace(A = [0.5;;], B = [1.0;;], C = [1.0;;]),
                     DiscreteTransferFunction(num = (0.5,), den = (1, -0.5)), scalar_hold(),
                     DiscretizedStateSpace(A = [-1.0;;], B = [1.0;;], C = [1.0;;], D = [1.0;;]),
                     DiscretizedTransferFunction(num = (1,), den = (0.5, 1)),
                     DiscretizedTransferFunction(num = (1, 2), den = (1, 5)),
                     DiscretePID(Kp = 1.0), DiscretePID(Kp = 1.0, hold = true),
                     DiscretePID(Kp = 1.0, Tt = 1.0, tracking = true), DiscretePID(Kp = 1.0, Tt = 1.0, hold = true, tracking = true),
                     DiscretePID(Kp = 1.0, Tt = 0.0, hold = true, tracking = true),
                     PID(Kp = SVector(1.0, 2.0), Tt = 1.0, hold = true, tracking = true),
                     DiscretePID(Kp = SVector(1.0, 2.0), Tt = 1.0, hold = true, tracking = true),
                     PID(Kp = AsPort(), b = 0.5, c = 1.0), DiscretePID(Kp = 1.0, Ki = AsPort(), Tt = AsPort()),
                     LQRTracker(; tracker_gains()..., hold = true, tracking = true),
                     DiscreteLQRTracker(; tracker_gains()..., Tt = 0.0, hold = true, tracking = true),
                     GaussianWhiteNoise(seed = 1, σ = 1.0),
                     GaussianWhiteNoise(seed = 7, μ = SVector(1.0, -1.0), σ = SVector(1.0, 2.0)))
            @test parentmodule(typeof(comp)) === Redstone.Library
            @test isempty(foreign_declarations(comp))
            # A bare input is no root input, so the component builds under the
            # rig (D-437).
            @test build(u_types(comp) isa NamedTuple ? comp : fed(comp)) isa Build
        end
    end

    @testset "the rig satisfies an abstract entry with a stub and surfaces the rest (§13.7, §8.2)" begin
        # Alone, the leaf's abstract entry becomes a root input nothing types.
        d = only(diagnostics(failure(() -> build(TerrainGain()))))
        @test d isa AbstractAtRoot && d.face === :terrain
        rig = TerrainRig()
        @test build(rig).structure.root_inputs == [:dut_k]
        sim = Simulation(rig; Δt_frame = 1//100)
        init!(sim, set(u = (dut_k = 2.0,)))
        @test signal(sim, "dut", :h) == rig.stub.value.h0 * 2
    end
end
