# --- runtime failures (§13.4; increment 24) -------------------------------------
# The execution cursor written per dispatch and per phase transition, the one
# catch site wrapping into `StepError` against it, an `InterruptException`
# included, then the `isfinite` sweep over `x` as the
# boundary's first act and the replay pointer it names. The fixtures are library
# components (`Tripwire`, `Mine`, `Landmine`, `Sapper`, `Primer`, `Interrupter`,
# `Diverger`, `Consumer`, `LateDiverger`); the models below live at top level for
# `code_rules.md`'s local-scope reason.

# The interrupter armed by its own ramp: `q = t` crosses the trigger's level at
# boundary 2, so frame 3's integrate is the first that raises the interrupt.
interrupted() = Group((c = Interrupter(), trig = Trigger(0.15));
                      local_wires = ("c/q" => "trig/sig", "trig/on" => "c/arm"))

# The ramp whose armed RHS runs a hook inside the frame, after the frame top's
# stop-word read and before the mask's end, where another issuer can land
# ahead of a deferred interrupt.
struct HookedRamp <: AbstractComponent
    hook::Base.RefValue{Any}
end
HookedRamp() = HookedRamp(Ref{Any}(nothing))
x_init(::HookedRamp) = (q = 0.0,)
u_types(::HookedRamp) = (arm = Bool,)
y_types(::HookedRamp) = (q = Float64,)
y_state(::HookedRamp, (; x)) = (q = x.q,)
x_deriv(c::HookedRamp, (; x, u)) = (u.arm && c.hook[](); (q = one(x.q),))
hooked_ramp(c) = Group((c = c, trig = Trigger(0.15));
                       local_wires = ("c/q" => "trig/sig", "trig/on" => "c/arm"))

# A ramp whose boundary event, holding once `q` reaches 0.15, raises an
# `InterruptException` from its handler: a throw at frame 2's top boundary, the
# clock already on the top and nothing published (§13.4).
struct TopInterrupter <: AbstractComponent end
x_init(::TopInterrupter) = (q = 0.0,)
y_types(::TopInterrupter) = (q = Float64,)
y_state(::TopInterrupter, (; x)) = (q = x.q,)
x_deriv(::TopInterrupter, (; x)) = (q = one(x.q),)
top_guard(::TopInterrupter, (; x)) = x.q ≥ 0.15
top_handler(::TopInterrupter, (; x)) =
    x.q ≥ 0.15 ? throw(InterruptException()) : (x = (q = x.q,),)
state_events(::TopInterrupter) = (cut = StateEvent(top_guard, top_handler; localized = false),)

# Hooks whose `settled!` raises an `InterruptException`: a throw after the
# boundary settled and before the caller saw it, in a frame or a restore.
struct InterruptingSettle <: FrameHooks end
frame_top!(::InterruptingSettle) = false
settled!(::InterruptingSettle) = throw(InterruptException())

# The self-interrupter under a stop request on its own ramp: the request holds
# at frame 3's publication, the frame whose integration sent the signal.
interrupter_watched() = Group((c = SelfInterrupter(0.22), trig = Trigger(0.25),
                               stop = StopRequest(reason = "ramp at level"));
                              local_wires = ("c/q" => "trig/sig", "trig/on" => "stop/u"))

# A test sending a real SIGINT runs under this: the signal raises rather than
# kills the process, and the default comes back after, the kill for a script
# and the prompt for a REPL. A worker process keeps the raise: Julia starts
# one without the kill, and the gate runs every file in one.
function sigint_raising(f)
    Base.exit_on_sigint(false)
    try
        f()
    finally
        Base.exit_on_sigint(!isinteractive() && Base.JLOptions().worker == 0)
    end
end

# The diverger and the innocent component downstream of it: `con` reads `div`'s
# state through the ordinary signal path, so a sweep running later than the
# integrate would blame the lookup rather than the component that blew up.
diverging() = Group((div = Diverger(), con = Consumer());
                    local_wires = ("div/q" => "con/in",), input_wires = ("in" => "div/arm",))

# A frame's hooks whose top throws, before the model touches any state: the
# cursor must name the drain, never the last frame's dispatch (§13.4, D-317).
struct ThrowingTop <: FrameHooks end
frame_top!(::ThrowingTop) = error("the top hook failed")
settled!(::ThrowingTop) = false

# A frame's hooks whose settle throws, after the boundary's stages ran: a throw
# of the framework's own code outside every dispatch (§13.4, D-502).
struct ThrowingSettle <: FrameHooks end
frame_top!(::ThrowingSettle) = false
settled!(::ThrowingSettle) = error("the settle hook failed")

# A stage behind a call, and a stage the compiler inlines that throws on a late
# branch. The compiler drops a cursor store that no call can read before the
# next store overwrites it (§13.4, D-502). Between two stages behind a call,
# the inlined one is where the first stage's name would outlive its dispatch.
struct BehindCall <: AbstractComponent end
x_init(::BehindCall) = nothing
y_types(::BehindCall) = (q = Float64,)
@noinline y_state(::BehindCall, (; t)) = (q = t,)

struct LateInlinedThrow <: AbstractComponent end
x_init(::LateInlinedThrow) = nothing
y_types(::LateInlinedThrow) = (q = Float64,)
@inline y_state(::LateInlinedThrow, (; t)) = t < 0.05 ? (q = 1.0,) : throw(Detonated())

# --- §9.5's always-on check at the write (D-235) --------------------------------
# Every fixture below conforms on the branch the probe sees at `t = 0` and
# diverges on the one a later frame takes — the case the probe cannot reach and
# the generated write refuses.

struct LateInteger <: AbstractComponent end
x_init(::LateInteger) = nothing
y_types(::LateInteger) = (q = Float64,)
y_state(::LateInteger, (; t)) = (q = t < 0.05 ? 1.0 : 0,)

# An array's mutability is a type parameter, not a leaf (D-238): the leafwise
# relation converted this write silently.
struct LateMutable <: AbstractComponent end
x_init(::LateMutable) = nothing
y_types(::LateMutable) = (v = SVector{2,Float64},)
y_state(::LateMutable, (; t)) = (v = t < 0.05 ? SVector(1.0, 2.0) : MVector(1.0, 2.0),)

struct LateExtraPort <: AbstractComponent end
x_init(::LateExtraPort) = nothing
y_types(::LateExtraPort) = (q = Float64,)
y_state(::LateExtraPort, (; t)) = t < 0.05 ? (q = 1.0,) : (q = 1.0, extra = 2.0)

struct LateMissingPort <: AbstractComponent end
x_init(::LateMissingPort) = nothing
y_types(::LateMissingPort) = (a = Float64, b = Float64)
y_state(::LateMissingPort, (; t)) = t < 0.05 ? (a = 1.0, b = 2.0) : (a = 1.0,)

struct LateScalarPort <: AbstractComponent end
x_init(::LateScalarPort) = nothing
y_types(::LateScalarPort) = (q = Float64,)
y_state(::LateScalarPort, (; t)) = t < 0.05 ? (q = 1.0,) : 1.0

# The names are the pairing: the same return in another order, at both seams.
struct ReorderedBarePort <: AbstractComponent end
x_init(::ReorderedBarePort) = nothing
y_types(::ReorderedBarePort) = @NamedTuple{a::Float64, b::Float64}
y_state(::ReorderedBarePort, (; t)) = t < 0.05 ? (a = 1.0, b = 2.0) : (b = 2.0, a = 1.0)

struct ScrambledPorts <: AbstractComponent end
x_init(::ScrambledPorts) = nothing
y_types(::ScrambledPorts) = (a = Float64, b = Float64)
y_state(::ScrambledPorts, (; t)) = (b = 2.0, a = 1.0)

struct ScrambledRate <: AbstractComponent end
x_init(::ScrambledRate) = (a = 1.0, b = 2.0)
y_types(::ScrambledRate) = (pa = Float64, pb = Float64)
y_state(::ScrambledRate, (; x)) = (pa = x.a, pb = x.b)
x_deriv(::ScrambledRate, (; x)) = (b = 0.0, a = 1.0)

struct LateIntegerRate <: AbstractComponent end
x_init(::LateIntegerRate) = (a = 1.0,)
y_types(::LateIntegerRate) = (q = Float64,)
y_state(::LateIntegerRate, (; x)) = (q = x.a,)
x_deriv(::LateIntegerRate, (; t)) = (a = t < 0.05 ? -1.0 : 0,)

struct LateIntegerProjection <: AbstractComponent end
x_init(::LateIntegerProjection) = (a = 1.0,)
y_types(::LateIntegerProjection) = (q = Float64,)
y_state(::LateIntegerProjection, (; x)) = (q = x.a,)
x_deriv(::LateIntegerProjection, (; x)) = (a = -10.0 * x.a,)
x_projection(::LateIntegerProjection, x) = x.a > 0.5 ? (a = x.a,) : (a = 0,)

# A projection that throws only on the state its own handler writes: the throw
# happens inside the fire walk, never at a routine boundary's projection.
struct DetonatedOnReset <: AbstractComponent end
x_init(::DetonatedOnReset) = (q = 0.0,)
y_types(::DetonatedOnReset) = (q = Float64,)
y_state(::DetonatedOnReset, (; x)) = (q = x.q,)
x_deriv(::DetonatedOnReset, (; x)) = (q = one(x.q),)
x_projection(::DetonatedOnReset, x) = x.q > 1.0 ? throw(Detonated()) : (q = x.q,)
detonated_reset_guard(::DetonatedOnReset, (; x)) = x.q ≥ 0.25
detonated_reset_handler(::DetonatedOnReset, (; x)) = (x = (q = 2.0,),)
state_events(::DetonatedOnReset) = (reset = StateEvent(detonated_reset_guard, detonated_reset_handler; localized = false),)

# The lawful late `Float64`: the constant branch under a `Dual` activation, which
# the write embeds as a zero-partial rather than refusing (§9.5, D-235).
struct DecayingBranch <: AbstractComponent end
x_init(::DecayingBranch) = (a = 1.0,)
y_types(::DecayingBranch) = (q = Float64,)
y_state(::DecayingBranch, (; x)) = (q = x.a > 0.5 ? 2.0 * x.a : 0.0,)
x_deriv(::DecayingBranch, (; x)) = (a = -10.0 * x.a,)

struct LateSuccessor <: AbstractComponent end
s_init(::LateSuccessor) = (n = 0.0,)
y_types(::LateSuccessor) = (u = Float64,)
y_state(::LateSuccessor, (; s)) = (u = s.n,)
s_update(::LateSuccessor, (; s, t)) = (n = t < 0.05 ? s.n + 1.0 : 0,)

# The probe sees the first firing; the second writes `k` at another type.
struct LateMode <: AbstractComponent end
m_init(::LateMode) = (k = 0,)
x_init(::LateMode) = nothing
y_types(::LateMode) = (k = Int,)
y_state(::LateMode, (; m)) = (k = m.k,)
late_mode_guard(::LateMode, (; m, t)) = t - 0.05 * (m.k + 1)
late_mode_handler(::LateMode, (; m)) = m.k == 0 ? (m = (k = m.k + 1,),) : (m = (k = 1.5,),)
state_events(::LateMode) = (fire = StateEvent(late_mode_guard, late_mode_handler; localized = true),)

# The probe sees the first firing; the second writes `m` as a scalar, not a NamedTuple.
struct LateModeScalar <: AbstractComponent end
m_init(::LateModeScalar) = (k = 0,)
x_init(::LateModeScalar) = nothing
y_types(::LateModeScalar) = (k = Int,)
y_state(::LateModeScalar, (; m)) = (k = m.k,)
late_mode_guard(::LateModeScalar, (; m, t)) = t - 0.05 * (m.k + 1)
late_mode_scalar_handler(::LateModeScalar, (; m)) = m.k == 0 ? (m = (k = m.k + 1,),) : (m = 5,)
state_events(::LateModeScalar) = (fire = StateEvent(late_mode_guard, late_mode_scalar_handler; localized = true),)

# A handler that returns no `NamedTuple` on the second firing.
struct LateHandlerReturn <: AbstractComponent end
m_init(::LateHandlerReturn) = (k = 0,)
x_init(::LateHandlerReturn) = nothing
y_types(::LateHandlerReturn) = (k = Int,)
y_state(::LateHandlerReturn, (; m)) = (k = m.k,)
late_mode_guard(::LateHandlerReturn, (; m, t)) = t - 0.05 * (m.k + 1)
late_return_handler(::LateHandlerReturn, (; m)) = m.k == 0 ? (m = (k = m.k + 1,),) : nothing
state_events(::LateHandlerReturn) = (fire = StateEvent(late_mode_guard, late_return_handler; localized = true),)

# The probe sees the first firing; the second returns `late`, whose keys the test picks.
struct LateHandlerKey{R<:NamedTuple} <: AbstractComponent
    late::R
end
m_init(::LateHandlerKey) = (k = 0,)
x_init(::LateHandlerKey) = nothing
y_types(::LateHandlerKey) = (k = Int,)
y_state(::LateHandlerKey, (; m)) = (k = m.k,)
late_mode_guard(::LateHandlerKey, (; m, t)) = t - 0.05 * (m.k + 1)
late_key_handler(c::LateHandlerKey, (; m)) = m.k == 0 ? (m = (k = m.k + 1,),) : c.late
state_events(::LateHandlerKey) = (fire = StateEvent(late_mode_guard, late_key_handler; localized = true),)

# A handler that writes the modes of a component that has none, on the second firing.
struct LateUndeclaredMode <: AbstractComponent end
x_init(::LateUndeclaredMode) = (q = 0.0,)
y_types(::LateUndeclaredMode) = (q = Float64,)
y_state(::LateUndeclaredMode, (; x)) = (q = x.q,)
x_deriv(::LateUndeclaredMode, _) = (q = 1.0,)
late_undeclared_guard(::LateUndeclaredMode, (; x)) = x.q - 0.05
late_undeclared_handler(::LateUndeclaredMode, (; t)) = t < 0.07 ? (x = (q = 0.0,),) : (m = (k = 1,),)
state_events(::LateUndeclaredMode) = (fire = StateEvent(late_undeclared_guard, late_undeclared_handler; localized = true),)

# A ramp `q = t` whose guard the test picks, a function of `q` and the input
# `arm`, with its policy. The probe calls it at `(0.0, false)`. A firing counts
# and records `q`.
struct ShiftingGuard{G} <: AbstractComponent
    guard::G
    localized::Bool
end
x_init(::ShiftingGuard) = (q = 0.0,)
m_init(::ShiftingGuard) = (k = 0, at = 0.0)
u_types(::ShiftingGuard) = (arm = Bool,)
y_types(::ShiftingGuard) = (q = Float64,)
y_state(::ShiftingGuard, (; x)) = (q = x.q,)
x_deriv(::ShiftingGuard, _) = (q = 1.0,)
shifting_guard(c::ShiftingGuard, (; x, u)) = c.guard(x.q, u.arm)
shifting_handler(::ShiftingGuard, (; x, m)) = (m = (k = m.k + 1, at = x.q),)
state_events(c::ShiftingGuard) = (fire = StateEvent(shifting_guard, shifting_handler; c.localized),)

function failures_runtime()
    @testset "the cursor names the last phase and no component after a quiet frame (§13.4, D-502)" begin
        sim = Simulation(feedback_model(); Δt_frame = 1//50)
        init!(sim, set(u = (ref = 0.0,)))
        step!(sim; t_end = 1.0)
        cursor = sim.model.exec.cursor
        # nothing is due at these frame tops, so the boundary takes the empty due
        # set and its last block is the event phase's round (§6.3, §10.5, D-445)
        @test cursor.phase === :round
        # every dispatch cleared the cursor as it returned
        @test cursor.comp == 0 && cursor.fn === FN_NONE
    end

    @testset "a throw in the frame's top hook names the drain, not a stale frame (§13.4, D-317)" begin
        model = Model(diverging(); Δt_frame = 1//10)
        init!(model, set(u = (in = false,)))
        frames!(model, 3)                               # the cursor holds frame 3's last dispatch
        err = failure(() -> frame!(model, 4, ThrowingTop()))
        @test err isa StepError{ErrorException}
        @test err.cursor == CursorFrame(nothing, :none, :drain, 0)
        @test err.boundary == 3 && err.host === :loop
        @test !model.consistent
        # An inconsistent model has no state to take, and the default linearization
        # no point to read (§12.6, §14.10, D-319).
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} checkpoint(model))
        @test d.op === :checkpoint && d.status === :inconsistent && d.legal == [:consistent]
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} linearize(
            model, taps(x = (q = get_state("div", :q),))))
        @test d.op === :linearize && d.status === :inconsistent && d.legal == [:consistent]
    end

    @testset "a throw outside every dispatch names the phase and no component (§13.4, D-502)" begin
        model = Model(diverging(); Δt_frame = 1//10)
        init!(model, set(u = (in = false,)))
        frames!(model, 3)
        # The frame's stages have all returned when the settle hook throws, so
        # the frame names the boundary's last phase and no stage of `con`,
        # the last one the sweep walked.
        err = failure(() -> frame!(model, 4, ThrowingSettle()))
        @test err isa StepError{ErrorException}
        @test err.cursor == CursorFrame(nothing, :none, :round, 1)
        @test err.boundary == 3 && err.host === :loop
    end

    @testset "a throw in an inlined stage names it, not the stage behind a call before it (§13.4, D-502)" begin
        sim = Simulation(Group((before = BehindCall(), late = LateInlinedThrow(), after = BehindCall()));
                         Δt_frame = 1//10)
        init!(sim)
        err = failure(() -> run!(sim; t_end = 5.0))
        @test err isa StepError{Detonated}
        @test err.cursor.path == "late" && err.cursor.fn === :y_state
    end

    @testset "a throw mid-integration names the component, `x_deriv` and the stage (§13.4)" begin
        sim = Simulation(fed(Tripwire(0.05), "arm"); Δt_frame = 1//10)
        init!(sim, set(u = (in = true,)))
        err = failure(() -> run!(sim; t_end = 5.0))
        @test err isa StepError
        @test err.cursor == CursorFrame("c", :x_deriv, :integrate, 2, 1)  # RK4's half-step evaluation, in the first attempt
        @test err.boundary == 0 && err.t == 0.05
        @test err.host === :loop                        # frame one, not boundary zero
        @test err.cause isa Tripped
        @test lifecycle(sim) === :errored
        record = termination(sim)
        @test record.source isa LoopError && record.source.exception === err   # the record retains the wrap
        @test latest(sim).t == 0.0                      # the failed frame published nothing
    end

    @testset "a throw in a handler names the event round (§13.4)" begin
        sim = Simulation(fed(Mine(), "sig"); Δt_frame = 1//10)
        init!(sim, set(u = (in = false,)))
        stage!(sim, "in" => true)                       # frame 1's drain arms the guard
        err = failure(() -> step!(sim; t_end = 5.0))
        @test err isa StepError{Detonated}
        @test err.cursor == CursorFrame("c", :handler, :round, 1)
        @test err.boundary == 0

        # The pointer is the frame-entry index actually recorded, not a constant.
        sim2 = Simulation(fed(Mine(), "sig"); Δt_frame = 1//10)
        init!(sim2, set(u = (in = false,)))
        @test step!(sim2; frames = 3, t_end = 5.0) == 3
        stage!(sim2, "in" => true)
        err = failure(() -> step!(sim2; t_end = 5.0))
        @test err isa StepError{Detonated} && err.boundary == 3
    end

    @testset "a bundle field missed past the probe is a `BundleFieldError` species (§13.2, §13.4, D-248)" begin
        sim = Simulation(single(LateRead()); Δt_frame = 1//100)
        init!(sim)
        err = failure(() -> run!(sim; t_end = 0.2))
        @test err isa StepError{BundleFieldError}
        @test err.cursor.fn === :y_state
        d = diagnostic(err)
        @test d.reason === :undeclared && d.field === :m && d.legal == [:x, :t]
        @test lifecycle(sim) === :errored

        # The author's own struct, missed just as late: unmatched, so the raw throw.
        own = Simulation(single(LateOwnMiss()); Δt_frame = 1//100)
        init!(own)
        @test failure(() -> run!(own; t_end = 0.2)) isa StepError{FieldError}
    end

    @testset "a throw inside boundary zero takes the catch with pointer 0 (§13.4, D-223, D-274)" begin
        # The same mine, armed by the *authored* condition: the guard holds against
        # the not-holding prior boundary zero establishes, so the handler fires
        # inside `init!` rather than inside the loop.
        sim = Simulation(fed(Mine(), "sig"); Δt_frame = 1//10)
        err = failure(() -> init!(sim, set(u = (in = true,))))
        @test err isa StepError
        @test err.cursor == CursorFrame("c", :handler, :round, 1)
        @test err.boundary == 0 && err.t == 0.0         # frame one's pointer too…
        @test err.host === :boundary_zero               # …so the host tells them apart
        @test err.cause isa Detonated

        # The service's disposition: back to `built`, no termination record, and
        # the advance entries meet §12.6's ordinary refusal.
        @test lifecycle(sim) === :built
        @test termination(sim) === nothing && !closed(sim.run)
        d =
            carried(@test_throws DiagnosticError{ServiceLifecycle} step!(sim; t_end = 5.0))
        @test d.op === :step! && d.status === :built
        d =
            carried(@test_throws DiagnosticError{ServiceLifecycle} run!(sim; t_end = 5.0))
        @test d.op === :run! && d.status === :built

        # No trace: the header is the checkpoint taken after boundary zero
        # publishes, so the throw left none, and `trace` refuses as at `built`.
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} trace(sim))
        @test d.op === :trace && d.status === :built

        # The reproduction is `init!` under the same condition (D-274): the same
        # frame, the same pointer, the same host, the same cause.
        sim2 = Simulation(fed(Mine(), "sig"); Δt_frame = 1//10)
        reproduced = failure(() -> init!(sim2, set(u = (in = true,))))
        @test reproduced isa StepError{Detonated}
        @test reproduced.cursor == err.cursor && reproduced.boundary == 0 && reproduced.t == err.t
        @test reproduced.host === :boundary_zero
        @test lifecycle(sim2) === :built

        # The remedy is a corrected condition, and `init!` re-establishes first.
        init!(sim, set(u = (in = false,)))
        @test lifecycle(sim) === :initialized
        @test step!(sim; t_end = 5.0) == 1
    end

    @testset "a throw in a guard trial names the localization trial (§13.4)" begin
        # Arrival, validation and the boundary rounds all sit on the grid before any
        # t* has occurred, so the off-grid guard is reachable by a trial alone.
        sim = Simulation(single(Landmine(1.0, 0.35, 0.1)); Δt_frame = 1//10)
        init!(sim)
        err = failure(() -> run!(sim; t_end = 5.0))
        @test err isa StepError{Detonated}
        @test err.cursor.path == "c" && err.cursor.fn === :guard && err.cursor.phase === :trial
        @test err.cursor.index ≥ 1
        @test err.boundary == 3 && 0.3 < err.t < 0.4    # strictly inside the frame
    end

    @testset "a throw in the arrival sweep names that phase (§13.4)" begin
        # The same guard, told a grid it is not deployed on: every frame top is now
        # "off the grid", so the first evaluation of the frame — the arrival sweep at
        # the segment's end — is the one that throws. The ordinal is deliberately not
        # asserted: `evaluate!` counts RHS evaluations within the phase, so the sweep
        # reads 0 and the ẋₙ₊₁ evaluation beside it 1.
        sim = Simulation(single(Landmine(1.0, 0.35, 0.03)); Δt_frame = 1//10)
        init!(sim)
        err = failure(() -> run!(sim; t_end = 5.0))
        @test err isa StepError{Detonated}
        @test err.cursor.path == "c" && err.cursor.fn === :guard &&
              err.cursor.phase === :arrival
        @test err.boundary == 0 && err.t == 0.1         # the frame top the integrate landed on
    end

    @testset "a throw in `s_update` or in `x_projection` names its own component (§13.4)" begin
        sim = Simulation(fed(Sapper(), "sig"); Δt_frame = 1//10, Δt_base = 1//10)
        init!(sim, set(u = (in = false,)))
        stage!(sim, "in" => true)
        err = failure(() -> step!(sim; t_end = 5.0))
        @test err isa StepError{Detonated}
        @test err.cursor.path == "c" && err.cursor.fn === :s_update && err.cursor.phase === :ticks

        projection_sim = Simulation(single(Primer(0.15)); Δt_frame = 1//10)
        init!(projection_sim)
        err = failure(() -> run!(projection_sim; t_end = 5.0))
        @test err isa StepError{Detonated}
        @test err.cursor.path == "c" && err.cursor.fn === :x_projection && err.cursor.phase === :project
        @test err.boundary == 1                         # `q` reaches the level in frame 2
    end

    @testset "a throw in a firing's projection names the projection, not the handler (§13.4)" begin
        sim = Simulation(single(DetonatedOnReset()); Δt_frame = 1//10)
        init!(sim)
        err = failure(() -> run!(sim; t_end = 5.0))
        @test err isa StepError{Detonated}
        @test err.cursor.path == "c" && err.cursor.fn === :x_projection
        # The firing's own, not the next boundary's routine projection: `q` reaches
        # the guard's level in frame 3, and a routine one would throw a frame later.
        @test err.cursor.phase === :round && err.boundary == 2
    end

    @testset "a failed frame is not counted, and the record ends at the last one (§13.4)" begin
        sim = Simulation(fed(Tripwire(0.25), "arm"); Δt_frame = 1//10)
        init!(sim, set(u = (in = true,)))
        err = failure(() -> step!(sim; frames = 5, t_end = 5.0))
        @test err isa StepError && err.boundary == 2    # frame 3 throws at its half step
        @test latest(sim).t == 0.2 && termination(sim).t == 0.2
    end

    @testset "an interrupt inside a model's frame leaves it not consistent and arrives wrapped (§13.4, §12.6, D-527)" begin
        # The flag says whether the stores are a settled boundary, whatever cut
        # the frame, so the checkpoint is refused after an interrupt as after any
        # throw, and a restore of an earlier state is the way back.
        same_state(a, b) = a.x == b.x && a.s == b.s && a.m == b.m && a.prior == b.prior &&
                           a.t == b.t && a.t₀ == b.t₀ && same_table(a.table, b.table)
        function refused_then_restored(model, before)
            d = carried(@test_throws DiagnosticError{ServiceLifecycle} checkpoint(model))
            @test d.op === :checkpoint && d.status === :inconsistent
            restore!(model, before)
            @test model.consistent && same_state(checkpoint(model), before)
        end

        # RK4's last stage: the clock already on the frame top and `x` at a stage
        # point, which the clock alone cannot tell from a settled top.
        staged = Model(fed(LastStage(), "arm"); Δt_frame = 1//10)
        init!(staged, set(u = (in = true,)))
        before = checkpoint(staged)
        err = failure(() -> frame!(staged, 1))
        @test err isa StepError{InterruptException}
        @test err.host === :loop && err.boundary == 0
        @test err.cursor == CursorFrame("c", :x_deriv, :integrate, 4, 1)
        @test staged.exec.clock.t == 0.1 && !staged.consistent
        refused_then_restored(staged, before)

        # An event handler at the frame-top boundary.
        top = Model(single(TopInterrupter()); Δt_frame = 1//10)
        init!(top)
        frame!(top, 1)
        before = checkpoint(top)
        err = failure(() -> frame!(top, 2))
        @test err isa StepError{InterruptException}
        @test err.host === :loop && err.boundary == 1
        @test err.cursor == CursorFrame("c", :handler, :round, 1)
        @test top.exec.clock.t == 0.2 && !top.consistent
        refused_then_restored(top, before)

        # The `settled!` hook, after the frame top settled.
        hooked = Model(fed(Interrupter(), "arm"); Δt_frame = 1//10)
        init!(hooked, set(u = (in = false,)))
        before = checkpoint(hooked)
        err = failure(() -> frame!(hooked, 1, InterruptingSettle()))
        @test err isa StepError{InterruptException}
        @test err.host === :loop && err.boundary == 0 && err.cursor.phase === :round
        @test hooked.exec.clock.t == 0.1 && !hooked.consistent
        refused_then_restored(hooked, before)
    end

    @testset "`frame!` refuses a model that is not consistent, before its top hook (§12.6, D-526, D-527)" begin
        function refused(model, k)
            t, x = model.exec.clock.t, copy(model.exec.xbuf)
            # `ThrowingTop` would arrive as a `StepError`, so its hook never ran
            d = carried(@test_throws DiagnosticError{ServiceLifecycle} frame!(model, k, ThrowingTop()))
            @test d.op === :frame! && d.status === :inconsistent && d.legal == [:consistent]
            @test !model.consistent && model.exec.clock.t == t && model.exec.xbuf == x
        end
        calm = set(u = (in = false,))
        model = Model(fed(Interrupter(), "arm"); Δt_frame = 1//10)
        refused(model, 1)                               # never initialized
        # `init!` lets its hook's throw through bare
        @test failure(() -> init!(model, calm; hooks = InterruptingSettle())) isa InterruptException
        refused(model, 1)                               # a door that threw

        # A cut frame whose clock already stands on the next frame's start, and
        # the two ways back.
        init!(model, calm)
        frame!(model, 1)
        before = checkpoint(model)
        @test failure(() -> frame!(model, 2, InterruptingSettle())) isa StepError
        @test model.exec.clock.t == 0.2
        refused(model, 3)
        restore!(model, before)
        frame!(model, 2)
        @test model.consistent && model.exec.clock.t == 0.2
        @test failure(() -> frame!(model, 3, InterruptingSettle())) isa StepError
        refused(model, 4)
        init!(model, calm)
        frame!(model, 1)
        @test model.consistent && model.exec.clock.t == 0.1
    end

    @testset "a restore an interrupt cuts leaves the model not consistent under host :restore (§12.6, §13.4, D-527)" begin
        model = Model(fed(Interrupter(), "arm"); Δt_frame = 1//10)
        init!(model, set(u = (in = false,)))
        frames!(model, 2)
        before = checkpoint(model)
        err = failure(() -> restore!(model, before; hooks = InterruptingSettle()))
        @test err isa StepError{InterruptException}
        @test err.host === :restore && err.boundary == 2 && err.t == 0.2
        # a restore runs no component, and its phase is its own, never the last frame's
        @test err.cursor == CursorFrame(nothing, :none, :restore, 0)
        @test !model.consistent                   # a door's throw, as `init!`'s
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} checkpoint(model))
        @test d.status === :inconsistent
        restore!(model, before)
        @test model.consistent && checkpoint(model).t == 0.2
        # …nor the drain a fresh model's cursor starts at
        fresh = Model(fed(Interrupter(), "arm"); Δt_frame = 1//10)
        err = failure(() -> restore!(fresh, before; hooks = InterruptingSettle()))
        @test err.cursor == CursorFrame(nothing, :none, :restore, 0)
    end

    @testset "a throw from the stepper's restore is the restore's, before the restored boundary settles (§12.6, §13.4, D-527, D-534)" begin
        # `Rigged` (test_lifecycle.jl) calls out inside the stepper's restore,
        # and the hooks' `settled!` throws a kind of its own after it.
        rig = Rigged()
        model = Model(fed(Interrupter(), "arm"); Δt_frame = 1//10, algorithm = rig)
        init!(model, set(u = (in = false,)))
        frames!(model, 2)
        before = checkpoint(model)
        rig.at_restore[] = () -> throw(DomainError(0.0, "the stepper's restore"))
        err = failure(() -> restore!(model, before; hooks = ThrowingSettle()))
        @test err isa StepError{DomainError}
        @test err.host === :restore && err.boundary == 2 && err.t == 0.2
        @test err.cursor == CursorFrame(nothing, :none, :restore, 0)
        @test !model.consistent
        rig.at_restore[] = Returns(nothing)
        restore!(model, before)
        @test model.consistent
    end

    @testset "a door's catch wraps an interrupt and leaves the model not consistent (§13.4, §12.6, D-441, D-527)" begin
        # The condition starts `q` past the handler's level, so the event fires in
        # boundary zero's first round, and in the overlay's settling likewise.
        past_level = at("c", set(x = (q = 0.2,)))
        model = Model(single(TopInterrupter()); Δt_frame = 1//10)
        err = failure(() -> init!(model, past_level))
        @test err isa StepError{InterruptException}
        @test err.host === :boundary_zero && err.boundary == 0
        @test err.cursor == CursorFrame("c", :handler, :round, 1)
        @test !model.consistent
        init!(model)                                    # the door reopens the model
        @test model.consistent

        frame!(model, 1)
        err = failure(() -> overlay!(model, past_level))
        @test err isa StepError{InterruptException}
        @test err.host === :overlay && err.boundary == 1
        @test !model.consistent
        init!(model)
        @test model.consistent

        # On a simulation the door's throw leaves it `built`, and `init!` legal again.
        sim = Simulation(single(TopInterrupter()); Δt_frame = 1//10)
        err = failure(() -> init!(sim, past_level))
        @test err isa StepError{InterruptException} && err.host === :boundary_zero
        @test lifecycle(sim) === :built
        init!(sim)
        @test lifecycle(sim) === :initialized
    end

    @testset "an interrupt thrown inside a frame ends the run errored under its StepError (§12.4, §13.4)" begin
        # The synchronous throw stands in for the one Julia forces after repeated
        # Ctrl-C, which no test can produce. The frame's catch wraps it like any
        # failure, and the type carries the disposition: a cut frame is a failure.
        sim = Simulation(interrupted(); Δt_frame = 1//10)
        init!(sim)
        err = failure(() -> step!(sim; frames = 5, t_end = 5.0))
        @test err isa StepError{InterruptException}
        @test err.host === :loop && err.boundary == 2   # frame 3's first stage
        @test lifecycle(sim) === :errored
        source = termination(sim).source
        @test source isa LoopError && source.exception === err
        # The cut frame published nothing, so the last published boundary is final.
        @test latest(sim).t == 0.2 && termination(sim).t == 0.2
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} checkpoint(sim))
        @test d.op === :checkpoint && d.status === :errored

        # Rostered, `run!` logs the failure and returns, the tail run as after any.
        rostered = Simulation(interrupted(); Δt_frame = 1//10)
        probe = TailProbe()
        attach!(rostered, probe, NoClaim())
        init!(rostered)
        logs, _ = Test.collect_test_logs() do
            run!(rostered; t_end = 5.0)
        end
        @test lifecycle(rostered) === :errored
        source = termination(rostered).source
        @test source isa LoopError && source.exception isa StepError{InterruptException}
        @test count(l -> l.level == Base.CoreLogging.Error, logs) == 1
        @test probe.log == [:init, :shutdown]
    end

    @testset "the run's frame index advances inside the frame's guarded sequence (§13.4, §11.5, D-317)" begin
        # A throw from the drain, the top hook's act after the index advanced:
        # the frame is cut like any, its pointer the boundary it started from, and
        # the index the clock's frame plus one. No fixture throws from inside the
        # drain, so the port of the harness writer's one face is replaced in place.
        sim = Simulation(fed(Interrupter(), "arm"); Δt_frame = 1//10)
        init!(sim, set(u = (in = false,)))
        step!(sim; frames = 2)
        harness(sim).ports[1] = BrokenPort()
        stage!(sim, "in" => true)
        err = failure(() -> step!(sim))
        @test err isa StepError{ErrorException} && err.host === :loop && err.boundary == 2
        @test err.cursor == CursorFrame(nothing, :none, :drain, 0)
        @test lifecycle(sim) === :errored
        @test sim.model.exec.clock.t == 0.2 && sim.run.frame == 3
    end

    @testset "a deferred interrupt after another issuer keeps that issuer as the source (§12.1, §12.4, D-268)" begin
        sigint_raising() do
            c = HookedRamp()
            sim = Simulation(hooked_ramp(c); Δt_frame = 1//10)
            sent, held = Ref(false), Ref(false)
            # inside frame 3's mask: the stop word first, then the signal it defers
            c.hook[] = () -> sent[] ||
                (sent[] = true; stop!(sim); interrupt_self(); held[] = sigint_pending())
            init!(sim)
            run!(sim; t_end = 5.0)
            @test held[] && lifecycle(sim) === :stopped   # the signal held, then taken as a stop
            @test termination(sim).source === ControlRequestedStop(:code)
            @test latest(sim).frame == 3 && !sigint_pending()   # raised at the mask's end
        end
    end

    @testset "a signal inside a frame is deferred to its unmask: the frame publishes and counts (§12.4, D-268)" begin
        sigint_raising() do
            sim = Simulation(single(SelfInterrupter(0.22)); Δt_frame = 1//10)
            init!(sim)
            run!(sim; t_end = 5.0)                      # returns normally: a stop, not a failure
            @test lifecycle(sim) === :stopped
            @test termination(sim).source === ControlRequestedStop(:interrupt)
            # Sent in frame 3's integration, raised only after its publication:
            # the interrupted frame's own boundary is final, not its predecessor.
            @test latest(sim).frame == 3 && termination(sim).t == latest(sim).t ≈ 0.3
            @test !sigint_pending()                     # taken at the unmask, nothing left
            # The count, against the synchronous carve-out's above: the
            # interrupted frame is one advanced.
            sim2 = Simulation(single(SelfInterrupter(0.22)); Δt_frame = 1//10)
            init!(sim2)
            @test step!(sim2; frames = 5, t_end = 5.0) == 3
            @test termination(sim2).source === ControlRequestedStop(:interrupt)
            @test !sigint_pending()
        end
    end

    @testset "a deferred interrupt yields to a stop request holding at the same publication (§12.4, §13.5, D-268)" begin
        sigint_raising() do
            sim = Simulation(interrupter_watched(); Δt_frame = 1//10)
            init!(sim)
            run!(sim; t_end = 5.0)
            @test termination(sim).source === ModelRequestedStop("stop", :y, "ramp at level")
            @test latest(sim).frame == 3 && !sigint_pending()
            # With the request ignored the same frame ends on the interrupt.
            unwatched = Simulation(interrupter_watched(); Δt_frame = 1//10)
            init!(unwatched)
            run!(unwatched; t_end = 5.0, ignore_stop_requests = :all)
            @test termination(unwatched).source === ControlRequestedStop(:interrupt)
            @test latest(unwatched).frame == 3 && !sigint_pending()
        end
    end

    @testset "a frame that throws with a signal pending ends errored under its own StepError (§12.4, §13.4, D-268)" begin
        sigint_raising() do
            sim = Simulation(single(SelfInterrupter(0.22; throws = true)); Δt_frame = 1//10)
            init!(sim)
            err = failure(() -> run!(sim; t_end = 5.0))
            @test err isa StepError{Exploded} && err.boundary == 2
            @test lifecycle(sim) === :errored
            @test termination(sim).source isa LoopError &&
                  termination(sim).source.exception isa StepError{Exploded}
            @test latest(sim).frame == 2                # the failed frame published nothing
            @test !sigint_pending()                     # consumed at the catch, never raised
        end
    end

    @testset "the rendering states the frame and the reproduction (§13.4, §13.2)" begin
        sim = Simulation(fed(Tripwire(0.05), "arm"); Δt_frame = 1//10)
        init!(sim, set(u = (in = true,)))
        err = failure(() -> run!(sim; t_end = 5.0))
        rendered = sprint(showerror, err)
        @test occursin("`c`", rendered) && occursin("x_deriv", rendered) &&
              occursin("stage 2", rendered)
        # The recipe follows the host (D-223, D-274). Frame one's failure takes the
        # general recipe at pointer 0, the halt restoring the header…
        @test occursin("replay!(sim2, trc); step!(sim2; t_to = 0.0); step!(sim2) reproduces it",
                       rendered) && !occursin("init!", rendered)
        # …and boundary zero's, on the same pointer, takes `init!`: no trace to
        # replay, and the `step!` it would refuse is not named.
        zero_sim = Simulation(fed(Mine(), "sig"); Δt_frame = 1//10)
        zero_rendered =
            sprint(showerror, failure(() -> init!(zero_sim, set(u = (in = true,)))))
        @test occursin("init!(sim2, condition) under the same condition reproduces it",
                       zero_rendered)
        @test !occursin("replay!", zero_rendered) && !occursin("step!", zero_rendered)
        # …and a settling's, under `overlay!`, names that door on the stopped state (D-429).
        armed_sim = Simulation(fed(Mine(), "sig"); Δt_frame = 1//10)
        init!(armed_sim, set(u = (in = false,)))
        step!(armed_sim; frames = 2)
        overlay_rendered =
            sprint(showerror, failure(() -> overlay!(armed_sim, set(u = (in = true,)))))
        @test occursin("overlay!(sim2, condition) on the same stopped state reproduces it",
                       overlay_rendered)
        @test !occursin("replay!", overlay_rendered) && !occursin("init!", overlay_rendered)
        # …and a restore's, which runs no phase of a frame, names the boundary and
        # `restore!` of the same checkpoint (§12.6).
        restore_rendered = sprint(showerror, StepError(CursorFrame(nothing, :none, :drain, 0),
                                                       0.2, 2, 0.2, :restore, Tripped()))
        @test startswith(restore_rendered, "StepError: restoring boundary 2 (t = 0.2):")
        @test occursin("restore!(sim2, cp) of the same checkpoint reproduces it",
                       restore_rendered)
        @test !occursin("drain", restore_rendered) && !occursin("replay!", restore_rendered)
        # An interrupt is no failure a rerun repeats: the line says so and names the
        # door that resumes from the pointer, the frame's or the restore's (§12.4).
        cut_rendered = sprint(showerror, StepError(CursorFrame("c", :x_deriv, :integrate, 4),
                                                   0.1, 0, 0.0, :loop, InterruptException()))
        @test occursin("an interrupt cut the frame, so nothing reproduces it; " *
                       "replay!(sim2, trc); step!(sim2; t_to = 0.0) resumes from the boundary " *
                       "it started at", cut_rendered)
        @test !occursin("step!(sim2)", cut_rendered)
        cut_restore = sprint(showerror, StepError(CursorFrame(nothing, :none, :drain, 0), 0.2, 2, 0.2,
                                                  :restore, InterruptException()))
        @test occursin("an interrupt cut the restore, so nothing reproduces it; " *
                       "restore!(sim2, cp) of the same checkpoint resumes from boundary 2",
                       cut_restore)
        # …and boundary zero's and the settling's name their own door (D-441).
        cut_zero = sprint(showerror, StepError(CursorFrame("c", :handler, :round, 1), 0.0, 0, 0.0,
                                               :boundary_zero, InterruptException()))
        @test occursin("an interrupt cut boundary zero, so nothing reproduces it; " *
                       "init!(sim2, condition) under the same condition runs it again", cut_zero)
        cut_overlay = sprint(showerror, StepError(CursorFrame("c", :handler, :round, 1), 0.1, 1, 0.1,
                                                  :overlay, InterruptException()))
        @test occursin("an interrupt cut the settling, so nothing reproduces it; " *
                       "overlay!(sim2, condition) on the same stopped state runs it again",
                       cut_overlay)
        @test !occursin("replay!", cut_zero) && !occursin("replay!", cut_overlay)
        # A service runs no frame: its line names the service, the evaluation and
        # the boundary its scratch stood at, and the same call reproduces it.
        trim_rendered = sprint(showerror, StepError(CursorFrame("c", :x_deriv, :evaluation, 3),
                                                    0.25, 0, 0.25, :trim, Tripped()))
        @test startswith(trim_rendered,
                         "StepError: in `c` x_deriv, evaluation 3 of trim! at boundary 0 (t = 0.25):")
        @test occursin("trim!(sim2, problem; baseline, t0) with the same arguments reproduces it",
                       trim_rendered)
        linearize_rendered = sprint(showerror, StepError(CursorFrame("c", :y_state, :evaluation, 2),
                                                         0.2, 2, 0.2, :linearize, Tripped()))
        @test startswith(linearize_rendered,
                         "StepError: in `c` y_state, evaluation 2 of linearize at boundary 2 (t = 0.2):")
        @test occursin("linearize(sim2, tap_set; about, t0) at the same operating point reproduces it",
                       linearize_rendered)
        cut_trim = sprint(showerror, StepError(CursorFrame("c", :x_deriv, :evaluation, 3), 0.0, 0, 0.0,
                                               :trim, InterruptException()))
        @test occursin("an interrupt cut the trim, so nothing reproduces it; " *
                       "trim!(sim2, problem; baseline, t0) with the same arguments runs it again",
                       cut_trim)
        cut_linearize = sprint(showerror, StepError(CursorFrame("c", :x_deriv, :evaluation, 1), 0.2, 2, 0.2,
                                                    :linearize, InterruptException()))
        @test occursin("an interrupt cut the linearization, so nothing reproduces it; " *
                       "linearize(sim2, tap_set; about, t0) at the same operating point runs it again",
                       cut_linearize)
        for rendered in (trim_rendered, linearize_rendered, cut_trim, cut_linearize)
            @test !occursin("of the frame", rendered) && !occursin("replay!", rendered)
        end

        # A `Diagnostic` cause renders as its logline: the kind name leads, and the
        # leaf the sweep named is in the line.
        diverging_sim = Simulation(diverging(); Δt_frame = 1//10)
        init!(diverging_sim, set(u = (in = true,)))
        diverging_rendered =
            sprint(showerror, failure(() -> step!(diverging_sim; t_end = 5.0)))
        @test occursin("NonfiniteState", diverging_rendered) &&
              occursin("`q`", diverging_rendered)
        # …and the sweep is no stage: the integrate phase renders bare at index 0.
        @test occursin("integration of the frame", diverging_rendered) &&
              !occursin("stage 0", diverging_rendered)

        # A frame whose cursor named no component drops the clause entirely: `""` is
        # a bare-leaf build's *own* root component, and "the root component" would
        # name a component where the cursor named none.
        none = StepError(CursorFrame(nothing, :none, :drain, 0), 0.3, 3, 0.3, :loop, Tripped())
        none_rendered = sprint(showerror, none)
        @test occursin("StepError: drain of the frame from boundary 3", none_rendered)
        # …and away from zero the recipe is the general one, halt then step.
        @test occursin("replay!(sim2, trc); step!(sim2; t_to = 0.3); step!(sim2)",
                      none_rendered)
        @test !occursin("root component", none_rendered) && !occursin(" in ", none_rendered)

        # An unrecognized phase renders as itself, never as another phase's spelling.
        odd = StepError(CursorFrame("c", :x_deriv, :nowhere, 0), 0.3, 3, 0.3, :loop, Tripped())
        @test occursin("nowhere of the frame", sprint(showerror, odd))

        # D-225's bound: a bare value is no cause the carrier admits.
        @test_throws MethodError StepError(CursorFrame(nothing, :none, :drain, 0), 0.3, 3, 0.3, :loop,
                                           "oops")
    end

    @testset "a bare value thrown inside a frame clears the model's flag, the carrier lost (§13.4, D-441, D-527)" begin
        # The constructor refuses the bare value, so its `MethodError` is what
        # propagates; the flag was written first, so the frame is a failure.
        bare = Model(single(BareThrower()); Δt_frame = 1//10)
        init!(bare); frame!(bare, 1)
        @test failure(() -> frame!(bare, 2)) isa MethodError
        @test !bare.consistent
    end

    @testset "the `Dual` activations reach the same carrier and cause (§13.4, §9.4)" begin
        # Appendix C's payloads are `Float64` and the clock under a `D8` activation
        # is a `Dual`, which `Float64` has no method for: the framing is what would
        # throw a `MethodError` over the model's own failure, losing the cause.
        # The model's frame hosts the catch: stepped under no hooks, it throws the
        # carrier and marks itself inconsistent (D-317).
        dual_model = Model(fed(Tripwire(0.05), "arm"), D8; Δt_frame = 1//10)
        init!(dual_model, set(u = (in = true,)))
        err = failure(() -> frames!(dual_model, 5))
        @test err isa StepError{Tripped}
        @test err.cursor == CursorFrame("c", :x_deriv, :integrate, 2, 1)
        @test err.t == 0.05 && err.boundary == 0 && err.host === :loop
        @test !dual_model.consistent

        # The sweep's own species too: `isfinite` is defined on a `Dual`, the value
        # rides as the `Dual` it is, and the payload times are seconds either way.
        diverging_model = Model(diverging(), D8; Δt_frame = 1//10)
        init!(diverging_model, set(u = (in = true,)))
        err = failure(() -> frames!(diverging_model, 1))
        @test err isa StepError{NonfiniteState}
        # the species rule unwrapped the carrier
        @test !(err.cause isa DiagnosticError)
        @test err.cause.path == "div" && err.cause.leaf == "q" &&
              isnan(err.cause.value)
        @test err.t == 0.1 && err.cause.t == 0.1 &&
              err.cause.boundary == 0
        @test err.boundary == 0 && err.host === :loop   # frame one's sweep, from the loop
        @test diagnostic(err) === err.cause
    end

    @testset "the sweep names the diverging component, never its downstream (§13.4, D-157)" begin
        sim = Simulation(diverging(); Δt_frame = 1//10)
        init!(sim, set(u = (in = false,)))
        @test step!(sim; t_end = 5.0) == 1
        stage!(sim, "in" => true)                       # frame 2's drain arms the RHS
        err = failure(() -> step!(sim; t_end = 5.0))
        @test err isa StepError{NonfiniteState}
        d = err.cause
        @test d.path == "div" && d.leaf == "q" && isnan(d.value)
        @test d.boundary == 1 && d.t ≈ 0.2
        @test err.boundary == 1 && err.t ≈ 0.2          # the frame from boundary 1, at its top
        # The sweep is the boundary's first act: the cursor is still the integrate's,
        # named at the block's owner and at no function, and neither `div`'s own
        # `x_projection` nor `con`'s lookup has run on the NaN.
        @test err.cursor.path == "div" && err.cursor.fn === :none &&
              err.cursor.phase === :integrate
        @test err.cursor.index == 0                     # the sweep is no stage, so no ordinal
        @test !(err.cause isa DomainError) && d.path != "con"
        @test lifecycle(sim) === :errored
        # A bare state's leaf is named by its field `x` (D-438).
        bare = Model(bare_world(); Δt_frame = 1//10, Δt_base = 1//10)
        init!(bare, set(u = (u = NaN, p = 0.0)))
        err = failure(() -> frames!(bare, 1))
        @test err isa StepError{NonfiniteState} && err.cause.path == "acc" && err.cause.leaf == "x"
    end

    @testset "a nonfinite state under subcycling names the frame its step lies in (§13.4, D-445)" begin
        sim = Simulation(diverging(); Δt_frame = 1//10, h_max = 1//40)
        init!(sim, set(u = (in = false,)))
        step!(sim; frames = 3)
        stage!(sim, "in" => true)                       # frame 4's drain arms the RHS
        err = failure(() -> step!(sim; frames = 2))
        @test err isa StepError{NonfiniteState}
        # The clock at frame 4's first step end rounds to the top that ended
        # frame 3, and the payload still names frame 4, the frame from boundary
        # 3, as the carrier does.
        Δt_frame, h = Float64(sim.model.deployment.Δt_frame), Float64(1//40)
        @test err.cause.boundary == 3 && err.boundary == 3
        @test err.cause.t ≈ 3 * Δt_frame + 1 * h
    end

    @testset "the sweep covers a localized frame's remainder segment (§13.4, D-157)" begin
        # `q` crosses 0.15 inside frame 2; the handler latches, and the remainder
        # segment from t* to the frame top is the integrate that diverges.
        sim = Simulation(single(LateDiverger(1.0, 0.15)); Δt_frame = 1//10)
        init!(sim)
        err = failure(() -> run!(sim; t_end = 5.0))
        @test err isa StepError{NonfiniteState}
        @test err.cause.path == "c" && err.cause.leaf == "q" && isnan(err.cause.value)
        @test err.cursor.phase === :integrate && err.cursor.path == "c"
        @test err.boundary == 1 && err.t ≈ 0.2          # the frame top, past the t* at 0.15
        @test err.cause.t ≈ 0.2 && err.cause.boundary == 1
    end
end

# §13.4's reproduction, end to end: a staged session that fails, the pointer its
# error names, and the same failure on a fresh twin one `step!` past the halt.
# The stage arms the failing frame *itself* — the batch is drained at that
# frame's own top and recorded at its ordinal, so the record the reproduction
# needs is the one past the halt, which is what the `:replay` mode keeps a
# consumer for (§12.7, D-218).
function reproduction(model, quiet::Int)
    sim = Simulation(model; Δt_frame = 1//10)
    init!(sim, set(u = (in = false,)))
    quiet > 0 && step!(sim; frames = quiet, t_end = 5.0)   # the quiet frames before it
    stage!(sim, "in" => true)                       # drained at the failing frame's top
    failure(() -> step!(sim; t_end = 5.0))
    err = termination(sim).source.exception
    sim2 = Simulation(model; Δt_frame = 1//10)
    init!(sim2, set(u = (in = false,)))
    replay!(sim2, trace(sim))
    step!(sim2; t_to = err.t_entry, t_end = 5.0)
    @test lifecycle(sim2) === :initialized          # the pointer is always a legal halt
    @test mode(sim2) === :replay                    # …with the recording still ahead of it
    @test sim2.run.frame == err.boundary
    twin_err = failure(() -> step!(sim2; t_end = 5.0))
    @test twin_err isa StepError
    @test twin_err.cursor == err.cursor && twin_err.t == err.t &&
          twin_err.boundary == err.boundary
    @test twin_err.host == err.host
    @test typeof(twin_err.cause) === typeof(err.cause)
    @test lifecycle(sim2) === :errored
    @test latest(sim2).t == latest(sim).t
    err
end

function failures_pointer_twin()
    @testset "the error's pointer reproduces the failure on a fresh twin (§13.4, §12.7)" begin
        # An ordinary cause: the RHS throws at frame 4's half step, armed by that
        # frame's own drain.
        err = reproduction(fed(Tripwire(0.35), "arm"), 3)
        @test err.cause isa Tripped && err.boundary == 3
        @test err.cursor == CursorFrame("c", :x_deriv, :integrate, 2, 1)

        # And the nonfinite species, which the sweep raises rather than model code.
        err = reproduction(diverging(), 1)
        @test err.cause isa NonfiniteState && err.cause.path == "div"
        @test err.boundary == 1               # frame 2's own drain armed it

        # Frame one, at the pointer boundary zero shares (D-274): the halt at 0
        # restores the header and runs no boundary zero, so frame one's record is
        # still ahead and `step!` re-executes that frame.
        err = reproduction(fed(Tripwire(0.05), "arm"), 0)
        @test err.cause isa Tripped && err.boundary == 0 && err.host === :loop
        @test err.cursor == CursorFrame("c", :x_deriv, :integrate, 2, 1)
        @test err.t == 0.05                   # inside frame one
        err = reproduction(diverging(), 0)
        @test err.cause isa NonfiniteState && err.boundary == 0 && err.host === :loop
        @test err.t == 0.1                    # frame one's own top

        # From a trace that opens past frame 0, the recipe's instant still names
        # the failing frame's entry.
        sim = Simulation(fed(Tripwire(0.35), "arm"); Δt_frame = 1//10)
        init!(sim, set(u = (in = false,)))
        step!(sim; frames = 2)
        restore!(sim, checkpoint(sim))
        step!(sim)
        stage!(sim, "in" => true)
        err = failure(() -> step!(sim))
        @test err.boundary == 3 && err.t_entry === 0.3
        twin = Simulation(fed(Tripwire(0.35), "arm"); Δt_frame = 1//10)
        replay!(twin, trace(sim))
        @test step!(twin; t_to = err.t_entry) == 1 && twin.run.frame == 3
        twin_err = failure(() -> step!(twin))
        @test twin_err.t == err.t && twin_err.cursor == err.cursor
    end

    @testset "`frames` and `t_to` count grid boundaries, not base ticks (§12.7, §13.4)" begin
        grid() = Simulation(feedback_model(); Δt_frame = 1//10, Δt_base = 1//5)
        sim = grid()
        init!(sim, set(u = (ref = 1.0,)))
        stage!(sim, "ref" => 2.0)
        @test step!(sim; frames = 6, t_end = 5.0) == 6
        trc = trace(sim)
        @test trc.frames == 6

        sim2 = grid()
        init!(sim2, set(u = (ref = 0.0,)))
        replay!(sim2, trc)
        step!(sim2; frames = 3, t_end = 5.0)
        @test lifecycle(sim2) === :initialized
        @test sim2.run.frame == 3                # the halt is at `k`, never at `k · n`
        @test 3 * sim2.model.deployment.Δt_frame / sim2.model.deployment.Δt_base ≈ 1.5   # an off-tick frame top here
        cells = logged_cells(sim)
        @test same_trajectory(logged_cells(sim2), retained_part(cells, cells.frame .≤ 3))

        # `t_to` counts the same boundaries: 0.3 is boundary 3's own time here,
        # off-tick and three grid steps in, not the base tick three ticks in (D-561).
        sim4 = grid()
        init!(sim4, set(u = (ref = 0.0,)))
        replay!(sim4, trc)
        step!(sim4; t_to = 0.3)
        @test sim4.run.frame == 3

        # The range is the recording's frame count, so one frame past it is cut.
        sim3 = grid()
        replay!(sim3, trc)
        @test step!(sim3; frames = trc.frames + 1) == trc.frames
        @test lifecycle(sim3) === :initialized && mode(sim3) === :live
    end
end

# --- §9.5's always-on conformance check (D-235) ---------------------------------
# The probe validates one branch; the write holds every frame's return to the
# type of the cells it writes, decided when the write's method is generated.

function failures_conformance()
    @testset "an integer port on a late branch is refused at the write (§9.5)" begin
        sim = Simulation(single(LateInteger()); Δt_frame = 1//100)
        init!(sim)
        err = failure(() -> run!(sim; t_end = 0.2))
        @test err isa StepError{ConformanceFailure}
        @test err.cause.path == "c" && err.cause.what == "y_state"
        @test err.cause.reason === :field_type && err.cause.shape === :ports
        @test err.cause.field === :q
        @test err.cause.observed === Int64 && err.cause.declared === Float64
        @test err.cursor.fn === :y_state
        @test lifecycle(sim) === :errored
    end

    @testset "a mutable static array on a late branch is refused at the write (§9.5, D-238)" begin
        sim = Simulation(single(LateMutable()); Δt_frame = 1//100)
        init!(sim)
        err = failure(() -> run!(sim; t_end = 0.2))
        @test err isa StepError{ConformanceFailure}
        @test err.cause.path == "c" && err.cause.what == "y_state"
        @test err.cause.reason === :field_type && err.cause.shape === :ports
        @test err.cause.field === :v
        @test err.cause.observed === MVector{2,Float64}
        @test err.cause.declared === SVector{2,Float64}
        @test lifecycle(sim) === :errored
    end

    @testset "an extra and a missing port on a late branch are key-set failures (§9.5)" begin
        sim = Simulation(single(LateExtraPort()); Δt_frame = 1//100)
        init!(sim)
        err = failure(() -> run!(sim; t_end = 0.2))
        @test err isa StepError{ConformanceFailure}
        @test err.cause.reason === :field_set && err.cause.shape === :ports
        @test Set(err.cause.observed_fields) == Set([:q, :extra])
        @test err.cause.declared_fields == [:q]

        sim2 = Simulation(single(LateMissingPort()); Δt_frame = 1//100)
        init!(sim2)
        err = failure(() -> run!(sim2; t_end = 0.2))
        @test err isa StepError{ConformanceFailure}
        @test err.cause.reason === :field_set && err.cause.shape === :ports
        @test err.cause.observed_fields == [:a]
        @test Set(err.cause.declared_fields) == Set([:a, :b])
    end

    @testset "a late branch's value under a named contract is a return-type failure (§9.5, D-437)" begin
        sim = Simulation(single(LateScalarPort()); Δt_frame = 1//100)
        init!(sim)
        err = failure(() -> run!(sim; t_end = 0.2))
        @test err isa StepError{ConformanceFailure}
        @test err.cause.path == "c" && err.cause.what == "y_state"
        @test err.cause.reason === :return_type && err.cause.shape === :ports
        @test err.cause.observed === Float64 && err.cause.field === nothing
    end

    @testset "a bare port's `NamedTuple` is one value, refused with its fields reordered (§9.5, D-437)" begin
        sim = Simulation(single(ReorderedBarePort()); Δt_frame = 1//100)
        init!(sim)
        err = failure(() -> run!(sim; t_end = 0.2))
        @test err isa StepError{ConformanceFailure}
        @test err.cause.path == "c" && err.cause.what == "y_state"
        @test err.cause.reason === :field_type && err.cause.shape === :ports && err.cause.field === :y
        @test err.cause.observed === @NamedTuple{b::Float64, a::Float64}
        @test err.cause.declared === @NamedTuple{a::Float64, b::Float64}
    end

    @testset "the names are the pairing, at the port write and the state write (§9.5)" begin
        sim = Simulation(single(ScrambledPorts()); Δt_frame = 1//100)
        init!(sim)
        run!(sim; t_end = 0.05)
        @test signal(sim, "c", :a) == 1.0
        @test signal(sim, "c", :b) == 2.0

        rate_sim = Simulation(single(ScrambledRate()); Δt_frame = 1//100)
        init!(rate_sim)
        run!(rate_sim; t_end = 0.1)
        @test signal(rate_sim, "c", :pa) ≈ 1.1    # ȧ = 1, over 0.1 s
        @test signal(rate_sim, "c", :pb) == 2.0   # ḃ = 0, untouched
    end

    @testset "an integer derivative leaf on a late branch is refused (§7.1, §9.5)" begin
        sim = Simulation(single(LateIntegerRate()); Δt_frame = 1//100)
        init!(sim)
        err = failure(() -> run!(sim; t_end = 0.2))
        @test err isa StepError{ConformanceFailure}
        @test err.cause.what == "x_deriv" && err.cause.shape === :x_init
        @test err.cause.reason === :field_type && err.cause.field === :a
        @test err.cause.observed === Int64 && err.cause.declared === Float64
        @test err.cursor.fn === :x_deriv
        @test lifecycle(sim) === :errored
    end

    @testset "an integer projection leaf on a late branch is refused (§9.3, §9.5)" begin
        sim = Simulation(single(LateIntegerProjection()); Δt_frame = 1//100)
        init!(sim)
        err = failure(() -> run!(sim; t_end = 0.2))
        @test err isa StepError{ConformanceFailure}
        @test err.cause.what == "x_projection" && err.cause.shape === :state
        @test err.cause.event === nothing    # a projection is the component's, not an event's
        @test err.cause.reason === :field_type && err.cause.field === :a
        @test err.cause.observed === Int64 && err.cause.declared === Float64
        @test err.cursor.fn === :x_projection
        @test lifecycle(sim) === :errored
    end

    @testset "the constant branch embeds as a zero-partial at the write (§9.5, D-235)" begin
        dual_model = Model(single(DecayingBranch()), D8; Δt_frame = 1//100)
        init!(dual_model)
        frames!(dual_model, 20)                 # `run!` to 0.2; `a` decays under 0.5 mid-run
        value = signal(dual_model, "c", :q)
        @test value isa D8
        @test ForwardDiff.value(value) == 0.0
        @test iszero(ForwardDiff.partials(value))
    end

    @testset "a discrete successor of another type on a late tick is refused (§9.5)" begin
        sim = Simulation(single(LateSuccessor()); Δt_frame = 1//100, Δt_base = 1//100)
        init!(sim)
        err = failure(() -> run!(sim; t_end = 0.2))
        @test err isa StepError{ConformanceFailure}
        @test err.cause.what == "s_update" && err.cause.shape === :s_init
        @test err.cause.reason === :field_type && err.cause.field === :n
        @test err.cause.observed === Int && err.cause.declared === Float64
        @test err.cursor.fn === :s_update
        @test lifecycle(sim) === :errored
    end

    @testset "a mode write of another type on the second firing is refused (§5.2, §9.5)" begin
        sim = Simulation(single(LateMode()); Δt_frame = 1//100)
        init!(sim)
        err = failure(() -> run!(sim; t_end = 0.2))
        @test err isa StepError{ConformanceFailure}
        @test err.cause.what == "handler" && err.cause.shape === :mode
        @test err.cause.event === :fire      # the event name, at run time too (§9.5, D-249)
        @test err.cause.reason === :field_type && err.cause.field === :k
        @test err.cause.observed === Float64 && err.cause.declared === Int
        @test err.cursor.fn === :handler
        @test lifecycle(sim) === :errored
    end

    @testset "a mode write that is not a NamedTuple on the second firing is refused (§5.2, §9.5)" begin
        sim = Simulation(single(LateModeScalar()); Δt_frame = 1//100)
        init!(sim)
        err = failure(() -> run!(sim; t_end = 0.2))
        @test err isa StepError{ConformanceFailure}
        @test err.cause.what == "handler" && err.cause.shape === :mode
        @test err.cause.event === :fire
        @test err.cause.reason === :return_type && err.cause.observed === Int
        @test err.cursor.fn === :handler
        @test lifecycle(sim) === :errored
    end

    @testset "a handler that returns no NamedTuple on the second firing is refused (§5.2, §9.5)" begin
        sim = Simulation(single(LateHandlerReturn()); Δt_frame = 1//100)
        init!(sim)
        err = failure(() -> run!(sim; t_end = 0.2))
        @test err isa StepError{ConformanceFailure}
        @test err.cause.path == "c" && err.cause.what == "handler" && err.cause.shape === :stores
        @test err.cause.event === :fire
        @test err.cause.reason === :return_type && err.cause.observed === Nothing
        @test err.cursor.fn === :handler
        @test lifecycle(sim) === :errored
    end

    @testset "a handler key that names no store on the second firing is refused (§5.2, §9.5)" begin
        for (component, key, stores) in ((LateHandlerKey((z = 1.0,)), :z, [:m]),
                                         (LateHandlerKey((m = (k = 2,), z = 1.0)), :z, [:m]),
                                         (LateHandlerKey((x = (q = 1.0,),)), :x, [:m]),
                                         (LateUndeclaredMode(), :m, [:x]))
            sim = Simulation(single(component); Δt_frame = 1//100)
            init!(sim)
            err = failure(() -> run!(sim; t_end = 0.2))
            @test err isa StepError{HandlerReturnKey}
            @test err.cause.path == "c" && err.cause.event === :fire
            @test err.cause.key === key && err.cause.stores == stores
            @test err.cursor.fn === :handler
            @test lifecycle(sim) === :errored
            # The keys are checked before any write.
            component isa LateHandlerKey && @test modes(sim, "c") == (k = 1,)
        end
    end

    @testset "a guard whose return leaves the form its policy asks for is refused before its event is judged (§9.5, §10.4, D-566)" begin
        nonlocalized(late) = (q, arm) -> q < 0.25 ? false : late
        localized(late) = (q, arm) -> q < 0.25 ? q - 0.53 : late
        trial(late) = (q, arm) -> 0.51 < q < 0.59 ? late : q - 0.53      # inside one step alone
        for (guard, policy, observed, phase) in (
                # `armed && margin`, whose first branch passes the probe
                ((q, arm) -> q > 0.25 && q - 0.53, false, Float64, :round),
                (nonlocalized(0), false, Int, :round), (nonlocalized("no"), false, String, :round),
                (nonlocalized(nothing), false, Nothing, :round),
                (nonlocalized(missing), false, Missing, :round),
                (localized(true), true, Bool, :arrival), (localized(false), true, Bool, :arrival),
                (localized(1), true, Int, :arrival), (localized("no"), true, String, :arrival),
                (localized(nothing), true, Nothing, :arrival),
                (localized(missing), true, Missing, :arrival),
                (trial(true), true, Bool, :trial), (trial(false), true, Bool, :trial))
            sim = Simulation(fed(ShiftingGuard(guard, policy), "arm"); Δt_frame = 1//10)
            init!(sim, set(u = (in = false,)))
            err = failure(() -> run!(sim; t_end = 1.0))
            @test err isa StepError{GuardForm}
            @test err.cause == GuardForm(; path = "c", event = :fire, localized = policy, observed)
            @test err.cursor.path == "c" && err.cursor.fn === :guard && err.cursor.phase === phase
            @test lifecycle(sim) === :errored
            @test modes(sim, "c").k == 0
        end
    end

    @testset "a guard's form is held at boundary zero, at the θ = 0 validation and in replay (§9.5, §10.4, §14.5)" begin
        for (guard, policy, observed) in (((q, arm) -> arm ? q - 0.53 : false, false, Float64),
                                          ((q, arm) -> arm ? true : q - 0.53, true, Bool))
            sim = Simulation(fed(ShiftingGuard(guard, policy), "arm"); Δt_frame = 1//10)
            err = failure(() -> init!(sim, set(u = (in = true,))))
            @test err isa StepError{GuardForm} && err.host === :boundary_zero
            @test err.cause.localized === policy && err.cause.observed === observed
            err = reproduction(fed(ShiftingGuard(guard, policy), "arm"), 2)
            @test err isa StepError{GuardForm} && err.host === :loop
        end
        # The input drained at the top of frame 6 changes the form at the step's start alone.
        validation(q, arm) = arm && q < 0.55 ? false : q - 0.53
        err = reproduction(fed(ShiftingGuard(validation, true), "arm"), 5)
        @test err isa StepError{GuardForm} && err.cursor.phase === :validation
    end

    @testset "a guard whose branches share one form runs under either policy (§9.5, §10.4)" begin
        for (guard, policy, at) in (((q, arm) -> q > 0.25 && q ≥ 0.53, false, 0.6),
                                    ((q, arm) -> q > 0.25 ? q - 0.53 : -1.0, true, 0.53))
            sim = Simulation(fed(ShiftingGuard(guard, policy), "arm"); Δt_frame = 1//10)
            init!(sim, set(u = (in = false,)))
            run!(sim; t_end = 1.0)
            @test lifecycle(sim) === :stopped
            @test modes(sim, "c").k == 1 && isapprox(modes(sim, "c").at, at; atol = 1e-6)
        end
    end
end

# An input port whose write throws, for a failure from inside the drain.
struct BrokenPort end
Redstone._write_input!(::BrokenPort, value) = error("the drain failed")

function test_failures()
    failures_runtime()
    failures_conformance()
    failures_pointer_twin()
end
