# --- the implicit backend (§10.2) ----------------------------------------------------
# `Rodas5P` on stiff models: its order, its damping, its control and its dense output, what
# it refuses, and that a run under it is a function of its condition. The claims it shares
# with every adaptive backend, the shaping and the floor among them, are `test_adaptive.jl`'s.

# Kaps' problem at the stiffness `1/ε`, whose slow manifold `x[1] = x[2]²` is a solution,
# `x[2] = exp(−t)`, at every `ε`.
struct Kaps <: AbstractComponent
    ε::Float64
    x₀::SVector{2,Float64}
end
Kaps(ε) = Kaps(ε, SVector(1.0, 1.0))
x_init(c::Kaps) = c.x₀
y_types(::Kaps) = (slow = Float64,)
y_state(::Kaps, (; x)) = (slow = x[2],)
x_deriv(c::Kaps, (; x)) = SVector((x[2]^2 - x[1]) / c.ε - 2x[1], x[1] - x[2] * (1 + x[2]))
kaps_exact(t) = [exp(-2t), exp(-t)]

struct VanDerPol <: AbstractComponent
    μ::Float64
end
x_init(::VanDerPol) = SVector(2.0, 0.0)
y_types(::VanDerPol) = (x = Float64,)
y_state(::VanDerPol, (; x)) = (x = x[1],)
x_deriv(c::VanDerPol, (; x)) = SVector(x[2], c.μ * (1 - x[1]^2) * x[2] - x[1])

# Robertson's kinetics, whose middle state stays near 3e-5.
struct Robertson <: AbstractComponent end
x_init(::Robertson) = SVector(1.0, 0.0, 0.0)
y_types(::Robertson) = (x = Float64,)
y_state(::Robertson, (; x)) = (x = x[1],)
function x_deriv(::Robertson, (; x))
    made, back, spent = 0.04x[1], 1e4 * x[2] * x[3], 3e7 * x[2]^2
    SVector(back - made, made - back - spent, spent)
end

# A slow state behind a fast one, at the rate `rate`, that every tick kicks by `kick`. Its
# guard marks where the fast state rises through `ceiling`.
struct Kicked <: AbstractComponent
    rate::Float64
    ceiling::Float64
end
x_init(::Kicked) = SVector(1.0, 1.0)
m_init(::Kicked) = (count = 0, t_fired = NaN)
u_types(::Kicked) = Float64
y_types(::Kicked) = (slow = Float64, fast = Float64)
y_state(::Kicked, (; x)) = (slow = x[1], fast = x[2])
x_deriv(c::Kicked, (; x, u)) = SVector(x[2] - x[1], -c.rate * (x[2] + 0.1x[2]^3 - 1.1 - u))
kicked_guard(c::Kicked, (; x)) = x[2] - c.ceiling
kicked_handler(::Kicked, (; m, t)) = (m = (count = m.count + 1, t_fired = t),)
state_events(::Kicked) = (over = StateEvent(kicked_guard, kicked_handler; localized = true),)

struct Alternator <: AbstractComponent
    kick::Float64
end
s_init(::Alternator) = (up = true,)
y_types(::Alternator) = Float64
y_state(c::Alternator, (; s)) = s.up ? c.kick / 2 : -c.kick / 2
s_update(::Alternator, (; s)) = (up = !s.up,)
kicked_rig(; rate = 1e4, kick = 0.1, ceiling = 1 + kick) =
    Group((; c = Kicked(rate, ceiling), beat = Alternator(kick)); local_wires = ("beat/y" => "c/u",))

# A short period under an electro-hydraulic actuator whose fluid column has the pole
# `rate`, a gust over it, and a pitch controller at each tick.
struct PitchActuator <: AbstractComponent
    rate::Float64
end
x_init(::PitchActuator) = (α = 0.0, q = 0.0, θ = 0.0, valve = 0.0, load = 0.0, ram = 0.0, δ = 0.0)
u_types(::PitchActuator) = Float64
y_types(::PitchActuator) = Float64
y_state(::PitchActuator, (; x)) = x.θ
function x_deriv(c::PitchActuator, (; x, u, t))
    gust = 0.5 < t < 1.1 ? deg2rad(3) * (1 - cos(2π * (t - 0.5) / 0.6)) / 2 : zero(t)
    α = x.α + gust
    drop = x.valve ≥ 0 ? 1 - x.load : 1 + x.load
    (α = -1.2α + x.q - 0.15x.δ, q = -12α - 60α^3 - 1.8x.q - 18x.δ, θ = x.q,
     valve = min(150.0, c.rate) * (clamp(30 * (u - x.δ), -1.0, 1.0) - x.valve),
     load = c.rate * (x.valve * sqrt(max(drop, 0.01)) - x.load - x.ram),
     ram = 100x.load - 20x.ram - 100x.δ - 40α, δ = x.ram)
end
struct PitchController <: AbstractComponent end
s_init(::PitchController) = (sum = 0.0, rate = 0.0, last = 0.0, command = 0.0)
u_types(::PitchController) = Float64
y_types(::PitchController) = Float64
y_state(::PitchController, (; s)) = s.command
function s_update(::PitchController, (; s, u, Δt))
    err = deg2rad(5) - u
    sum = clamp(s.sum + 0.8Δt * err, -0.3, 0.3)
    rate = (s.rate + 17.5 * (u - s.last)) / (1 + 50Δt)
    (sum = sum, rate = rate, last = u, command = clamp(rate - err - sum, -deg2rad(25), deg2rad(25)))
end
pitch_rig(; rate = 1e4) =
    Group((; c = PitchActuator(rate), ctl = PitchController()); local_wires = ("c/y" => "ctl/u", "ctl/y" => "c/u"))

# A state that a `Dual` cannot follow below 1/2, though every probe passes.
struct HalfDual <: AbstractComponent end
x_init(::HalfDual) = 1.0
y_types(::HalfDual) = Float64
y_state(::HalfDual, (; x)) = x
x_deriv(::HalfDual, (; x)) = x < 0.5 ? -Float64(x) : -x

# A body at rest under a drag in `norm(v)·v`, whose slope at rest `Dual`s do not see, and
# under a steady push. Pushed by 1, `v = tanh t` and `r = log(cosh t)`.
struct Drag <: AbstractComponent
    push::Float64
end
x_init(::Drag) = (r = 0.0, v = SVector(0.0, 0.0))
y_types(::Drag) = Float64
y_state(::Drag, (; x)) = x.r
x_deriv(c::Drag, (; x)) = (r = x.v[1], v = SVector(c.push, 0.0) - norm(x.v) * x.v)

# A body that gathers speed from rest at zero incidence, and a lag that follows the
# incidence, `lag = 1 - exp(-t)`.
struct Incidence <: AbstractComponent end
x_init(::Incidence) = (u = 0.0, w = 0.0, lag = 0.0)
y_types(::Incidence) = Float64
y_state(::Incidence, (; x)) = x.lag
x_deriv(::Incidence, (; x)) = (u = 1.0, w = 0.0, lag = 1.0 + atan(x.w, x.u) - x.lag)

# A state whose first stage writes it three ways, behind a pin, as a flag and plainly.
struct Dipstick <: AbstractComponent end
x_init(::Dipstick) = 1.0
y_types(::Dipstick) = (shown = Pinned{Float64}, low = Bool, level = Float64)
y_state(::Dipstick, (; x)) = (shown = drop_partials(x), low = x < 0.5, level = x)
x_deriv(::Dipstick, (; x)) = -x

# A stateless block that holds its output still, as a C table declares itself, over two
# inputs declared `A` and `B`.
struct PinnedTable{A,B} <: AbstractComponent end
x_init(::PinnedTable) = nothing
u_types(::PinnedTable{A,B}) where {A,B} = (a = A, b = B)
y_types(::PinnedTable) = Pinned{Float64}
y_feedthrough(::PinnedTable, (; u)) = drop_partials(u.a) * drop_partials(u.b)

# A lag whose flow throws on a negative input.
struct Nonnegative <: AbstractComponent end
x_init(::Nonnegative) = 0.0
u_types(::Nonnegative) = Float64
y_types(::Nonnegative) = Float64
y_state(::Nonnegative, (; x)) = x
x_deriv(::Nonnegative, (; x, u)) = u < 0 ? error("negative") : u - x

# A state of `N` components from `x₀` under any flow `f(t, x)`.
struct VectorFlow{N,F} <: AbstractComponent
    f::F
    x₀::SVector{N,Float64}
end
x_init(c::VectorFlow) = c.x₀
y_types(::VectorFlow{N}) where {N} = SVector{N,Float64}
y_state(::VectorFlow, (; x)) = x
x_deriv(c::VectorFlow, (; x, t)) = c.f(t, x)

# A pinned output of the state that loses one `Dual` layer alone.
struct OneLayer <: AbstractComponent end
x_init(::OneLayer) = 1.0
y_types(::OneLayer) = Pinned{Float64}
y_state(::OneLayer, (; x)) = ForwardDiff.value(x)
x_deriv(::OneLayer, (; x)) = -x

# The flow `f`, counting in `passes` its evaluations at a `Dual`.
counting(passes, f) = (t, x) -> (eltype(x) <: ForwardDiff.Dual && (passes[] += 1); f(t, x))

# The model of `rig` after `n` steps of length `h` that every error test passes.
function free_steps(rig, h, n, T = Float64)
    model = Model(rig, T; h_max = 1000, h_min = 1//10^9, algorithm = Rodas5P(reltol = 1e9, abstol = 1e9))
    init!(model)
    foreach(_ -> integrate!(model, h), 1:n)
    model
end

# The largest error over the states at the end of a run, in units of the tolerance's scale.
function end_error(rig, t_end, exact, algorithm; kw...)
    model = Model(rig; algorithm, kw...)
    init!(model)
    while model.executor.clock.t < t_end
        step!(model; land_at = t_end)
    end
    x = model.executor.xbuf
    maximum(abs.(x .- exact) ./ (algorithm.abstol .+ algorithm.reltol .* abs.(exact)))
end
# The state at `t_end` under `DP5` at a tight tolerance and a short `h_max`.
function tight_end(rig, t_end; h_max, kw...)
    model = Model(rig; algorithm = DP5(reltol = 1e-12, abstol = 1e-14), h_max, h_min = 1//10^12, kw...)
    init!(model)
    while model.executor.clock.t < t_end
        step!(model; land_at = t_end)
    end
    copy(model.executor.xbuf)
end

# The method in its classical form, from the published weights alone. The stages'
# nodes and time weights are the row sums of the two matrices, so the package's own
# are checked by them. `f(t, x)` takes and returns vectors.
const PUBLISHED_GAMMA = 0.21193756319429014
const PUBLISHED_A = [
    0 0 0 0 0 0 0 0
    3.0 0 0 0 0 0 0 0
    2.849394379747939 0.45842242204463923 0 0 0 0 0 0
    -6.954028509809101 2.489845061869568 -10.358996098473584 0 0 0 0 0
    2.8029986275628964 0.5072464736228206 -0.3988312541770524 -0.04721187230404641 0 0 0 0
    -7.502846399306121 2.561846144803919 -11.627539656261098 -0.18268767659942256 0.030198172008377946 0 0 0
    -7.502846399306121 2.561846144803919 -11.627539656261098 -0.18268767659942256 0.030198172008377946 1 0 0
    -7.502846399306121 2.561846144803919 -11.627539656261098 -0.18268767659942256 0.030198172008377946 1 1 0]
const PUBLISHED_C = [
    0 0 0 0 0 0 0 0
    -14.155112264123755 0 0 0 0 0 0 0
    -17.97296035885952 -2.859693295451294 0 0 0 0 0 0
    147.12150275711716 -1.41221402718213 71.68940251302358 0 0 0 0 0
    165.43517024871676 -0.4592823456491126 42.90938336958603 -5.961986721573306 0 0 0 0
    24.854864614690072 -3.0009227002832186 47.4931110020768 5.5814197821558125 -0.6610691825249471 0 0 0
    30.91273214028599 -3.1208243349937974 77.79954646070892 34.28646028294783 -19.097331116725623 -28.087943162872662 0 0
    37.80277123390563 -3.2571969029072276 112.26918849496327 66.9347231244047 -40.06618937091002 -54.66780262877968 -9.48861652309627 0]
function rosenbrock_reference(f, t₀, x₀, h)
    γ = big(PUBLISHED_GAMMA)
    Γ = inv(I / γ - big.(PUBLISHED_C))
    α, t, x, step = big.(PUBLISHED_A) * Γ, big(t₀), big.(x₀), big(h)
    J = ForwardDiff.jacobian(x -> f(t, x), x)
    slope = ForwardDiff.derivative(t -> f(t, x), t)
    k = zeros(BigFloat, length(x), 8)
    for s in 1:8
        earlier = 1:s-1
        rate = f(t + sum(α[s, :]) * step, x + k[:, earlier] * α[s, earlier])
        k[:, s] = (I - step * γ * J) \ (step * rate + step * J * (k[:, earlier] * Γ[s, earlier]) +
                                         step^2 * sum(Γ[s, :]) * slope)
    end
    estimate = k * Γ[8, :]
    (x₁ = x + k * (α[8, :] + Γ[8, :]), estimate)
end

# Two states that each other and the time drive, for the attempt in literals.
coupled_pair(t, x) = [x[1] * x[2] * cos(t) - x[1]^2, sin(3t) * x[1] - 2x[2]^2]
coupled_pair(t, x::SVector) = SVector(x[1] * x[2] * cos(t) - x[1]^2, sin(3t) * x[1] - 2x[2]^2)

function rosenbrock_accuracy()
    @testset "a `Rodas5P` attempt's end, its error estimate and the controller's three factors are the published method's, against its classical form in `BigFloat` (§10.2, D-461, D-594, D-600)" begin
        h, t₀ = 0.25, 0.5
        # The state whose error decides falls from the first start and grows from the
        # second, so each end of the step sets the scale once.
        for (x₀, grows) in (([0.5, 0.8], false), ([0.5, 0.1], true))
            (; x₁, estimate) = rosenbrock_reference(coupled_pair, t₀, x₀, h)
            worst, decides = findmax(Float64.(abs.(estimate) ./ max.(abs.(x₀), abs.(x₁))))
            @test (abs(x₁[decides]) > abs(x₀[decides])) == grows
            # Rejected, accepted with no history, and accepted after an error of 0.3.
            for (scaled_error, memory, factor) in ((1.5, 0.0, 0.9 * 1.5^(-1/5)), (0.5, 0.0, 0.9 * 0.5^(-1/5)),
                                                   (0.5, 0.3, 0.9 * 0.5^(-0.7/5) * 0.3^(0.4/5)))
                model = Model(VectorFlow(coupled_pair, SVector(x₀...)); h_max = 1,
                              algorithm = Rodas5P(reltol = worst / scaled_error, abstol = 1e-300))
                init!(model; t0 = t₀)
                stepper = model.stepper
                restore_stepper!(stepper, (h, memory))
                @test first_attempt!(model, h) == (scaled_error < 1)
                @test end_point(stepper) ≈ Float64.(x₁) rtol = 1e-13
                @test sum(_tableau(Rodas5P).e .* stepper.k) ≈ Float64.(estimate) rtol = 1e-9
                @test stepper.control.proposal ≈ h * factor rtol = 1e-8
                @test stepper.control.memory ≈ (scaled_error < 1 ? scaled_error : memory) rtol = 1e-8
                # The start is kept for the retry, and the interpolant meets both ends.
                @test first(start_point(stepper)) == x₀ && last(start_point(stepper)) ≈ coupled_pair(t₀, x₀)
                x̂ = zeros(2)
                @test (dense!(stepper, x̂, x̂, 0.0, h); x̂ == x₀)
                @test (dense!(stepper, x̂, x̂, 1.0, h); x̂ == end_point(stepper))
            end
        end
    end

    @testset "`Rodas5P` is of order 5 on a stiff flow and on one that the time forces, and its dense output of order 4 (§10.2, §10.4, D-594)" begin
        orders(errs) = [log2(errs[i] / errs[i+1]) for i in 1:length(errs)-1]
        end_errors(rig, exact, counts) =
            [maximum(abs, free_steps(rig(), 1.0 / n, n).executor.xbuf .- exact(1.0)) for n in counts]
        # Kaps' problem at a rate of 12, and a forced relaxation onto `cos t` at 20, at
        # steps the fast rate has begun to resolve. Longer ones show the order reduced.
        forced() = single(Flow((t, x) -> -20 * (x - cos(t)) - x^3 + cos(t)^3 - sin(t), 1.0))
        for (rig, exact) in ((() -> single(Kaps(0.1)), kaps_exact), (forced, t -> [cos(t)]))
            @test all(o -> 4.6 < o < 5.6, orders(end_errors(rig, exact, (16, 32, 64, 128))))
            inside = map((8, 16, 32, 64)) do n
                h = 0.5 / n
                model = free_steps(rig(), h, n)
                x̂ = zero(model.executor.xbuf)
                maximum((0.2, 0.5, 0.8)) do θ
                    dense!(model.stepper, x̂, model.executor.ẋbuf, θ, h)
                    maximum(abs, x̂ .- exact(0.5 + (θ - 1) * h))
                end
            end
            @test all(>(4.3), orders(inside))
        end
        # Where the order is reduced, the errors are those of OrdinaryDiffEq's `Rodas5P`.
        @test end_errors(() -> single(Kaps(1e-2)), kaps_exact, (4, 8, 16, 32)) ≈
              [1.103e-5, 6.268e-7, 7.604e-8, 1.538e-8] rtol = 1e-3
    end

    @testset "one step far longer than the fast state's time constant lands on the slow manifold (§10.2, D-594)" begin
        for ε in (1e-4, 1e-8)
            model = free_steps(single(Kaps(ε, SVector(3.0, 1.0))), 0.05, 1)
            (fast, slow) = model.executor.xbuf
            # the stability function goes as 12.5/|z| far out, and the kick is 2
            @test abs(fast - slow^2) < 13 * 2ε / 0.05
            @test slow ≈ exp(-0.05) rtol = 3e-4
        end
    end

    @testset "the error tracks the tolerance on every stiff model, unforced, kicked and closed-loop (§10.2, D-594)" begin
        ticked = (Δt_base = 1//100, h_max = 1//100)
        cases = ((single(Kaps(1e-6)), 1.0, kaps_exact(1.0), (h_max = 10,)),
                 (single(VanDerPol(100.0)), 100.0, tight_end(single(VanDerPol(100.0)), 100.0; h_max = 1//100), (h_max = 10,)),
                 (single(Robertson()), 40.0, tight_end(single(Robertson()), 40.0; h_max = 1//1000), (h_max = 10,)),
                 (kicked_rig(), 0.105, tight_end(kicked_rig(), 0.105; Δt_base = 1//100, h_max = 1//10^4), ticked),
                 (pitch_rig(), 1.0, tight_end(pitch_rig(), 1.0; Δt_base = 1//50, h_max = 1//10^4),
                  (Δt_base = 1//50, h_max = 1//50)))
        for (rig, t_end, exact, kw) in cases, tol in (1e-3, 1e-6, 1e-8)
            @test end_error(rig, t_end, exact, Rodas5P(reltol = tol, abstol = 1e-3tol); kw...) < 30
        end
    end
end

function rosenbrock_duals_and_restores()
    @testset "the attempt loop, the Jacobian and the dense output allocate nothing, rejections included, at Float64 and at ServiceDual (§9.8, §10.2, D-594, D-595)" begin
        for T in (Float64, ServiceDual)
            deployed() = Model(everything_rig(), T; h_max = 1//20, Δt_base = 1//10,
                               algorithm = Rodas5P(reltol = 1e-9, abstol = 1e-12))
            model = deployed()
            for _ in 1:2        # the first run compiles the event's localization
                init!(model, start_values(T))
                steps!(model, 10)
                sum(_ -> allocated_bytes(step!, model), 1:40)
            end
            init!(model, start_values(T))
            steps!(model, 10)
            @test sum(_ -> allocated_bytes(step!, model), 1:40) == 0
            model = deployed()
            init!(model, start_values(T))
            stepper = model.stepper
            h_long, h_short = T(1//2), T(1//1024)
            @test !first_attempt!(model, h_long)
            model.executor.xbuf .= first(start_point(stepper)); model.executor.clock.t = 0
            @test attempt!(stepper, model.executor, h_short, 2)
            model.executor.xbuf .= first(start_point(stepper)); model.executor.clock.t = 0
            @test allocated_bytes(_open_substep!, model, false, :integrate) == 0
            @test allocated_bytes(attempt!, stepper, model.executor, h_long, 1) == 0
            model.executor.xbuf .= first(start_point(stepper)); model.executor.clock.t = 0
            @test allocated_bytes(integrate!, model, h_long) == 0
            x̂, ẋ₁ = copy(model.executor.xbuf), copy(model.executor.ẋbuf)
            dense!(stepper, x̂, ẋ₁, 0.3, h_short)
            @test allocated_bytes(dense!, stepper, x̂, ẋ₁, 0.3, h_short) == 0
        end
    end

    @testset "a run at a `Dual` takes the steps and the values of its `Float64` twin, bit for bit (§9.4, §14.10, D-598)" begin
        runs = map((Float64, D8, ServiceDual)) do T
            model = Model(kicked_rig(rate = 1e3), T; h_max = 1//10, Δt_base = 1//10,
                          algorithm = Rodas5P(reltol = 1e-6, abstol = 1e-9))
            slow = T === Float64 ? 0.7 : T(0.7, ForwardDiff.Partials(ntuple(i -> 1e3 * i, 8)))
            init!(model, at("c", set(x = SVector(slow, one(T)))))
            hooks = ClockHooks(model)
            step_to!(model, 0.1, hooks)
            T === Float64 || @test ForwardDiff.partials(model.executor.xbuf[1], 8) ≈ 8e3 * exp(-0.1) rtol = 1e-5
            hooks.clocks, ForwardDiff.value.(model.executor.xbuf)
        end
        @test length(runs[1][1]) > 5 && runs[1] == runs[2] == runs[3]
    end

    @testset "the partials of an attempt's end are its derivatives by a state, a root input and the length, and those of a run through a `Source` and a `Freeze` are the run's (§9.4, §14.10, D-598)" begin
        seed(value, k) = _seed(value, k, 1:8)
        function attempt_end(T, x₂, drive, h)
            model = Model(everything_deployment().build, T; h_max = 1, Δt_base = 1, algorithm = Rodas5P())
            init!(model, set(u = (; drive, frozen = 0.4)))
            model.executor.xbuf[2] = x₂
            model.executor.clock.t = 0.3
            first_attempt!(model, h)
            copy(end_point(model.stepper))
        end
        seeded = attempt_end(ServiceDual, seed(0.2, 1), seed(0.7, 3), seed(0.25, 5))
        @test ForwardDiff.value.(seeded) == attempt_end(Float64, 0.2, 0.7, 0.25)
        δ = 1e-5
        for (slot, shifted) in ((1, s -> (0.2 + s, 0.7, 0.25)), (3, s -> (0.2, 0.7 + s, 0.25)), (5, s -> (0.2, 0.7, 0.25 + s)))
            difference = (attempt_end(Float64, shifted(δ)...) - attempt_end(Float64, shifted(-δ)...)) / 2δ
            @test ForwardDiff.partials.(seeded, slot) ≈ difference rtol = 1e-8
        end
        # Two lags in a row, forced by the time and through a stop-gradient: `x₂` follows `x₁` in
        # value alone, so its partial by its own start is `exp(-t/τ)`, and by the other's zero.
        model = Model(Group((; src = Source(sin), a = FirstOrderLag(; τ = 0.5), hold = Freeze{Float64}(), b = FirstOrderLag(; τ = 0.25));
                            local_wires = ("src/y" => "a/u", "a/y" => "hold/u", "hold/y" => "b/u")), ServiceDual;
                      h_max = 1, algorithm = Rodas5P(reltol = 1e-8, abstol = 1e-10))
        init!(model)
        model.executor.xbuf .= [seed(0.0, 1), seed(0.0, 2)]
        step_to!(model, 1.0)
        partials = [ForwardDiff.partials(x, slot) for x in model.executor.xbuf, slot in 1:2]
        t = _seconds(model.executor.clock.t)
        @test partials ≈ [exp(-t / 0.5) 0.0; 0.0 exp(-t / 0.25)] rtol = 1e-6
    end

    @testset "under `Rodas5P` a model at a `Dual` nests two, so a pinned output takes `drop_partials`, and a stage that drops a layer alone is refused there (§9.4, §9.5, D-598)" begin
        for T in (Float64, ServiceDual)
            @test Model(Deployment(single(Dipstick()); h_max = 1, algorithm = Rodas5P()), T) isa Model
        end
        deployment = Deployment(single(OneLayer()); h_max = 1, algorithm = Rodas5P())
        @test Model(deployment) isa Model
        @test only(diagnostics(failure(() -> Model(deployment, ServiceDual)))) isa ConformanceFailure
        # What a stage strips of one layer and then multiplies meets the other scalar.
        deployment = Deployment(single(Flow((t, x) -> -ForwardDiff.value(x) * x, 1.0)); h_max = 1, algorithm = Rodas5P())
        @test Model(deployment) isa Model
        @test failure(() -> Model(deployment, ServiceDual)) isa DiagnosticError{UserCodeFraming}
        nested = ForwardDiff.Dual{Nothing}(ServiceDual(2.0), one(ServiceDual))
        @test drop_partials(nested) === 2.0 && drop_partials(3) === 3
    end

    @testset "a run restored from a checkpoint, replayed or cut into calls publishes the original's snapshots bit for bit, through ticks, an event and rejected attempts (§2.4, §12.6, §12.7, D-452, D-594)" begin
        # the kicked half has the rejections, the other the drain and both kinds of mode
        rig() = Group((; e = everything_rig(), k = kicked_rig(rate = 1e3, ceiling = 1.02));
                      input_wires = ("drive" => "e/drive", "frozen" => "e/frozen"))
        deployed() = Simulation(rig(); h_max = 1//10, Δt_base = 1//10,
                                algorithm = Watched(Rodas5P(reltol = 1e-7, abstol = 1e-10)))
        original = deployed()
        init!(original, start_values(); log_max = Inf)
        step!(original; steps = 7)
        cp = checkpoint(original)
        feed!(sim) = (step!(sim; t_until = 3/10); stage!(sim, "drive" => -20.0); step!(sim; t_until = 0.7))
        feed!(original)
        @test modes(original, "e/c").gain > 1.0 && modes(original, "k/c").count > 0
        @test any(attempt -> !attempt[3], original.model.stepper.attempts)
        resumed = deployed()
        restore!(resumed, cp; log_max = Inf)
        feed!(resumed)
        cells = logged_cells(original)
        from_cp = retained_part(cells, cells.boundary .≥ first(series(resumed, reads()).boundary))
        @test first(from_cp.t) === cp.state.t && same_snapshots(logged_cells(resumed), from_cp)
        replayed = deployed()
        replay!(replayed, trace(original); log_max = Inf)
        run!(replayed)
        @test same_snapshots(logged_cells(replayed), cells)
        cut = deployed()
        init!(cut, start_values(); log_max = Inf)
        while latest(cut).t < 3/10
            step!(cut)
        end
        stage!(cut, "drive" => -20.0)
        while latest(cut).t < 0.7
            step!(cut)
        end
        @test same_snapshots(logged_cells(cut), cells)
    end
end

function rosenbrock_step_control()
    @testset "a tick that kicks a fast state sends no step to the floor and fires no guard past the state's range, whatever `h_max` (§10.2, §10.4, D-594)" begin
        for rate in (1e3, 1e4, 1e5), kick in (0.01, 0.1, 1.0), h_max in (1//100, 10)
            # The default floor is `h_max/10^6`, which must be shorter than `1/rate`.
            h_min = min(h_max // 10^6, 1//10^6)
            sim = Simulation(kicked_rig(; rate, kick); Δt_base = 1//100, h_max, h_min, algorithm = Rodas5P())
            init!(sim)
            run!(sim; t_end = 0.5)
            @test writer_status(latest(sim), "loop").totals.step_floor == 0
            @test modes(sim, "c").count == 0
        end
    end

    @testset "the default floor under a long `h_max` can be a fast state's time constant: the run warns `StepFloor` and its end is right (§9.2, §10.2, D-460)" begin
        rig() = kicked_rig(rate = 1e5, kick = 1.0)
        sim = Simulation(rig(); Δt_base = 1//100, h_max = 10, algorithm = Rodas5P())
        init!(sim)
        run!(sim; t_end = 0.5)
        @test sim.model.deployment.h_min == 1//10^5 && writer_status(latest(sim), "loop").totals.step_floor > 0
        # inside the transient after a tick
        exact = tight_end(rig(), 0.2001; Δt_base = 1//100, h_max = 1//10^5)
        @test end_error(rig(), 0.2001, exact, Rodas5P(); Δt_base = 1//100, h_max = 10) < 1
    end

    @testset "a step's first rejection shrinks by its error, each later one fivefold, and a first step grows by its error (§10.2, D-461, D-594)" begin
        sim = Simulation(kicked_rig(kick = 1.0); Δt_base = 1//100, h_max = 1//100, algorithm = Watched(Rodas5P()))
        init!(sim)
        run!(sim; t_end = 0.5)
        attempts = sim.model.stepper.attempts
        ordinal = 0
        rejections = map(attempts) do (_, h, accepted, _, _, proposal)
            ordinal = accepted ? 0 : ordinal + 1
            (ordinal, proposal / h)
        end
        firsts = [ratio for (n, ratio) in rejections if n == 1]
        later = [ratio for (n, ratio) in rejections if n > 1]
        @test any(>(0.25), firsts) && length(later) > 5 && all(≈(0.2), later)
        # An accepted step with a history grows by the proportional-integral pair.
        accepted = [a for a in attempts if a[3] && a[4] > 0.0]
        @test !isempty(accepted) && all(accepted) do (_, h, _, last, error_ratio, proposal)
            error_ratio == 1e-4 || proposal ≈ h * clamp(0.9 * error_ratio^(-0.7/5) * last^(0.4/5), 0.2, 10.0)
        end
        # A first rejection and a step with no history take the fifth root, both short of the clamps.
        for (h, accepted) in ((0.2, false), (0.05, true))
            model = Model(single(Flow((t, x) -> cos(5t) - x, 1.0)); h_max = 1, algorithm = Rodas5P(reltol = 1e-6, abstol = 1e-9))
            init!(model)
            @test first_attempt!(model, h) == accepted
            ratio = 0.9 * _scaled_error(model.stepper, 1.0)^(-1/5)
            @test 0.2 < ratio < 10.0 && propose(model.stepper) ≈ h * ratio
        end
    end

    @testset "a localized event on a stiff model lands on its crossing within the tolerance (§10.4, D-594)" begin
        sim = Simulation(Group((; c = Kaps(1e-6), s = Stamper(-0.5), n = Fn{Float64,Float64}(-));
                               local_wires = ("c/slow" => "n/u", "n/y" => "s/sig"));
                         h_max = 10, algorithm = Rodas5P(reltol = 1e-7, abstol = 1e-10),
                         localization_abstol = 1e-10)
        init!(sim)
        run!(sim; t_end = 1.0)
        @test modes(sim, "s").count == 1
        @test modes(sim, "s").t_fired ≈ log(2) atol = 1e-6
        # Inside the step after a tick, between two values of a fast state.
        clocks = map(((1//10, Rodas5P(reltol = 1e-7, abstol = 1e-10)), (1//1000, DP5(reltol = 1e-11, abstol = 1e-13)))) do (h_max, algorithm)
            kicked = Simulation(kicked_rig(rate = 100.0, kick = 1.0, ceiling = 1.2); Δt_base = 1//10, h_max,
                                algorithm, localization_abstol = 1e-10)
            init!(kicked)
            run!(kicked; t_end = 0.35)
            @test modes(kicked, "c").count == 2
            modes(kicked, "c").t_fired
        end
        @test 0.2 < clocks[2] < 0.25
        @test clocks[1] ≈ clocks[2] atol = 1e-6
    end
end

function rosenbrock_jacobian()
    @testset "a `Source` into a fast lag keeps the order, since its output carries the partial of the clock (§10.2, §13.7, D-594, D-600)" begin
        exact(τ, t) = (sin(t) - τ * cos(t)) / (1 + τ^2)
        lagged(τ) = Group((; src = Source(sin), lag = FirstOrderLag(; τ, x0 = exact(τ, 0.0))); local_wires = ("src/y" => "lag/u",))
        errors(τ, counts) = [abs(only(free_steps(lagged(τ), 1.0 / n, n).executor.xbuf) - exact(τ, 1.0)) for n in counts]
        errs = errors(0.1, (8, 16, 32))
        @test all(o -> 4.6 < o < 5.6, [log2(errs[i] / errs[i+1]) for i in 1:2])
        # At steps the lag does not resolve, the errors are those of OrdinaryDiffEq's `Rodas5P`.
        @test errors(1e-3, (2, 4, 8)) ≈ [4.960e-7, 6.313e-8, 6.644e-9] rtol = 1e-3
        # A tight tolerance bears it, on a clock from zero.
        sim = Simulation(lagged(1e-4); h_max = 1, algorithm = Rodas5P(reltol = 1e-10, abstol = 1e-13))
        init!(sim)
        run!(sim; t_end = 1.0)
        @test latest(sim).boundary < 1000
        @test state(sim, "lag") ≈ exact(1e-4, 1.0) rtol = 1e-9
    end

    @testset "the derivative by the time is exact at a clock near a Unix time, and no evaluation passes the attempt's end (§10.2, D-600)" begin
        t0, reached = 1_700_000_000, Float64[]
        model = Model(single(Flow((t, x) -> (push!(reached, _seconds(t)); t - 1.7e9), 0.0)); h_max = 1, h_min = 1//10^9,
                      algorithm = Rodas5P())
        init!(model; t0)
        empty!(reached)
        integrate!(model, 1e-4)
        @test model.stepper.jacobian.by_time == [1.0]
        @test all(t -> t0 ≤ t ≤ t0 + 1e-4 + eps(Float64(t0)), reached)
    end

    @testset "a step takes one Jacobian, a pass to eight of the states and the time, whatever its rejections, and the next step, or the substep after an event or a tick, another (§10.2, D-595, D-596)" begin
        for (n, n_passes) in ((1, 1), (7, 1), (8, 2), (15, 2), (16, 3))
            passes = Ref(0)
            # A pole of -50 per second, which a tight tolerance rejects at 1/2 s.
            flow = counting(passes, (t, x) -> -50 .* (x .- cos(5t)))
            model = Model(VectorFlow(flow, zero(SVector{n,Float64})); h_max = 1, algorithm = Rodas5P(reltol = 1e-8, abstol = 1e-10))
            init!(model)
            passes[] = 0
            integrate!(model, 0.5)
            @test model.executor.cursor.attempt > 1 && passes[] == n_passes
            integrate!(model, 1e-3)
            @test model.executor.cursor.attempt == 1 && passes[] == 2n_passes
        end
        # One pass to each substep that a run accepts. The event is `Stamper`'s.
        passes = Ref(0)
        sim = Simulation(Group((; c = Flow(counting(passes, (t, x) -> -50 * (x - cos(5t))), 0.0), s = Stamper(0.5), a = TickCounter());
                               local_wires = ("c/y" => "s/sig",), sample_times = (; a = Absolute(1//10)));
                         h_max = 1, algorithm = Watched(Rodas5P(reltol = 1e-6, abstol = 1e-9)))
        init!(sim)
        passes[] = 0
        run!(sim; t_end = 2.0)
        (; attempts) = sim.model.stepper
        @test modes(sim, "s").count > 0 && any(attempt -> !attempt[3], attempts)
        @test passes[] == count(attempt -> attempt[3], attempts)
        # A start with no finite derivative takes none, in any attempt, so none is kept from the step before.
        model = Model(single(Flow(counting(passes, (t, x) -> t > 0.05 ? NaN * x : -x), 1.0)); h_max = 1, h_min = 1//10^4,
                      algorithm = Rodas5P(reltol = 1e6, abstol = 1e6))
        init!(model)
        integrate!(model, 0.05); model.executor.clock.t = 0.06
        passes[] = 0
        d = diagnostic(failure(() -> integrate!(model, 0.5)))
        @test d isa NonfiniteState && model.executor.cursor.attempt > 1 && passes[] == 0
    end
end

function rosenbrock_nonfinite_partials()
    partials_reported(sim) = [d for status in status_series(sim).status
                              for d in writer_status(status, "loop").recent if d isa NonfinitePartial]
    partial_episodes(sim) = writer_status(latest(sim), "loop").totals.nonfinite_partial

    @testset "a partial that is not finite is read as zero, and the run is right and warns once of each state whose derivative has one (§10.2, §11.8, D-597)" begin
        function finished(rig)
            sim = Simulation(rig; h_max = 1//10, algorithm = Rodas5P(reltol = 1e-6, abstol = 1e-9))
            init!(sim)
            run!(sim; t_end = 1.0)
            sim
        end
        rows(sim) = [(d.path, d.leaf, d.t) for d in partials_reported(sim)]
        # parked for the whole run, then pushed off rest
        parked = finished(single(Drag(0.0)))
        @test state(parked, "c").v == [0.0, 0.0]
        pushed = finished(single(Drag(1.0)))
        @test state(pushed, "c").v[1] ≈ tanh(1.0) rtol = 1e-5
        @test state(pushed, "c").r ≈ log(cosh(1.0)) rtol = 1e-5
        for sim in (parked, pushed)
            @test rows(sim) == [("c", "v[1]", 0.0), ("c", "v[2]", 0.0)] && partial_episodes(sim) == 2
        end
        @test all(d -> isnan(d.value), partials_reported(parked))
        lagged = finished(single(Incidence()))
        @test state(lagged, "c").lag ≈ 1 - exp(-1.0) rtol = 1e-5
        @test rows(lagged) == [("c", "lag", 0.0)] && partial_episodes(lagged) == 1
        # an empty tank that fills, beside a state that has no part in it:
        # `t = -2(√x + log(1 - √x))`
        tank = finished(Group((; a = Expo(-1.0), b = Flow((t, x) -> 1.0 - sqrt(x), 0.0))))
        depth = sqrt(state(tank, "b"))
        @test -2 * (depth + log(1 - depth)) ≈ 1.0 rtol = 1e-5
        @test rows(tank) == [("b", "x", 0.0)] && partial_episodes(tank) == 1
        # the first of a row's is the one named, here past a finite one
        crossed = finished(single(VectorFlow((t, x) -> SVector(sqrt(x[2]), sqrt(x[1])), SVector(0.0, 0.0))))
        @test isequal([(d.leaf, d.value) for d in partials_reported(crossed)], [("x[1]", NaN), ("x[2]", Inf)])
        # the finite partials beside a bad one stay
        model = Model(single(Drag(0.0)); h_max = 1, h_min = 1//10^6, algorithm = Rodas5P())
        init!(model)
        @test first_attempt!(model, 0.1)
        @test model.stepper.jacobian.by_state == [0.0 1.0 0.0; 0.0 0.0 0.0; 0.0 0.0 0.0]
    end

    @testset "a `NonfinitePartial` episode is one report over a step's attempts and every following step with the fault, and a clean step or a door ends it (§10.2, §11.8, §12.6, D-583, D-597)" begin
        # At rest at 0, with a bad partial at the start of every step but the third.
        gated(clean) = Simulation(single(Flow((t, x) -> clean(t) ? 0.0 : sqrt(x), 0.0));
                                  h_max = 1//10, algorithm = Rodas5P())
        sim = gated(t -> 0.15 < t < 0.25)
        init!(sim)
        step!(sim; steps = 7)
        clocks = series(sim, reads()).t
        @test [d.t for d in partials_reported(sim)] == clocks[[1, 4]] && partial_episodes(sim) == 2
        # the fault that spans a door is filed again after it, as `StepFloor`'s is
        for reopen in (sim -> restore!(sim, checkpoint(sim)), sim -> overlay!(sim), sim -> init!(sim))
            sim = gated(t -> false)
            init!(sim)
            step!(sim; steps = 3)
            before = partial_episodes(sim)
            reopen(sim)
            step!(sim; steps = 3)
            @test before == 1 && partial_episodes(sim) == 1
        end
        # a parked body beside a state whose kicks reject attempts
        sim = Simulation(Group((; d = Drag(0.0), k = kicked_rig(kick = 1.0))); Δt_base = 1//100, h_max = 1//100,
                         algorithm = Watched(Rodas5P()))
        init!(sim)
        step!(sim; t_until = 0.1)
        @test count(attempt -> !attempt[3], sim.model.stepper.attempts) > 10 && partial_episodes(sim) == 2
    end

    @testset "the warning of a partial read as zero outlives a throw in the probe or in a later stage of the first attempt (§10.2, §11.8, §13.4, D-597)" begin
        # The `nominal`-th evaluation at `Float64` throws, beside an empty tank. A run's first
        # step takes the start's, the probe's and then the stages', from the second.
        for (nominal, phase, index) in ((2, :start, 2), (3, :integrate, 2), (9, :integrate, 8))
            calls = Ref(typemin(Int))
            late = Flow((t, x) -> (x isa Float64 && (calls[] += 1) == nominal && throw(Detonated()); -x), 1.0)
            sim = Simulation(Group((; tank = Flow((t, x) -> sqrt(x), 0.0), late)); h_max = 1//10, algorithm = Rodas5P())
            init!(sim)
            calls[] = 0
            err = @test_logs (:warn, r"^NonfinitePartial.*tank") failure(() -> step!(sim))
            @test err isa StepError{Detonated} && (err.cursor.phase, err.cursor.index) == (phase, index)
        end
    end

    @testset "a step with a partial read as zero allocates nothing past the first report (§9.8, §10.2, D-597)" begin
        for T in (Float64, ServiceDual)
            model = Model(single(Drag(0.0)), T; h_max = 1//10, algorithm = Rodas5P())
            init!(model)
            steps!(model, 3)
            @test sum(_ -> allocated_bytes(step!, model), 1:20) == 0
        end
    end

    @testset "at a `Dual`, what is not finite in a partial's own partials is dropped alone and in silence, and the run's partials stay finite and right (§9.4, §10.2, D-597, D-598)" begin
        mixed = ServiceDual(2.0, ForwardDiff.Partials((NaN, 3.0, Inf, -4.0, 0.0, 0.0, 0.0, 0.0)))
        @test _finite_part(mixed) === ServiceDual(2.0, ForwardDiff.Partials((0.0, 3.0, 0.0, -4.0, 0.0, 0.0, 0.0, 0.0)))
        @test _finite_part(ServiceDual(NaN, ForwardDiff.partials(mixed))) === zero(ServiceDual)
        # ẋ = f(x) = c + |x|^1.5 from 0, where f′ is 0 and f″ infinite, has ∂x/∂x₀ = f(x)/f(0).
        c = 1e-3
        model = Model(VectorFlow((t, x) -> SVector(c + abs(x[1])^1.5, x[1] - x[2]), SVector(0.0, 1.0)), ServiceDual;
                      h_max = 1, algorithm = Rodas5P(reltol = 1e-8, abstol = 1e-10))
        init!(model)
        model.executor.xbuf .= [_seed(0.0, 1, 1:8), _seed(1.0, 2, 1:8)]
        step_to!(model, 1.0)
        x, t = model.executor.xbuf, _seconds(model.executor.clock.t)
        @test all(value -> all(isfinite, ForwardDiff.partials(value)), x)
        @test ForwardDiff.partials(x[1], 1) ≈ (c + ForwardDiff.value(x[1])^1.5) / c rtol = 1e-5
        @test ForwardDiff.partials(x[2], 2) ≈ exp(-t) rtol = 1e-6
        @test all(==(Redstone.NO_STEP), model.partial_steps)
        # A slope by the time alone that is not finite is read as zero and warned of too.
        sim = Simulation(single(Flow((t, x) -> sqrt(t), 0.0)); h_max = 1//10, algorithm = Rodas5P(reltol = 1e-6, abstol = 1e-9))
        init!(sim)
        run!(sim; t_end = 1.0)
        @test state(sim, "c") ≈ 2/3 rtol = 1e-5
        @test only(partials_reported(sim)).leaf == "x"
    end

    @testset "a derivative that is not finite is a rejection before any partial is asked, and the floor reports the state it moves (§10.2, §13.4, D-594)" begin
        sim = Simulation(Group((; a = Expo(-1.0), b = Expo(NaN))); h_max = 1//10, algorithm = Rodas5P())
        init!(sim)
        err = @test_logs (:warn, r"^StepFloor") failure(() -> step!(sim))
        @test err isa StepError{NonfiniteState} && err.cause.path == err.cursor.path == "b"
        # The Jacobian of the step before couples the states, and takes no part in the rejection.
        model = Model(single(VectorFlow((t, x) -> SVector(x[2] - x[1], t > 0.05 ? NaN * x[2] : -x[2]), SVector(1.0, 1.0)));
                      h_max = 1, h_min = 1//10^4, algorithm = Rodas5P(reltol = 1e6, abstol = 1e6))
        init!(model)
        integrate!(model, 0.05); model.executor.clock.t = 0.06
        @test diagnostic(failure(() -> integrate!(model, 0.5))).leaf == "x[2]"
    end
end

function rosenbrock_failures()
    @testset "a throw inside a Jacobian evaluation names its component, and the stage after the Jacobian counts from the first (§13.4, D-595)" begin
        sim = Simulation(Group((; a = Expo(-1.0), b = HalfDual())); h_max = 1//10, algorithm = Rodas5P())
        init!(sim, at("b", set(x = 0.25)))
        err = failure(() -> step!(sim))
        @test err isa StepError{MethodError}
        @test (err.cursor.path, err.cursor.fn, err.cursor.phase, err.cursor.index, err.cursor.attempt) ==
              ("b", :x_deriv, :jacobian, 1, 1)
        @test occursin("Jacobian, evaluation 1", sprint(showerror, err))
        # a throw on the values alone is the first stage's, before any Jacobian
        fed = Simulation(Group((; a = Expo(-1.0), b = Nonnegative()); input_wires = ("in" => "b/u",)); h_max = 1//10,
                         algorithm = Rodas5P())
        init!(fed, set(u = (in = 1.0,)))
        step!(fed)
        stage!(fed, "in" => -1.0)
        err = failure(() -> step!(fed))
        @test (err.cursor.path, err.cursor.fn, err.cursor.phase, err.cursor.index, err.cursor.attempt) ==
              ("b", :x_deriv, :integrate, 1, 1)
        # the third stage's node is the first past 0.5 of the step to throw
        late = Simulation(single(Flow((t, x) -> t > 0.06 ? error("late") : -x, 1.0)); h_max = 1//10,
                          algorithm = Rodas5P(reltol = 1e6, abstol = 1e6))
        init!(late)
        err = failure(() -> step!(late))
        @test (err.cursor.phase, err.cursor.index) == (:integrate, 2) && err.t ≈ 0.06358126895828704
    end

    @testset "a model that cannot be made at a `Dual` is refused at its construction (§9.4, §10.2, D-595)" begin
        rig = Group((; c = Plant(), g = TypedGain()); local_wires = ("c/y" => "g/e", "g/out" => "c/u"))
        deployment = Deployment(rig; h_max = 1//10, algorithm = Rodas5P())
        @test failure(() -> Model(deployment)) isa Exception
        @test Model(Deployment(rig; h_max = 1//10, algorithm = BS3())) isa Model
    end

    @testset "a `Pinned` output of a stage that takes the state or an input is warned of under `Rodas5P` alone, and neither a source's nor a discrete component's is (§9.2, §10.2, D-599)" begin
        rig() = Group((; src = Source(sin), hold = Freeze{Float64}(), lag = FirstOrderLag(; τ = 1.0));
                      local_wires = ("src/y" => "hold/u", "hold/y" => "lag/u"))
        deployment = @test_logs (:warn, r"^FrozenOutput") Deployment(rig(); h_max = 1, algorithm = Rodas5P())
        d = only(warnings(deployment))
        @test d isa FrozenOutput && (d.path, d.port, d.stage, d.method) == ("hold", :y, :y_feedthrough, :Rodas5P)
        @test warnings(Model(deployment)) == [d]
        for algorithm in (RK4(), BS3())
            @test isempty(@test_logs warnings(Deployment(rig(); h_max = 1, algorithm)))
        end
        @test isempty(@test_logs warnings(Deployment(everything_rig(); h_max = 1//20, Δt_base = 1//10, algorithm = Rodas5P())))
        # of a first stage's outputs the pinned real alone, neither the flag nor the plain one
        deployment = @test_logs (:warn, r"^FrozenOutput") Deployment(single(Dipstick()); h_max = 1, algorithm = Rodas5P())
        d = only(warnings(deployment))
        @test (d.path, d.port, d.stage) == ("c", :shown, :y_state)
        # nothing is lost behind pinned inputs, and one input that can carry partials is enough
        deployed(A, B) = Deployment(Group((; src = Constant(1.0), table = PinnedTable{A,B}());
            local_wires = ("src/y" => "table/a", "src/y" => "table/b")); h_max = 1, algorithm = Rodas5P())
        for still in (Pinned{Float64}, Pinned{AbstractFloat})
            @test isempty(warnings(@test_logs deployed(Pinned{Float64}, still)))
        end
        for walking in (Float64, Union{Float64,ForwardDiff.Dual})
            deployment = @test_logs (:warn, r"^FrozenOutput") deployed(Pinned{Float64}, walking)
            d = only(warnings(deployment))
            @test (d.path, d.port, d.stage) == ("table", :y, :y_feedthrough)
        end
    end

    @testset "a singular system is a rejection before any stage meets a state that is not finite, and the next length has another (§10.2, D-594)" begin
        h = 1/8
        λ = inv(h * 0.21193756319429014)
        flow(t, x) = isfinite(x) ? λ * x : error("a stage ran past the singular system")
        model = Model(single(Flow(flow, 1.0)); h_max = 1, h_min = 1//2^20,
                      algorithm = Rodas5P(reltol = 1e6, abstol = 1e6))
        init!(model)
        @test !first_attempt!(model, h) && propose(model.stepper) ≈ h / 5
        @test !isfinite(only(end_point(model.stepper)))
        model.executor.xbuf .= 1.0
        @test attempt!(model.stepper, model.executor, h / 5, 2)
    end

    @testset "a stage that is not finite ends the attempt at the strongest shrink, the model's code never meets it, and the floor refuses it as `NonfiniteState` (§10.2, §13.4, D-460, D-594)" begin
        # `floor` throws on a state that is not finite. The first flow's matrix is singular at
        # the length `h`, so its first stage is lost. The second's rate is infinite at the
        # second stage, at 0.64h.
        h, calls = 0.25, Ref(0)
        λ = inv(h * 0.21193756319429014)
        for (flow, n_stages) in (((t, x) -> λ * x, 1), ((t, x) -> t > 0.5h ? oftype(x, Inf) : -x, 2))
            guarded = (t, x) -> (x isa Float64 && (calls[] += 1); floor(Int, x); flow(t, x))
            model = Model(single(Flow(guarded, 1.0)); h_max = 1, h_min = 1//4, algorithm = Rodas5P())
            init!(model)
            calls[] = 0
            @test !first_attempt!(model, h)
            @test calls[] == n_stages && propose(model.stepper) == 0.2h
            # At the floor no shorter length is left, so the attempt is taken as it is.
            model.executor.xbuf .= 1.0; model.executor.clock.t = 0.0
            d = diagnostic(failure(() -> integrate!(model, h)))
            @test d isa NonfiniteState && d.path == "c" && !isfinite(d.value) && d.t == h
        end
    end

    @testset "a throw in a stage around the Jacobian is framed by its ordinal and its attempt, and a retry evaluates its second stage first (§13.4, D-595, D-596)" begin
        # The `nominal`-th evaluation at `Float64` throws. The first attempt holds the start's and
        # seven more, and the tolerance rejects it for one that holds seven.
        for (nominal, index, attempt) in ((1, 1, 1), (2, 2, 1), (8, 8, 1), (9, 2, 2), (11, 4, 2), (15, 8, 2))
            calls = Ref(typemin(Int))
            flow = (t, x) -> (eltype(x) === Float64 && (calls[] += 1) == nominal && throw(Detonated()); -50 .* (x .- cos(5t)))
            model = Model(VectorFlow(flow, zero(SVector{2,Float64})); h_max = 1, algorithm = Rodas5P(reltol = 1e-8, abstol = 1e-10))
            init!(model)
            calls[] = 0
            @test_throws Detonated integrate!(model, 0.5)
            (; cursor) = model.executor
            @test (cursor.phase, cursor.index, cursor.attempt) == (:integrate, index, attempt)
        end
        # Eight states leave the time alone in the second pass.
        seeded(t) = t isa ForwardDiff.Dual && !iszero(ForwardDiff.partials(t))
        for (n, pass) in ((8, 2), (7, 1))
            model = Model(VectorFlow((t, x) -> (seeded(t) && throw(Detonated()); -x), ones(SVector{n,Float64})); h_max = 1, algorithm = Rodas5P())
            init!(model)
            @test_throws Detonated integrate!(model, 0.5)
            @test (model.executor.cursor.phase, model.executor.cursor.index) == (:jacobian, pass)
        end
    end
end

function rosenbrock_solver()
    @testset "the factorization and the solve agree with `\\`, through row swaps and absent couplings, at `Float64` and at a `Dual` (§10.2, D-594, D-598)" begin
        pivoting = [0.0 2.0 1.0; 1e-20 1.0 -3.0; 4.0 1.0 1.0]          # a zero pivot, then a tiny one
        full(n) = [sin(3.0i * j + i) + (n == 1) for i in 1:n, j in 1:n]
        sparse = [0.0 1.0 0.0 0.0; -4.0 -0.2 0.0 1.0; 0.0 0.0 1e6 0.0; 2.0 0.0 0.0 0.5]
        for A in (pivoting, full(1), full(2), full(9), full(20), sparse)
            n = size(A, 1)
            b, pivots = [cos(i + 2.0) for i in 1:n], zeros(Int, n)
            system, solution = copy(A), copy(b)
            _factorize!(system, pivots)
            _solve!(solution, system, pivots)
            @test solution ≈ A \ b rtol = 1e-9
            # d(A⁻¹b) = A⁻¹(db − dA·A⁻¹b), in one direction of the eight
            dA, db = [cos(2.0i - j) for i in 1:n, j in 1:n], [sin(i + 0.5) for i in 1:n]
            lifted(value, slope) = ServiceDual(value, ForwardDiff.Partials(ntuple(k -> k == 3 ? slope : 0.0, 8)))
            seeded_system, seeded, seeded_pivots = lifted.(A, dA), lifted.(b, db), zeros(Int, n)
            _factorize!(seeded_system, seeded_pivots)
            _solve!(seeded, seeded_system, seeded_pivots)
            @test seeded_pivots == pivots && ForwardDiff.value.(seeded) == solution
            @test ForwardDiff.partials.(seeded, 3) ≈ A \ (db - dA * (A \ b)) rtol = 1e-9
        end
        # A tie of two pivots falls alike, whatever the partials: `abs` turns these to 1.
        A = [1.0 2.0; -1.0 1.0]
        seeded = ServiceDual.(A)
        seeded[2, 1] = ServiceDual(-1.0, ForwardDiff.Partials(ntuple(_ -> -1.0, 8)))
        pivots, seeded_pivots = zeros(Int, 2), zeros(Int, 2)
        _factorize!(A, pivots); _factorize!(seeded, seeded_pivots)
        @test pivots == seeded_pivots == [1, 2]
        # A singular matrix leaves a solution that is not finite.
        for A in ([0.0;;], [1.0 2.0; 2.0 4.0], [0.0 1.0; 0.0 1.0])
            rhs, pivots = ones(size(A, 1)), zeros(Int, size(A, 1))
            _factorize!(A, pivots)
            _solve!(rhs, A, pivots)
            @test !all(isfinite, rhs)
        end
    end

    @testset "a model with no continuous state runs, and one with one state (§10.2, D-156)" begin
        sim = Simulation(Group((; a = TickCounter()); sample_times = (; a = Absolute(1//10)));
                         h_max = 1, algorithm = Rodas5P())
        init!(sim)
        run!(sim; t_end = 1.0)
        @test state(sim, "a").n == 11
        @test end_error(single(Expo(-3.0)), 1.0, [exp(-3.0)], Rodas5P(); h_max = 1) < 1
    end

    @testset "the token prints as it is spelled, compares by its tolerances and refuses one that is not positive and finite (§10.2, D-442, D-594)" begin
        @test repr(Rodas5P()) == "Rodas5P(reltol = 0.001, abstol = 1.0e-6)"
        @test Rodas5P() == Rodas5P(1e-3, 1e-6) != Rodas5P(reltol = 1e-4)
        @test only(diagnostics(failure(() -> Rodas5P(reltol = 0.0)))) isa ArgumentInvalid
        @test proposes(Rodas5P())
    end
end

function test_rosenbrock()
    rosenbrock_accuracy()
    rosenbrock_duals_and_restores()
    rosenbrock_step_control()
    rosenbrock_jacobian()
    rosenbrock_nonfinite_partials()
    rosenbrock_failures()
    rosenbrock_solver()
end
