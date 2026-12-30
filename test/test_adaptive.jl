# --- the adaptive backends (§10.2, §10.5, increment 97) --------------------------
# Bogacki–Shampine 3(2) and Dormand–Prince 5(4) under proportional-integral
# control, shaped by the Model's bounds `h_min` and `h_max`. The claims: a run
# under either is a function of its condition and its recorded inputs, bit for bit
# across a checkpoint; each method has its order and its controller its constants;
# the floor degrades and reports; and nothing outside the backend reads its
# tolerances. What the Model does with a proposal is tested under `BS3` alone.

# An adaptive method through the seam's protocol with a record kept, every call
# forwarded. Per attempt it keeps the start's clock, the length, the verdict, the
# controller's memory before and after, and the proposal after, all values, and
# apart from them the state buffer the attempt found. Past
# 10 000 attempts it throws, so a step loop that never ends fails its test.
struct Watched{A<:Union{BS3,DP5,Rodas5P}} <: AbstractAlgorithm
    inner::A
end
Watched() = Watched(BS3())
struct WatchedStepper{S<:RungeKuttaStepper} <: AbstractStepper
    inner::S
    attempts::Vector{NTuple{6,Any}}
    found::Vector{Vector{Float64}}
end
bind_stepper(algorithm::Watched, deployment::Deployment, executor::Executor) =
    WatchedStepper(bind_stepper(algorithm.inner, deployment, executor), NTuple{6,Any}[], Vector{Float64}[])
proposes(::Watched) = true
propose(stepper::WatchedStepper) = propose(stepper.inner)
open_substep!(stepper::WatchedStepper, executor::Executor) = open_substep!(stepper.inner, executor)
start!(stepper::WatchedStepper, executor::Executor, reach, h_limit) = start!(stepper.inner, executor, reach, h_limit)
checkpoint_stepper(stepper::WatchedStepper) = checkpoint_stepper(stepper.inner)
restore_stepper!(stepper::WatchedStepper, carried) = restore_stepper!(stepper.inner, carried)
reset_stepper!(stepper::WatchedStepper) = reset_stepper!(stepper.inner)
discontinuity!(stepper::WatchedStepper) = discontinuity!(stepper.inner)
start_point(stepper::WatchedStepper) = start_point(stepper.inner)
end_point(stepper::WatchedStepper) = end_point(stepper.inner)
dense!(stepper::WatchedStepper, x̂, ẋ₁, θ::Float64, h′) = dense!(stepper.inner, x̂, ẋ₁, θ, h′)
function attempt!(stepper::WatchedStepper, executor::Executor, h, attempt::Int)
    length(stepper.attempts) ≥ 10_000 && error("the watched backend ran past 10 000 attempts")
    inner, t = stepper.inner, ForwardDiff.value(executor.clock.t)
    before = inner.control.memory
    push!(stepper.found, _seconds.(executor.xbuf))
    accepted = attempt!(inner, executor, h, attempt)
    push!(stepper.attempts, (Float64(ForwardDiff.value(t)), Float64(ForwardDiff.value(h)),
                             accepted, before, inner.control.memory, inner.control.proposal))
    accepted
end

# Hooks keeping each settled boundary's clock as its value, at any scalar.
mutable struct ClockHooks{M} <: StepHooks
    model::M
    clocks::Vector{Float64}
end
ClockHooks(model) = ClockHooks(model, Float64[])
step_start!(::ClockHooks) = false
settled!(hooks::ClockHooks) =
    (push!(hooks.clocks, Float64(ForwardDiff.value(hooks.model.executor.clock.t))); false)

# A state falling at unit rate from 1 toward a cliff at 0, below which its
# derivative is not a number: a step that overshoots the cliff blows up.
struct Cliff <: AbstractComponent end
x_init(::Cliff) = 1.0
y_types(::Cliff) = Float64
y_state(::Cliff, (; x)) = x
x_deriv(::Cliff, (; x)) = x ≥ 0 ? -1.0 : NaN

# A state relaxing toward 1, reset to 0 by a localized event at 0.6: a
# nonlinear flow whose handler raises the discontinuity notice.
struct Recharger <: AbstractComponent end
x_init(::Recharger) = (q = 0.0,)
m_init(::Recharger) = (count = 0,)
y_types(::Recharger) = (q = Float64,)
y_state(::Recharger, (; x)) = (q = x.q,)
x_deriv(::Recharger, (; x)) = (q = 1.0 - x.q,)
recharger_guard(::Recharger, (; x)) = x.q - 0.6
recharger_handler(::Recharger, (; m)) = (x = (q = 0.0,), m = (count = m.count + 1,))
state_events(::Recharger) = (reset = StateEvent(recharger_guard, recharger_handler; localized = true),)

# An orbit of eccentricity 0.8 from pericentre, μ = a = 1. At the start the
# speed is 3 and the acceleration 25, so the first stage is hand-computable.
struct Kepler <: AbstractComponent end
x_init(::Kepler) = (r = SVector(0.2, 0.0), v = SVector(0.0, 3.0))
y_types(::Kepler) = (rx = Float64,)
y_state(::Kepler, (; x)) = (rx = x.r[1],)
x_deriv(::Kepler, (; x)) = (r = x.v, v = -x.r / sqrt(x.r[1]^2 + x.r[2]^2)^3)

# A state growing or decaying at the rate `λ` from 1, whose stages are
# hand-computable from the tableau; at `λ = NaN` its derivative at the start
# is not a number.
struct Expo <: AbstractComponent
    λ::Float64
end
x_init(::Expo) = 1.0
y_types(::Expo) = Float64
y_state(::Expo, (; x)) = x
x_deriv(c::Expo, (; x)) = c.λ * x

# A state driven from 0 at 1e308 per second while it is finite and below
# 1e300: over a 10 s step the trial overflows to `Inf` while the error
# estimate stays finite.
struct Overflowing <: AbstractComponent end
x_init(::Overflowing) = 0.0
y_types(::Overflowing) = Float64
y_state(::Overflowing, (; x)) = x
x_deriv(::Overflowing, (; x)) = (isfinite(x) && x < 1e300) ? 1e308 : 0.0

# A state that both its own square and the time drive, x(t) = 1 / (2 − sin t), so
# the nodes and every stage weight of a tableau move its steps.
struct Wave <: AbstractComponent end
x_init(::Wave) = 0.5
y_types(::Wave) = Float64
y_state(::Wave, (; x)) = x
x_deriv(::Wave, (; x, t)) = wave_flow(t, x)
wave_flow(t, x) = x^2 * cos(t)
wave_exact(t) = 1 / (2 - sin(t))

# A state from `x₀` under any flow `f(t, x)`.
struct Flow{F} <: AbstractComponent
    f::F
    x₀::Float64
end
x_init(c::Flow) = c.x₀
y_types(::Flow) = Float64
y_state(::Flow, (; x)) = x
x_deriv(c::Flow, (; x, t)) = c.f(t, x)

# The seam rig under an adaptive method, at a tolerance that takes several steps
# to a tick.
adaptive_sim(algorithm = Watched(BS3(reltol = 1e-6, abstol = 1e-9))) =
    Simulation(seam_rig(); h_max = 1//8, Δt_base = 1//32, h_min = 1//2^20, algorithm)

# The controller's two branches, in literals: the integral gain alone without
# history, Gustafsson's proportional-integral pair with it, inside [0.2, 10].
elementary(h, error_ratio) = h * clamp(0.9 * error_ratio^(-1/3), 0.2, 10.0)
proportional_integral(h, error_ratio, last) =
    h * clamp(0.9 * error_ratio^(-0.7/3) * last^(0.4/3), 0.2, 10.0)

# A standalone model stepped until its clock reaches `t`.
function step_to!(model, t, hooks = NoHooks())
    while model.executor.clock.t < t
        step!(model, hooks)
    end
end

# A ramp that resets every 0.1 s, faster than any bound the tests give a step.
restless() = Group((; b = Bouncer(1.0, 0.1), u = Plant()); input_wires = ("in" => "u/u",))

function adaptive_accuracy()
    @testset "a recording replayed from a checkpoint taken mid-run, through rejected attempts, publishes the original's snapshots bit for bit (§10.2, §12.6, §12.7, D-452, D-461)" begin
        for algorithm in (BS3(reltol = 1e-6, abstol = 1e-9), DP5(reltol = 1e-9, abstol = 1e-12))
            # A counter due every 3/32 s, several steps to each tick under the
            # tolerance, and a reference staged between two advances, which makes the
            # next attempts fail their error test.
            original = adaptive_sim(Watched(algorithm))
            init!(original, set(u = (ref = 0.7,)))
            step!(original; t_until = 3/8)
            stage!(original, "ref" => 1.0)
            step!(original; t_until = 0.7)
            cp = checkpoint(original)
            @test cp.state.stepper isa Tuple{Float64,Float64} && isfinite(cp.state.stepper[1])
            @test cp.state.stepper[2] > 0          # off a tick, so the controller has a history to carry
            attempts_at_cp = length(original.model.stepper.attempts)
            feed!(sim) = (step!(sim; t_until = 3/4);
                          stage!(sim, "ref" => -40.0); step!(sim; t_until = 1.0);
                          stage!(sim, "ref" => 20.0); step!(sim; t_until = 11/8))
            feed!(original)
            after = original.model.stepper.attempts[(attempts_at_cp + 1):end]
            @test any(attempt -> !attempt[3], after)                       # rejected attempts
            # Restored from the checkpoint and fed the same, the run is the original's,
            # from the restore's own publication at the checkpoint's clock.
            resumed = adaptive_sim(Watched(algorithm))
            restore!(resumed, cp)
            feed!(resumed)
            cells = logged_cells(original)
            from_cp = retained_part(cells, cells.boundary .≥ first(series(resumed, reads()).boundary))
            @test first(from_cp.t) === cp.state.t
            @test length(from_cp.t) > 2 * 7 + 1                             # several steps to a tick
            @test (24//32:3//32:42//32) ⊆ from_cp.t                         # every due instant
            @test same_snapshots(logged_cells(resumed), from_cp)
            @test resumed.model.stepper.attempts == after
            # Its recording, whose header is the checkpoint, replays bit for bit.
            replayed = adaptive_sim(Watched(algorithm))
            replay!(replayed, trace(resumed))
            run!(replayed)
            @test same_snapshots(logged_cells(replayed), logged_cells(resumed))
            @test state(replayed, "plant").q === state(original, "plant").q
        end
    end

    @testset "order of convergence on a known solution: 3 under equal steps for `BS3`, and either method's error proportional to the tolerance under the integral gain alone (§10.2, D-461, D-589)" begin
        ω, ζ, k, r = 2.0, 0.1, 4.0, 0.7
        A = SMatrix{2,2}(0.0, -ω^2, 1.0, -2ζ * ω)
        B = SVector(0.0, 1.0)
        Acl = A - B * k * SVector(1.0, 0.0)'
        exact(t) = exp(Acl * t) * (Acl \ (B * k * r)) - Acl \ (B * k * r)
        # Tolerances no error reaches accept every attempt, and the growth
        # limit holds every proposal above the bound, so each step is `h` long:
        # the method's own order. A tick at each step's end keeps the ends exact,
        # which a clock summed from proposals would leave.
        function stepped_error(h)
            sim = Simulation(Group((; loop = feedback_model(; k, ω, ζ), a = TickCounter());
                                   input_wires = ("ref" => "loop/ref",), sample_times = (; a = Absolute(h)));
                             h_max = h, h_min = 1//10^6,
                             algorithm = BS3(reltol = 1e6, abstol = 1e6))
            init!(sim, set(u = (ref = r,)))
            run!(sim; t_end = 2.0)
            @test length(series(sim, reads()).t) == 2 / h + 1
            norm(state(sim, "loop/plant").q - exact(2.0))
        end
        errs = [stepped_error(h) for h in (1//10, 1//20, 1//40, 1//80)]
        @test all(o -> abs(o - 3) < 0.25, [log2(errs[i] / errs[i+1]) for i in 1:3])
        # The integral gain alone: every step taken after a notice, which
        # clears the controller's history. The error estimate is of the method's
        # order in the step and the solution's local error one higher, so the
        # global error goes as the tolerance.
        function controlled_error(method, tol)
            model = Model(feedback_model(; k, ω, ζ); h_max = 4, h_min = 1//10^9,
                          algorithm = method(reltol = tol, abstol = tol))
            init!(model, set(u = (ref = r,)))
            while model.executor.clock.t < 2.0
                discontinuity!(model.stepper)
                integrate!(model, min(propose(model.stepper), 0.25, 2.0 - model.executor.clock.t))
            end
            norm(state(model, "plant").q - exact(2.0))
        end
        for (method, tols) in ((BS3, (1e-4, 1e-5, 1e-6, 1e-7, 1e-8)), (DP5, (1e-7, 1e-8, 1e-9, 1e-10, 1e-11)))
            errs = [controlled_error(method, tol) for tol in tols]
            @test all(s -> abs(s - 1) < 0.1, [log10(errs[i] / errs[i+1]) for i in 1:4])
            @test all(errs[i] < 20 * tols[i] for i in eachindex(tols))
        end
    end

    @testset "the attempt loop and the dense output allocate nothing, rejections included, at Float64 and at ServiceDual (§9.8, D-461)" begin
        for T in (Float64, ServiceDual), algorithm in (BS3(reltol = 1e-6, abstol = 1e-9), DP5(reltol = 1e-6, abstol = 1e-9))
            deployed() = Model(seam_rig(), T; h_max = 1//8, Δt_base = 1//32, h_min = 1//2^20, algorithm)
            # The step loop, over several due instants.
            model = deployed()
            init!(model, set(u = (ref = T(0.7),)))
            step_to!(model, 0.25)
            t = ForwardDiff.value(model.executor.clock.t)
            @test sum(_ -> allocated_bytes(step!, model), 1:40) == 0
            @test ForwardDiff.value(model.executor.clock.t) > t + 3/32
            # One attempt the tolerance refuses and one it admits, and the bare
            # step offered too much, which retries.
            model = deployed()
            init!(model, set(u = (ref = T(0.7),)))
            stepper = model.stepper
            h_long, h_short = T(1//8), T(1//1024)
            @test !first_attempt!(model, h_long) && first_attempt!(model, h_short)
            @test allocated_bytes(_evaluate_start!, model, false, :integrate) == 0
            @test allocated_bytes(attempt!, stepper, model.executor, h_long, 1) == 0
            @test allocated_bytes(attempt!, stepper, model.executor, h_short, 1) == 0
            @test allocated_bytes(integrate!, model, h_long) == 0
            x̂, ẋ₁ = copy(model.executor.xbuf), copy(model.executor.ẋbuf)
            dense!(stepper, x̂, ẋ₁, 0.3, h_short)
            @test allocated_bytes(dense!, stepper, x̂, ẋ₁, 0.3, h_short) == 0
        end
    end
end

function adaptive_controller()
    @testset "a handler's reset raises the notice, and the step after it is controlled by the integral gain alone (§10.2, D-452, D-461)" begin
        sim = Simulation(single(Recharger()); h_max = 1//4, h_min = 1//2^20,
                         algorithm = Watched(BS3(reltol = 1e-6, abstol = 1e-9)))
        init!(sim)
        run!(sim; t_end = 3.0)
        @test modes(sim, "c").count == 3
        attempts = sim.model.stepper.attempts
        accepted = [a for a in attempts if a[3] && a[5] > 1e-4]
        # The run's first step and the step after each reset have no history: each
        # proposes by the integral gain alone.
        after_notice = [a for a in accepted if a[4] == 0.0]
        @test length(after_notice) == 1 + 3 && after_notice[1] === attempts[1]
        @test all(a -> a[6] ≈ elementary(a[2], a[5]), after_notice)
        # Every other accepted step proposes from its error and the last one's.
        with_history = [a for a in accepted if a[4] > 0.0]
        @test length(with_history) > 10
        @test all(a -> a[6] ≈ proportional_integral(a[2], a[5], a[4]), with_history)
        # A rejection shrinks by the integral gain alone and keeps the history.
        rejected = [a for a in attempts if !a[3]]
        @test !isempty(rejected) && all(a -> a[5] == a[4], rejected)
        # An exact step grows by the limit, and its error enters the memory at
        # its floor.
        exact = Model(Group((; r = BareRamp())); h_max = 1, h_min = 1//2^20, algorithm = BS3())
        init!(exact)
        @test first_attempt!(exact, 0.01)
        @test exact.stepper.control.proposal == 10 * 0.01 && exact.stepper.control.memory == 1e-4
    end

    @testset "an attempt's error estimate, its scale max(|xₙ|, |xₙ₊₁|) and its rejection's shrink are the tableau's, in literals (§10.2, D-461)" begin
        # One attempt from x = 1 at h = 1/2 on ẋ = λx, past the starting state,
        # its stages and estimate written from the tableau's literals, the
        # tolerance set so the scaled error is 3/2. Growth puts the larger state
        # at the step's end and decay at its start.
        for λ in (1.0, -1.0)
            h = 0.5
            k1 = λ; k2 = λ * (1 + h / 2 * k1); k3 = λ * (1 + 3h / 4 * k2)
            x1 = 1 + h * (2 / 9 * k1 + 1 / 3 * k2 + 4 / 9 * k3); k4 = λ * x1
            estimate = h * (-5 / 72 * k1 + 1 / 12 * k2 + 1 / 9 * k3 - 1 / 8 * k4)
            reltol = abs(estimate) / (1.5 * max(1.0, abs(x1)))
            model = Model(Group((; e = Expo(λ))); h_max = 1, h_min = 1//2^20,
                          algorithm = BS3(reltol = reltol, abstol = 1e-300))
            init!(model)
            stepper = model.stepper
            restore_stepper!(stepper, (h, 0.0))
            @test !first_attempt!(model, h)
            @test end_point(stepper)[1] ≈ x1 rtol = 1e-14
            # The rejection shrinks by the integral gain alone, 0.9 · (3/2)^(-1/3).
            @test stepper.control.proposal ≈ h * 0.9 * 1.5^(-1/3) rtol = 1e-9
        end
    end

    @testset "each rejection of a step shrinks by its own error under `BS3` and `DP5`, the later ones as the first (§10.2, D-461)" begin
        for algorithm in (BS3(reltol = 1e-6, abstol = 1e-9), DP5(reltol = 1e-9, abstol = 1e-12))
            sim = Simulation(kicked_rig(rate = 1e3, kick = 1.0); Δt_base = 1//100, h_max = 1//100,
                             algorithm = Watched(algorithm))
            init!(sim)
            step!(sim; t_until = 0.2)
            attempts = sim.model.stepper.attempts
            later = [attempts[i][6] / attempts[i][2] for i in 2:length(attempts)
                     if !attempts[i][3] && !attempts[i-1][3]]
            # the strongest shrink is fivefold
            @test count(>(0.3), later) > 5 && all(ratio -> 0.2 ≤ ratio < 0.9, later)
        end
    end
end

function adaptive_steps_and_events()
    @testset "a localized event fires at its crossing, and its t* ends a substep and never the step, which closes at the end it opened with (§10.4, D-460, D-577, D-582)" begin
        # The stamper crosses at 0.315, on a linear trajectory the method integrates
        # exactly. Past the first few steps each is 1/40 s, the one that crosses too.
        model = Model(stamped(); h_max = 1//40, h_min = 1//2^20, algorithm = BS3())
        init!(model)
        hooks = RecordingHooks(model, 0, Float64[], false)
        while model.executor.clock.t + 1/40 < 0.315
            step!(model, hooks)
        end
        n, opened = model.steps, model.executor.clock.t
        step!(model, hooks)
        t★ = modes(model, "s").t_fired
        @test modes(model, "s").count == 1
        @test t★ ≈ 0.315 atol = 1e-6
        # One pass of the loop, one drain, and two boundaries.
        @test hooks.starts == n + 1 && hooks.boundaries[n+1:end] == [t★, opened + 1/40]
    end

    @testset "a step closes at or before the end of the length it opened with, however often events cut it, so an input lands and a stop is read (§10.4, §10.5, D-460, D-577)" begin
        # The ramp resets every 0.1 s, so no substep but the last ends off a `t*`.
        model = Model(restless(); h_max = 1, h_min = 1//10^6, localization_budget = 100,
                      algorithm = Watched())
        init!(model, set(u = (in = 0.0,)))
        attempts = model.stepper.attempts
        cuts = Int[]
        for _ in 1:25
            before, opened = length(attempts), model.executor.clock.t
            hooks = ClockHooks(model)
            step!(model, hooks)
            taken = [a for a in attempts[(before + 1):end] if a[3]]
            @test model.executor.clock.t === opened + first(taken)[2] && first(taken)[2] ≤ 1.0
            # after a `t*` the controller is asked again, and never past that end
            @test all(a -> a[1] + a[2] ≤ model.executor.clock.t, taken)
            push!(cuts, length(hooks.clocks) - 1)
        end
        @test maximum(cuts) ≥ 9
        # An input staged where a step that held several `t*` has closed lands there, not
        # at the run's end.
        sim = Simulation(restless(); h_max = 1, h_min = 1//10^6, localization_budget = 100,
                         algorithm = BS3())
        init!(sim, set(u = (in = 0.0,)))
        held = 0
        while held < 3 && sim.model.steps < 10
            fired = modes(sim, "b").count
            step!(sim)
            held = modes(sim, "b").count - fired
        end
        @test held ≥ 3
        t = latest(sim).t
        stage!(sim, "in" => 1.0)
        run!(sim; t_end = 10.0)
        @test 0.0 < t < 10.0 && only(trace(sim).batches).t === t
        history = series(sim, reads(u = get_input("", :in)))
        @test history.u == (history.t .> t)
        @test sim.model.steps ≥ 10
    end
end

function adaptive_floor_and_budget()
    @testset "the floor accepts what the error test refuses, the budget sends a step there, and either warns once an episode (§10.2, Appendix C, D-460, D-583)" begin
        # A step at rest is exact and `h_max` long. The input after it asks for a
        # tolerance no step of at least `h_min` meets: every step from there is taken at
        # the floor, the first after spending a budget of one attempt.
        sim = Simulation(feedback_model(); h_max = 1//10, h_min = 1//100, attempt_budget = 1,
                         algorithm = Watched(BS3(reltol = 1e-12, abstol = 1e-12)))
        init!(sim, set(u = (ref = 0.0,)))
        step!(sim)
        stage!(sim, "ref" => 0.7)
        @test_logs min_level = Base.CoreLogging.Warn step!(sim; steps = 50)
        @test sim.model.stepper.attempts[1][1:3] == (0.0, 0.1, true)
        attempts = sim.model.stepper.attempts[2:end]
        @test !any(a -> a[3], attempts)                       # the backend accepted none
        tries = [count(a -> a[1] == t, attempts) for t in unique(a[1] for a in attempts)]
        @test tries == [2; fill(1, 49)]
        # Fifty steps with the fault, one report, folded at the start of their second.
        history = status_series(sim)
        reported = [i for i in eachindex(history.status)
                    if !isempty(writer_status(history.status[i], "loop").recent)]
        @test history.boundary[only(reported)] == 3
        @test only(writer_status(history.status[only(reported)], "loop").recent) ==
              StepFloor(0.1, 0.01, 0.01, 1, :budget)
        @test writer_status(latest(sim), "loop").totals.step_floor == 1
    end

    @testset "a `StepFloor` episode lasts through every following step with the fault, over a localized event and a second call too, and a clean step or a door ends it (§10.2, §11.8, §12.6, D-460, D-583)" begin
        # The backend rejects the listed attempts, and proposes a rejected length
        # again, already the floor's, so each of them is taken at the floor.
        floored(rejected, rig = Group((; r = BareRamp()))) =
            Simulation(rig; h_max = 1//10, h_min = 1//20, algorithm = Scheduled(0.05; rejected))
        episodes(sim) = writer_status(latest(sim), "loop").totals.step_floor
        reported(sim) = [d.t for status in status_series(sim).status
                         for d in writer_status(status, "loop").recent if d isa StepFloor]
        # Steps 1, 2 and 4 to 6 at the floor: the clean third splits two episodes.
        sim = floored((1, 2, 4, 5, 6))
        init!(sim)
        step!(sim; steps = 7)
        clocks = series(sim, reads()).t
        @test reported(sim) == clocks[[1, 4]] && episodes(sim) == 2
        # One step a call reports the same.
        split = floored((1, 2, 4, 5, 6))
        init!(split)
        foreach(_ -> step!(split), 1:7)
        @test reported(split) == reported(sim) && episodes(split) == 2
        # A door starts the episodes afresh: the fault that spans it is filed again,
        # after a checkpoint restored and after an overlay.
        for reopen in (sim -> restore!(sim, checkpoint(sim)), sim -> overlay!(sim))
            sim = floored(Tuple(1:6))
            init!(sim)
            step!(sim; steps = 3)
            before = episodes(sim)
            reopen(sim)
            step!(sim; steps = 3)
            @test before == 1 && episodes(sim) == 1 && reported(sim) == [series(sim, reads()).t[1]]
        end
        # `init!` too, whose steps count from 0 again.
        sim = floored(Tuple(1:6))
        init!(sim)
        step!(sim; steps = 2)
        init!(sim)
        step!(sim; steps = 2)
        @test reported(sim) == [0.0]
        # The fault is a step's: a clean substep after a `t*` leaves the episode open.
        rig = Group((; src = Sawtooth(1.0), s = Stamper(0.02)); local_wires = ("src/q" => "s/sig",))
        sim = floored((1, 3), rig)               # step 1 at the floor, cut at 0.02, then step 2 at it
        init!(sim)
        step!(sim; steps = 3)
        @test modes(sim, "s").count == 1 && sim.model.stepper.attempts == 4
        @test reported(sim) == [0.0]
    end

    @testset "a nonfinite error estimate is a rejection at the strongest shrink, and only the floor's acceptance throws NonfiniteState (§10.2, §13.4, D-460, D-461)" begin
        sim = Simulation(single(Cliff()); h_max = 2, h_min = 1//1000, algorithm = Watched())
        init!(sim)
        err = @test_logs (:warn, r"^StepFloor") failure(() -> run!(sim; t_end = 4.0))
        @test err isa StepError{NonfiniteState} && err.cause.path == "c"
        attempts = sim.model.stepper.attempts
        # The trajectory is linear, so every rejection is an overshoot of the cliff
        # whose estimate is not finite, the first at `h_max`, and each retries at a fifth.
        overshoots = filter(a -> !a[3], attempts)
        @test first(overshoots)[2] == 2.0
        @test length(overshoots) ≥ 3 && all(a -> a[6] == 0.2 * a[2], overshoots)
        # Overshoots recover until the state reaches the cliff, then the floor
        # takes a step the backend rejected, and the trial is checked.
        @test count(a -> a[3], attempts) ≥ 5
        @test !attempts[end][3] && attempts[end][2] == 0.001
        @test all(a -> !isnan(a[6]), attempts)
        # A trial that overflows to `Inf` under a finite estimate is a rejection
        # too: its scale max(|xₙ|, |xₙ₊₁|) is infinite, so the norm alone would
        # pass it. The attempt runs past the starting state.
        model = Model(single(Overflowing()); h_max = 10, h_min = 1//1000, algorithm = BS3())
        init!(model)
        stepper = model.stepper
        restore_stepper!(stepper, (10.0, 0.0))
        @test !first_attempt!(model, 10.0)
        @test end_point(stepper)[1] == Inf && stepper.control.proposal == 0.2 * 10.0
    end
end

function adaptive_duals_and_restores()
    @testset "a Dual run takes the steps the Float64 run takes, the error over the values alone (§9.4, §14.10, D-461)" begin
        for algorithm in (BS3(reltol = 1e-6, abstol = 1e-9), DP5(reltol = 1e-6, abstol = 1e-9))
            clocks = map((Float64, D8)) do T
                model = Model(seam_rig(), T; h_max = 1//8, Δt_base = 1//32, h_min = 1//2^20, algorithm)
                ref = T === Float64 ? 0.7 : D8(0.7, ForwardDiff.Partials(ntuple(i -> 1e3 * i, 8)))
                init!(model, set(u = (ref = ref,)))
                hooks = ClockHooks(model)
                step_to!(model, 0.75, hooks)
                T === Float64 || @test ForwardDiff.partials(state(model, "plant").q[1])[8] != 0
                hooks.clocks
            end
            @test length(clocks[1]) > 8 * 2 && clocks[1] == clocks[2]
        end
    end

    @testset "projection raises no notice: the controller keeps its history across a projecting boundary (§10.2, D-452, D-460)" begin
        sim = Simulation(single(Rotor(; ω = 3.0)); h_max = 1//2, h_min = 1//2^20,
                         algorithm = Watched(BS3(reltol = 1e-6, abstol = 1e-9)))
        init!(sim)
        run!(sim; t_end = 2.0)
        accepted = [a for a in sim.model.stepper.attempts if a[3]]
        @test length(accepted) > 10
        @test accepted[1][4] == 0.0 && all(a -> a[4] > 0.0, accepted[2:end])
    end

    @testset "the checkpoint carries the proposal and the controller's memory, and init! puts both back as bound (§10.2, §12.6, D-452)" begin
        sim = adaptive_sim()
        init!(sim, set(u = (ref = 0.7,)))
        @test trace(sim).header.state.stepper === (Inf, 0.0)
        step!(sim; t_until = 3/8)
        stepper = sim.model.stepper.inner
        @test checkpoint(sim).state.stepper === (stepper.control.proposal, stepper.control.memory)
        @test isfinite(stepper.control.proposal)
        @test stepper.control.memory == 0.0          # the counter's tick at 3/8 cleared the history
        again = adaptive_sim()
        init!(again, set(u = (ref = 0.7,)))
        step!(again; t_until = 1/4)
        init!(again, set(u = (ref = 0.7,)))
        @test trace(again).header.state.stepper === (Inf, 0.0)
        step!(again; t_until = 3/8)
        @test same_snapshots(logged_cells(again), logged_cells(sim))
    end
end

function adaptive_shaping()
    @testset "the shaping rule: equal division to the next due instant, clamped into [h_min, h_max], the count capped at the floor (§10.2, §10.5, D-460)" begin
        model = Model(Group((; r = BareRamp())); h_max = 1//2, h_min = 1//10, algorithm = BS3())
        init!(model)
        shaped(proposal, t, t_limit) = first(_shaped(model, proposal, t, t_limit))
        # ⌈1/0.3⌉ = 4 steps of a quarter; a proposal past the bound is the bound.
        @test shaped(0.3, 0.0, 1.0) == 0.25
        @test shaped(Inf, 0.0, 1.0) == 0.5 && shaped(7.0, 0.0, 0.9) == 0.45
        # A proposal below the floor is the floor: ⌈1/0.1⌉ = 10.
        @test shaped(0.01, 0.0, 1.0) == 0.1 && shaped(-1.0, 0.0, 1.0) == 0.1
        # The cap lengthens a step past its proposal: ⌈0.25/0.1⌉ = 3, capped at
        # ⌊0.25/0.1⌋ = 2, steps of 0.125; that attempt is the floor's.
        @test shaped(0.1, 0.0, 0.25) == 0.125 && _at_floor(model, 0.125, 0.0, 0.25)
        @test !_at_floor(model, 0.25, 0.0, 1.0)
        # A distance shorter than the floor is one step.
        @test shaped(0.3, 0.0, 0.05) == 0.05 && _at_floor(model, 0.05, 0.0, 0.05)
        # A constant proposal that divides the distance takes its count, from
        # an interior clock whose distance rounds a hair above it.
        @test shaped(0.2, 0.2, 0.8) ≈ 0.2 && (0.8 - 0.2) / 0.2 > 3
        # The last step ends at the limit's own clock.
        @test _shaped(model, 0.2, 0.6, 0.8) == (0.8 - 0.6, 0.8)
        # Not a number is the backend's bug.
        err = failure(() -> shaped(NaN, 0.0, 1.0))
        @test err isa InternalInvariant
    end

    @testset "with nothing due ahead a step is the proposal itself, clamped into [h_min, h_max], and the floor's is h_min (§10.2, §10.5, D-460, D-578)" begin
        model = Model(Group((; r = BareRamp())); h_max = 1//2, h_min = 1//10, algorithm = BS3())
        init!(model)
        @test _shaped(model, 0.3, 2.0, Inf) == (0.3, 2.3)
        @test _shaped(model, Inf, 2.0, Inf) == (0.5, 2.5)
        @test _shaped(model, 0.01, 2.0, Inf) == (0.1, 2.1)
        @test _at_floor(model, 0.1, 2.0, Inf) && !_at_floor(model, nextfloat(0.1), 2.0, Inf)
        # A run to 10 s is a prefix of one to 20 s but for its last point (§2.4).
        clocks = map((10.0, 20.0)) do t_end
            sim = Simulation(feedback_model(); h_max = 1, h_min = 1//10^6, algorithm = BS3())
            init!(sim, set(u = (ref = 0.7,)))
            run!(sim; t_end)
            @test latest(sim).t === t_end
            logged_cells(sim)
        end
        n = length(clocks[1].t)
        @test n > 20 && same_snapshots(retained_part(clocks[1], 1:(n - 1)), retained_part(clocks[2], 1:(n - 1)))
        @test clocks[2].t[n] > 10.0
        # A model with no continuous state proposes nothing shorter than the bound.
        sim = Simulation(Group((; s = Step(; t_step = 0.35))); h_max = 1//10, h_min = 1//10^6,
                         algorithm = BS3())
        init!(sim)
        run!(sim; t_end = 0.5)
        @test all(h -> h ≤ 0.1 + eps(0.5), diff(series(sim, reads()).t)) && sim.model.steps == 5
    end

    @testset "a `land_at` instant cuts the step that would cross it and shapes none before it, and the controller is asked again after it (§2.4, §10.5, D-460, D-579)" begin
        landed(land_at; rig = feedback_model(), kw...) = begin
            sim = Simulation(rig; h_max = 1, h_min = 1//10^6, algorithm = BS3(), kw...)
            init!(sim, set(u = (ref = 0.7,)); land_at)
            run!(sim; t_end = 6.0)
            logged_cells(sim)
        end
        free = landed(())
        instants = [2.5, 3.1, 4.0]
        cut = landed(instants)
        @test instants ⊆ cut.t && isdisjoint(instants, free.t)
        # Nothing before the first instant moves, and the step it cuts is the first to differ.
        n = findfirst(==(2.5), cut.t)
        @test same_snapshots(retained_part(cut, 1:(n - 1)), retained_part(free, 1:(n - 1)))
        @test free.t[n] > 2.5
        # Instants that miss the ticks by rounding add no step and move nothing.
        ticked() = Group((; loop = feedback_model(), a = TickCounter()); input_wires = ("ref" => "loop/ref",),
                         sample_times = (; a = Absolute(1//10)))
        ticks = landed((); rig = ticked())
        near = [k * 0.1 for k in 1:60]
        @test any(near .!= (1:60) ./ 10)
        @test same_snapshots(landed(near; rig = ticked()), ticks)
        # One a rejected substep lands on before the floor's length is taken there,
        # with its report.
        sim = Simulation(Group((; r = BareRamp())); h_max = 1//10, h_min = 1//20,
                         algorithm = Scheduled(0.1; rejected = (1,)))
        init!(sim; land_at = 0.01)
        step!(sim; steps = 2)
        @test series(sim, reads()).t[2] === 0.01 && sim.model.stepper.attempts == 2
        d = only(writer_status(latest(sim), "loop").recent)
        @test d isa StepFloor && d.t === 0.0 && d.h === 0.01 && d.reason === :rejected
    end

    @testset "a cut attempt that the method rejects is retried short of the instant, and every row before the first step cut is the whole run's (§2.4, §10.2, §10.5, D-579, D-591)" begin
        # The flow jumps at 0.5, inside the second step, whose first attempt
        # passes 0.62 and is rejected, cut or whole.
        flown(; land_at = (), t_end = 2.0) = begin
            sim = Simulation(Group((; c = Flow((t, x) -> (t < 0.5 ? 0.0 : 300.0) - x, 1.0)));
                             h_max = 1, algorithm = Watched(DP5()))
            init!(sim; land_at)
            run!(sim; t_end)
            sim
        end
        attempts(sim) = sim.model.stepper.attempts
        instant = 0.62
        whole = flown()
        k = findfirst(((t, h),) -> t + h > instant, attempts(whole))
        start = attempts(whole)[k][1]
        @test start > 0
        rows_before(sim) = (cells = logged_cells(sim); retained_part(cells, cells.t .≤ start))
        for cut in (flown(; t_end = instant), flown(; land_at = instant))
            @test attempts(cut)[1:(k - 1)] == attempts(whole)[1:(k - 1)]
            @test same_snapshots(rows_before(cut), rows_before(whole))
            (t, h, accepted) = attempts(cut)[k]
            @test t === start && h === instant - start && !accepted
            # The retries reach the instant in several steps, none at the floor.
            clocks = series(cut, reads()).t
            @test instant in clocks && count(t -> start < t ≤ instant, clocks) > 1
            @test writer_status(latest(cut), "loop").totals.step_floor == 0
        end
    end

    @testset "a floor at half the bound keeps every step within h_max: a tolerance no step meets takes the floor's count, and one every step meets the bound's (§9.2, §10.2, D-463)" begin
        # Ticks every 3 ms under a bound of 2 ms and a floor of 1 ms, over a reset
        # at ln 2.5 s, inside span 306. A floor at the bound, which the door
        # refuses, would take one step of 3 ms a span.
        h_max, h_min = 1//500, 1//1000
        function steps_by_span(algorithm)
            rig = Group((; c = Recharger(), a = TickCounter()); sample_times = (; a = Absolute(3//1000)))
            model = Model(rig; h_max, h_min, algorithm)
            init!(model)
            spans = map(1:310) do k
                hooks = ClockHooks(model, [Float64(model.executor.clock.t)])
                step_to!(model, Float64(3k//1000), hooks)
                @test model.executor.clock.t === Float64(3k//1000)
                diff(hooks.clocks)
            end
            @test modes(model, "c").count == 1
            spans
        end
        quiet(spans) = spans[setdiff(1:310, 306)]
        # A tolerance no step meets lifts every proposal to the floor: a quiet
        # span takes the floor's count, ⌊3/1⌋ = 3 steps of 1 ms. The reset
        # divides one of them and moves none.
        tight = steps_by_span(BS3(reltol = 1e-15, abstol = 1e-15))
        @test all(f -> length(f) == 3 && all(h -> isapprox(h, 1e-3; atol = 1e-15), f), quiet(tight))
        @test length(tight[306]) == 4 && maximum(tight[306]) ≤ 1e-3 + 1e-15
        # Under the default tolerance a quiet span's proposal passes the bound,
        # whose count ⌈3/2⌉ = 2 is below the floor's: two steps of 1.5 ms. The run
        # starts at the estimate, a state's change of its scale: 1e-3 over a rate of 1.
        loose = steps_by_span(BS3())
        @test loose[1] ≈ [1e-3, 2e-3] atol = 1e-15
        @test all(f -> length(f) == 2 && all(h -> isapprox(h, 1.5e-3; atol = 1e-15), f), quiet(loose)[2:end])
        @test maximum(reduce(vcat, loose)) ≤ Float64(h_max)
    end
end

function adaptive_parameters()
    @testset "an absent h_min is h_max / 10^6 rounded to 1//n under a proposing method, held as if given, and nothing under a fixed-step one (§9.2, D-587)" begin
        feedback_build = build(feedback_model())
        deployed(; kw...) = Deployment(feedback_build; algorithm = BS3(), kw...)
        # The exact quotient of a binary fraction leaves `Rational{Int}`, a bound of
        # days gives a floor of 1 s, and one below 1e-13 s the finest floor there is.
        for (h_max, h_min) in ((1//100, 1//10^8), (3, 1//333_333), (Rational(0.1), 1//10^7),
                               (Rational(1/3), 1//(3 * 10^6)), (10^7, 1//1),
                               (1//10^14, 1//typemax(Int)))
            @test deployed(; h_max).h_min === h_min
        end
        implied, given = deployed(h_max = 1//100), deployed(h_max = 1//100, h_min = 1//10^8)
        @test implied == given && hash(implied) == hash(given)
        @test deployed(h_max = 1//100, h_min = 1//1000).h_min === 1//1000
        @test deployed(h_max = 1//100, algorithm = RK4()).h_min === nothing
        # With no sound bound there is no floor to derive, and the bound's fault stands
        # alone. A bound under twice the finest floor is refused as any other (D-463).
        refused(; kw...) = only(diagnostics(failure(() -> deployed(; kw...))))
        for (h_max, reason) in ((nothing, :missing), (1e-3, :inexact), (0, :range))
            d = refused(; h_max)
            @test d.parameter === :h_max && d.reason === reason
        end
        d = refused(h_max = 1//typemax(Int))
        @test d.parameter === :h_min && d.reason === :range && d.value === d.related === 1//typemax(Int)
    end

    @testset "h_min, h_max_start and attempt_budget are deployment parameters: h_min refused above half h_max and h_max_start below twice h_min or above h_max, all compared, hashed and named (§9.2, §12.7, Appendix C, D-460, D-462, D-463, D-590)" begin
        feedback_build = build(feedback_model())
        refused(; kw...) = diagnostics(failure(() -> Deployment(feedback_build; h_max = 1//100, kw...)))
        d = only(refused(algorithm = BS3(), h_min = 1e-6))
        @test d isa DeploymentInvalid && d.parameter === :h_min && d.reason === :inexact
        for bad in (0, -1//10^6, 1//0)
            d = only(refused(algorithm = BS3(), h_min = bad))
            @test d.parameter === :h_min && d.reason === :range && d.value == bad
        end
        d = only(refused(algorithm = BS3(), h_max = 1//400, h_min = 1//200))
        @test d.parameter === :h_min && d.reason === :range && d.value === 1//200 &&
              d.related === 1//400
        # A floor above half the bound is refused, the bound itself included,
        # and one at half the bound is admitted.
        d = only(refused(algorithm = BS3(), h_max = 1//400, h_min = 1//400))
        @test d.parameter === :h_min && d.reason === :range && d.value === 1//400 &&
              d.related === 1//400
        @test Deployment(feedback_build; h_max = 1//400, h_min = 1//800,
                         algorithm = BS3()).h_min === 1//800
        # The half is exact where `Rational{Int}` cannot hold it, an odd
        # numerator over a denominator past 2^62.
        odd_bound = 3 // (2^62 + 1)
        @test Deployment(feedback_build; h_max = odd_bound,
                         h_min = 1 // (2^62 + 1), algorithm = BS3()).h_min === 1 // (2^62 + 1)
        d = only(refused(algorithm = BS3(), h_max = odd_bound, h_min = 2 // (2^62 + 1)))
        @test d.parameter === :h_min && d.reason === :range && d.related === odd_bound
        # The first step's bound takes the values from twice the floor to the step bound,
        # under every method.
        for (kw, related) in (((; h_max_start = 1//99), 1//100), ((; h_min = 1//1000, h_max_start = 2//1001), 1//1000),
                              ((; h_max_start = 2//(10^8 + 1), algorithm = BS3()), 1//10^8))
            d = only(refused(; kw...))
            @test d.parameter === :h_max_start && d.reason === :range &&
                  d.value === kw.h_max_start && d.related === related
        end
        for h_max_start in (1//100, 1//500), algorithm in (RK4(), BS3())
            @test Deployment(feedback_build; h_max = 1//100, h_min = 1//1000, h_max_start,
                             algorithm).h_max_start === h_max_start
        end
        # Twice the floor is exact where `Rational{Int}` cannot hold it.
        @test Deployment(feedback_build; h_max = typemax(Int), h_min = (2^62 + 1)//3,
                         h_max_start = typemax(Int), algorithm = BS3()).h_max_start === typemax(Int)//1
        for (bad, reason) in ((1e-3, :inexact), (0, :range), (-1//1000, :range), ("1", :not_a_quantity))
            d = only(refused(algorithm = BS3(), h_max_start = bad))
            @test d.parameter === :h_max_start && d.reason === reason
        end
        @test only(refused(algorithm = BS3(), h_min = 1//150)).parameter === :h_min
        for bad in (0, 1.5, "2", true, big(2)^70)
            d = only(refused(algorithm = BS3(), h_min = 1//10^6, attempt_budget = bad))
            @test d.parameter === :attempt_budget && d.reason === :range
        end
        # A fixed-step method leaves the floor and the first step's bound unused, and
        # the values still compare.
        plain = Deployment(feedback_build; h_max = 1//100)
        @test plain.h_min === plain.h_max_start === nothing && plain.attempt_budget == 7
        for kw in ((; h_min = 1//10^6), (; h_max_start = 1//1000))
            given = Deployment(feedback_build; h_max = 1//100, kw...)
            @test given != plain && hash(given) != hash(plain)
        end
        adaptive(; kw...) = Deployment(feedback_build; h_max = 1//100, h_min = 1//10^6,
                                       algorithm = BS3(), kw...)
        @test adaptive() == adaptive() && hash(adaptive()) == hash(adaptive())
        # Absent, the first step's bound is `h_max`, held as if given.
        @test adaptive().h_max_start === 1//100
        @test adaptive() == adaptive(h_max_start = 1//100) && hash(adaptive()) == hash(adaptive(h_max_start = 1//100))
        for other in (adaptive(attempt_budget = 3), adaptive(h_min = 1//10^5), adaptive(h_max_start = 1//1000),
                      adaptive(algorithm = BS3(reltol = 1e-4)), adaptive(algorithm = BS3(abstol = 1e-9)))
            @test other != adaptive() && hash(other) != hash(adaptive())
        end
        # A token refuses a tolerance that is not positive and finite, by its own name.
        for (method, call) in ((BS3, :BS3), (DP5, :DP5))
            for (kw, argument) in (((; reltol = 0), :reltol), ((; abstol = -1e-6), :abstol),
                                   ((; reltol = Inf), :reltol))
                d = only(diagnostics(failure(() -> method(; kw...))))
                @test d isa ArgumentInvalid && d.call === call && d.argument === argument
            end
            @test [d.argument for d in diagnostics(failure(() -> method(reltol = 0, abstol = -1)))] == [:reltol, :abstol]
            @test repr(method()) == "$call(reltol = 0.001, abstol = 1.0e-6)" && proposes(method())
        end
        @test !proposes(RK4()) && !proposes(Heun())
        # Replay names what differs: a tolerance by its field, another method
        # whole, the floor and the budget by name.
        recorded = adaptive_sim(BS3(reltol = 1e-6, abstol = 1e-9))
        init!(recorded, set(u = (ref = 0.7,)))
        step!(recorded; t_until = 1/4)
        trc = trace(recorded)
        mismatch(; kw...) = diagnostics(failure(() -> _compile_feed(
            Simulation(seam_rig(); merge((; h_max = 1//8, Δt_base = 1//32, h_min = 1//2^20, h_max_start = 1//8,
                                          algorithm = BS3(reltol = 1e-6, abstol = 1e-9)), kw)...),
            trc)))
        d = only(mismatch(algorithm = BS3(reltol = 1e-5, abstol = 1e-9)))
        @test d isa CheckpointMismatch && d.what === :deployment &&
              d.name === Symbol("algorithm.reltol") && d.expected == 1e-6 && d.found == 1e-5
        @test Set(d.name for d in mismatch(algorithm = BS3())) ==
              Set([Symbol("algorithm.reltol"), Symbol("algorithm.abstol")])
        d = only(mismatch(algorithm = RK4()))
        @test d.name === :algorithm && d.found == RK4()
        d = only(mismatch(h_min = 1//2^10))
        @test d.name === :h_min && d.expected === 1//2^20 && d.found === 1//2^10
        d = only(mismatch(h_max_start = 1//16))
        @test d.name === :h_max_start && d.expected === 1//8 && d.found === 1//16
        d = only(mismatch(attempt_budget = 3))
        @test d.name === :attempt_budget && d.expected == 7 && d.found == 3
    end

    @testset "a floor finer than the clock resolves limits no run, and only a step that short is refused (§10.2, §10.5, D-460, D-572)" begin
        # A floor of 1 ns under steps of milliseconds, from an origin whose clock
        # moves in steps of 0.24 µs. The model reads no time, so the run takes the
        # states of the same steps from 0, to the clock's round-off.
        rig = Group((; loop = feedback_model(), a = TickCounter()); input_wires = ("ref" => "loop/ref",),
                    sample_times = (; a = Absolute(1//100)))
        point, unix = set(u = (ref = 0.7,)), 1.7980000001e9
        adaptive(; kw...) = Model(rig; h_max = 1//100, h_min = 1//10^9, algorithm = BS3(; kw...))
        model, near = adaptive(), adaptive()
        init!(model, point; t0 = unix)
        init!(near, point)
        t = Float64(big(Rational{Int}(unix)) + 2)
        step_to!(near, 2.0)
        hooks = ClockHooks(model)
        step_to!(model, t, hooks)
        @test issorted(hooks.clocks; lt = ≤) && last(hooks.clocks) === t
        @test model.executor.xbuf ≈ near.executor.xbuf rtol = 1e-5
        @test checkpoint(model).t === t
        # A floor past what the clock resolves at 1e-17 s runs from 0 too.
        finest = Model(rig; h_max = 1//100, h_min = 1//10^17, algorithm = BS3())
        init!(finest, point)
        step_to!(finest, 0.1)
        @test finest.executor.clock.t === 0.1
        # A tolerance that asks for steps the clock cannot resolve is refused at the
        # first of them, no boundary having repeated a clock.
        tight = adaptive(reltol = 1e-14, abstol = 1e-20)
        init!(tight, point; t0 = unix)
        clocks = Float64[tight.executor.clock.t]
        err = failure(() -> step_to!(tight, unix + 1, ClockHooks(tight, clocks)))
        @test err isa StepError{ClockLimit} && err.cause.reason === :resolution
        @test err.cause.t === last(clocks) && Float64(err.cause.instant) === last(clocks) &&
              err.cause.instant > last(clocks)
        @test issorted(clocks; lt = ≤) && !tight.consistent
    end

    @testset "show(deployment) prints the floor, the first step's bound and the attempt budget (§9.2, D-460, D-578, D-590)" begin
        deployment = Deployment(build(feedback_model()); h_max = 1//400, h_min = 1//10^5,
                                h_max_start = 1//1000, algorithm = BS3())
        text = sprint(show, MIME"text/plain"(), deployment)
        @test startswith(text, "Deployment: BS3(reltol = 0.001, abstol = 1.0e-6), " *
                               "h_max = 1//400, h_min = 1//100000, h_max_start = 1//1000, attempt_budget = 7; " *
                               "firing_budget = 4, localization_reltol = 1.0e-6, " *
                               "localization_budget = 8\n  build: ")
        @test sprint(show, deployment) == "Deployment(BS3(reltol = 0.001, abstol = 1.0e-6), " *
                                          "h_max = 1//400, h_min = 1//100000, h_max_start = 1//1000)"
    end
end

function test_adaptive()
    adaptive_accuracy()
    adaptive_controller()
    adaptive_steps_and_events()
    adaptive_floor_and_budget()
    adaptive_duals_and_restores()
    adaptive_shaping()
    adaptive_parameters()
    test_first_step()
    test_dormand_prince()
end

function test_first_step()
    # The estimate as a run's first step makes it, its probe reaching `reach`.
    function estimate!(model, reach, h_limit)
        _evaluate_start!(model, false, :start)
        start!(model.stepper, model.executor, reach, h_limit)
    end
    # The proposal that a method starts `f` from `x₀` with.
    function started(f, x₀, algorithm; reach = 1e-3, h_limit = 1e3, t0 = 0)
        model = Model(single(Flow(f, x₀)); h_max = 1000, algorithm)
        init!(model; t0)
        estimate!(model, reach, h_limit)
        propose(model.stepper)
    end
    methods = ((BS3(reltol = 1e-3, abstol = 1e-6), 3), (DP5(reltol = 1e-3, abstol = 1e-6), 5))

    @testset "a run's first proposal is Hairer's estimate, in literals at both orders: from the change of the derivative over a probe, from the derivative alone, or from the state's scale (§10.2, D-590)" begin
        for (algorithm, order) in methods
            root(slope) = (0.01 / slope)^(1 / order)
            # ẋ = −50x² from 1 changes the state by 1 % over 0.01 / 50 = 2e-4 s, inside the
            # reach. The rate there is −50 · 0.99², so the derivative changes by 4975 a second.
            square(t, x) = -50 * x^2
            @test started(square, 1.0, algorithm) ≈ root(4975 / (1e-6 + 1e-3)) rtol = 1e-9
            # Within a reach of 1e-4 s it goes to 0.995, and changes by 4987.5 a second.
            @test started(square, 1.0, algorithm; reach = 1e-4) ≈ root(4987.5 / (1e-6 + 1e-3)) rtol = 1e-9
            # From rest only the time moves it, by 3t² over the whole reach.
            @test started((t, x) -> 3t^2, 0.0, algorithm) ≈ root(3e-3 / 1e-6) rtol = 1e-9
            # A constant derivative counts alone, over the scale of the state.
            @test started((t, x) -> 5.0, 1.0, algorithm) ≈ root(5 / (1e-6 + 1e-3)) rtol = 1e-9
            @test started((t, x) -> 1.0, 1e6, algorithm) ≈ root(1 / (1e-6 + 1e3)) rtol = 1e-9
            # From zero the least scale is 1e-6 / 1e-3, and at a rate of 1 the state changes
            # by no more than it, where the root would give 2.2 ms or 25 ms.
            @test started((t, x) -> 1.0, 0.0, algorithm) ≈ 1e-3 rtol = 1e-9
            # The scale of a negative state is its size, and a derivative that falls counts as
            # one that rises, by the same 3t² here.
            @test started((t, x) -> 5.0, -1.0, algorithm) ≈ root(5 / (1e-6 + 1e-3)) rtol = 1e-9
            @test started((t, x) -> -3t^2, 0.0, algorithm) ≈ root(3e-3 / 1e-6) rtol = 1e-9
            # With no derivative at either point there is no estimate but the limit, which
            # also holds down one that is longer.
            @test started((t, x) -> 0.0, 1.0, algorithm) === 1e3
            @test started(square, 1.0, algorithm; h_limit = 1e-5) === 1e-5
        end
        # The largest over the state decides, whichever state holds it. One moves at 50
        # over a scale of 1, and the other, at rest, is driven at 1e4 a second.
        for (algorithm, order) in methods, order_of_states in ((:a, :b), (:b, :a))
            flows = (; a = Flow((t, x) -> 50.0, 1.0), b = Flow((t, x) -> 1e4 * t, 1.0))
            model = Model(Group(flows[order_of_states]); h_max = 1000, algorithm)
            init!(model)
            estimate!(model, 1e-3, 1e3)
            @test propose(model.stepper) ≈ min(1 / 50, (0.01 * (1e-6 + 1e-3) / 1e4)^(1 / order)) rtol = 1e-9
        end
        # Kepler's start has a scale of 1e-3 for a speed at zero, and an acceleration of 25.
        for algorithm in (BS3(reltol = 1e-6, abstol = 1e-9), DP5(reltol = 1e-6, abstol = 1e-9))
            sim = Simulation(single(Kepler()); h_max = 2, h_min = 1//2^40, algorithm = Watched(algorithm))
            init!(sim)
            @test_logs min_level = Base.CoreLogging.Warn run!(sim; t_end = 2.0)
            attempts = sim.model.stepper.attempts
            @test attempts[1][2] ≈ 1e-3 / 25 rtol = 1e-12
            @test attempts[1][1] === 0.0 && attempts[1][3] && writer_status(latest(sim), "loop").totals.step_floor == 0
        end
    end

    @testset "a derivative that is not finite leaves an estimate: the floor where the start's is not, and the bound of the start's alone where the probe's is not (§10.2, §13.4, D-590)" begin
        for (algorithm, order) in methods
            @test started((t, x) -> NaN, 1.0, algorithm) === started((t, x) -> Inf, 1.0, algorithm) === 0.0
            # 0.8 · reltol^(1/order) of the scale, over the rate, or the limit with no rate.
            @test started((t, x) -> t > 0 ? NaN : -50.0, 1.0, algorithm) ≈ 0.8 * 1e-3^(1 / order) / 50 rtol = 1e-12
            @test started((t, x) -> t > 0 ? Inf : 0.0, 1.0, algorithm) === 1e3
        end
        # A rate past `Float64` is no estimate either.
        @test started((t, x) -> 1e308, 0.0, BS3()) === 0.0
        # The one attempt is the floor's, whose acceptance throws.
        model = Model(Group((; e = Expo(NaN))); h_max = 1, h_min = 1//1000, algorithm = Watched())
        init!(model)
        err = failure(() -> step!(model))
        @test err isa StepError{NonfiniteState} && err.cause.path == "e"
        @test only(model.stepper.attempts)[2:3] == (0.001, false) && !isnan(propose(model.stepper))
    end

    @testset "the estimate evaluates twice, from the state and the clock of the step's start, which it puts back, and allocates nothing at Float64 and at ServiceDual (§9.8, §10.2, D-590)" begin
        for T in (Float64, ServiceDual), algorithm in (BS3(), DP5())
            model = Model(seam_rig(), T; h_max = 1//8, Δt_base = 1//32, h_min = 1//2^20, algorithm)
            init!(model, set(u = (ref = T(0.7),)); t0 = 1)
            (; executor, stepper) = model
            before = copy(executor.xbuf)
            _evaluate_start!(model, false, :start)
            _start_stepper!(model, executor.clock.t + 1//32, Inf)
            @test executor.xbuf == before == first(start_point(stepper)) && executor.clock.t === T(1)
            @test executor.cursor.phase === :start && executor.cursor.index == 2
            h = propose(stepper)
            reset_stepper!(stepper)
            @test allocated_bytes(_evaluate_start!, model, false, :start) == 0
            @test allocated_bytes(_start_stepper!, model, executor.clock.t + 1//32, Inf) == 0
            @test propose(stepper) === h && isfinite(h)
            # The whole first step, the estimate included.
            init!(model, set(u = (ref = T(0.7),)))
            step!(model)
            reset_stepper!(stepper)
            @test allocated_bytes(step!, model) == 0
        end
    end

    @testset "a substep evaluates its start once, whatever its rejections, a run's first step evaluates its probe besides, and each attempt finds the state buffer and the clock at the start (§10.2, §10.3, D-447, D-452, D-590, D-604)" begin
        for (method, n_stages) in ((BS3, 4), (DP5, 7), (Rodas5P, 8))
            counter = SweepCounter()
            # `f` starts at a rate of 1, so the probe moves it.
            rig = Group((; f = Flow((t, x) -> cos(5t) - x, 0.0), k = kicked_rig(kick = 1.0), n = counter))
            model = Model(rig; Δt_base = 1//100, h_max = 1//100, algorithm = Watched(method()))
            init!(model)
            (; executor, stepper) = model
            records = map(1:300) do step
                t, x = executor.clock.t, copy(executor.xbuf)
                observe!(counter, model); empty!(stepper.attempts); empty!(stepper.found)
                run_step!(model, NoHooks(), Inf, step > 1)
                (; t, x, evaluations = copy(counter.evaluations), found = copy(stepper.found),
                   clocks = first.(stepper.attempts))
            end
            retried = [length(record.clocks) for record in records]
            @test count(>(1), retried) > 5
            @test all(record -> all(==(record.t), record.clocks) && all(==(record.x), record.found), records)
            @test [e.phase for e in first(records).evaluations[1:3]] == [:start, :start, :integrate]
            @test [length(record.evaluations) for record in records] ==
                  [1 + (step == 1) + (n_stages - 1) * n for (step, n) in enumerate(retried)]
            @test all(record -> count(e -> e.t == record.t, record.evaluations) == 1, records)
            # Only a start over a fresh table goes without its sweep.
            @test all(enumerate(records)) do (step, record)
                [e.sweeps for e in record.evaluations] == [step == 1; ones(Int, length(record.evaluations) - 1)]
            end
        end
    end

    @testset "the start's derivative reads the start's table and not the probe's (§10.3, D-447, D-590, D-604)" begin
        # The lag's derivative at the start is its input, which it reads off the table.
        # The probe leaves there the input a floor of 1/20 s ahead.
        rig = Group((; f = Flow((t, x) -> 1.0, 2.0), lag = FirstOrderLag(τ = 1.0)); local_wires = ("f/y" => "lag/u",))
        model = Model(rig; h_max = 1, h_min = 1//20, algorithm = BS3())
        init!(model)
        step!(model)
        @test last(start_point(model.stepper)) == [1.0, 2.0]
    end

    @testset "the estimate looks no farther than h_min, or the clock's next float where that is farther, the next due instant and the run's next instant, and one within 4 ulps cuts no probe (§10.2, D-579, D-590)" begin
        clocks = Float64[]
        flow = Flow((t, x) -> (push!(clocks, t); 0.0), 1.0)
        # The clock of the last evaluation before the first attempt's.
        function probed(rig, land_at; t0 = 0, h_min = 1//100)
            model = Model(rig; h_max = 1, h_min, algorithm = BS3())
            init!(model; t0)
            empty!(clocks)
            step!(model; land_at)
            clocks[2]
        end
        free = Group((; f = flow))
        ticked = Group((; f = flow, a = TickCounter()); sample_times = (; a = Absolute(1//400)))
        @test probed(free, Inf) === 0.01
        @test probed(ticked, Inf) === 1/400
        @test probed(free, 0.004) === 0.004 && probed(ticked, 0.001) === 0.001
        # Behind the clock, or within 4 ulps of either end of the probe.
        for land_at in (-1.0, 1.0, nextfloat(1.0, 4), prevfloat(1.01, 4))
            @test probed(free, land_at; t0 = 1) === 1.01
        end
        @test probed(free, nextfloat(1.0, 5); t0 = 1) === nextfloat(1.0, 5)
        # At a Unix time a floor of 1e-7 s is below half an ulp of the clock, and a probe
        # that short would read a start at rest as no drive at all. It goes one ulp.
        @test probed(free, Inf; t0 = 1798000000, h_min = 1//10^7) === nextfloat(1.798e9)
        for (algorithm, order) in methods
            driven = single(Flow((t, x) -> 1e3 * (t - 1798000000), 0.0))
            model = Model(driven; h_max = 1//10, algorithm = Watched(algorithm))
            init!(model; t0 = 1798000000)
            step!(model)
            @test Float64(model.deployment.h_min) < eps(1.798e9) / 2
            @test model.stepper.attempts[1][2] ≈ (0.01 * 1e-6 / 1e3)^(1 / order) rtol = 1e-9
        end
        # So data that end with the run are never asked for past their end.
        recorded(t, x) = t ≤ 1/2^20 ? 1.0 : error("past the end of the data")
        for algorithm in (BS3(), DP5())
            sim = Simulation(single(Flow(recorded, 1.0)); h_max = 100, algorithm)
            init!(sim)
            run!(sim; t_end = 1/2^20)
            @test latest(sim).t === 1/2^20
        end
    end

    @testset "a throw in the probe is framed as the starting estimate's, at the probe's clock (§13.4, D-590)" begin
        # The probe goes 1e-5 s ahead, a hundredth of the least scale at a rate of 1.
        for (t_trip, index, t) in ((0.0, 1, 0.0), (5e-6, 2, 1e-5))
            sim = Simulation(fed(Tripwire(t_trip), "arm"); h_max = 1, h_min = 1//1000, algorithm = BS3())
            init!(sim, set(u = (in = false,)))
            stage!(sim, "in" => true)
            err = failure(() -> step!(sim))
            @test err isa StepError{Tripped} && err.host === :loop
            @test err.cursor == CursorFrame("c", :x_deriv, :start, index)
            @test err.t_entry === 0.0 && isapprox(err.t, t; rtol = 1e-12)
            @test occursin("in `c` x_deriv, starting estimate, evaluation $index ", sprint(showerror, err))
        end
    end

    @testset "a start that a long h_max made unsafe runs: a state near its domain's edge, a drive from rest, and one whose every stage met a zero (§10.2, D-590)" begin
        for method in (BS3, DP5)
            # ẋ = 0.2 − √x empties toward 0.04 from 1, and an attempt of 10 s leaves the domain.
            sim = Simulation(single(Flow((t, x) -> 0.2 - sqrt(x), 1.0)); h_max = 10, algorithm = method())
            init!(sim)
            run!(sim; t_end = 10.0)
            @test 0.0 < series(sim, reads()).t[2] < 1.0
            @test 0.03 < state(sim, "c") < 0.05
            # A lag at rest under sin 3t. No attempt is rejected on so smooth a start.
            lag = Group((; src = Source(t -> sin(3t)), lag = FirstOrderLag(τ = 0.3)); local_wires = ("src/y" => "lag/u",))
            sim = Simulation(lag; h_max = 10, algorithm = Watched(method()))
            init!(sim)
            step!(sim)
            @test only(sim.model.stepper.attempts)[3]
        end
        # ẋ = sin²(4πt) is zero at every stage of a 1 s step of `BS3`.
        sim = Simulation(single(Flow((t, x) -> sinpi(4t)^2, 0.0)); h_max = 1, algorithm = BS3())
        init!(sim)
        run!(sim; t_end = 10.0)
        @test state(sim, "c") ≈ 5.0 atol = 0.01
    end

    @testset "h_max_start bounds the first step after init! and no later one: a tick, an event, an overlay and a restore do not bring it back, and the floor's count before a due instant lengthens no first step past it (§9.2, §10.2, D-460, D-590)" begin
        # At rest the estimate asks for all it may have, and each step then grows tenfold.
        quiet(rig = single(Flow((t, x) -> 0.0, 1.0)); kw...) =
            Simulation(rig; h_max = 1, h_max_start = 1//1000, algorithm = BS3(), kw...)
        lengths(sim) = diff(series(sim, reads()).t)
        sim = quiet()
        init!(sim)
        step!(sim; steps = 5)
        @test lengths(sim) ≈ [0.001, 0.01, 0.1, 1.0, 1.0] rtol = 1e-12
        # Neither door is a start, and `init!` is.
        cp = checkpoint(sim)
        overlay!(sim)
        step!(sim)
        @test lengths(sim) ≈ [1.0] rtol = 1e-12
        other = quiet()
        restore!(other, cp)
        step!(other)
        @test lengths(other) ≈ [1.0] rtol = 1e-12
        init!(sim)
        step!(sim)
        @test lengths(sim) == [0.001]
        # Nor is a tick, after which a step goes on from the last one's length, nor an event.
        ticked = quiet(Group((; f = Flow((t, x) -> 0.0, 1.0), a = TickCounter()); sample_times = (; a = Absolute(2))))
        init!(ticked)
        run!(ticked; t_end = 4.0)
        times = series(ticked, reads()).t
        @test lengths(ticked)[1] == 0.001 && lengths(ticked)[findfirst(==(2.0), times)] == 1.0
        reset = quiet(single(Recharger()); h_max = 1//4)
        init!(reset)
        run!(reset; t_end = 1.5)
        @test modes(reset, "c").count == 1 && count(≤(0.001), lengths(reset)) == 1
        # The backend carries the bound itself, so a step cut far below it does not free
        # the next: at 0.0001 s the controller proposes ten times that.
        cut = quiet()
        init!(cut; land_at = 0.0001)
        step!(cut; steps = 2)
        @test lengths(cut) ≈ [0.0001, 0.001] rtol = 1e-12
        # Before a tick, the least bound admitted holds under a floor of 0.01 s. At rest the
        # estimate is the bound. At 1e6 a second it is below the floor, which sets the count.
        for distance in (1//200, 3//200, 1999//10^5, 1//50, 2001//10^5, 1//40, 2999//10^5, 3//100, 3001//10^5, 4999//10^5),
            (rate, step_count) in ((0.0, cld(distance, 1//50)), (1e6, max(1, fld(distance, 1//100))))

            floored = quiet(Group((; f = Flow((t, x) -> rate, 1.0), a = TickCounter()); sample_times = (; a = Absolute(distance)));
                            h_min = 1//100, h_max_start = 1//50)
            init!(floored)
            step!(floored)
            first_length = only(lengths(floored))
            @test first_length ≤ 0.02
            @test first_length ≈ distance / step_count rtol = 1e-12
        end
        # A model with no continuous state starts with a step of `h_max` (D-578).
        stateless = quiet(Group((; s = Step(; t_step = 10.0))))
        init!(stateless)
        step!(stateless)
        @test lengths(stateless) == [1.0]
    end

    @testset "a run from boundary zero starts alike however it is opened: from its checkpoint, a replay, under a `Dual`, and cut anywhere (§2.4, §12.6, §12.7, §14.10, D-274, D-579, D-590)" begin
        for method in (BS3, DP5, Rodas5P), kw in ((;), (; h_max_start = 1//500))
            deployed(; algorithm = Watched(method())) =
                Simulation(feedback_model(); h_max = 10, algorithm, kw...)
            sim = deployed()
            init!(sim, set(u = (ref = 0.7,)))
            cp = checkpoint(sim)
            @test cp.state.stepper === (Inf, 0.0)
            run!(sim; t_end = 3.0)
            cells, attempts = logged_cells(sim), sim.model.stepper.attempts
            @test attempts[1][2] < (isempty(kw) ? 10.0 : 1/500 + eps())
            resumed, replayed = deployed(), deployed()
            restore!(resumed, cp)
            run!(resumed; t_end = 3.0)
            replay!(replayed, trace(sim))
            run!(replayed)
            for again in (resumed, replayed)
                @test again.model.stepper.attempts == attempts && same_snapshots(logged_cells(again), cells)
            end
            # A stopped run is a prefix up to the first step cut, its last one here,
            # however early it stops.
            for t_end in (1e-7, 1e-6, 5e-6, 1e-5, 1e-3, 0.02, 1.0)
                stopped = deployed()
                init!(stopped, set(u = (ref = 0.7,)))
                run!(stopped; t_end)
                part = logged_cells(stopped)
                n = length(part.t) - 1
                @test latest(stopped).t === t_end && same_snapshots(retained_part(part, 1:n), retained_part(cells, 1:n))
            end
            clocks = map((Float64, D8)) do T
                model = Model(feedback_model(), T; h_max = 10, algorithm = method(), kw...)
                init!(model, set(u = (ref = T === Float64 ? 0.7 : D8(0.7, ForwardDiff.Partials(ntuple(i -> 1e3 * i, 8))),)))
                hooks = ClockHooks(model)
                step_to!(model, 1.0, hooks)
                hooks.clocks
            end
            @test clocks[1] == clocks[2]
        end
    end
end

function test_dormand_prince()
    @testset "`DP5` is of order 5 on a nonlinear flow that reads the time (§10.2, D-589)" begin
        # Tolerances no error reaches, and a tick at each step's end, as for `BS3`.
        function stepped_error(h)
            sim = Simulation(Group((; w = Wave(), a = TickCounter()); sample_times = (; a = Absolute(h)));
                             h_max = h, algorithm = DP5(reltol = 1e6, abstol = 1e6))
            init!(sim)
            run!(sim; t_end = 3.0)
            @test length(series(sim, reads()).t) == 3 / h + 1
            abs(state(sim, "w") - wave_exact(3.0))
        end
        errs = [stepped_error(h) for h in (1//5, 1//10, 1//20, 1//40)]
        @test all(o -> abs(o - 5) < 0.25, [log2(errs[i] / errs[i+1]) for i in 1:3])
    end

    @testset "a `DP5` attempt's end, its error estimate and the controller's three factors are the tableau's and the method's, in literals (§10.2, D-589)" begin
        # One attempt over 1/2 s from the start, its stages written from the
        # tableau's literals, at a tolerance that sets the scaled error.
        h, x0, f = 0.5, 0.5, wave_flow
        k1 = f(0.0, x0)
        k2 = f(h / 5, x0 + h * k1 / 5)
        k3 = f(3h / 10, x0 + h * (3 / 40 * k1 + 9 / 40 * k2))
        k4 = f(4h / 5, x0 + h * (44 / 45 * k1 - 56 / 15 * k2 + 32 / 9 * k3))
        k5 = f(8h / 9, x0 + h * (19372 / 6561 * k1 - 25360 / 2187 * k2 + 64448 / 6561 * k3 - 212 / 729 * k4))
        k6 = f(h, x0 + h * (9017 / 3168 * k1 - 355 / 33 * k2 + 46732 / 5247 * k3 + 49 / 176 * k4 - 5103 / 18656 * k5))
        x1 = x0 + h * (35 / 384 * k1 + 500 / 1113 * k3 + 125 / 192 * k4 - 2187 / 6784 * k5 + 11 / 84 * k6)
        k7 = f(h, x1)
        estimate = h * (71 / 57600 * k1 - 71 / 16695 * k3 + 71 / 1920 * k4 - 17253 / 339200 * k5 +
                        22 / 525 * k6 - 1 / 40 * k7)
        # Rejected, accepted with no history, and accepted after an error of 0.3.
        for (scaled_error, memory, factor) in ((1.5, 0.0, 0.9 * 1.5^(-1/5)), (0.5, 0.0, 0.9 * 0.5^(-1/5)),
                                               (0.5, 0.3, 0.9 * 0.5^(-0.17) * 0.3^0.04))
            model = Model(Group((; w = Wave())); h_max = 1,
                          algorithm = DP5(reltol = abs(estimate) / (scaled_error * x1), abstol = 1e-300))
            init!(model)
            stepper = model.stepper
            restore_stepper!(stepper, (h, memory))
            @test first_attempt!(model, h) == (scaled_error < 1)
            @test end_point(stepper)[1] ≈ x1 rtol = 1e-14
            @test stepper.control.proposal ≈ h * factor rtol = 1e-8
        end
    end

    @testset "`DP5`'s dense output is of fourth order, its error inside a step falling as h⁵ (§10.4, D-534, D-589)" begin
        function widest_error(h)
            model = Model(Group((; w = Wave())); h_max = 1, algorithm = DP5(reltol = 1e6, abstol = 1e6))
            init!(model)
            first_attempt!(model, h)
            x̂, ẋ₁ = [0.0], [wave_flow(h, end_point(model.stepper)[1])]
            maximum(0.1:0.1:0.9) do θ
                dense!(model.stepper, x̂, ẋ₁, θ, h)
                abs(x̂[1] - wave_exact(θ * h))
            end
        end
        errs = [widest_error(h) for h in (1/4, 1/8, 1/16)]
        @test all(o -> abs(o - 5) < 0.25, [log2(errs[i] / errs[i+1]) for i in 1:2])
    end

    @testset "a localized event under `DP5` lands on its crossing within 2e-8 s (§10.4, D-582, D-589)" begin
        # The cubic Hermite alone misses these crossings by 1.6e-7 s or more.
        for level in (0.6, 2/3, 0.75)
            sim = Simulation(Group((; src = Wave(), s = Stamper(level)); local_wires = ("src/y" => "s/sig",));
                             h_max = 1, localization_abstol = 1e-12, algorithm = DP5(reltol = 1e-9, abstol = 1e-9))
            init!(sim)
            run!(sim; t_end = 1.0)
            @test modes(sim, "s").count == 1
            @test modes(sim, "s").t_fired ≈ asin(2 - 1 / level) atol = 2e-8
        end
    end

    @testset "a `DP5` run with localized events, restored from a checkpoint and replayed, publishes the original's snapshots bit for bit (§10.4, §12.6, §12.7, D-452, D-589)" begin
        # The state recharges to its reset every ln 2.5 = 0.92 s. The checkpoint lies
        # past the first reset, with a history, and two more follow it.
        method = DP5(reltol = 1e-6, abstol = 1e-9)
        recharged(algorithm) = Simulation(single(Recharger()); h_max = 1//4, algorithm)
        original, bare = recharged(Watched(method)), recharged(method)
        init!(original)
        step!(original; t_until = 1.0)
        cp = checkpoint(original)
        @test modes(original, "c").count == 1 && cp.state.stepper[2] > 0
        step!(original; t_until = 3.0)
        @test modes(original, "c").count == 3
        cells = logged_cells(original)
        # The record changes nothing, so the method's own dense output placed each reset.
        init!(bare)
        step!(bare; t_until = 3.0)
        @test same_snapshots(logged_cells(bare), cells)
        resumed = recharged(Watched(method))
        restore!(resumed, cp)
        step!(resumed; t_until = 3.0)
        from_cp = retained_part(cells, cells.boundary .≥ first(series(resumed, reads()).boundary))
        @test same_snapshots(logged_cells(resumed), from_cp)
        replayed = recharged(Watched(method))
        replay!(replayed, trace(original))
        run!(replayed)
        @test same_snapshots(logged_cells(replayed), cells)
    end
end
