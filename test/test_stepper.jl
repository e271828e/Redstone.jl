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
# across a frame top, so a restore that dropped them would move the schedule.
# Under `record` it keeps the clock and the state each attempt found at its
# start, each accepted length, and the attempt count at which each
# discontinuity notice arrived, and it throws past 10 000 attempts, so a loop
# that never ends fails its test where it would fill the memory.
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
    const starts::Vector{Tuple{Float64,Vector{T}}}
    const lengths::Vector{Float64}
    const notices::Vector{Int}
end
bind_stepper(algorithm::Scheduled{N}, ::Type{T}, n_x::Int) where {T,N} =
    ScheduledStepper{T,N}(algorithm, zeros(T, n_x), zeros(T, n_x), zeros(T, n_x), zeros(T, n_x),
                          algorithm.h, 0,
                        Tuple{Float64,Vector{T}}[], Float64[], Int[])
propose(stepper::ScheduledStepper) = stepper.proposal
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
function attempt!(stepper::ScheduledStepper, model::Model, h)
    exec, algorithm = model.exec, stepper.algorithm
    x, ẋ, (; x₀, k₁, k₂) = exec.xbuf, exec.ẋbuf, stepper
    t = exec.clock.t
    ordinal = (stepper.attempts += 1)
    algorithm.record && ordinal > 10_000 && error("the scheduled stub ran past 10 000 attempts")
    algorithm.record && push!(stepper.starts, (ForwardDiff.value(t), copy(x)))
    copyto!(x₀, x)
    evaluate!(model); copyto!(k₁, ẋ)
    x .= x₀ .+ h .* k₁; exec.clock.t = t + h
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
bind_stepper(algorithm::Tallied, ::Type{T}, n_x::Int) where {T} =
    (algorithm.binds[] += 1; bind_stepper(Heun(), T, n_x))
proposes(::Tallied) = false

# A backend that records what `dense!` is handed: the wrapped method, every call
# forwarded. Each `dense!` call keeps `θ` and copies of `ẋ₁` and of the end
# point before it delegates. Under `alternate` the wrapper returns copies of the
# inner pair and trial, two sets used in turn, so `start_point` and `end_point`
# return other vectors after each attempt.
struct Recorded{A} <: AbstractAlgorithm
    inner::A
    alternate::Bool
end
mutable struct RecordedStepper{T,S} <: AbstractStepper
    const inner::S
    const alternate::Bool
    const copies::NTuple{2,NTuple{3,Vector{T}}}    # (xₙ, ẋₙ, xₙ₊₁), a set an attempt
    turn::Int
    const calls::Vector{Tuple{Float64,Vector{T},Vector{T}}}   # (θ, ẋ₁, x₁)
end
function bind_stepper(algorithm::Recorded, ::Type{T}, n_x::Int) where {T}
    inner = bind_stepper(algorithm.inner, T, n_x)
    RecordedStepper{T,typeof(inner)}(inner, algorithm.alternate,
                                     ntuple(_ -> ntuple(_ -> zeros(T, n_x), 3), 2), 1,
                                     Tuple{Float64,Vector{T},Vector{T}}[])
end
proposes(algorithm::Recorded) = proposes(algorithm.inner)
propose(stepper::RecordedStepper) = propose(stepper.inner)
checkpoint_stepper(stepper::RecordedStepper) = checkpoint_stepper(stepper.inner)
restore_stepper!(stepper::RecordedStepper, carried) = restore_stepper!(stepper.inner, carried)
reset_stepper!(stepper::RecordedStepper) = reset_stepper!(stepper.inner)
discontinuity!(stepper::RecordedStepper) = discontinuity!(stepper.inner)
function attempt!(stepper::RecordedStepper, model::Model, h)
    accepted = attempt!(stepper.inner, model, h)
    if stepper.alternate
        stepper.turn = 3 - stepper.turn
        (x₀, ẋ₀, x₁) = stepper.copies[stepper.turn]
        copyto!(x₀, first(start_point(stepper.inner)))
        copyto!(ẋ₀, last(start_point(stepper.inner)))
        copyto!(x₁, end_point(stepper.inner))
    end
    accepted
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
# -ln 0.51, both inside the step from 0.6 to 0.7 s at a 0.1 s frame, and its
# own reset at 0.6 only past 0.9 s. Its flow is a function of the state alone,
# `recharger_flow`.
recharger_stamped() = Group((; src = Recharger(), a = Stamper(0.47), b = Stamper(0.49));
                            local_wires = ("src/q" => "a/sig", "src/q" => "b/sig"))
recharger_flow(x) = [1.0 - x[1]]

# The closed loop beside a counter due at 3/32 s, off the 1/8 s frame tops: the
# plant's derivative reads a cell the sweep computes from its state, and every
# period is dyadic, so a clock written as the clock plus a length is exact.
seam_rig() = Group((plant = Plant(), ctl = Gain(4.0), sum = Sum(), a = TickCounter());
                   local_wires = ("ctl/out" => "plant/u", "sum/e" => "ctl/e",
                                  "plant/y" => "sum/b"),
                   input_wires = "ref" => "sum/a",
                   sample_times = (; a = Absolute(3//32)))
seam_sim(algorithm) = Simulation(seam_rig(); Δt_frame = 1//8, Δt_base = 1//32, h_min = 1//2^20, algorithm)

# A sawtooth whose stamper crosses inside a step, and whose own wrap does too: a
# model with localized events.
stamped() = Group((; src = Sawtooth(1.0), s = Stamper(0.315)); local_wires = ("src/q" => "s/sig",))

function test_stepper()
    @testset "the method is a deployment binding by instance, RK4() the default (§10.2, D-442, D-449)" begin
        sim = Simulation(feedback_model(); Δt_frame = 1//100)
        @test sim.model.stepper isa RK4Stepper{Float64}
        heun_sim = Simulation(feedback_model(); Δt_frame = 1//100, algorithm = Heun())
        @test heun_sim.model.stepper isa HeunStepper{Float64}
        @test sim.model.deployment.algorithm == RK4() && heun_sim.model.deployment.algorithm == Heun()
        @test sim.model.deployment != heun_sim.model.deployment
        # A token carries no step: the bound is the deployment's `h_max` (D-449).
        @test_throws MethodError RK4(1//100)
        @test_throws MethodError Heun(1//100)
        # validated with its siblings: anything but a token is refused at binding,
        # the type form included, not deep in a MethodError
        for bad in (4, Int, RK4, Heun)
            d = only(diagnostics(failure(() ->
                Simulation(feedback_model(); Δt_frame = 1//100, algorithm = bad))))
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
        model = Model(fed(Pendulum(), :u); Δt_frame = 1//10, algorithm)
        @test algorithm.binds[] == 1
        @test trim!(model, u_problem(); baseline = pend_base()).converged
        @test linearize(model, taps(x = (θ = get_state("c", :θ),),
                                    u = (in = get_input("", :in),))) isa Linearization
        @test algorithm.binds[] == 1
        dual = Model(lin_sampled(), D8; Δt_frame = 1//10, Δt_base = 1//10, algorithm)
        @test algorithm.binds[] == 2
        init!(dual, lin_sampled_point())
        frame!(dual, 1)
        @test algorithm.binds[] == 2
    end

    @testset "h_max bounds the step, divides nothing, and is recorded resolved against the frame (§9.2, §10.5, D-449)" begin
        feedback_build = build(feedback_model())
        multirate_build = build(MultiRate())   # discrete work: three rows
        refused(; kw...) = diagnostics(failure(() -> Deployment(multirate_build;
                                                              merge((; Δt_base = 1//500), NamedTuple(kw))...)))
        # No bound, a bound at the frame and one above it are one trajectory, so
        # they deploy as one value, the bound resolved to the frame.
        unbounded = Deployment(feedback_build; Δt_frame = 1//100)
        for spelled in (Deployment(feedback_build; Δt_frame = 1//100, h_max = 1//100),
                        Deployment(feedback_build; Δt_frame = 1//100, h_max = 1//50),
                        Deployment(feedback_build; Δt_frame = 1//100, h_max = 7))
            @test spelled == unbounded && hash(spelled) == hash(unbounded)
            @test spelled.h_max === unbounded.h_max === 1//100
        end
        # A bound below the frame is a different deployment.
        bounded = Deployment(feedback_build; Δt_frame = 1//100, h_max = 1//400)
        @test bounded.h_max === 1//400 && bounded != unbounded
        # A bound need divide nothing: with discrete work, `Δt_frame = 1//500`,
        # `Δt_base = 1//300` and `h_max = 3//2000` deploy, the bound a ratio of
        # the unit `gcd(1//500, 1//300) = 1//1500`.
        deployment = Deployment(multirate_build; Δt_frame = 1//500, Δt_base = 1//300,
                                h_max = 3//2000)
        @test (deployment.lattice.frame, deployment.lattice.base, deployment.lattice.bound) ==
              (3, 5, 9//4)
        # `h_max` is a premise of its own, exact, positive and finite.
        d = only(refused(Δt_frame = 1//500, h_max = 0.001))
        @test d isa DeploymentInvalid && d.parameter === :h_max && d.reason === :inexact &&
              d.value === 0.001
        for bad in (0, -1//500, 1//0)
            d = only(refused(Δt_frame = 1//500, h_max = bad))
            @test d.parameter === :h_max && d.reason === :range && d.value == bad
        end
        d = only(refused(Δt_frame = 1//500, h_max = "1//1000"))
        @test d.parameter === :h_max && d.reason === :not_a_quantity
        # `Δt_base` is a premise of its own, positive and finite (D-445).
        for bad in (0, -1//300, 1//0)
            d = only(refused(Δt_frame = 1//500, Δt_base = bad))
            @test d.parameter === :Δt_base && d.reason === :range && d.value == bad
        end
        # Every check whose premise holds runs (D-229): a bound's fault skips
        # nothing, since the anchor loop reads `Δt_base` alone.
        @test Set((d.parameter, d.reason)
                  for d in refused(Δt_frame = 1//500, Δt_base = 3//250, h_max = 0)) ==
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
            sim = Simulation(feedback_model(; k, ω, ζ); Δt_frame = h, algorithm)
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
        sim = Simulation(model; Δt_frame = 1//10, algorithm = Heun())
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
            rotor_sim = Simulation(rotor_model; Δt_frame = h, algorithm = Heun())
            init!(rotor_sim)
            run!(rotor_sim; t_end = 1.5)
            @test modes(rotor_sim, "s").count == 1
            abs(modes(rotor_sim, "s").t_fired - π / 3)
        end
        coarse_error, fine_error = stamp_error(1//10), stamp_error(1//40)
        @test coarse_error < 5e-3
        @test 10 < coarse_error / fine_error < 24               # h²: ×16 over two halvings

        # The frame-top claims never depended on the method: an epoch-caused edge
        # falls through to fire at the indexed grid time bitwise under Heun too.
        fed_sim = Simulation(fed(Stamper(0.5), "sig"); Δt_frame = 1//10, algorithm = Heun())
        init!(fed_sim, set(u = (in = 0.0,)))
        step!(fed_sim; t_plus = 0.3)
        stage!(fed_sim, "in" => 1.0)                   # frame 4's drain, at its frame top
        step!(fed_sim; t_plus = 0.3)
        @test modes(fed_sim, "c").t_fired == Float64(4 * fed_sim.model.deployment.Δt_frame)
    end

    @testset "gate 4: the second backend holds the §9.8 invariant" begin
        sim = Simulation(feedback_model(); Δt_frame = 1//1000, algorithm = Heun())
        init!(sim, set(u = (ref = 0.0,)))
        integrate!(sim, 1e-3)
        @test allocated_bytes(integrate!, sim, 1e-3) == 0
        # The localizing frame allocates exactly its two boundaries' publications,
        # the t* one's and the frame top's — the framework-side carve-out (§9.8,
        # §11.2) — as under RK4 (gate 3).
        bouncer_sim = Simulation(single(Bouncer(1.0, 0.07)); Δt_frame = 1//10, algorithm = Heun())
        init!(bouncer_sim; log_signals = false, log_status = false)
        publish_bytes = allocated_bytes(publish!, bouncer_sim, bouncer_sim.data_plane.roster)
        no_mask = Bool[]                    # the advance's argument (D-260, D-261)
        hooks = LoopHooks(bouncer_sim, bouncer_sim.data_plane.roster, nothing, no_mask)
        init!(bouncer_sim; log_signals = false, log_status = false); frame!(bouncer_sim.model, 1, hooks)   # warm the localizing frame
        init!(bouncer_sim; log_signals = false, log_status = false)
        @test allocated_bytes(frame!, bouncer_sim.model, 1, hooks) == 2 * publish_bytes
        # One honoured requester adds the scan of its buffer and no allocation
        # (§13.5, D-316).
        requested_sim = Simulation(requested_bouncer(); Δt_frame = 1//10, algorithm = Heun())
        init!(requested_sim; log_signals = false, log_status = false)
        requested_bytes = allocated_bytes(publish!, requested_sim, requested_sim.data_plane.roster)
        honoured_mask = Bool[false]
        requested_hooks = LoopHooks(requested_sim, requested_sim.data_plane.roster, nothing, honoured_mask)
        init!(requested_sim; log_signals = false, log_status = false); frame!(requested_sim.model, 1, requested_hooks)
        init!(requested_sim; log_signals = false, log_status = false)
        @test allocated_bytes(frame!, requested_sim.model, 1, requested_hooks) == 2 * requested_bytes
    end

    @testset "the second backend is generic over the scalar (§7.2)" begin
        dual_model = Model(feedback_model(), D8; Δt_frame = 1//1000, algorithm = Heun())
        init!(dual_model, set(u = (ref = D8(0.7),)))
        frames!(dual_model, 50)                # `run!` to 0.05
        @test state(dual_model, "plant").q isa SVector{2,D8}
    end

    test_seam_protocol()
end


function test_seam_protocol()
    @testset "a rejected attempt leaves no trace: the retry starts from the step's start, and the run publishes the unrejected one bit for bit (§10.2, §10.3, D-452)" begin
        # Every third attempt is rejected and retried at the same length. The
        # rejected attempts ran both stages, so the state buffer, the clock and
        # the table held their scratch; the drain at frame 3 makes that frame's
        # first attempt read a written table, and every later step's a fresh one.
        plain, rejecting = seam_sim(Scheduled(1/16)), seam_sim(Scheduled(1/16; every = 3))
        for sim in (plain, rejecting)
            init!(sim, set(u = (ref = 0.7,)))
            step!(sim; frames = 2)
            stage!(sim, "ref" => 1.0)
            step!(sim; frames = 6)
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
        # in the steps shaped from `t*` alike.
        localized = [Simulation(stamped(); Δt_frame = 1//10, h_min = 1//2^20, algorithm) for algorithm in
                     (Scheduled(1/40), Scheduled(1/40; every = 3))]
        for sim in localized
            init!(sim)
            run!(sim; t_end = 0.5)
        end
        @test modes(localized[1], "s").t_fired ≈ 0.315 atol = 1e-6
        @test same_snapshots(logged_cells(localized[2]), logged_cells(localized[1]))
        # A retry from `t*` never passes the end of its span (D-446, D-460).
        # Over dyadic periods the stamper's `t*` ends step 11, and the span's
        # rest to 3/8 takes two equal steps. Attempt 12, the first of them, is
        # rejected for four times its length, and the retry is shaped back to
        # the span's end, one step where the straight run takes two.
        straight, grown = [Simulation(stamped(); Δt_frame = 1//8, h_min = 1//2^20, algorithm) for algorithm in
                           (Scheduled(1/32), Scheduled(1/32; rejected = (12,), factor = 4.0))]
        for sim in (straight, grown)
            init!(sim)
            run!(sim; t_end = 0.5)
        end
        @test grown.model.stepper.attempts == straight.model.stepper.attempts == 17
        @test series(grown, reads()).t == series(straight, reads()).t[[1:12; 14:end]]
        @test series(grown, reads()).t[13] == 3/8
    end

    @testset "a proposal is clamped to h_max and the span divided equally, a rejection's proposal is the retry's, and a shortened step ends at the clock plus its length (§10.2, §10.5, D-452, D-460)" begin
        # Every period is dyadic, so each clock below is exact. The proposal of
        # 0.1 is clamped to `h_max = 1/16`, so the span to the due instant at
        # 3/32 takes two steps of 3/64. Attempt 2, offered the second, is
        # rejected for a quarter of it, so the retry divides the rest into four
        # and the step ends at 15/256, a boundary on no lattice, and the next
        # step takes the span's rest to 3/32.
        model = Model(seam_rig(); Δt_frame = 1//8, Δt_base = 1//32, h_max = 1//16,
                      h_min = 1//2^20, algorithm = Scheduled(0.1; rejected = (2,), factor = 0.25))
        init!(model, set(u = (ref = 0.7,)))
        hooks = RecordingHooks(model, 0, Float64[], false)
        frame!(model, 1, hooks)
        frame!(model, 2, hooks)
        stepper = model.stepper
        @test hooks.boundaries == [3/64, 15/256, 3/32, 1/8, 3/16, 1/4]
        @test stepper.lengths == [3/64, 3/256, 9/256, 1/32, 1/16, 1/16]
        @test stepper.attempts == 7
        @test stepper.starts[3] == stepper.starts[2]
        @test state(model, "a").n == 1 + 2         # the ticks at 3/32 and 3/16, at their instants
        # A localized event inside a step a rejection shortened still fires at
        # its crossing. Attempt 13 is offered 0.3 to 0.325 and rejected, and the
        # retry from 0.3 divides the span into five, so it ends at 0.32, past
        # the crossing at 0.315.
        sim = Simulation(stamped(); Δt_frame = 1//10,
                         h_min = 1//2^20, algorithm = Scheduled(1/40; rejected = (13,), factor = 0.8))
        init!(sim)
        run!(sim; t_end = 0.5)
        stepper = sim.model.stepper
        @test first(stepper.starts[13]) === first(stepper.starts[14]) === 0.3
        @test modes(sim, "s").count == 1
        @test modes(sim, "s").t_fired ≈ 0.315 atol = 1e-6
        @test 0.3 < modes(sim, "s").t_fired < 0.3 + 0.8 * 0.025
    end

    @testset "the notice reaches the backend where a handler fired, a tick ran, a drain wrote, and at init! and overlay!, never at a restore, and the same under one advance and many (§10.2, §12.6, D-452)" begin
        # One step a span: frame tops at k/8, ticks every 3/32. The tick at 3/8
        # lands on a frame top. The notices are recorded as the attempt count
        # they arrived at: boundary zero's at 0, a tick's after its step, and
        # frame 4's drain at its top, after the 3/8 tick's.
        notices = [0, 1, 3, 5, 6, 6, 7, 9, 11, 12]
        once, stepped = seam_sim(Scheduled(0.2)), seam_sim(Scheduled(0.2))
        init!(once, set(u = (ref = 0.7,)))
        step!(once; frames = 3)
        stage!(once, "ref" => 1.0)
        step!(once; frames = 3)
        # the same frames one advance at a time: only a drain that wrote notifies at a top
        init!(stepped, set(u = (ref = 0.7,)))
        foreach(_ -> step!(stepped), 1:3)
        stage!(stepped, "ref" => 1.0)
        foreach(_ -> step!(stepped), 1:3)
        @test once.model.stepper.notices == stepped.model.stepper.notices == notices
        @test same_snapshots(logged_cells(stepped), logged_cells(once))
        # `overlay!` notifies; a restore hands the carried state back and does not.
        cp = checkpoint(once)
        overlay!(once, set(u = (ref = 0.5,)))
        @test once.model.stepper.notices == [notices; 12]
        restore!(once, cp)
        @test once.model.stepper.notices == [notices; 12]
        # A handler that fires notifies at its boundary: the stamper's `t*`, in
        # frame 4's one step.
        sim = Simulation(stamped(); Δt_frame = 1//10, h_min = 1//2^20, algorithm = Scheduled(0.2))
        init!(sim)
        run!(sim; t_end = 0.5)
        @test sim.model.stepper.notices == [0, 4]
    end

    @testset "a checkpoint carries the stepper's state, and a restore followed by a step is the unrestored run bit for bit (§12.6, D-274, D-452)" begin
        # The stepper carries its proposal and its attempt count. A restore that
        # dropped the count would reject attempts 5 and 9 again.
        algorithm = Scheduled(1/16; rejected = (5, 9, 14, 20), factor = 0.5)
        original = seam_sim(algorithm)
        init!(original, set(u = (ref = 0.7,)))
        @test trace(original).header.state.stepper == (1/16, 0)
        step!(original; frames = 3)
        cp = checkpoint(original)
        stepper = original.model.stepper
        @test cp.state.stepper == (stepper.proposal, stepper.attempts) && stepper.attempts > 9
        attempts_at_cp, accepted_at_cp = stepper.attempts, length(stepper.lengths)
        step!(original; frames = 4)
        resumed = seam_sim(algorithm)
        restore!(resumed, cp)
        step!(resumed; frames = 4)
        resumed_stepper = resumed.model.stepper
        @test resumed_stepper.attempts == stepper.attempts > attempts_at_cp
        @test resumed_stepper.lengths == stepper.lengths[(accepted_at_cp + 1):end]
        cells = logged_cells(original)
        after = retained_part(cells, cells.boundary .≥ first(series(resumed, reads()).boundary))
        @test same_snapshots(logged_cells(resumed), after)
        # The model's own pair: a state taken from a standalone model and
        # restored into a fresh one.
        model = Model(seam_rig(); Δt_frame = 1//8, Δt_base = 1//32, h_min = 1//2^20, algorithm)
        init!(model, set(u = (ref = 0.7,)))
        frames!(model, 3)
        model_state = checkpoint(model)
        @test model_state.stepper == (model.stepper.proposal, model.stepper.attempts)
        twin = Model(seam_rig(); Δt_frame = 1//8, Δt_base = 1//32, h_min = 1//2^20, algorithm)
        restore!(twin, model_state)
        frames!(model, 4)
        frames!(twin, 4)
        @test state(twin, "plant").q === state(model, "plant").q
        @test twin.stepper.lengths == model.stepper.lengths[(end - length(twin.stepper.lengths) + 1):end]
        # The trace's header is detached and replays through the same attempts.
        replayed = seam_sim(algorithm)
        init!(replayed, set(u = (ref = 0.7,)))
        replay!(replayed, trace(original))
        @test replayed.model.stepper.lengths == stepper.lengths
        replayed_cells, original_cells = logged_cells(replayed), logged_cells(original)
        @test same_snapshots(retained_part(replayed_cells, 2:length(replayed_cells.t)),
                             retained_part(original_cells, 2:length(original_cells.t)))
    end

    @testset "a cursor frame names the attempt, rendered past the first (§13.4, D-452)" begin
        # Attempt 1 offers 0.02, whose second stage at 0.02 is short of the
        # trip; it is rejected for four times its length, which divides the
        # frame into two, and attempt 2's second stage, at 0.05, trips.
        model = Model(fed(Tripwire(0.05), "arm"); Δt_frame = 1//10,
                      h_min = 1//2^20, algorithm = Scheduled(0.02; rejected = (1,), factor = 4.0))
        init!(model, set(u = (in = true,)))
        err = failure(() -> frame!(model, 1))
        @test err isa StepError{Tripped}
        @test err.cursor == CursorFrame("c", :x_deriv, :integrate, 2, 2)
        @test err.t == 0.05 && err.boundary == 0
        @test occursin("integration stage 2 in attempt 2 of the frame from boundary 0",
                       sprint(showerror, err))
    end

    @testset "a rejected trial is discarded unread: a nonfinite one raises nothing (§13.4, D-157, D-452)" begin
        poisoned, clean = seam_sim(Scheduled(1/16; every = 2, poison = true)),
                          seam_sim(Scheduled(1/16; every = 2))
        for sim in (poisoned, clean)
            init!(sim, set(u = (ref = 0.7,)))
            step!(sim; frames = 4)
        end
        @test lifecycle(poisoned) === :initialized
        @test same_snapshots(logged_cells(poisoned), logged_cells(clean))
    end

    @testset "a step that reaches the span's end takes its clock where the float sum would miss it (§10.2, §10.5, D-452)" begin
        # From 0.03 the span's rest is 0.27, and 0.03 + 0.27 is one ulp past 0.3,
        # so every end below is written from the frame top's index or missed.
        Δt = Float64(3//10)
        short = 0.1 * Δt
        @test short + (Δt - short) != Δt
        ramp() = Model(Group((; r = BareRamp())); Δt_frame = 3//10,
                       h_min = 1//2^20, algorithm = Scheduled(1.0; rejected = (1,), factor = 0.1))
        # A first offer: attempt 1 is rejected for a tenth of the frame, and the
        # next step is offered the rest of the span.
        model = ramp()
        init!(model)
        hooks = RecordingHooks(model, 0, Float64[], false)
        frame!(model, 1, hooks)
        @test hooks.boundaries == [short, Δt] && model.exec.clock.t === Δt
        # A retry: the second step is offered `short`, rejected for a hundred
        # times that, and the retry is clamped to the span's rest. The same on a
        # model with localized events, whose loop moves the step's end.
        for root in (Group((; r = BareRamp())), stamped())
            model = Model(root; Δt_frame = 3//10,
                          h_min = 1//2^20, algorithm = Scheduled(short; rejected = (2,), factor = 100.0))
            init!(model)
            hooks = RecordingHooks(model, 0, Float64[], false)
            frame!(model, 1, hooks)
            @test hooks.boundaries == [short, Δt] && model.exec.clock.t === Δt
            @test model.stepper.attempts == 3
        end
        # A localized step's first retry is clamped to the span's end, not to the
        # end it was first offered: rejected at 1/32 for four times that, it takes
        # the whole frame.
        localized = Model(stamped(); Δt_frame = 1//8,
                          h_min = 1//2^20, algorithm = Scheduled(1/32; rejected = (1,), factor = 4.0))
        init!(localized)
        frame!(localized, 1)
        @test localized.stepper.lengths == [1/8]
        # The bare primitive's retry never passes the length it was given.
        bare = Model(Group((; r = BareRamp())); Δt_frame = 1//8,
                     h_min = 1//2^20, algorithm = Scheduled(1/16; rejected = (1,), factor = 4.0))
        init!(bare)
        integrate!(bare, 1/16)
        @test bare.stepper.lengths == [1/16] && bare.exec.clock.t === 1/16
    end

    @testset "a localized event that never fires leaves the trajectory bit-identical to the same model without it, under a bound and under a proposal (§10.4, §10.5, D-455)" begin
        # A lag driven by a sine beside a comparator whose threshold it never
        # reaches. The localized twin runs every step through the localization
        # loop, the other the bare path. Under a bound of a third of a 0.1 s
        # frame, and under a stub proposing 1/40, a step's float distance from
        # clock to clock is not its length, so the loop must integrate by the
        # length the bare path takes.
        lagged(localized) = Group((; src = Source(t -> sin(3t)), lag = FirstOrderLag(τ = 0.3),
                                    cmp = Comparator(; threshold = 10.0, localized));
                                  local_wires = ("src/y" => "lag/u", "lag/y" => "cmp/u"))
        for (kw, h) in (((; h_max = 1//30), Float64(1//30)), ((; algorithm = Scheduled(1/40), h_min = 1//2^20), 1/40))
            (localized, bare) = map((true, false)) do policy
                sim = Simulation(lagged(policy); Δt_frame = 1//10, kw...)
                init!(sim)
                run!(sim; t_end = 3.0)
                sim
            end
            @test localized.model.exec.has_localized && !bare.model.exec.has_localized
            ends = series(bare, reads()).t
            @test any(!=(h), diff(ends))
            @test same_snapshots(logged_cells(localized), logged_cells(bare))
            @test state(localized, "lag") === state(bare, "lag")
        end
    end

    @testset "an accepted trial is checked before it is committed, and the report reads the trial (§13.4, D-157, D-452)" begin
        # Attempt 3, the first of frame 2, is accepted with an infinite trial.
        model = Model(Group((; r = BareRamp())); Δt_frame = 1//4, h_min = 1//2^20, algorithm = Scheduled(1/8; spoil = 3))
        init!(model)
        frame!(model, 1)
        err = failure(() -> frame!(model, 2))
        @test err isa StepError{NonfiniteState}
        @test err.cause.value == Inf && err.cause.t == 3/8
        @test err.cursor == CursorFrame("r", :none, :integrate, 0, 1)
        @test all(isfinite, model.exec.xbuf)       # the trial never reached the state buffer
        @test CursorFrame("r", :x_deriv, :integrate, 2, 1) != CursorFrame("r", :x_deriv, :integrate, 2, 2)
    end

    @testset "init! resets the stepper's carried state, so a run is a function of its condition (§2.4, §10.2, D-452)" begin
        algorithm = Scheduled(1/16; rejected = (5, 9), factor = 0.5)
        fresh, again = seam_sim(algorithm), seam_sim(algorithm)
        init!(fresh, set(u = (ref = 0.7,)))
        step!(fresh; frames = 3)
        init!(again, set(u = (ref = 0.7,)))
        step!(again; frames = 2)                   # leaves the stepper past attempt 5
        init!(again, set(u = (ref = 0.7,)))
        @test trace(again).header.state.stepper == trace(fresh).header.state.stepper == (1/16, 0)
        step!(again; frames = 3)
        @test again.model.stepper.attempts == fresh.model.stepper.attempts
        @test same_snapshots(logged_cells(again), logged_cells(fresh))
    end

    @testset "a model with no continuous state never asks its stepper for a proposal (§10.2, D-156, D-452)" begin
        # One step a frame, though the backend's standing proposal is 0.03.
        model = Model(Group((; a = TickCounter())); Δt_frame = 1//10, Δt_base = 1//10, h_min = 1//2^20, algorithm = Scheduled(0.03))
        init!(model)
        hooks = RecordingHooks(model, 0, Float64[], false)
        frame!(model, 1, hooks)
        @test hooks.boundaries == [Float64(1//10)] && model.stepper.attempts == 0
    end

    @testset "a proposal that would not advance the clock is lifted to the floor, and one that is not a number is refused as the backend's bug (§10.2, D-452, D-460)" begin
        # At t₀ = 1 a length of 1e-20 is below the clock's resolution. The clamp
        # into `[h_min, h_max]` lifts it, `0.0` and `-0.1` to the floor, so the
        # frame takes four steps of 1/32, and it would read `NaN` as the whole
        # span. The frame names integration and no component, since no stage ran.
        for proposal in (0.0, -0.1, 1e-20)
            model = Model(Group((; r = BareRamp())); Δt_frame = 1//8, h_min = 1//32, algorithm = Scheduled(proposal))
            init!(model; t0 = 1.0)
            frame!(model, 1)
            @test model.stepper.lengths == fill(1/32, 4) && model.exec.clock.t == 1.125
        end
        model = Model(Group((; r = BareRamp())); Δt_frame = 1//8, h_min = 1//32, algorithm = Scheduled(NaN))
        init!(model; t0 = 1.0)
        err = failure(() -> frame!(model, 1))
        @test err isa StepError && err.cause isa InternalInvariant
        @test err.t == 1.0 && model.stepper.attempts == 0
        @test err.cursor == CursorFrame(nothing, :none, :integrate, 0, 0)
        # A retry is shaped the same way: rejected for none of its length, it
        # takes the floor, and the next step the span's rest in two.
        model = Model(Group((; r = BareRamp())); Δt_frame = 1//8,
                      h_min = 1//2^20, algorithm = Scheduled(1/16; rejected = (1,), factor = 0.0))
        init!(model)
        frame!(model, 1)
        @test model.stepper.attempts == 4 && model.stepper.lengths[1] == 1/2^20
        @test model.exec.clock.t == 1/8
        # An infinite proposal asks for all it may have, and takes the span.
        model = Model(Group((; r = BareRamp())); Δt_frame = 1//8, h_min = 1//2^20, algorithm = Scheduled(Inf))
        init!(model)
        frame!(model, 1)
        @test model.stepper.lengths == [1/8]
    end

    @testset "the attempt loop allocates nothing, rejections included (§9.8, D-452)" begin
        model = Model(seam_rig(); Δt_frame = 1//8, Δt_base = 1//32,
                      h_min = 1//2^20, algorithm = Scheduled(1/16; every = 2, factor = 0.5, record = false))
        init!(model, set(u = (ref = 0.7,)))
        # Every frame here takes the floor and reports its warning (D-460), and a
        # report allocates its record until the model's ring is full (§11.8).
        # Nothing drains a standalone model's ring, so past `DIAG_RING` frames
        # the attempt loop is read alone.
        frames!(model, DIAG_RING)
        attempts = model.stepper.attempts
        first_frame = DIAG_RING + 1
        @test sum(k -> allocated_bytes(frame!, model, k), first_frame:first_frame + 7) == 0
        @test model.stepper.attempts > attempts
    end

    @testset "dense! is handed the flow at the step's end through every root-finding of a step, and the default reads each derivative at its own end (§10.2, §10.4, D-534)" begin
        # The step from 0.6 to 0.7 s root-finds both events in its first segment
        # and fires `a`, and its rest from `t*` localizes `b`: two end points.
        sim = Simulation(recharger_stamped(); Δt_frame = 1//10, algorithm = Recorded(RK4(), false))
        init!(sim)
        run!(sim; t_end = 0.8)
        @test modes(sim, "a").count == modes(sim, "b").count == 1
        @test 0.6 < modes(sim, "a").t_fired < modes(sim, "b").t_fired < 0.7
        calls = sim.model.stepper.calls
        @test length(unique(last.(calls))) == 2
        @test all(isequal(ẋ₁, recharger_flow(x₁)) for (_, ẋ₁, x₁) in calls)
        # The default over literal ends of `t³` and `1 + t - t³/4` on a step of
        # 2 s, whose cubic Hermite is each cubic itself.
        stepper = bind_stepper(RK4(), Float64, 2)
        (x₀, ẋ₀) = start_point(stepper)
        copyto!(x₀, [0.0, 1.0]); copyto!(ẋ₀, [0.0, 1.0]); copyto!(end_point(stepper), [8.0, 1.0])
        x̂ = zeros(2)
        dense!(stepper, x̂, [12.0, -2.0], 0.25, 2.0)
        @test x̂ ≈ [0.125, 1.46875] atol = 1e-14
        dense!(stepper, x̂, [12.0, -2.0], 0.75, 2.0)
        @test x̂ ≈ [3.375, 1.65625] atol = 1e-14
    end

    @testset "a backend may return other vectors from start_point and end_point after each attempt, and localizes bit for bit as one that keeps its own (§10.2, §10.4, D-534)" begin
        (kept, alternating) = map((false, true)) do alternate
            sim = Simulation(recharger_stamped(); Δt_frame = 1//10, algorithm = Recorded(RK4(), alternate))
            init!(sim)
            run!(sim; t_end = 0.8)
            sim
        end
        @test !isempty(alternating.model.stepper.calls)
        @test isequal(alternating.model.stepper.calls, kept.model.stepper.calls)
        @test modes(alternating, "a") === modes(kept, "a") && modes(alternating, "b") === modes(kept, "b")
        @test same_snapshots(logged_cells(alternating), logged_cells(kept))
    end
end
