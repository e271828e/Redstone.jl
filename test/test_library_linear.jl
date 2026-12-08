# --- the library's linear systems (§13.7) --------------------------------------
# The state space, the transfer function and their discrete twins, each built in
# a model and read off the snapshot. The models are built at top level, like the
# fixtures they reuse.

# The two-state state space with two inputs and two outputs, strictly proper
# unless given a direct term.
two_state_system(; kwargs...) = StateSpace(A = [-1 0.5; 0 -2], B = [1 0.5; 0 1], C = [1 2; 0 1]; kwargs...)

# Its discrete counterpart, a state space in `z`.
two_state_discrete(; kwargs...) = DiscreteStateSpace(A = [0.5 0.1; 0 0.8], B = [1 0.5; 0 1], C = [1 2; 0 1]; kwargs...)

# A direct term for either, every entry apart from the others.
two_state_direct() = [1 0.5; 0.25 2]

# A scalar state space's arguments, with a direct term.
scalar_direct() = (A = [-0.5;;], B = [1.0;;], C = [1.0;;], D = [1.0;;])

# A linear system under the root faces `in` and `out`.
linear_root_model(system) =
    Group((; c = system); input_wires = ("in" => "c/u",), output_wires = ("c/y" => "out",))

# The transfer functions: the lag `1/(0.5s + 1)`, the lead-lag `(s + 2)/(s + 5)`
# and the second-order `4/(s² + 1.2s + 4)`.
lag_form() = TransferFunction(num = (1,), den = (0.5, 1))
lead_lag() = TransferFunction(num = (1, 2), den = (1, 5))
second_order() = TransferFunction(num = (4,), den = (1, 1.2, 4))

# The lag form beside `FirstOrderLag` at the same time constant, both fed by one
# constant.
lag_pair_model() =
    Group((; k = Constant(1.0), tf = lag_form(), l = FirstOrderLag(τ = 0.5));
          local_wires = ("k/y" => "tf/u", "k/y" => "l/u"))

# The lead-lag driving a lag plant in a unit-feedback loop.
lead_lag_loop() =
    Group((; r = Constant(1.0), e = Junction{Float64, Float64, 2}(-), controller = lead_lag(),
             plant = FirstOrderLag(τ = 1.0));
          local_wires = ("r/y" => "e/in1", "plant/y" => "e/in2", "e/y" => "controller/u",
                         "controller/y" => "plant/u"))

# The hold of the scalar lag `1/(s + 1)` from `x0`.
scalar_hold(; x0 = 0.0) = DiscretizedStateSpace(A = [-1.0;;], B = [1.0;;], C = [1.0;;], x0 = x0)

# The hold of the transfer function `num / den` beside a continuous component,
# both fed by one constant, under the given rates.
hold_pair_model(num, den, continuous; sample_times = (;)) =
    Group((; k = Constant(1.0), d = DiscretizedTransferFunction(num = num, den = den), c = continuous);
          local_wires = ("k/y" => "d/u", "k/y" => "c/u"), sample_times = sample_times)

function test_library_linear()
    @testset "the discrete linear systems' phase bodies, at Float64 and at LinearizeDual, allocate nothing (§9.8)" begin
        for model in (fed_by(Constant(1.0), scalar_hold()),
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
                      fed_by(Constant(1.0), DiscreteTransferFunction(num = (1, -0.9), den = (1, -0.5))))
            @test build(model; activations = (Float64, LinearizeDual)) isa Build
            sim = Simulation(model; Δt_frame = 1//10, Δt_base = 1//10)
            bodies_allocate_nothing(sim)
            bodies_allocate_nothing(Model(sim.model.deployment, LinearizeDual))
            quiet_boundaries_allocate_nothing(sim, set())
        end
    end

    @testset "the linear systems' phase bodies, at Float64 and at LinearizeDual, and their quiet boundaries allocate nothing (§9.8)" begin
        for model in (fed_by(Constant(SVector(1.0, -1.0)), two_state_system()),
                      fed_by(Constant(SVector(1.0, -1.0)), two_state_system(D = two_state_direct())),
                      feedback_loop(0.0), fed_by(Constant(1.0), StateSpace(; scalar_direct()...)),
                      fed_by(Constant(1.0), lag_form()), lead_lag_loop())
            @test build(model; activations = (Float64, LinearizeDual)) isa Build
            sim = Simulation(model; Δt_frame = 1//100)
            bodies_allocate_nothing(sim)
            bodies_allocate_nothing(Model(sim.model.deployment, LinearizeDual))
            quiet_boundaries_allocate_nothing(sim, set())
        end
    end

    @testset "the state space linearizes to its own matrices at any operating point, over scalar or vector ports (§13.7, §14.10, D-313)" begin
        sim = Simulation(linear_root_model(two_state_system()); Δt_frame = 1//100)
        init!(sim, set(u = (in = SVector(1.0, -1.0),)))
        step!(sim; t_plus = 0.3)
        linearization = linearize(sim, taps(x = (q1 = get_state("c", "[1]"), q2 = get_state("c", "[2]")),
                                            u = (in1 = get_input_face("in[1]"), in2 = get_input_face("in[2]")),
                                            y = (out1 = get_output_face("out[1]"), out2 = get_output_face("out[2]"))))
        @test isapprox(linearization.A, [-1 0.5; 0 -2]; atol = 1e-12)
        @test isapprox(linearization.B, [1 0.5; 0 1]; atol = 1e-12)
        @test isapprox(linearization.C, [1 2; 0 1]; atol = 1e-12)
        @test isapprox(linearization.D, zeros(2, 2); atol = 1e-12)
        # The bare state's headless `"[1]"` is its field `x` stepped, the one site (D-438).
        headed = linearize(sim, taps(x = (q1 = get_state("c", "x[1]"), q2 = get_state("c", "x[2]")),
                                     u = (in1 = get_input_face("in[1]"), in2 = get_input_face("in[2]")),
                                     y = (out1 = get_output_face("out[1]"), out2 = get_output_face("out[2]"))))
        @test (headed.A, headed.B, headed.C, headed.D) ==
              (linearization.A, linearization.B, linearization.C, linearization.D)
        # The state is an `SVector` at every size, so a scalar system's tap
        # takes an index step.
        scalar_sim = Simulation(fed(StateSpace(A = [-2.0;;], B = [3.0;;], C = [1.0;;])); Δt_frame = 1//100)
        init!(scalar_sim, set(u = (in = 0.0,)))
        scalar_linearization = linearize(scalar_sim, taps(x = (q = get_state("c", "[1]"),),
                                                          u = (in = get_input_face(:in),)))
        @test isapprox(scalar_linearization.A, [-2.0;;]; atol = 1e-12)
        @test isapprox(scalar_linearization.B, [3.0;;]; atol = 1e-12)
        # The ports are scalars one wide and `SVector`s wider, by the matrix shapes.
        scalar_system = StateSpace(A = [-1.0;;], B = [1.0;;], C = [1.0;;])
        @test u_types(scalar_system) == Float64 && y_types(scalar_system) == Float64
        @test u_types(two_state_system()) == SVector{2, Float64}
        @test y_types(two_state_system()) == SVector{2, Float64}
        single_output = StateSpace(A = [-1 0.5; 0 -2], B = [1 0.5; 0 1], C = [1 2])
        @test u_types(single_output) == SVector{2, Float64} && y_types(single_output) == Float64
    end

    @testset "the direct term picks the stage: `D = 0` breaks the loop, `D ≠ 0` closes an algebraic cycle (§5.3, §5.5, D-313)" begin
        @test build(feedback_loop(0.0)) isa Build
        err = failure(() -> build(feedback_loop(1.0)))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa AlgebraicCycle
        @test StateSpace(A = [-1.0;;], B = [1.0;;], C = [1.0;;], D = [1.0;;]) isa StateSpace{1, 1, 1, true}
        @test StateSpace(A = [-1.0;;], B = [1.0;;], C = [1.0;;]) isa StateSpace{1, 1, 1, false}
    end

    @testset "the state space runs from `x0` and walks under `Dual` (§7.2, §13.7)" begin
        scalar_model = fed_by(Constant(1.0), StateSpace(A = [-1.0;;], B = [1.0;;], C = [1.0;;], x0 = 2))
        sim = Simulation(scalar_model; Δt_frame = 1//100)
        init!(sim, set())
        step!(sim; t_plus = 1.0)
        @test state(sim, "c")[1] ≈ 1 + exp(-1) rtol = 1e-7
        @test signal(sim, "c") == state(sim, "c")[1]
        @test build(scalar_model; activations = (Float64, LinearizeDual)) isa Build
        @test build(fed_by(Constant(SVector(1.0, -1.0)), two_state_system()); activations = (Float64, LinearizeDual)) isa Build
        @test build(linear_root_model(two_state_system()); activations = (Float64, LinearizeDual)) isa Build
    end

    @testset "the transfer function realizes in controllable canonical form, the direct term split off (§13.7, D-313)" begin
        for (transfer_function, A, B, C, D, parameters) in
                ((lag_form(), [-2.0;;], [1.0;;], [2.0;;], [0.0;;], (1, false, 1, 2, 1)),
                 (lead_lag(), [-5.0;;], [1.0;;], [-3.0;;], [1.0;;], (1, true, 2, 2, 1)),
                 (second_order(), [0.0 1.0; -4.0 -1.2], [0.0; 1.0;;], [4.0 0.0], [0.0;;], (2, false, 1, 3, 4)))
            system = Redstone.Library.realization(transfer_function)
            @test system.A == A
            @test system.B == B
            @test system.C == C
            @test system.D == D
            @test typeof(transfer_function) === TransferFunction{parameters...}
        end
        # The class follows the true degree, so a leading zero in `num` is strictly proper.
        @test TransferFunction(num = (0, 1), den = (1, 5)) isa TransferFunction{1, false}
    end

    @testset "the transfer function of the lag matches `FirstOrderLag` (§13.7)" begin
        sim = Simulation(lag_pair_model(); Δt_frame = 1//100)
        init!(sim, set())
        step!(sim; t_plus = 0.3)
        @test signal(sim, "tf") ≈ signal(sim, "l") rtol = 1e-12
        step!(sim; t_plus = 0.7)
        @test signal(sim, "tf") ≈ signal(sim, "l") rtol = 1e-12
        # The realized state is the lag's scaled by `τ`.
        @test state(sim, "tf")[1] ≈ 0.5 * state(sim, "l") rtol = 1e-12
        @test build(lag_pair_model(); activations = (Float64, LinearizeDual)) isa Build
    end

    @testset "the lead-lag and the second-order system linearize to their transfer functions (§14.10, D-313)" begin
        sim = Simulation(linear_root_model(lead_lag()); Δt_frame = 1//100)
        init!(sim, set(u = (in = 0.0,)))
        linearization = linearize(sim, taps(x = (q = get_state("c", "[1]"),), u = (in = get_input_face(:in),),
                                            y = (out = get_output_face(:out),)))
        @test isapprox(linearization.A, [-5.0;;]; atol = 1e-12)
        @test isapprox(linearization.B, [1.0;;]; atol = 1e-12)
        @test isapprox(linearization.C, [-3.0;;]; atol = 1e-12)
        @test isapprox(linearization.D, [1.0;;]; atol = 1e-12)
        second_sim = Simulation(linear_root_model(second_order()); Δt_frame = 1//100)
        init!(second_sim, set(u = (in = 0.0,)))
        (; A, B, C, D) = linearize(second_sim, taps(x = (q1 = get_state("c", "[1]"), q2 = get_state("c", "[2]")),
                                                    u = (in = get_input_face(:in),), y = (out = get_output_face(:out),)))
        for s in (0, im, 2im, 1 + 3im)
            H = (C * ((s * I - A) \ B) + D)[1]
            @test abs(H - 4 / (s^2 + 1.2s + 4)) < 1e-12
        end
    end

    @testset "the transfer function starts at rest or at the steady state for `u0`, and refuses an improper function or an origin pole with `u0` (§13.7)" begin
        sim = Simulation(linear_root_model(TransferFunction(num = (1,), den = (0.5, 1), u0 = 3.0)); Δt_frame = 1//100)
        init!(sim, set(u = (in = 3.0,)))
        @test signal(sim, "c") == 3.0
        step!(sim; t_plus = 1.0)
        @test signal(sim, "c") ≈ 3.0 rtol = 1e-12
        # A pole at the origin starts at rest.
        origin_pole = TransferFunction(num = (1,), den = (1, 0))
        @test origin_pole isa TransferFunction{1, false}
        origin_sim = Simulation(fed_by(Constant(1.0), origin_pole); Δt_frame = 1//100)
        init!(origin_sim, set())
        step!(origin_sim; t_plus = 1.0)
        @test signal(origin_sim, "c") ≈ 1.0 rtol = 1e-12
        @test_throws ArgumentError TransferFunction(num = (1, 1, 1), den = (1, 1))
        @test_throws ArgumentError TransferFunction(num = (1,), den = (1, 0), u0 = 1.0)
        @test_throws ArgumentError TransferFunction(num = (1,), den = (0, 1))
        # The message is matched: both inputs threw Julia's own `ArgumentError`
        # before the explicit refusal existed.
        @test_throws "order zero" TransferFunction(num = (2,), den = (1,))
        @test_throws "order zero" TransferFunction(num = (), den = ())
    end

    @testset "the zero-pole spelling expands to the coefficients on all three transfer functions, and refuses a mixed spelling, an unpaired complex root, a gain that is not real and more zeros than poles (§13.7, D-313)" begin
        # The lead-lag `(s + 2)/(s + 5)` from its roots.
        zero_pole = TransferFunction(zeros = (-2,), poles = (-5,))
        @test zero_pole.num == lead_lag().num && zero_pole.den == lead_lag().den
        @test Redstone.Library.realization(zero_pole) == Redstone.Library.realization(lead_lag())
        # The second-order `4/(s² + 1.2s + 4)` from its conjugate pair, `zeros` left out.
        pole = -0.6 + sqrt(3.64)im
        resonant = TransferFunction(poles = (pole, conj(pole)), gain = 4)
        @test resonant.num == (4.0,)
        @test collect(resonant.den) ≈ [1.0, 1.2, 4.0] atol = 1e-12
        @test resonant isa TransferFunction{2, false}
        # The gain scales the numerator alone, vectors qualify, and `u0` reaches `G(0) u0`.
        scaled = TransferFunction(zeros = [-1], poles = [-2, -3], gain = 6, u0 = 2.0)
        @test scaled.num == (6.0, 6.0) && scaled.den == (1.0, 5.0, 6.0)
        sim = Simulation(linear_root_model(scaled); Δt_frame = 1//100)
        init!(sim, set(u = (in = 2.0,)))
        @test signal(sim, "c") ≈ 2.0 rtol = 1e-12
        # The discrete pair take the same spelling, the roots in `z` and in `s`.
        in_z = DiscreteTransferFunction(zeros = (0.9,), poles = (0.5,))
        @test in_z.num == (1.0, -0.9) && in_z.den == (1.0, -0.5)
        @test_throws ArgumentError DiscreteTransferFunction(poles = (1.0,), u0 = 1.0)
        # Twenty conjugate pairs on the unit circle expand to real coefficients, where a check
        # on the expansion's imaginary parts reads a residue 7500 times its tolerance, and one
        # root moved by `1e-6` leaves its partner unmatched.
        circle = [exp(im * π * k / 21) for k in 1:20]
        @test DiscreteTransferFunction(poles = [circle; conj.(circle)]) isa DiscreteTransferFunction{40, false}
        @test_throws ArgumentError DiscreteTransferFunction(poles = [circle; conj.(circle[1:end-1]); conj(circle[end]) + 1e-6])
        # Each refusal names the spelling it saw.
        @test_throws "without `poles`" TransferFunction(zeros = (-1,))
        @test_throws "zeros over" TransferFunction(zeros = (-1, -2), poles = (-3,))
        held_lead_lag = DiscretizedTransferFunction(zeros = (-2,), poles = (-5,))
        @test held_lead_lag.num == (1.0, 2.0) && held_lead_lag.den == (1.0, 5.0)
        @test Redstone.Library.held(held_lead_lag) == Redstone.Library.held(DiscretizedTransferFunction(num = (1, 2), den = (1, 5)))
        for spelling in ((num = (1,), den = (1, 2), poles = (-2,)), (num = (1,), den = (1, 2), gain = 2.0),
                         (zeros = (-1,),), (gain = 2.0,), (;), (poles = (),),
                         (poles = (-1 + 1im, -2),), (zeros = (-1 + 1im, -1 + 1im), poles = (-2, -3)),
                         (zeros = (-1, -2), poles = (-3,)), (poles = (-2,), gain = [1, 2]),
                         (poles = (-2,), gain = 2im))
            @test_throws ArgumentError TransferFunction(; spelling...)
            @test_throws ArgumentError DiscreteTransferFunction(; spelling...)
            @test_throws ArgumentError DiscretizedTransferFunction(; spelling...)
        end
    end

    @testset "the transfer function's stage follows its degree, and it declares no stage of its own (§5.3, D-313)" begin
        @test build(feedback_loop(lag_form())) isa Build
        err = failure(() -> build(feedback_loop(lead_lag())))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa AlgebraicCycle
        # The only stages are the arms on `AbstractLinearSystem`, picked by `FT`.
        @test !Redstone.has_stage(y_feedthrough, lag_form())
        @test !Redstone.has_stage(y_state, lead_lag())
    end

    @testset "the pair in `z` mirrors the continuous pair over `AbstractDiscreteLinearSystem`, with `D` picking the stage (§13.7, §5.3, D-313)" begin
        system = DiscreteStateSpace(A = [0.5;;], B = [1.0;;], C = [1.0;;])
        @test typeof(system) === DiscreteStateSpace{1, 1, 1, false, 1, 1, 1, 1}
        sim = Simulation(fed_by(Constant(1.0), system); Δt_frame = 1//100, Δt_base = 1//100)
        init!(sim, set())
        step!(sim; t_plus = 5//100)
        @test signal(sim, "c") == 2(1 - 0.5^5)
        @test build(fed_by(Constant(1.0), system); activations = (Float64, LinearizeDual)) isa Build
        @test build(feedback_loop(system)) isa Build
        err = failure(() -> build(feedback_loop(DiscreteStateSpace(A = [0.5;;], B = [1.0;;], C = [1.0;;], D = [1.0;;]))))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa AlgebraicCycle
        # The initial state is `s0`, the discrete tier's letter, checked as `StateSpace`'s `x0` is.
        @test s_init(DiscreteStateSpace(A = [0.5;;], B = [1.0;;], C = [1.0;;], s0 = 4)) === SVector(4.0)
        @test_throws ArgumentError("`s0` has length 2 where `A` asks for 1") DiscreteStateSpace(
            A = [0.5;;], B = [1.0;;], C = [1.0;;], s0 = [1.0, 2.0])
        two_state = DiscreteStateSpace(A = [0.5 0.1; 0 0.8], B = [1 0; 0 1], C = [1 0; 0 1])
        @test u_types(two_state) == SVector{2, Float64} && y_types(two_state) == SVector{2, Float64}
        two_state_model = fed_by(Constant(SVector(1.0, 1.0)), two_state)
        two_state_sim = Simulation(two_state_model; Δt_frame = 1//100, Δt_base = 1//100)
        init!(two_state_sim, set())
        step!(two_state_sim; t_plus = 3//100)
        @test isapprox(signal(two_state_sim, "c"), SVector(1.98, 2.44); atol = 1e-12)
        @test build(two_state_model; activations = (Float64, LinearizeDual)) isa Build
    end

    @testset "the discrete transfer function realizes in `z`, starts at `G(1) u0` and refuses a pole at `z = 1` with `u0` by tolerance (§13.7, D-313)" begin
        strict = DiscreteTransferFunction(num = (0.5,), den = (1, -0.5))
        system = Redstone.Library.held(strict)
        @test system.A == [0.5;;] && system.B == [1.0;;] && system.C == [0.5;;] && system.D == [0.0;;]
        @test typeof(strict) === DiscreteTransferFunction{1, false, 1, 2, 1}
        sim = Simulation(fed_by(Constant(1.0), strict); Δt_frame = 1//100, Δt_base = 1//100)
        init!(sim, set())
        step!(sim; t_plus = 5//100)
        @test signal(sim, "c") == 0.96875
        @test build(fed_by(Constant(1.0), strict); activations = (Float64, LinearizeDual)) isa Build
        # The steady state solves `(I - A) q = B u0`, so `out` starts at `G(1) u0`.
        steady = DiscreteTransferFunction(num = (0.5,), den = (1, -0.5), u0 = 2.0)
        @test Redstone.Library.held(steady).s0 == SVector(4.0)
        steady_sim = Simulation(fed_by(Constant(2.0), steady); Δt_frame = 1//100, Δt_base = 1//100)
        init!(steady_sim, set())
        @test signal(steady_sim, "c") == 2.0
        step!(steady_sim; t_plus = 1)
        @test signal(steady_sim, "c") == 2.0
        # At this pole `I - A` differs from `A`, which the pole at 0.5 cannot show.
        slow = DiscreteTransferFunction(num = (0.2,), den = (1, -0.8), u0 = 2.0)
        @test isapprox(Redstone.Library.held(slow).s0, SVector(10.0); atol = 1e-12)
        slow_sim = Simulation(fed_by(Constant(2.0), slow); Δt_frame = 1//100, Δt_base = 1//100)
        init!(slow_sim, set())
        @test signal(slow_sim, "c") ≈ 2.0 atol = 1e-12
        proper = DiscreteTransferFunction(num = (1, -0.9), den = (1, -0.5))
        @test typeof(proper) === DiscreteTransferFunction{1, true, 2, 2, 1}
        # The third denominator sums to about 5.6e-17, which an exact test would pass.
        for den in ((1, -1), (1, -0.7, -0.3), (1, -1.5, 0.5))
            @test_throws ArgumentError DiscreteTransferFunction(num = (1,), den = den, u0 = 1.0)
        end
        @test build(fed(DiscreteTransferFunction(num = (1,), den = (1, -1)))) isa Build
        @test !Redstone.has_stage(y_feedthrough, strict)
        @test !Redstone.has_stage(y_state, proper)
    end

    @testset "the zero-order hold reproduces the exact solution at every period and keeps the class (§6.3, §8.7, §13.7, D-313)" begin
        for sample_times in ((;), (c = Relative(2),))
            sim = Simulation(fed_by(Constant(1.0), scalar_hold(); sample_times); Δt_frame = 1//100, Δt_base = 1//100)
            init!(sim, set())
            step!(sim; t_plus = 1)
            @test signal(sim, "c") ≈ 1 - exp(-1) atol = 1e-12
        end
        from_x0 = Simulation(fed_by(Constant(1.0), scalar_hold(x0 = 2.0)); Δt_frame = 1//100, Δt_base = 1//100)
        init!(from_x0, set())
        step!(from_x0; t_plus = 1)
        @test signal(from_x0, "c") ≈ 1 + exp(-1) atol = 1e-12
        (; A, B) = Redstone.Library.realization(scalar_hold(), 0.01)
        @test A[1] ≈ exp(-0.01) && B[1] ≈ 1 - exp(-0.01)
        # The two-state hold against the continuous system it wraps, RK4 at the
        # same h.
        hold_sim = Simulation(fed_by(Constant(SVector(1.0, -1.0)), DiscretizedStateSpace(two_state_system()));
                              Δt_frame = 1//100, Δt_base = 1//100)
        continuous_sim = Simulation(fed_by(Constant(SVector(1.0, -1.0)), two_state_system()); Δt_frame = 1//100)
        for sim in (hold_sim, continuous_sim)
            init!(sim, set())
            step!(sim; t_plus = 3//10)
        end
        @test isapprox(signal(hold_sim, "c"), signal(continuous_sim, "c"); atol = 1e-8)
        lag_sim = Simulation(hold_pair_model((1,), (0.5, 1), FirstOrderLag(τ = 0.5)); Δt_frame = 1//100, Δt_base = 1//100)
        init!(lag_sim, set())
        step!(lag_sim; t_plus = 1)
        @test signal(lag_sim, "d") ≈ 1 - exp(-2) atol = 1e-12
        @test signal(lag_sim, "d") ≈ signal(lag_sim, "c") atol = 1e-8
        slow_sim = Simulation(hold_pair_model((1,), (0.5, 1), FirstOrderLag(τ = 0.5);
                                              sample_times = (d = Relative(5),)); Δt_frame = 1//100, Δt_base = 1//100)
        init!(slow_sim, set())
        step!(slow_sim; t_plus = 1)
        @test signal(slow_sim, "d") ≈ 1 - exp(-2) atol = 1e-12
        steady_sim = Simulation(fed_by(Constant(3.0), DiscretizedTransferFunction(num = (1,), den = (0.5, 1), u0 = 3.0));
                                Δt_frame = 1//100, Δt_base = 1//100)
        init!(steady_sim, set())
        @test signal(steady_sim, "c") == 3.0
        step!(steady_sim; t_plus = 1)
        @test signal(steady_sim, "c") ≈ 3.0 rtol = 1e-12
        second_sim = Simulation(hold_pair_model((4,), (1, 1.2, 4), second_order()); Δt_frame = 1//100, Δt_base = 1//100)
        init!(second_sim, set())
        step!(second_sim; t_plus = 1)
        @test signal(second_sim, "d") ≈ signal(second_sim, "c") atol = 1e-9
        # The class is the continuous one: the lag breaks a loop, the lead-lag closes one.
        lag = DiscretizedTransferFunction(num = (1,), den = (0.5, 1))
        lead_lag_hold = DiscretizedTransferFunction(num = (1, 2), den = (1, 5))
        @test typeof(lag) === DiscretizedTransferFunction{1, false, 1, 2, 1}
        @test typeof(lead_lag_hold) === DiscretizedTransferFunction{1, true, 2, 2, 1}
        @test build(feedback_loop(lag); activations = (Float64, LinearizeDual)) isa Build
        err = failure(() -> build(feedback_loop(lead_lag_hold)))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa AlgebraicCycle
        @test !Redstone.has_stage(y_feedthrough, lag)
        @test !Redstone.has_stage(y_state, lead_lag_hold)
        @test_throws ArgumentError DiscretizedTransferFunction(num = (1,), den = (1, 0), u0 = 1.0)
    end
end
