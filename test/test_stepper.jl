# --- the stepper seam (§10.2, increment 8) --------------------------------------
# Interchangeability is the claim under test: the loop, the localization
# machinery and the deployment surface are method-blind, and the two backends
# differ exactly where their orders say they must.

# The bouncer beside a stop request that never holds: one honoured requester,
# scanned at every publication.
requested_bouncer() = Group((; b = Bouncer(1.0, 0.07), r = requested(false, "never")))

# A backend that rejects on a schedule (§10.2, D-452): Heun's method through the
# seam's protocol, proposing a standing length `h`. It rejects the attempts whose
# ordinals over the run `rejected` lists, and every `every`-th one, and proposes
# `factor` times a rejected length for the retry; after an acceptance it proposes
# `h` again. Its stages write the state buffer and the clock, so a rejection
# leaves real scratch for the Model to discard, and under `poison` it fills a
# rejected trial with `NaN`. It fills the accepted trial of attempt `spoil` with
# `Inf`. It carries its proposal and its attempt count
# across an advance's end, so a restore that dropped them would move the schedule.
# It counts the substeps opened.
# Under `record` it keeps the clock and the state buffer each attempt found, each
# accepted length, and the attempt count at which each discontinuity notice
# arrived, and it throws past 10 000 attempts, so a loop that never ends fails
# its test where it would fill the memory.
struct Scheduled{N} <: AbstractAlgorithm
    h::Float64
    rejected::NTuple{N,Int}
    every::Int
    factor::Float64
    poison::Bool
    spoil::Int
    record::Bool
end
Scheduled(h; rejected = (), every = 0, factor = 1.0, poison = false, spoil = 0, record = true) =
    Scheduled(h, rejected, every, factor, poison, spoil, record)

mutable struct ScheduledStepper{T,N} <: AbstractStepper
    const algorithm::Scheduled{N}
    const x₀::Vector{T}
    const k₁::Vector{T}
    const k₂::Vector{T}
    const xnext::Vector{T}
    proposal::Float64
    attempts::Int
    openings::Int
    const starts::Vector{Tuple{Float64,Vector{T}}}
    const lengths::Vector{Float64}
    const notices::Vector{Int}
end
bind_stepper(algorithm::Scheduled{N}, ::Deployment, (; xbuf)::Executor{T}) where {T,N} =
    ScheduledStepper{T,N}(algorithm, zero(xbuf), zero(xbuf), zero(xbuf), zero(xbuf),
                          algorithm.h, 0, 0,
                        Tuple{Float64,Vector{T}}[], Float64[], Int[])
propose(stepper::ScheduledStepper) = stepper.proposal
function open_substep!(stepper::ScheduledStepper, (; executor)::Model)
    stepper.openings += 1
    copyto!(stepper.x₀, executor.xbuf); copyto!(stepper.k₁, executor.ẋbuf)
    nothing
end
# It estimates nothing, so an infinite proposal stands.
start!(::ScheduledStepper, ::Model, reach, h_limit) = nothing
discontinuity!(stepper::ScheduledStepper) =
    (stepper.algorithm.record && push!(stepper.notices, stepper.attempts); nothing)
start_point(stepper::ScheduledStepper) = (stepper.x₀, stepper.k₁)
end_point(stepper::ScheduledStepper) = stepper.xnext
proposes(::Scheduled) = true
checkpoint_stepper(stepper::ScheduledStepper) = (stepper.proposal, stepper.attempts)
restore_stepper!(stepper::ScheduledStepper, (proposal, attempts)::Tuple{Float64,Int}) =
    (stepper.proposal = proposal; stepper.attempts = attempts; nothing)
reset_stepper!(stepper::ScheduledStepper) =
    (stepper.proposal = stepper.algorithm.h; stepper.attempts = 0; nothing)
function attempt!(stepper::ScheduledStepper, model::Model, h, ::Int)
    executor, algorithm = model.executor, stepper.algorithm
    x, ẋ, (; x₀, k₁, k₂) = executor.xbuf, executor.ẋbuf, stepper
    t = executor.clock.t
    ordinal = (stepper.attempts += 1)
    algorithm.record && ordinal > 10_000 && error("the scheduled stub ran past 10 000 attempts")
    algorithm.record && push!(stepper.starts, (ForwardDiff.value(t), copy(x)))
    x .= x₀ .+ h .* k₁; executor.clock.t = t + h
    evaluate!(model); copyto!(k₂, ẋ)
    stepper.xnext .= x₀ .+ (h / 2) .* (k₁ .+ k₂)
    if ordinal in algorithm.rejected || (algorithm.every > 0 && ordinal % algorithm.every == 0)
        algorithm.poison && fill!(stepper.xnext, NaN)
        stepper.proposal = algorithm.factor * ForwardDiff.value(h)
        return false
    end
    ordinal == algorithm.spoil && fill!(stepper.xnext, Inf)
    algorithm.record && push!(stepper.lengths, ForwardDiff.value(h))
    stepper.proposal = algorithm.h
    true
end

# A backend that counts its bindings: Heun's stepper, bound through a token that
# keeps the count, so that a service's scratch that bound one would show.
struct Tallied <: AbstractAlgorithm
    binds::Base.RefValue{Int}
end
bind_stepper(algorithm::Tallied, deployment::Deployment, executor::Executor) =
    (algorithm.binds[] += 1; bind_stepper(Heun(), deployment, executor))
proposes(::Tallied) = false

# A backend that records what `dense!` is handed: the wrapped method, every call
# forwarded. Each `dense!` call keeps `θ` and copies of `ẋ₁` and of the end
# point before it delegates. Under `alternate` the wrapper returns copies of the
# inner pair and trial, three sets used in turn, so `start_point` and `end_point`
# return other vectors after each `open_substep!`, `start!` and `attempt!`. It spoils
# the set it leaves, and an attempt throws where it does not find the start in the
# state buffer, so a vector read across a call shows.
struct Recorded{A} <: AbstractAlgorithm
    inner::A
    alternate::Bool
end
mutable struct RecordedStepper{T,S} <: AbstractStepper
    const inner::S
    const alternate::Bool
    const copies::NTuple{3,NTuple{3,Vector{T}}}    # (xₙ, ẋₙ, xₙ₊₁), a set a call
    turn::Int
    const calls::Vector{Tuple{Float64,Vector{T},Vector{T}}}   # (θ, ẋ₁, x₁)
end
function bind_stepper(algorithm::Recorded, deployment::Deployment, executor::Executor{T}) where {T}
    inner = bind_stepper(algorithm.inner, deployment, executor)
    RecordedStepper{T,typeof(inner)}(inner, algorithm.alternate,
                                     ntuple(_ -> ntuple(_ -> zero(executor.xbuf), 3), 3), 1,
                                     Tuple{Float64,Vector{T},Vector{T}}[])
end
proposes(algorithm::Recorded) = proposes(algorithm.inner)
propose(stepper::RecordedStepper) = propose(stepper.inner)
checkpoint_stepper(stepper::RecordedStepper) = checkpoint_stepper(stepper.inner)
restore_stepper!(stepper::RecordedStepper, carried) = restore_stepper!(stepper.inner, carried)
reset_stepper!(stepper::RecordedStepper) = reset_stepper!(stepper.inner)
discontinuity!(stepper::RecordedStepper) = discontinuity!(stepper.inner)
open_substep!(stepper::RecordedStepper, model::Model) =
    (open_substep!(stepper.inner, model); _alternate!(stepper))
start!(stepper::RecordedStepper, model::Model, reach, h_limit) =
    (start!(stepper.inner, model, reach, h_limit); _alternate!(stepper))
function attempt!(stepper::RecordedStepper, model::Model, h, n_attempts::Int)
    model.executor.xbuf == first(start_point(stepper.inner)) || error("the attempt found another state than the start")
    accepted = attempt!(stepper.inner, model, h, n_attempts)
    _alternate!(stepper)
    accepted
end
function _alternate!(stepper::RecordedStepper)
    if stepper.alternate
        foreach(left -> fill!(left, NaN), stepper.copies[stepper.turn])
        stepper.turn = mod1(stepper.turn + 1, 3)
        (x₀, ẋ₀, x₁) = stepper.copies[stepper.turn]
        copyto!(x₀, first(start_point(stepper.inner)))
        copyto!(ẋ₀, last(start_point(stepper.inner)))
        copyto!(x₁, end_point(stepper.inner))
    end
    nothing
end
start_point(stepper::RecordedStepper) =
    stepper.alternate ? stepper.copies[stepper.turn][1:2] : start_point(stepper.inner)
end_point(stepper::RecordedStepper) =
    stepper.alternate ? stepper.copies[stepper.turn][3] : end_point(stepper.inner)
function dense!(stepper::RecordedStepper, x̂, ẋ₁, θ::Float64, h′)
    push!(stepper.calls, (θ, copy(ẋ₁), copy(end_point(stepper))))
    dense!(stepper.inner, x̂, ẋ₁, θ, h′)
end

# A recharger whose `q = 1 - exp(-t)` crosses 0.47 at -ln 0.53 and 0.49 at
# -ln 0.51, both inside the step from 0.6 to 0.7 s at a 0.1 s bound, and its
# own reset at 0.6 only past 0.9 s. Its flow is a function of the state alone,
# `recharger_flow`.
recharger_stamped() = Group((; src = Recharger(), a = Stamper(0.47), b = Stamper(0.49));
                            local_wires = ("src/q" => "a/sig", "src/q" => "b/sig"))
recharger_flow(x) = [1.0 - x[1]]

# The closed loop beside a counter due every 3/32 s: the plant's derivative reads a cell the sweep computes from its state, and every
# period is dyadic, so a clock written as the clock plus a length is exact.
seam_rig() = Group((plant = Plant(), ctl = Gain(4.0), sum = Sum(), a = TickCounter());
                   local_wires = ("ctl/out" => "plant/u", "sum/e" => "ctl/e",
                                  "plant/y" => "sum/b"),
                   input_wires = "ref" => "sum/a",
                   sample_times = (; a = Absolute(3//32)))
seam_sim(algorithm) = Simulation(seam_rig(); h_max = 1//8, Δt_base = 1//32, h_min = 1//2^20, algorithm)

# A sawtooth whose stamper crosses inside a step, and whose own wrap does too: a
# model with localized events.
stamped() = Group((; src = Sawtooth(1.0), s = Stamper(0.315)); local_wires = ("src/q" => "s/sig",))

function test_stepper()
    @testset "the method is a deployment binding by instance, RK4() the default (§10.2, D-442, D-449)" begin
        sim = Simulation(feedback_model(); h_max = 1//100)
        @test sim.model.stepper isa RKStepper{RK4,Float64}
        heun_sim = Simulation(feedback_model(); h_max = 1//100, algorithm = Heun())
        @test heun_sim.model.stepper isa RKStepper{Heun,Float64}
        @test sim.model.deployment.algorithm == RK4() && heun_sim.model.deployment.algorithm == Heun()
        @test sim.model.deployment != heun_sim.model.deployment
        # A token carries no step: the bound is the deployment's `h_max` (D-449).
        @test_throws MethodError RK4(1//100)
        @test_throws MethodError Heun(1//100)
        # validated with its siblings: anything but a token is refused at binding,
        # the type form included, not deep in a MethodError
        for bad in (4, Int, RK4, Heun)
            d = only(diagnostics(failure(() ->
                Simulation(feedback_model(); h_max = 1//100, algorithm = bad))))
            @test d isa DeploymentInvalid && d.parameter === :algorithm &&
                  d.reason === :range && d.value === bad
        end
        # The token prints as it is spelled, so a header reads alike from any module.
        @test repr(RK4()) == "RK4()" && repr(Heun()) == "Heun()"
    end

    @testset "a service's scratch binds no stepper: trim!, linearize and an init! at a Dual bind the model's own alone (§10.2, §14.8, D-534)" begin
        # Each service builds two scratches from the model's deployment, and an
        # `init!` at a `Dual` a nominal one for the held cells.
        algorithm = Tallied(Ref(0))
        model = Model(fed(Pendulum(), :u); h_max = 1//10, algorithm)
        @test algorithm.binds[] == 1
        @test trim!(model, u_problem(); baseline = pend_base()).converged
        @test linearize(model, taps(x = (θ = get_state("c", :θ),),
                                    u = (in = get_input("", :in),))) isa Linearization
        @test algorithm.binds[] == 1
        dual = Model(lin_sampled(), D8; h_max = 1//10, Δt_base = 1//10, algorithm)
        @test algorithm.binds[] == 2
        init!(dual, lin_sampled_point())
        step!(dual)
        @test algorithm.binds[] == 2
    end

    @testset "h_max is required, exact, positive and finite, divides nothing, and is held as given (§9.2, §10.5, D-449, D-578)" begin
        feedback_build = build(feedback_model())
        multirate_build = build(MultiRate())   # discrete work: three rows
        refused(; kw...) = diagnostics(failure(() -> Deployment(multirate_build;
                                                              merge((; h_max = 1//500, Δt_base = 1//500), NamedTuple(kw))...)))
        # Required under every method, whatever is due.
        for kw in ((;), (; algorithm = BS3(), h_min = 1//10^6)), root in (feedback_build, multirate_build)
            d = only(diagnostics(failure(() -> Deployment(root; Δt_base = 1//500, kw...))))
            @test d isa DeploymentInvalid && d.parameter === :h_max && d.reason === :missing
        end
        # Two bounds are two deployments, past the longest span too.
        bounds = [Deployment(multirate_build; Δt_base = 1//500, h_max) for h_max in (1//2000, 1, 7)]
        @test [deployment.h_max for deployment in bounds] == [1//2000, 1, 7]
        @test allunique(bounds) && allunique(hash.(bounds))
        @test Deployment(multirate_build; Δt_base = 1//500, h_max = 1) == bounds[2]
        # A bound need divide nothing.
        deployment = Deployment(multirate_build; Δt_base = 1//300, h_max = 1//400)
        grid = _grid(deployment.h_max, deployment.Δt_base, deployment.schedule.rows, false)
        @test (grid.unit, grid.bound) == (1//300, 3//4)
        d = only(refused(h_max = 0.001))
        @test d isa DeploymentInvalid && d.parameter === :h_max && d.reason === :inexact &&
              d.value === 0.001
        for bad in (0, -1//500, 1//0)
            d = only(refused(h_max = bad))
            @test d.parameter === :h_max && d.reason === :range && d.value == bad
        end
        d = only(refused(h_max = "1//1000"))
        @test d.parameter === :h_max && d.reason === :not_a_quantity
        # `Δt_base` is a premise of its own, positive and finite (D-445).
        for bad in (0, -1//300, 1//0)
            d = only(refused(Δt_base = bad))
            @test d.parameter === :Δt_base && d.reason === :range && d.value == bad
        end
        # Every check whose premise holds runs (D-229): a bound's fault skips
        # nothing, since the anchor loop reads `Δt_base` alone.
        @test Set((d.parameter, d.reason)
                  for d in refused(Δt_base = 3//250, h_max = 0)) ==
              Set([(:h_max, :range), (:Δt_base, :anchor_period)])
    end

    @testset "convergence order: each backend is itself — 4 and 2 (§10.2)" begin
        # The sharp form of the interchangeability claim: same model, same loop,
        # same reference, and the fitted order is the method's own. A mislabeled
        # backend cannot sit in both bands, where a shared loose tolerance would
        # let it hide.
        ω, ζ, k, r = 2.0, 0.1, 4.0, 0.7
        A = SMatrix{2,2}(0.0, -ω^2, 1.0, -2ζ * ω)
        B = SVector(0.0, 1.0)
        Acl = A - B * k * SVector(1.0, 0.0)'
        exact(t) = exp(Acl * t) * (Acl \ (B * k * r)) - Acl \ (B * k * r)
        function final_error(algorithm, h)
            sim = Simulation(feedback_model(; k, ω, ζ); h_max = h, algorithm)
            init!(sim, set(u = (ref = r,)))
            run!(sim; t_end = 2.0)
            norm(state(sim, "plant").q - exact(2.0))
        end
        hs = (1//10, 1//20, 1//40, 1//80)   # errors 5e-8..2e-4: well above float noise
        for (algorithm, p) in ((RK4(), 4.0), (Heun(), 2.0))
            errs = [final_error(algorithm, h) for h in hs]
            orders = [log2(errs[i] / errs[i+1]) for i in 1:3]
            @test all(o -> abs(o - p) < 0.3, orders)
        end
    end

    @testset "localization is seam-generic: t* under Heun (§10.2, §10.4)" begin
        # Linear trajectory: Heun and the Hermite are both exact, so the stamp is
        # method-independent down to the bracket width — the machinery, not the
        # method, sets the error.
        model = Group((; src = Sawtooth(1.0), s = Stamper(0.315));
                      local_wires = ("src/q" => "s/sig",))
        sim = Simulation(model; h_max = 1//10, algorithm = Heun())
        init!(sim)
        run!(sim; t_end = 0.5)
        @test modes(sim, "s").count == 1
        @test modes(sim, "s").t_fired ≈ 0.315 atol = 1e-6

        # Nonlinear trajectory: the stamp error is now the discrete solution's
        # O(h²), not RK4's O(h⁴) — quartering under h-halving is the method
        # showing through the same machinery. (Boundary-resolution firing would
        # sit at ~h and shrink linearly instead.)
        stamp_error(h) = begin
            rotor_model = Group((; src = Rotor(; ω = 1.0, r₀ = SVector(-1.0, 0.0)), s = Stamper(-0.5));
                                local_wires = ("src/c" => "s/sig",))
            rotor_sim = Simulation(rotor_model; h_max = h, algorithm = Heun())
            init!(rotor_sim)
            run!(rotor_sim; t_end = 1.5)
            @test modes(rotor_sim, "s").count == 1
            abs(modes(rotor_sim, "s").t_fired - π / 3)
        end
        coarse_error, fine_error = stamp_error(1//10), stamp_error(1//40)
        @test coarse_error < 5e-3
        @test 10 < coarse_error / fine_error < 24               # h²: ×16 over two halvings

        # The claims at a step's end never depended on the method: an epoch-caused edge
        # falls through to fire at the indexed grid time bitwise under Heun too.
        fed_sim = Simulation(fed(Stamper(0.5), "sig"); h_max = 1//10, algorithm = Heun())
        init!(fed_sim, set(u = (in = 0.0,)))
        step!(fed_sim; t_plus = 0.3)
        stage!(fed_sim, "in" => 1.0)                   # the fourth step's drain
        step!(fed_sim; t_plus = 0.3)
        @test modes(fed_sim, "c").t_fired === 0.4
    end

    @testset "gate 4: the second backend holds the §9.8 invariant" begin
        sim = Simulation(feedback_model(); h_max = 1//1000, algorithm = Heun())
        init!(sim, set(u = (ref = 0.0,)))
        integrate!(sim.model, 1e-3)
        @test allocated_bytes(integrate!, sim.model, 1e-3) == 0
        # The localizing step allocates exactly its two boundaries' publications,
        # the t* one's and its end's — the framework-side carve-out (§9.8,
        # §11.2) — as under RK4 (gate 3).
        bouncer_sim = Simulation(single(Bouncer(1.0, 0.07)); h_max = 1//10, algorithm = Heun())
        init!(bouncer_sim; log_signals = false, log_status = false)
        publish_bytes = allocated_bytes(publish!, bouncer_sim)
        none_ignored = String[]             # the advance's argument (D-260, D-547)
        hooks = LoopHooks(bouncer_sim, nothing, none_ignored)
        init!(bouncer_sim; log_signals = false, log_status = false); step!(bouncer_sim.model, hooks)   # warm the localizing step
        init!(bouncer_sim; log_signals = false, log_status = false)
        @test allocated_bytes(step!, bouncer_sim.model, hooks) == 2 * publish_bytes
        # One honoured requester adds the scan of its buffer and no allocation
        # (§13.5, D-316).
        requested_sim = Simulation(requested_bouncer(); h_max = 1//10, algorithm = Heun())
        init!(requested_sim; log_signals = false, log_status = false)
        requested_bytes = allocated_bytes(publish!, requested_sim)
        requested_hooks = LoopHooks(requested_sim, nothing, none_ignored)
        init!(requested_sim; log_signals = false, log_status = false); step!(requested_sim.model, requested_hooks)
        init!(requested_sim; log_signals = false, log_status = false)
        @test allocated_bytes(step!, requested_sim.model, requested_hooks) == 2 * requested_bytes
    end

    @testset "the second backend is generic over the scalar (§7.2)" begin
        dual_model = Model(feedback_model(), D8; h_max = 1//1000, algorithm = Heun())
        init!(dual_model, set(u = (ref = D8(0.7),)))
        steps!(dual_model, 50)                # `run!` to 0.05
        @test state(dual_model, "plant").q isa SVector{2,D8}
    end

    @testset "the partials of a run at a `Dual` are its derivatives under every explicit method: ẋ = −x is at e⁻ᵗ of its start (§9.4, §10.2, D-598)" begin
        for algorithm in (RK4(), Heun(), BS3(reltol = 1e-8, abstol = 1e-10), DP5(reltol = 1e-8, abstol = 1e-10))
            model = Model(single(Expo(-1.0)), D8; h_max = 1//100, algorithm)
            init!(model, at("c", set(x = D8(1.0, ForwardDiff.Partials(ntuple(i -> Float64(i == 1), 8))))))
            step_to!(model, 1.0)
            x, t = only(model.executor.xbuf), _seconds(model.executor.clock.t)
            @test ForwardDiff.value(x) ≈ exp(-t) rtol = 1e-4
            @test ForwardDiff.partials(x, 1) ≈ exp(-t) rtol = 1e-4
        end
    end

    test_seam_protocol()
end


function test_seam_protocol()
    @testset "a rejected attempt leaves no trace: the retry starts from the step's start, and the run publishes the unrejected one bit for bit (§10.2, §10.3, D-452)" begin
        # Every third attempt is rejected and retried at the same length. The
        # rejected attempts ran both stages, so the state buffer, the clock and
        # the table held their scratch; the drain at step 5 makes that step's
        # first attempt read a written table, and every later step's a fresh one.
        plain, rejecting = seam_sim(Scheduled(1/16)), seam_sim(Scheduled(1/16; every = 3))
        for sim in (plain, rejecting)
            init!(sim, set(u = (ref = 0.7,)))
            step!(sim; steps = 4)
            stage!(sim, "ref" => 1.0)
            step!(sim; steps = 14)
        end
        stepper = rejecting.model.stepper
        @test length(stepper.lengths) == plain.model.stepper.attempts ≥ 2 * stepper.attempts ÷ 3
        # each retry found the clock and the state its rejected attempt found
        @test all(stepper.starts[n + 1][1] === stepper.starts[n][1] &&
                  stepper.starts[n + 1][2] == stepper.starts[n][2]
                  for n in 3:3:(stepper.attempts - 1))
        @test stepper.lengths == plain.model.stepper.lengths
        @test same_snapshots(logged_cells(rejecting), logged_cells(plain))
        @test state(rejecting, "plant").q === state(plain, "plant").q
        # A model with localized events: the rejections land in whole steps and
        # in the substeps from a `t*` alike.
        localized = [Simulation(stamped(); h_max = 1//10, h_min = 1//2^20, algorithm) for algorithm in
                     (Scheduled(1/40), Scheduled(1/40; every = 3))]
        for sim in localized
            init!(sim)
            run!(sim; t_end = 0.5)
        end
        @test modes(localized[1], "s").t_fired ≈ 0.315 atol = 1e-6
        @test same_snapshots(logged_cells(localized[2]), logged_cells(localized[1]))
        # A retry from `t*` never passes the end of its step (D-446, D-460). Over
        # dyadic lengths the stamper's `t*` cuts step 11, whose end is 11/32.
        # Attempt 12, the rest of it, is rejected for four times its length, and
        # the retry is shaped back to that end.
        straight, grown = [Simulation(stamped(); h_max = 1//8, h_min = 1//2^20, algorithm) for algorithm in
                           (Scheduled(1/32), Scheduled(1/32; rejected = (12,), factor = 4.0))]
        for sim in (straight, grown)
            init!(sim)
            run!(sim; t_end = 0.5)
        end
        @test grown.model.stepper.attempts == straight.model.stepper.attempts + 1 == 18
        @test same_snapshots(logged_cells(grown), logged_cells(straight))
        @test series(grown, reads()).t[13] == 11/32
    end

    @testset "a proposal is clamped to h_max and the span divided equally, a rejection's proposal is the retry's, and a shortened step ends at the clock plus its length (§10.2, §10.5, D-452, D-460)" begin
        # Every period is dyadic, so each clock below is exact. The proposal of
        # 0.1 is clamped to `h_max = 1/16`, so the span to the due instant at
        # 3/32 takes two steps of 3/64. Attempt 2, offered the second, is
        # rejected for a quarter of it, so the retry divides the rest into four
        # and the step ends at 15/256, and the next takes the span's rest to 3/32.
        model = Model(seam_rig(); Δt_base = 1//32, h_max = 1//16,
                      h_min = 1//2^20, algorithm = Scheduled(0.1; rejected = (2,), factor = 0.25))
        init!(model, set(u = (ref = 0.7,)))
        hooks = RecordingHooks(model, 0, Float64[], false)
        steps!(model, 5, hooks)
        stepper = model.stepper
        @test hooks.boundaries == [3/64, 15/256, 3/32, 9/64, 3/16]
        @test stepper.lengths == [3/64, 3/256, 9/256, 3/64, 3/64]
        @test stepper.attempts == 6
        @test stepper.starts[3] == stepper.starts[2]
        @test state(model, "a").n == 1 + 2         # the ticks at 3/32 and 3/16, at their instants
        # A localized event inside a step a rejection shortened still fires at
        # its crossing. Attempt 13 is offered 0.3 to 0.325 and rejected, and the
        # retry from 0.3 ends at 0.32, past the crossing at 0.315.
        sim = Simulation(stamped(); h_max = 1//10,
                         h_min = 1//2^20, algorithm = Scheduled(1/40; rejected = (13,), factor = 0.8))
        init!(sim)
        run!(sim; t_end = 0.5)
        stepper = sim.model.stepper
        @test first(stepper.starts[13]) === first(stepper.starts[14]) ≈ 0.3
        @test modes(sim, "s").count == 1
        @test modes(sim, "s").t_fired ≈ 0.315 atol = 1e-6
        @test 0.3 < modes(sim, "s").t_fired < 0.3 + 0.8 * 0.025
    end

    @testset "the notice reaches the backend where a handler fired, a tick ran, a drain wrote, and at init! and overlay!, never at a restore, and the same under one advance and many (§10.2, §12.6, D-452)" begin
        # Two steps a span of 3/32, a tick at every other one's end. The notices
        # are recorded as the attempt count they arrived at: boundary zero's at 0,
        # a tick's after its step, and the drain's at the start of step 6, inside
        # a span. The other steps' ends raise none.
        notices = [0, 2, 4, 5, 6, 8, 10, 12]
        once, stepped = seam_sim(Scheduled(1/16)), seam_sim(Scheduled(1/16))
        init!(once, set(u = (ref = 0.7,)))
        step!(once; steps = 5)
        stage!(once, "ref" => 1.0)
        step!(once; steps = 7)
        # the same steps one a call: only a drain that wrote notifies at a start
        init!(stepped, set(u = (ref = 0.7,)))
        foreach(_ -> step!(stepped), 1:5)
        stage!(stepped, "ref" => 1.0)
        foreach(_ -> step!(stepped), 1:7)
        @test once.model.stepper.notices == stepped.model.stepper.notices == notices
        @test same_snapshots(logged_cells(stepped), logged_cells(once))
        # `overlay!` notifies; a restore hands the carried state back and does not.
        cp = checkpoint(once)
        overlay!(once, set(u = (ref = 0.5,)))
        @test once.model.stepper.notices == [notices; 12]
        restore!(once, cp)
        @test once.model.stepper.notices == [notices; 12]
        # A handler that fires notifies at its boundary: the stamper's `t*`, in
        # the fourth step.
        sim = Simulation(stamped(); h_max = 1//10, h_min = 1//2^20, algorithm = Scheduled(0.2))
        init!(sim)
        run!(sim; t_end = 0.5)
        @test sim.model.stepper.notices == [0, 4]
    end

    @testset "what a substep finds: the table swept at a call's start and after a drain that wrote, reused elsewhere, and a notice for the drain and the handler alone (§10.2, §10.3, D-447, D-452, D-577)" begin
        # Steps of 0.1 beside a stamper that crosses at 0.63, and a run that lands
        # at 0.25. The counter keeps the sweeps of each substep under a method of
        # `n_stages`, one less where the start reuses the table, and `Scheduled` the
        # attempt count at each notice.
        counters = [SweepCounter() for _ in 1:4]
        sims = [Simulation(Group((; c = Plant(), src = Sawtooth(1.0), s = Stamper(0.63), n = counter);
                                 input_wires = ("in" => "c/u",), local_wires = ("src/q" => "s/sig",));
                           h_max = 1//10, h_min = 1//2^20, algorithm)
                for (counter, algorithm) in zip(counters, (Recorder(), Heun(), RK4(), Scheduled(0.1)))]
        fixed = collect(zip(sims, counters, (1, 2, 4)))
        reused(counter, n_stages) = n_stages .- substep_sweeps(counter, n_stages)
        for (sim, counter) in zip(sims, counters)
            init!(sim, set(u = (in = 0.0,)); land_at = 0.25)
            observe!(counter, sim.model)
            step!(sim; steps = 3)              # the start of a call, then a boundary with nothing drained
            step!(sim)                         # the step after the instant, at a call's start
            stage!(sim, "in" => 1.0)
            step!(sim; steps = 2)              # a drain that wrote
            step!(sim)
            step!(sim; t_until = 0.8)          # a call whose first step holds the `t*`
        end
        for (sim, counter, n_stages) in fixed
            # the substeps end at 0.1, 0.2, 0.25, 0.3, 0.4, 0.5, 0.6, the `t*`, 0.7 and 0.8
            @test reused(counter, n_stages) == [0, 1, 1, 0, 0, 1, 0, 0, 1, 1]
            @test count(t -> 0.62 < t < 0.64, series(sim, reads()).t) == 1
        end
        notice = last(sims).model.stepper
        # Boundary zero's, the drain's, and the handler's at the `t*`, once.
        crossing = count(start -> first(start) < 0.63, notice.starts)
        @test notice.notices == [0, 4, crossing]
        # Replayed in one call, the drain that wrote falls inside it, and its step
        # sweeps beside others that reuse the table.
        for (sim, counter, n_stages) in fixed
            replay!(sim, trace(sim))
            observe!(counter, sim.model)
            step!(sim; t_until = 0.8)
            @test reused(counter, n_stages) == [0, 1, 1, 1, 0, 1, 1, 1, 1, 1]
        end
        # The step that lands and the one after it, in one call: the cut leaves the
        # table to reuse and raises nothing.
        for sim in sims
            init!(sim, set(u = (in = 0.0,)); land_at = 0.25)
        end
        foreach((sim, counter) -> observe!(counter, sim.model), sims, counters)
        before = length(notice.notices)
        for sim in sims
            step!(sim; steps = 5)
            @test series(sim, reads()).t[4] === 0.25
        end
        for (_, counter, n_stages) in fixed
            @test reused(counter, n_stages) == [0, 1, 1, 1, 1]
        end
        @test length(notice.notices) == before
    end

    @testset "a checkpoint carries the stepper's state, and a restore followed by a step is the unrestored run bit for bit (§12.6, D-274, D-452)" begin
        # The stepper carries its proposal and its attempt count. A restore that
        # dropped the count would reject attempts 5 and 9 again.
        algorithm = Scheduled(1/16; rejected = (5, 9, 14, 20), factor = 0.5)
        original = seam_sim(algorithm)
        init!(original, set(u = (ref = 0.7,)))
        @test trace(original).header.state.stepper == (1/16, 0)
        step!(original; t_until = 3/8)
        cp = checkpoint(original)
        stepper = original.model.stepper
        @test cp.state.stepper == (stepper.proposal, stepper.attempts) && stepper.attempts > 9
        attempts_at_cp, accepted_at_cp = stepper.attempts, length(stepper.lengths)
        step!(original; t_until = 7/8)
        resumed = seam_sim(algorithm)
        restore!(resumed, cp)
        step!(resumed; t_until = 7/8)
        resumed_stepper = resumed.model.stepper
        @test resumed_stepper.attempts == stepper.attempts > attempts_at_cp
        @test resumed_stepper.lengths == stepper.lengths[(accepted_at_cp + 1):end]
        cells = logged_cells(original)
        after = retained_part(cells, cells.boundary .≥ first(series(resumed, reads()).boundary))
        @test same_snapshots(logged_cells(resumed), after)
        # The model's own pair: a state taken from a standalone model and
        # restored into a fresh one.
        model = Model(seam_rig(); h_max = 1//8, Δt_base = 1//32, h_min = 1//2^20, algorithm)
        init!(model, set(u = (ref = 0.7,)))
        steps!(model, 9)
        model_state = checkpoint(model)
        @test model_state.stepper == (model.stepper.proposal, model.stepper.attempts)
        twin = Model(seam_rig(); h_max = 1//8, Δt_base = 1//32, h_min = 1//2^20, algorithm)
        restore!(twin, model_state)
        steps!(model, 12)
        steps!(twin, 12)
        @test state(twin, "plant").q === state(model, "plant").q
        @test twin.stepper.lengths == model.stepper.lengths[(end - length(twin.stepper.lengths) + 1):end]
        # The trace's header is detached and replays through the same attempts.
        replayed = seam_sim(algorithm)
        init!(replayed, set(u = (ref = 0.7,)))
        replay!(replayed, trace(original))
        run!(replayed)
        @test replayed.model.stepper.lengths == stepper.lengths
        replayed_cells, original_cells = logged_cells(replayed), logged_cells(original)
        @test same_snapshots(retained_part(replayed_cells, 2:length(replayed_cells.t)),
                             retained_part(original_cells, 2:length(original_cells.t)))
    end

    @testset "a cursor frame names each evaluation of a step: a run's start and its probe in no attempt, a Jacobian and any other start in the first (§10.2, §13.4, D-452, D-590, D-595, D-604)" begin
        # The `nth` evaluation throws, those at a `Dual` counted. The second step continues the
        # first, so its start is evaluated over a fresh table.
        stages(range) = [(:integrate, index, 1) for index in range]
        for (algorithm, frames) in
            ((Heun(), [stages(1:2); stages(1:2)]),
             (BS3(), [(:start, 1, 0); (:start, 2, 0); stages(2:4); stages(1:4)]),
             (Rodas5P(), [(:start, 1, 0); (:jacobian, 1, 1); (:start, 2, 0); stages(2:8);
                          stages(1:1); (:jacobian, 1, 1); stages(2:8)]))
            for (nth, (phase, index, attempt)) in enumerate(frames)
                calls = Ref(typemin(Int))
                flow = Flow((t, x) -> ((calls[] += 1) == nth && throw(Detonated()); -x), 1.0)
                sim = Simulation(single(flow); h_max = 1//10, algorithm)
                init!(sim)
                calls[] = 0
                err = failure(() -> step!(sim; steps = 2))
                @test err isa StepError{Detonated} && err.cursor == CursorFrame("c", :x_deriv, phase, index, attempt)
            end
        end
    end

    @testset "a cursor frame names the attempt, rendered past the first (§13.4, D-452)" begin
        # Attempt 1 offers 0.02, whose second stage at 0.02 is short of the
        # trip; it is rejected for 5/2 of its length, and attempt 2's second
        # stage, at 0.05, trips.
        model = Model(fed(Tripwire(0.05), "arm"); h_max = 1//10,
                      h_min = 1//2^20, algorithm = Scheduled(0.02; rejected = (1,), factor = 2.5))
        init!(model, set(u = (in = true,)))
        err = failure(() -> step!(model))
        @test err isa StepError{Tripped}
        @test err.cursor == CursorFrame("c", :x_deriv, :integrate, 2, 2)
        @test err.t == 0.05 && err.t_entry == 0.0
        @test occursin("integration stage 2 in attempt 2 of the step from t = 0.0",
                       sprint(showerror, err))
    end

    @testset "a rejected trial is discarded unread: a nonfinite one raises nothing (§13.4, D-157, D-452)" begin
        poisoned, clean = seam_sim(Scheduled(1/16; every = 2, poison = true)),
                          seam_sim(Scheduled(1/16; every = 2))
        for sim in (poisoned, clean)
            init!(sim, set(u = (ref = 0.7,)))
            step!(sim; t_until = 1/2)
        end
        @test lifecycle(poisoned) === :initialized
        @test same_snapshots(logged_cells(poisoned), logged_cells(clean))
    end

    @testset "a step that reaches the span's end takes its clock where the float sum would miss it (§10.2, §10.5, D-452)" begin
        # From 0.03 the span's rest is 0.27, and 0.03 + 0.27 is one ulp past 0.3,
        # so every end below is written from the tick's index or missed.
        Δt = Float64(3//10)
        short = 0.1 * Δt
        @test short + (Δt - short) != Δt
        ramp(period) = Group((; r = BareRamp(), a = TickCounter()); sample_times = (; a = Absolute(period)))
        stamps(period) = Group((; src = Sawtooth(1.0), s = Stamper(0.315), a = TickCounter());
                               local_wires = ("src/q" => "s/sig",), sample_times = (; a = Absolute(period)))
        # A first offer: attempt 1 is rejected for a tenth of the span, and the
        # next step is offered the rest of it.
        model = Model(ramp(3//10); h_max = 1, h_min = 1//2^20,
                      algorithm = Scheduled(1.0; rejected = (1,), factor = 0.1))
        init!(model)
        hooks = RecordingHooks(model, 0, Float64[], false)
        steps!(model, 2, hooks)
        @test hooks.boundaries == [short, Δt] && model.executor.clock.t === Δt
        # A retry: the second step is offered `short`, rejected for a hundred
        # times that, and the retry is clamped to the span's rest. The same on a
        # model with localized events, whose loop moves the step's end.
        for root in (ramp(3//10), stamps(3//10))
            model = Model(root; h_max = 1, h_min = 1//2^20,
                          algorithm = Scheduled(short; rejected = (2,), factor = 100.0))
            init!(model)
            hooks = RecordingHooks(model, 0, Float64[], false)
            steps!(model, 2, hooks)
            @test hooks.boundaries == [short, Δt] && model.executor.clock.t === Δt
            @test model.stepper.attempts == 3
        end
        # A localized step's first retry is clamped to the span's end, not to the
        # end it was first offered: rejected at 1/32 for eight times that, it takes
        # the whole span.
        localized = Model(stamps(1//8); h_max = 1, h_min = 1//2^20,
                          algorithm = Scheduled(1/32; rejected = (1,), factor = 8.0))
        init!(localized)
        step!(localized)
        @test localized.stepper.lengths == [1/8]
        # The bare primitive's retry never passes the length it was given.
        bare = Model(Group((; r = BareRamp())); h_max = 1//8,
                     h_min = 1//2^20, algorithm = Scheduled(1/16; rejected = (1,), factor = 4.0))
        init!(bare)
        integrate!(bare, 1/16)
        @test bare.stepper.lengths == [1/16] && bare.executor.clock.t === 1/16
    end

    @testset "a localized event that never fires leaves the trajectory bit-identical to the same model without it, under a bound and under a proposal (§10.4, §10.5, D-455)" begin
        # A lag driven by a sine beside a comparator whose threshold it never
        # reaches. The localized twin runs every step through the localization
        # loop, the other the bare path. Under a bound of 1/30 s, and under a stub
        # proposing 1/40, a step's float distance from clock to clock is not its length, so the loop must integrate by the
        # length the bare path takes.
        lagged(localized) = Group((; src = Source(t -> sin(3t)), lag = FirstOrderLag(τ = 0.3),
                                    cmp = Comparator(; threshold = 10.0, localized));
                                  local_wires = ("src/y" => "lag/u", "lag/y" => "cmp/u"))
        for (kw, h) in (((; h_max = 1//30), Float64(1//30)), ((; h_max = 1//10, algorithm = Scheduled(1/40), h_min = 1//2^20), 1/40))
            (localized, bare) = map((true, false)) do policy
                sim = Simulation(lagged(policy); kw...)
                init!(sim)
                run!(sim; t_end = 3.0)
                sim
            end
            @test localized.model.executor.has_localized && !bare.model.executor.has_localized
            ends = series(bare, reads()).t
            @test any(!=(h), diff(ends))
            @test same_snapshots(logged_cells(localized), logged_cells(bare))
            @test state(localized, "lag") === state(bare, "lag")
        end
    end

    @testset "an accepted trial is checked before it is committed, and the report reads the trial (§13.4, D-157, D-452)" begin
        # Attempt 3 is accepted with an infinite trial.
        model = Model(Group((; r = BareRamp())); h_max = 1//4, h_min = 1//2^20, algorithm = Scheduled(1/8; spoil = 3))
        init!(model)
        steps!(model, 2)
        err = failure(() -> step!(model))
        @test err isa StepError{NonfiniteState}
        @test err.cause.value == Inf && err.cause.t == 3/8
        @test err.cursor == CursorFrame("r", :none, :integrate, 0, 1)
        @test all(isfinite, model.executor.xbuf)       # the trial never reached the state buffer
        @test CursorFrame("r", :x_deriv, :integrate, 2, 1) != CursorFrame("r", :x_deriv, :integrate, 2, 2)
    end

    @testset "init! resets the stepper's carried state, so a run is a function of its condition (§2.4, §10.2, D-452)" begin
        algorithm = Scheduled(1/16; rejected = (5, 9), factor = 0.5)
        fresh, again = seam_sim(algorithm), seam_sim(algorithm)
        init!(fresh, set(u = (ref = 0.7,)))
        step!(fresh; t_until = 3/8)
        init!(again, set(u = (ref = 0.7,)))
        step!(again; t_until = 1/4)                # leaves the stepper past attempt 5
        init!(again, set(u = (ref = 0.7,)))
        @test trace(again).header.state.stepper == trace(fresh).header.state.stepper == (1/16, 0)
        step!(again; t_until = 3/8)
        @test again.model.stepper.attempts == fresh.model.stepper.attempts
        @test same_snapshots(logged_cells(again), logged_cells(fresh))
    end

    @testset "a model with no continuous state takes the steps its stepper proposes, and opens and attempts none (§10.2, §10.5, D-156, D-452, D-578)" begin
        # A proposal of 0.03 divides the 0.1 s between two ticks in four.
        model = Model(Group((; a = TickCounter())); h_max = 1//10, Δt_base = 1//10, h_min = 1//2^20, algorithm = Scheduled(0.03))
        init!(model)
        hooks = RecordingHooks(model, 0, Float64[], false)
        steps!(model, 4, hooks)
        @test hooks.boundaries ≈ [0.025, 0.05, 0.075, 0.1] && last(hooks.boundaries) === 0.1
        @test model.stepper.openings == model.stepper.attempts == 0 && state(model, "a").n == 1 + 1
    end

    @testset "a proposal that would not advance the clock is lifted to the floor, and one that is not a number is refused as the backend's bug (§10.2, D-452, D-460)" begin
        # At t₀ = 1 a length of 1e-20 is below the clock's resolution. The clamp
        # into `[h_min, h_max]` lifts it, `0.0` and `-0.1` to the floor, so each
        # step is 1/32 long, and it would read `NaN` as all it may take. The
        # cursor names integration and no component, since no stage ran.
        for proposal in (0.0, -0.1, 1e-20)
            model = Model(Group((; r = BareRamp())); h_max = 1//8, h_min = 1//32, algorithm = Scheduled(proposal))
            init!(model; t0 = 1.0)
            steps!(model, 4)
            @test model.stepper.lengths == fill(1/32, 4) && model.executor.clock.t == 1.125
        end
        model = Model(Group((; r = BareRamp())); h_max = 1//8, h_min = 1//32, algorithm = Scheduled(NaN))
        init!(model; t0 = 1.0)
        err = failure(() -> step!(model))
        @test err isa StepError && err.cause isa InternalInvariant
        @test err.t == 1.0 && model.stepper.attempts == 0
        @test err.cursor == CursorFrame(nothing, :none, :integrate, 0, 0)
        # A retry is shaped the same way: rejected for none of its length, it
        # takes the floor, and the next steps the span's rest in two.
        ticked() = Group((; r = BareRamp(), a = TickCounter()); sample_times = (; a = Absolute(1//8)))
        model = Model(ticked(); h_max = 1//8,
                      h_min = 1//2^20, algorithm = Scheduled(1/16; rejected = (1,), factor = 0.0))
        init!(model)
        steps!(model, 3)
        @test model.stepper.attempts == 4 && model.stepper.lengths[1] == 1/2^20
        @test model.executor.clock.t == 1/8
        # An infinite proposal asks for all it may have, and takes the span.
        model = Model(ticked(); h_max = 1, h_min = 1//2^20, algorithm = Scheduled(Inf))
        init!(model)
        step!(model)
        @test model.stepper.lengths == [1/8]
    end

    @testset "the attempt loop allocates nothing, rejections included (§9.8, D-452)" begin
        model = Model(seam_rig(); h_max = 1//8, Δt_base = 1//32,
                      h_min = 1//2^20, algorithm = Scheduled(1/16; every = 2, factor = 0.5, record = false))
        init!(model, set(u = (ref = 0.7,)))
        # A step at the floor reports where it opens an episode, and a report
        # allocates its record until the model's ring is full (§11.8). Nothing
        # drains a standalone model's ring, so past `DIAG_RING` reports the
        # attempt loop is read alone.
        while !(model.step_diag.batch.suppressed.step_floor > 0)
            step!(model)
        end
        attempts = model.stepper.attempts
        @test sum(_ -> allocated_bytes(step!, model), 1:16) == 0
        @test model.stepper.attempts > attempts + 16
    end

    @testset "dense! is handed the flow at the step's end through every root-finding of a step, and the default reads each derivative at its own end (§10.2, §10.4, D-534)" begin
        # The step from 0.6 to 0.7 s root-finds both events in its first substep
        # and fires `a`, and its rest from `t*` localizes `b`: two end points.
        sim = Simulation(recharger_stamped(); h_max = 1//10, algorithm = Recorded(RK4(), false))
        init!(sim)
        run!(sim; t_end = 0.8)
        @test modes(sim, "a").count == modes(sim, "b").count == 1
        @test 0.6 < modes(sim, "a").t_fired < modes(sim, "b").t_fired < 0.7
        calls = sim.model.stepper.calls
        @test length(unique(last.(calls))) == 2
        @test all(isequal(ẋ₁, recharger_flow(x₁)) for (_, ẋ₁, x₁) in calls)
        # The default over literal ends of `t³` and `1 + t - t³/4` on a step of
        # 2 s, whose cubic Hermite is each cubic itself.
        stepper = RKStepper{RK4}(Float64, 2, nothing)
        (x₀, ẋ₀) = start_point(stepper)
        copyto!(x₀, [0.0, 1.0]); copyto!(ẋ₀, [0.0, 1.0]); copyto!(end_point(stepper), [8.0, 1.0])
        x̂ = zeros(2)
        dense!(stepper, x̂, [12.0, -2.0], 0.25, 2.0)
        @test x̂ ≈ [0.125, 1.46875] atol = 1e-14
        dense!(stepper, x̂, [12.0, -2.0], 0.75, 2.0)
        @test x̂ ≈ [3.375, 1.65625] atol = 1e-14
    end

    @testset "a backend may return other vectors from start_point and end_point after each call, and starts and localizes bit for bit as one that keeps its own (§10.2, §10.4, D-534, D-604)" begin
        twins(rig, inner, t_end; kw...) = map((false, true)) do alternate
            sim = Simulation(rig; kw..., algorithm = Recorded(inner, alternate))
            init!(sim)
            run!(sim; t_end)
            sim
        end
        for algorithm in (RK4(), BS3())
            (kept, alternating) = twins(recharger_stamped(), algorithm, 0.8; h_max = 1//10)
            @test !isempty(alternating.model.stepper.calls)
            @test isequal(alternating.model.stepper.calls, kept.model.stepper.calls)
            @test modes(alternating, "a") === modes(kept, "a") && modes(alternating, "b") === modes(kept, "b")
            @test same_snapshots(logged_cells(alternating), logged_cells(kept))
        end
        # A tick that kicks a fast state has attempts rejected.
        (kept, alternating) = twins(kicked_rig(kick = 1.0), BS3(), 0.1; Δt_base = 1//100, h_max = 1//100)
        @test same_snapshots(logged_cells(alternating), logged_cells(kept))
    end
end
