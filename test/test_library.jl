# --- the standard component library as a whole (§13.7) -------------------------
# The library-wide sweeps: the keyword constructors, the shadowing check and the
# rig. Each group's own tests are in `test_library_<group>.jl`, its allocation
# checks among them, and the models built there are used here by name. The
# helpers below serve more than one group's tests.

# A component fed by a source, under the given rates.
fed_by(src, c; sample_times = (;)) =
    Group((; k = src, c = c); local_wires = ("k/y" => "c/u",), sample_times = sample_times)

# An integrator under a held `reset` and a constant input.
held_reset_model(integrator, value) =
    Group((; k = Constant(value), r = Constant(true), i = integrator); local_wires = ("k/y" => "i/u", "r/y" => "i/reset"))

# A unit-feedback loop through a difference junction around a scalar linear
# system, or around a scalar state space whose direct term is `D`.
feedback_loop(plant) =
    Group((; r = Constant(1.0), e = Junction{Float64, Float64, 2}(-), p = plant);
          local_wires = ("r/y" => "e/in1", "p/y" => "e/in2", "e/y" => "p/u"))
feedback_loop(D::Real) = feedback_loop(StateSpace(A = [-1.0;;], B = [1.0;;], C = [1.0;;], D = [D;;]))

function test_library()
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
        @test PID(Kp = 1) isa PID{Float64}
        @test DiscretePID(Kp = 1) isa DiscretePID{Float64}
        @test PID(Kp = 1, Tt = 1, v = AsPort()) isa PID{Float64}
        @test DiscretePID(Kp = 1, Tt = 1, v = AsPort()) isa DiscretePID{Float64}
        @test PID(Kp = 1, Ki = 1, Kd = 1, τd = 1, Tt = 1, u_min = -1, u_max = 1) isa PID{Float64}
        @test PID(Kp = SVector(1, 2)) isa PID{SVector{2, Float64}}
        @test PID(Kp = SVector(1, 2)).fixed.Ki === SVector(0.0, 0.0)
        @test DiscretePID(Kp = 1, u_max = SVector(1.0, 2.0)) isa DiscretePID{SVector{2, Float64}}
        @test DiscretePID(Kp = 1, u_max = SVector(1.0, 2.0)).fixed.Kp === SVector(1.0, 1.0)
        @test u_types(PID(Kp = SVector(1.0, 2.0), saturation = AsPort(), engaged = AsPort())).saturation === NoFeedthrough{SVector{2, Int8}}
        @test PID(Kp = 1, Ki = AsPort()) isa PID{Float64, <:NamedTuple}
        @test PID(Kp = AsPort(), Ki = AsPort(), Kd = AsPort(), τd = AsPort(), Tt = AsPort(), u_min = AsPort(),
                  u_max = AsPort(), b = AsPort(), c = AsPort()) isa PID{Float64}
        @test PID(Kp = AsPort(), Ki = AsPort(), Kd = AsPort(), τd = AsPort(), Tt = AsPort(), u_min = AsPort(),
                  u_max = AsPort(), b = AsPort(), c = AsPort()).fixed ===
              (saturation = Int8(0), engaged = true, v = nothing)
        @test u_types(PID(Kp = SVector(1.0, 2.0), Ki = AsPort())).Ki === NoFeedthrough{SVector{2, Float64}}
        @test LQRTracker(K_fbk = [1 0; 0 1], K_fwd = [1 -1; 2 4]) isa LQRTracker{2, 2, 2}
        @test DiscreteLQRTracker(K_fbk = [1 0; 0 1], K_fwd = [1 -1; 2 4]) isa DiscreteLQRTracker{2, 2, 2}
        fixed = LQRTracker(K_fbk = [1 0; 0 1], K_fwd = [1 -1; 2 4]).fixed
        @test all(name -> eltype(fixed[name]) === Float64, filter(∉((:saturation, :engaged, :v)), keys(fixed)))
        @test (fixed.saturation, fixed.engaged, fixed.v) === (SVector{2, Int8}(0, 0), SVector(true, true), nothing)
        @test LQRTracker(K_fbk = [1 0; 0 1], K_fwd = [1 -1; 2 4], u_max = 1).fixed.u_max === SVector(1.0, 1.0)
        @test StateSpace(A = [-1;;], B = [1;;], C = [1;;]) isa StateSpace{1, 1, 1, false}
        @test StateSpace(A = [-1;;], B = [1;;], C = [1;;], x0 = 1).x0 === SVector(1.0)
        @test TransferFunction(num = (1,), den = (1, 2)) isa TransferFunction{1, false}
        @test TransferFunction(num = [1], den = [1, 2]) isa TransferFunction{1, false}
        @test DiscreteStateSpace(A = [1;;], B = [1;;], C = [1;;]) isa DiscreteStateSpace{1, 1, 1, false}
        @test DiscreteTransferFunction(num = (1,), den = (2, -1)) isa DiscreteTransferFunction{1, false}
        @test Discretized(StateSpace(A = [-1;;], B = [1;;], C = [1;;])) isa Discretized{false}
        @test Discretized(TransferFunction(num = (1,), den = (1, 2))) isa Discretized{false}
        for pid in (PID, DiscretePID)
            @test pid(Kp = 1, Tt = 2, v = 3).fixed ===
                  (saturation = Int8(0), engaged = true, v = 3.0, Kp = 1.0, Ki = 0.0, Kd = 0.0, τd = 0.1, Tt = 2.0,
                   u_min = -Inf, u_max = Inf, b = 1.0, c = 0.0)
            @test pid(Kp = 1, engaged = [true, false]).fixed.saturation === SVector{2, Int8}(0, 0)
        end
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
        @test_throws InexactError PID(Kp = 1, saturation = 0.5)
        @test_throws InexactError PID(Kp = 1, engaged = 2)
        @test_throws DimensionMismatch PID(Kp = SVector(1, 2), Tt = 1, v = SVector(1, 2, 3))
        @test_throws ArgumentError StateSpace(A = [-1 0.5; 0 -2], B = [1 0.5], C = [1 2; 0 1])
        @test_throws ArgumentError StateSpace(A = [-1 0.5; 0 -2], B = [1 0.5; 0 1], C = [1 2; 0 1], x0 = [1, 2, 3])
        @test_throws ArgumentError StateSpace(A = zeros(0, 0), B = zeros(0, 1), C = zeros(1, 0), D = [2.0;;])
        @test_throws ArgumentError GaussianWhiteNoise(seed = 1)
        @test_throws ArgumentError GaussianWhiteNoise(seed = 1, σ = 1.0, psd = 1.0)
        for scale in (-1.0, NaN, SVector(1.0, -1.0))
            @test_throws ArgumentError GaussianWhiteNoise(seed = 1, σ = scale)
            @test_throws ArgumentError GaussianWhiteNoise(seed = 1, psd = scale)
        end
        @test GaussianWhiteNoise(seed = 1, σ = 0).σ === 0.0
        @test_throws ArgumentError Step(t_step = NaN)
        @test_throws ArgumentError Sequence(times = (NaN,), values = (0, 1))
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
                     PID(Kp = 1.0), PID(Kp = 1.0, saturation = AsPort(), engaged = AsPort()), PID(Kp = 1.0, Tt = 1.0, v = AsPort()),
                     PID(Kp = 1.0, Tt = 1.0, saturation = AsPort(), engaged = AsPort(), v = AsPort()),
                     StateSpace(A = [-1.0;;], B = [1.0;;], C = [1.0;;], D = [0.0;;]),
                     StateSpace(A = [-1.0;;], B = [1.0;;], C = [1.0;;], D = [1.0;;]), two_state_system(),
                     lag_form(), lead_lag(), second_order(),
                     DiscreteStateSpace(A = [0.5;;], B = [1.0;;], C = [1.0;;]),
                     DiscreteTransferFunction(num = (0.5,), den = (1, -0.5)), scalar_hold(),
                     Discretized(StateSpace(A = [-1.0;;], B = [1.0;;], C = [1.0;;], D = [1.0;;])),
                     Discretized(TransferFunction(num = (1,), den = (0.5, 1))),
                     Discretized(TransferFunction(num = (1, 2), den = (1, 5))),
                     DiscretePID(Kp = 1.0), DiscretePID(Kp = 1.0, saturation = AsPort(), engaged = AsPort()),
                     DiscretePID(Kp = 1.0, Tt = 1.0, v = AsPort()), DiscretePID(Kp = 1.0, Tt = 1.0, saturation = AsPort(), engaged = AsPort(), v = AsPort()),
                     DiscretePID(Kp = 1.0, Tt = 0.0, saturation = AsPort(), engaged = AsPort(), v = AsPort()),
                     PID(Kp = SVector(1.0, 2.0), Tt = 1.0, saturation = AsPort(), engaged = AsPort(), v = AsPort()),
                     DiscretePID(Kp = SVector(1.0, 2.0), Tt = 1.0, saturation = AsPort(), engaged = AsPort(), v = AsPort()),
                     PID(Kp = AsPort(), b = 0.5, c = 1.0), DiscretePID(Kp = 1.0, Ki = AsPort(), Tt = AsPort()),
                     LQRTracker(; tracker_gains()..., saturation = AsPort(), engaged = AsPort(), v = AsPort()),
                     DiscreteLQRTracker(; tracker_gains()..., Tt = 0.0, saturation = AsPort(), engaged = AsPort(), v = AsPort()),
                     GaussianWhiteNoise(seed = 1, σ = 1.0),
                     GaussianWhiteNoise(seed = 7, μ = SVector(1.0, -1.0), σ = SVector(1.0, 2.0)))
            @test parentmodule(typeof(comp)) === Redstone.Library
            @test isempty(foreign_declarations(comp))
            # A bare input is no root input, so the component builds under the
            # rig (D-437). Each gets its `Dual` activation in CI (§9.4, D-280).
            @test build(u_types(comp) isa NamedTuple ? comp : fed(comp);
                        activations = (Float64, ProbeDual)) isa Build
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
