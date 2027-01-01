# The suite's fixture set: the components, assemblies, devices and bindings the
# tests build models from. Coverage-driven — between them they exercise every
# shape the framework has to handle, and no more. None of it is framework
# material: no name here is known to `src/`.
#
# Everything lives at top level because a declaration written in a local scope
# binds a new local function rather than extending Redstone's generic (D-164,
# code_rules.md's authoring caveat).

"""
Damped second-order plant. Carries state, publishes a **stage-1** port (`y`,
state-derived, no feedthrough — the port that lets a feedback loop close
legally) and a **stage-2** port (`power`, input-dependent), and defines `x_deriv`.
"""
struct Plant <: AbstractComponent
    ω::Float64
    ζ::Float64
    q₀::SVector{2,Float64}
end

Plant(; ω = 2.0, ζ = 0.1, q₀ = SVector(0.0, 0.0)) = Plant(ω, ζ, q₀)

x_init(c::Plant) = (q = c.q₀,)
u_types(::Plant) = (u = Float64,)
y_types(::Plant) = (y = Float64, power = Float64)

y_state(::Plant, (; x)) = (y = x.q[1],)
y_feedthrough(::Plant, (; x, u)) = (power = u.u * x.q[2],)

function x_deriv(c::Plant, (; x, u))
    q, ω, ζ = x.q, c.ω, c.ζ
    (q = SVector(q[2], -ω^2 * q[1] - 2ζ * ω * q[2] + u.u),)
end

# --- bare stores (§7.1, §7.3, §8.2) --------------------------------------------
# One store per letter declared as one value, not a `NamedTuple`: the bundle
# hands it bare, and a return is one value at its type. `Negator` is a
# stateless leaf, its store marked `nothing`.

"A bare continuous state relaxing to its input, `ẋ = u - x`, published from stage 1."
struct BareAccumulator <: AbstractComponent end
x_init(::BareAccumulator) = 1.0
u_types(::BareAccumulator) = (u = Float64,)
y_types(::BareAccumulator) = (y = Float64,)
y_state(::BareAccumulator, (; x)) = (y = x,)
x_deriv(::BareAccumulator, (; x, u)) = u.u - x

"A bare discrete state, the count of its ticks."
struct BareTicker <: AbstractComponent end
s_init(::BareTicker) = 0
y_types(::BareTicker) = (n = Int,)
y_state(::BareTicker, (; s)) = (n = s,)
s_update(::BareTicker, (; s)) = s + 1

"A bare mode beside a bare `SVector` state: a latch its one event sets as `x[1]` reaches 1."
struct BareLatch <: AbstractComponent end
x_init(::BareLatch) = SVector(0.0, 1.0)
m_init(::BareLatch) = false
y_types(::BareLatch) = (y = Float64, latched = Bool)
y_state(::BareLatch, (; x, m)) = (y = x[1], latched = m)
x_deriv(::BareLatch, (; x)) = SVector(x[2], 0.0)
latch_guard(::BareLatch, (; x)) = x[1] - 1.0
latch_handler(::BareLatch, (; x)) = (x = SVector(1.0, -x[2]), m = true)
state_events(::BareLatch) = (latch = StateEvent(latch_guard, latch_handler; localized = true),)

"A stateless leaf, `x_init` marked `nothing`."
struct Negator <: AbstractComponent end
x_init(::Negator) = nothing
u_types(::Negator) = (u = Float64,)
y_types(::Negator) = (y = Float64,)
y_feedthrough(::Negator, (; u)) = (y = -u.u,)

# The four beside a named store: `acc` fed by the root input `u`, `neg` by
# `acc`, and `plant`, whose `x` is a `NamedTuple`, by the root input `p`.
bare_world() = Group((; acc = BareAccumulator(), tick = BareTicker(), latch = BareLatch(),
                        neg = Negator(), plant = Plant());
                     local_wires = ("acc/y" => "neg/u",),
                     input_wires = ("u" => "acc/u", "p" => "plant/u"))

# --- bare contracts (§8.2, §8.6, D-437) ----------------------------------------
# A contract declared as one type: one port with the default face `u` or `y`,
# wired by that face and read by it or headless. The bundle's `u` and `y` carry
# the values themselves, and a stage over a bare `y_types` returns the port's
# value.

"A stateless bare gain, `y = -2u`, its one port produced by stage 2."
struct BareScale <: AbstractComponent end
x_init(::BareScale) = nothing
u_types(::BareScale) = Float64
y_types(::BareScale) = Float64
y_feedthrough(::BareScale, (; u)) = -2.0 * u

"A bare integrator, `ẋ = u`, publishing its state from stage 1."
struct BareFlow <: AbstractComponent end
x_init(::BareFlow) = 1.0
u_types(::BareFlow) = Float64
y_types(::BareFlow) = Float64
y_state(::BareFlow, (; x)) = x
x_deriv(::BareFlow, (; u)) = u

"A bare rotation, `ẋ = u (-x₂, x₁)`, its one port the state vector."
struct BareSpin <: AbstractComponent end
x_init(::BareSpin) = SVector(1.0, 0.0)
u_types(::BareSpin) = Float64
y_types(::BareSpin) = SVector{2,Float64}
y_state(::BareSpin, (; x)) = x
x_deriv(::BareSpin, (; x, u)) = u * SVector(-x[2], x[1])

"A bare discrete sum, `s⁺ = y + u`, its update reading its own bare port."
struct BareSummer <: AbstractComponent end
s_init(::BareSummer) = 0.0
u_types(::BareSummer) = Float64
y_types(::BareSummer) = Float64
y_state(::BareSummer, (; s)) = s
s_update(::BareSummer, (; y, u)) = y + u

"A bare source with no input, `ẋ = 1`: at the root its one output face is `y`."
struct BareRamp <: AbstractComponent end
x_init(::BareRamp) = 0.0
y_types(::BareRamp) = Float64
y_state(::BareRamp, (; x)) = x
x_deriv(::BareRamp, _) = 1.0

# A bare loop, `ẋ = -2x` from `x(0) = 1`: `flow` feeds `scale` and `scale` feeds
# `flow` back, each endpoint the default face. `echo` reads `scale`, a stage-2
# port, so the feedthrough graph has one edge between two bare ports.
bare_loop() = Group((; flow = BareFlow(), scale = BareScale(), echo = BareScale());
                    local_wires = ("flow/y" => "scale/u", "scale/y" => "flow/u",
                                   "scale/y" => "echo/u"),
                    output_wires = ("flow/y" => "x",))

# The bare ports two levels down: `plant/loop/flow` and its peers, `plant/spin`
# driven by the loop's face, and `plant/summer` by the root input `u` through
# the face `plant/u`; `ramp` beside them. The root exports `summer` and `ramp`.
bare_ports_world() = Group((; plant = Group((; loop = bare_loop(), spin = BareSpin(),
                                               summer = BareSummer());
                                            local_wires = ("loop/x" => "spin/u",),
                                            input_wires = ("u" => "summer/u",),
                                            output_wires = ("summer/y" => "total",
                                                            "spin/y" => "spin")),
                              ramp = BareRamp());
                           input_wires = ("u" => "plant/u",),
                           output_wires = ("plant/total" => "total", "ramp/y" => "ramp"))

# --- §5.3's stage-1 return of exposed state ------------------------------------
# Components exposing a state or mode field by returning it from `y_state`,
# plus the refusal fixtures that declare one and return it from no stage (D-252).

"""
§8.2's worked engine at the suite's size: `ω` is a state field and `running` a
mode field, both declared and both returned from `y_state`; `M_shaft` is
the one stage-2 product. The non-localized `start` event flips `running` at
`t = 0.1`, after which `M_shaft = 1` — with `M_load = 0` and `J = 1`,
`ω(t) = max(t − 0.1, 0)` at every boundary.
"""
struct Motor <: AbstractComponent
    J::Float64
end

x_init(::Motor) = (ω = 0.0,)
m_init(::Motor) = (running = false,)
u_types(::Motor) = (M_load = Float64,)
y_types(::Motor) = (M_shaft = Float64, ω = Float64, running = Bool)

y_state(::Motor, (; x, m)) = (ω = x.ω, running = m.running)
y_feedthrough(::Motor, (; x, m, u)) = (M_shaft = m.running ? one(x.ω) : zero(x.ω),)
x_deriv(c::Motor, (; x, y, u)) = (ω = (y.M_shaft - u.M_load) / c.J,)

motor_start_guard(::Motor, (; m, t)) = !m.running && t ≥ 0.1
motor_start_handler(::Motor, (; m)) = (m = (running = true,),)
state_events(::Motor) = (start = StateEvent(motor_start_guard, motor_start_handler; localized = false),)

"""
`Plant` exposing its whole state vector as one stage-1 port: `q` is declared as
an `SVector` and returned from `y_state`, which is what lets
`vector_feedback_model` close the same loop through it.
"""
struct VectorPlant <: AbstractComponent
    ω::Float64
    ζ::Float64
    q₀::SVector{2,Float64}
end

VectorPlant(; ω = 2.0, ζ = 0.1, q₀ = SVector(0.0, 0.0)) = VectorPlant(ω, ζ, q₀)

x_init(c::VectorPlant) = (q = c.q₀,)
u_types(::VectorPlant) = (u = Float64,)
y_types(::VectorPlant) = (q = SVector{2,Float64}, power = Float64)

y_state(::VectorPlant, (; x)) = (q = x.q,)
y_feedthrough(::VectorPlant, (; x, u)) = (power = u.u * x.q[2],)

function x_deriv(c::VectorPlant, (; x, u))
    q, ω, ζ = x.q, c.ω, c.ζ
    (q = SVector(q[2], -ω^2 * q[1] - 2ζ * ω * q[2] + u.u),)
end

"""Proportional state feedback on the plant's state-vector port: stage 2 only."""
struct StateFeedback <: AbstractComponent
    k::Float64
end

x_init(::StateFeedback) = nothing
u_types(::StateFeedback) = (q = SVector{2,Float64},)
y_types(::StateFeedback) = (u = Float64,)

y_feedthrough(c::StateFeedback, (; u)) = (u = -c.k * u.q[1],)

"""`DiscreteCounter` without its `y_state`: `n` is declared and no stage returns it."""
struct UnreturnedCounter <: AbstractComponent end

s_init(::UnreturnedCounter) = (n = 0,)
y_types(::UnreturnedCounter) = (n = Int,)
s_update(::UnreturnedCounter, (; s)) = (n = s.n + 1,)

"""
A `Pinned` declaration of a walking state field, returned from stage 1:
exact at the nominal activation, and a refusal at every other one — stripping
the partials would be a stop-gradient the author never wrote (§5.3, D-263).
"""
struct PinnedState <: AbstractComponent end

x_init(::PinnedState) = (q = 0.0,)
y_types(::PinnedState) = (q = Pinned{Float64},)
y_state(::PinnedState, (; x)) = (q = x.q,)
x_deriv(::PinnedState, (; x)) = (q = 0.0,)

"""One port returned from both stages: two writers of one cell (§8.3)."""
struct Twice <: AbstractComponent end

x_init(::Twice) = (q = 0.0,)
y_types(::Twice) = (q = Float64,)
y_state(::Twice, (; x)) = (q = x.q,)
y_feedthrough(::Twice, (; x)) = (q = x.q,)
x_deriv(::Twice, (; x)) = (q = 0.0,)

"""
A stage-2 product named after a mode field the store holds at *another* type,
beside a declared state field no stage returns. The classification is structural
and names only (§9.1, the nominal evaluation), so `flag` is a stage-2 product at every
activation, over a non-empty product list.
"""
struct ModeNamedProduct <: AbstractComponent end

x_init(::ModeNamedProduct) = (q = 0.0,)
m_init(::ModeNamedProduct) = (flag = 0,)
y_types(::ModeNamedProduct) = (flag = Float64, q = Float64)
y_feedthrough(::ModeNamedProduct, (; x, m)) = (flag = m.flag * one(x.q),)
x_deriv(::ModeNamedProduct, (; x)) = (q = 0.0,)

"""
Proportional gain: **stateless**, stage 2 only. The three-level funnel of §5.2
in its smallest instance — a component that legitimately writes `y_feedthrough` while
owning no state at all, so its bundle carries `u` and `t` and nothing else.
"""
struct Gain <: AbstractComponent
    k::Float64
end

x_init(::Gain) = nothing
u_types(::Gain) = (e = Float64,)
y_types(::Gain) = (out = Float64,)

y_feedthrough(c::Gain, (; u)) = (out = c.k * u.e,)

"""
Two-input summing junction (§6.2): aggregation is an explicit, ordered entry in
the schedule, never an implicit fan-in.
"""
struct Sum <: AbstractComponent
    sa::Float64
    sb::Float64
end

Sum(; sa = 1.0, sb = -1.0) = Sum(sa, sb)

x_init(::Sum) = nothing
u_types(::Sum) = (a = Float64, b = Float64)
y_types(::Sum) = (e = Float64,)

y_feedthrough(c::Sum, (; u)) = (e = c.sa * u.a + c.sb * u.b,)

# --- the discrete tier --------------------------------------------------------
# The tier's own store and update law (D-195) — `s_init`, `s_update` — with
# the shared output stages (D-220): these components declare the pinned world,
# and nothing about them walks with the activation (D-263).

"""
Discrete accumulator: publishes its state from **stage 1** — the loop-breaking
port, exactly as on the continuous tier — and accumulates in `s_update`, which is
where `Δt` earns its place in the bundle.
"""
struct DiscreteAccumulator <: AbstractComponent
    k::Float64
end

s_init(::DiscreteAccumulator) = (acc = 0.0,)
u_types(::DiscreteAccumulator) = (e = Float64,)
y_types(::DiscreteAccumulator) = (u = Float64,)

y_state(::DiscreteAccumulator, (; s)) = (u = s.acc,)
s_update(c::DiscreteAccumulator, (; s, u, Δt)) = (acc = s.acc + c.k * Δt * u.e,)

"""
Tick counter: `Int` state, `Int` and `Bool` ports. The second and third store
buffers of the bundle, which a continuous model never needs (D-162).
"""
struct TickCounter <: AbstractComponent end

s_init(::TickCounter) = (n = 0,)
y_types(::TickCounter) = (n = Int, even = Bool)

y_state(::TickCounter, (; s)) = (n = s.n, even = iseven(s.n))
s_update(::TickCounter, (; s)) = (n = s.n + 1,)

"""
Stateful discrete leaf whose update law decides its tier beside its store:
`s_update` present. The classifier's positive case, and the discrete half of
the bundle law.
"""
struct DiscreteCounter <: AbstractComponent end

s_init(::DiscreteCounter) = (n = 0,)
y_types(::DiscreteCounter) = (n = Int,)

y_state(::DiscreteCounter, (; s)) = (n = s.n,)
s_update(::DiscreteCounter, (; s)) = (n = s.n + 1,)

"""
Stateless discrete leaf: its empty store alone declares the tier.
"""
struct DiscreteMap <: AbstractComponent end

s_init(::DiscreteMap) = nothing
u_types(::DiscreteMap) = (a = Int,)
y_types(::DiscreteMap) = (b = Int,)

y_feedthrough(::DiscreteMap, (; u)) = (b = 2u.a,)

"""
Two-channel exponential smoother, written in §8.2's blessed idiom: the in-place
math runs on the workspace, and what reaches the store is an isbits snapshot.
Nothing carries between calls — the scratch is garbage until written.
"""
struct Smoother <: AbstractComponent
    α::Float64
end

s_init(::Smoother) = (v = SVector(0.0, 0.0),)
u_types(::Smoother) = (a = Float64, b = Float64)
y_types(::Smoother) = (v = SVector{2,Float64},)
ws_init(::Smoother, ::Type) = (tmp = Vector{Float64}(undef, 2),)

y_state(::Smoother, (; s)) = (v = s.v,)

function s_update(c::Smoother, (; s, u, ws))
    ws.tmp[1] = u.a
    ws.tmp[2] = u.b
    for i in 1:2
        ws.tmp[i] = c.α * ws.tmp[i] + (1 - c.α) * s.v[i]
    end
    (v = SVector{2,Float64}(ws.tmp[1], ws.tmp[2]),)
end

"""
Wide store: one `s` store of 64 `Float64` fields, `f1` to `f64`. A condition
authoring all of them compiles to one store write over 64 authored values,
past the 32 elements where a tuple walk starts to allocate (§14.4).
"""
struct WideStore <: AbstractComponent end

s_init(::WideStore) = NamedTuple{ntuple(i -> Symbol(:f, i), 64)}(ntuple(_ -> 0.0, 64))
y_types(::WideStore) = (f1 = Float64,)

y_state(::WideStore, (; s)) = (f1 = s.f1,)
s_update(::WideStore, (; s)) = s

# --- the other two declarations the bundle law owes -------------------------

"""
A continuous workspace user, allocating at the activation scalar so the scratch
follows `Dual` when the activation does.
"""
struct WorkGain <: AbstractComponent
    k::Float64
end

x_init(::WorkGain) = nothing
u_types(::WorkGain) = (in = Float64,)
y_types(::WorkGain) = (out = Float64,)
ws_init(::WorkGain, ::Type{T}) where {T <: Real} = (tmp = Vector{T}(undef, 1),)

function y_feedthrough(c::WorkGain, (; u, ws))
    ws.tmp[1] = c.k * u.in
    (out = ws.tmp[1],)
end

# The mode labels the fixtures carry: an enum, as a store value is isbits
# (§7.3, D-518).
@enum ModePhase IDLE RUNNING ON
@enum TriggerState ARMED FIRED

"""
A mode-carrying source: modes are continuous-only, read here and written by
nothing — a component may legitimately declare modes no event of its own
transitions (§8.2). The branch returning a literal is the constant-branch
idiom (D-238).
"""
struct ModedSource <: AbstractComponent end

m_init(::ModedSource) = (phase = IDLE,)
x_init(::ModedSource) = nothing
y_types(::ModedSource) = (out = Float64,)

y_state(::ModedSource, (; m)) = (out = m.phase === IDLE ? 0.0 : 1.0,)

"""
Modes and a derivative, and no store: `m_init` is no state store, so nothing
declares a tier — §8.2's `TierUnreadable`.
"""
struct ModesNoContract <: AbstractComponent end

m_init(::ModesNoContract) = (phase = IDLE,)
x_deriv(::ModesNoContract, (; m)) = (;)

# --- the event coverage set (§2.3, §10.6) -------------------------------------
# Guards and handlers are ordinary named functions referenced by `state_events` —
# nothing global-generic about them, which is why they carry component-prefixed
# names here rather than adding methods to a framework surface.

"""
Threshold trigger: mode-only state, a `Bool` guard on its input against a
level, and a *sticky* predicate — the input stays above the level after the
transition, so edge semantics must make it fire exactly once. `count` records
firings, which is what the tests read.
"""
struct Trigger <: AbstractComponent
    level::Float64
end

m_init(::Trigger) = (state = ARMED, count = 0)
x_init(::Trigger) = nothing
u_types(::Trigger) = (sig = Float64,)
y_types(::Trigger) = (on = Bool,)

y_state(::Trigger, (; m)) = (on = m.state === FIRED,)

trigger_guard(c::Trigger, (; u)) = u.sig ≥ c.level
trigger_handler(::Trigger, (; m)) = (m = (state = FIRED, count = m.count + 1),)
state_events(::Trigger) = (fire = StateEvent(trigger_guard, trigger_handler; localized = false),)

"""
Cascade follower: goes `IDLE → ON` on the rising edge of its `Bool` input. A
chain of these under a `Trigger` is §10.6's logically-simultaneous cascade —
settled within one boundary, one iteration round per link, independent of `h`.
"""
struct Follower <: AbstractComponent end

m_init(::Follower) = (state = IDLE,)
x_init(::Follower) = nothing
u_types(::Follower) = (go = Bool,)
y_types(::Follower) = (on = Bool,)

y_state(::Follower, (; m)) = (on = m.state === ON,)

follower_guard(::Follower, (; u)) = u.go
follower_handler(::Follower, (; m)) = (m = (state = ON,),)
state_events(::Follower) = (engage = StateEvent(follower_guard, follower_handler; localized = false),)

"""
Sawtooth: `q̇ = rate`, and a **sign-form** guard `q − 1` whose handler carries
the overshoot across the reset, `q ← q − 1`. The event is declared localized
(§10.4, D-566) — and the carrying handler makes the *trajectory*
invariant to where the firing lands, `q(t) = rate·t − #wraps` either way, so
the non-localized recursion stays its exact reference. What localization
changes here is only the timing resolution `Bouncer` makes observable.
"""
struct Sawtooth <: AbstractComponent
    rate::Float64
end

x_init(::Sawtooth) = (q = 0.0,)
y_types(::Sawtooth) = (q = Float64,)

y_state(::Sawtooth, (; x)) = (q = x.q,)
x_deriv(c::Sawtooth, (; x)) = (q = c.rate,)

sawtooth_guard(::Sawtooth, (; x)) = x.q - 1.0
sawtooth_handler(::Sawtooth, (; x)) = (x = (q = x.q - 1.0,),)
state_events(::Sawtooth) = (wrap = StateEvent(sawtooth_guard, sawtooth_handler; localized = true),)

"""
    sawtooth_bank()

64 sawtooths, `s1` to `s64`: a condition, a read set or a device reading them
all walks a tuple of 64, past the 32 elements where a tuple walk starts to
allocate (§14.4).
"""
sawtooth_bank() = Group(NamedTuple{ntuple(i -> Symbol(:s, i), 64)}(ntuple(_ -> Sawtooth(1.0), 64)))

"""
Unit-circle rotor: `ċ = -ω s, ṡ = ω c` under a renormalizing `x_projection` — the
state manifold in miniature. Boundary zero already projects (§14.5), so a
deliberately off-manifold `x_init` lands on the circle before the first step.
"""
struct Rotor <: AbstractComponent
    ω::Float64
    r₀::SVector{2,Float64}
end

Rotor(; ω = 1.0, r₀ = SVector(1.0, 0.0)) = Rotor(ω, r₀)

x_init(c::Rotor) = (r = c.r₀,)
y_types(::Rotor) = (c = Float64,)

y_state(::Rotor, (; x)) = (c = x.r[1],)
x_deriv(c::Rotor, (; x)) = (r = SVector(-c.ω * x.r[2], c.ω * x.r[1]),)
x_projection(::Rotor, x) = (r = x.r / sqrt(x.r[1]^2 + x.r[2]^2),)

"""
Two events toggling one mode: each transition re-arms the other, so the pair
chatters without bound and each spends `firing_budget` at the first boundary —
the §10.6 degradation path, warned and bounded while the rest of the model
iterates untouched. `flips` counts every firing.
"""
struct Chatterer <: AbstractComponent end

m_init(::Chatterer) = (v = false, flips = 0)
x_init(::Chatterer) = nothing
y_types(::Chatterer) = (v = Bool,)

y_state(::Chatterer, (; m)) = (v = m.v,)

chatter_up(::Chatterer, (; m)) = !m.v
chatter_down(::Chatterer, (; m)) = m.v
chatter_flip(::Chatterer, (; m)) = (m = (v = !m.v, flips = m.flips + 1),)
state_events(::Chatterer) = (up = StateEvent(chatter_up, chatter_flip; localized = false),
                       down = StateEvent(chatter_down, chatter_flip; localized = false))

"""
Two events on one predicate: both edges rise in the same round, the first fires
by declaration order, and the second is eligible but blocked — its sample is
*not* overwritten (D-191), so the standing edge fires it in the next round.
"""
struct TwoShot <: AbstractComponent end

m_init(::TwoShot) = (a = false, b = false)
x_init(::TwoShot) = nothing
u_types(::TwoShot) = (sig = Float64,)
y_types(::TwoShot) = (a = Bool,)

y_state(::TwoShot, (; m)) = (a = m.a,)

twoshot_guard(::TwoShot, (; u)) = u.sig ≥ 1.0
twoshot_a(::TwoShot, (; m)) = (m = (; a = true),)
twoshot_b(::TwoShot, (; m)) = (m = (; b = true),)
state_events(::TwoShot) = (first = StateEvent(twoshot_guard, twoshot_a; localized = false),
                     second = StateEvent(twoshot_guard, twoshot_b; localized = false))

"""
The blocked-then-falsified variant: the second event's premise includes the
first's *not* having fired, so the round-1 block defers it into a round where
the premise is gone — it re-decides against the post-transition sweep and never
fires, where a within-round sequence would have fired it on the stale premise.
"""
struct Preempted <: AbstractComponent end

m_init(::Preempted) = (a = false, b = false)
x_init(::Preempted) = nothing
u_types(::Preempted) = (sig = Float64,)
y_types(::Preempted) = (a = Bool,)

y_state(::Preempted, (; m)) = (a = m.a,)

preempted_guard_a(::Preempted, (; u)) = u.sig ≥ 1.0
preempted_guard_b(::Preempted, (; u, m)) = u.sig ≥ 1.0 && !m.a
preempted_a(::Preempted, (; m)) = (m = (; a = true),)
preempted_b(::Preempted, (; m)) = (m = (; b = true),)
state_events(::Preempted) = (first = StateEvent(preempted_guard_a, preempted_a; localized = false),
                       second = StateEvent(preempted_guard_b, preempted_b; localized = false))

# --- the localization coverage set (§10.4) --------------------------------------

"""
Crossing stamper: a **sign-form** guard on its input against a level, and a
handler that records the boundary time it fired at — the direct observable for
`t*`. A localized firing stamps within the localization tolerance of the true
crossing (exactly, when the trajectory feeding it is polynomial of degree ≤ 3,
where the Hermite interpolant is exact); an epoch-caused or degenerate edge
stamps its step's end exactly.
"""
struct Stamper <: AbstractComponent
    level::Float64
end

m_init(::Stamper) = (t_fired = -1.0, count = 0)
x_init(::Stamper) = nothing
u_types(::Stamper) = (sig = Float64,)
y_types(::Stamper) = (armed = Bool,)

y_state(::Stamper, (; m)) = (armed = m.count == 0,)

stamper_guard(c::Stamper, (; u)) = u.sig - c.level
stamper_handler(::Stamper, (; m, t)) = (m = (t_fired = t, count = m.count + 1),)
state_events(::Stamper) = (cross = StateEvent(stamper_guard, stamper_handler; localized = true),)

"""
The gate idiom (§10.4): a mixed predicate in its blessed spelling,
`(gate) ? σ : -one(σ)` — the `Bool` factor rides the branch, the continuous
factor rides the value, and the guard's return type stays the nominal scalar,
as a localized event asks. Trial evaluations vary only θ, with `u` fixed
through a localization, so the gate is constant over the bracket and σ
restricted to it is the continuous atom.
"""
struct GatedStamper <: AbstractComponent
    level::Float64
end

m_init(::GatedStamper) = (t_fired = -1.0, count = 0)
x_init(::GatedStamper) = nothing
u_types(::GatedStamper) = (sig = Float64, gate = Bool)
y_types(::GatedStamper) = (armed = Bool,)

y_state(::GatedStamper, (; m)) = (armed = m.count == 0,)

function gated_stamper_guard(c::GatedStamper, (; u))
    σ = u.sig - c.level
    u.gate ? σ : -one(σ)
end
gated_stamper_handler(::GatedStamper, (; m, t)) = (m = (t_fired = t, count = m.count + 1),)
state_events(::GatedStamper) = (cross = StateEvent(gated_stamper_guard, gated_stamper_handler; localized = true),)

"""
Resetting ramp: `q̇ = rate` against a sign guard at `level`, and a handler that
*discards* the overshoot, `q ← 0` — unlike `Sawtooth`'s carrying handler, so
the trajectory itself depends on where the firing lands. Localized resets give
the exact period `level/rate`; boundary-resolution resets accumulate the
overshoot as phase error, which is the observable §10.4 buys.
"""
struct Bouncer <: AbstractComponent
    rate::Float64
    level::Float64
end

x_init(::Bouncer) = (q = 0.0,)
m_init(::Bouncer) = (count = 0,)
y_types(::Bouncer) = (q = Float64,)

y_state(::Bouncer, (; x)) = (q = x.q,)
x_deriv(c::Bouncer, (; x)) = (q = c.rate,)

bouncer_guard(c::Bouncer, (; x)) = x.q - c.level
bouncer_handler(::Bouncer, (; x, m)) = (x = (q = 0.0,), m = (count = m.count + 1,))
state_events(::Bouncer) = (reset = StateEvent(bouncer_guard, bouncer_handler; localized = true),)

"""
Relaxation chatterer: `q̇ = rate` against a sign guard at `level`, re-armed by
its own handler to `level − drop` — each remainder substep re-crosses within the
same step, so localizations pile up until `localization_budget` is spent and
the step degrades to boundary granularity under a `ChatteringBudget` warning
(§10.4), while the run proceeds deterministically.
"""
struct Relaxer <: AbstractComponent
    rate::Float64
    level::Float64
    drop::Float64
end

x_init(::Relaxer) = (q = 0.0,)
m_init(::Relaxer) = (count = 0,)
y_types(::Relaxer) = (q = Float64,)

y_state(::Relaxer, (; x)) = (q = x.q,)
x_deriv(c::Relaxer, (; x)) = (q = c.rate,)

relaxer_guard(c::Relaxer, (; x)) = x.q - c.level
relaxer_handler(c::Relaxer, (; x, m)) =
    (x = (q = c.level - c.drop,), m = (count = m.count + 1,))
state_events(::Relaxer) = (pop = StateEvent(relaxer_guard, relaxer_handler; localized = true),)

# --- the termination coverage set (§13.5, §13.6) -------------------------------

"""
Overload monitor: §13.5's touchdown archetype — a **sign-form** guard on its
input against a level, a handler that latches `m.tripped`, and the sticky
`Bool` output a stop request is fed from. The event is declared
localized, so a run stopped on `tripped` ends at the crossing's `t*` boundary
with the crossing state as the terminal snapshot.
"""
struct Overload <: AbstractComponent
    level::Float64
end

m_init(::Overload) = (tripped = false,)
x_init(::Overload) = nothing
u_types(::Overload) = (sig = Float64,)
y_types(::Overload) = (tripped = Bool,)

y_state(::Overload, (; m)) = (tripped = m.tripped,)

overload_guard(c::Overload, (; u)) = u.sig - c.level
overload_handler(::Overload, (; m)) = (m = (tripped = true,),)
state_events(::Overload) = (trip = StateEvent(overload_guard, overload_handler; localized = true),)

"""
    overloaded()

A sawtooth crossing the overload's level mid-step, so the stop the overload
requests localizes to the crossing's `t*` boundary (§13.5).
"""
overloaded() = Group((; src = Sawtooth(1.0), mon = Overload(0.315),
                        stop = StopRequest(reason = "overload tripped"));
                     local_wires = ("src/q" => "mon/sig", "mon/tripped" => "stop/u"))

"""
Tick alarm: a discrete counter whose `alarm` holds once its store has counted
three ticks.
"""
struct TickAlarm <: AbstractComponent end

s_init(::TickAlarm) = (n = 0,)
y_types(::TickAlarm) = (alarm = Bool,)

y_state(::TickAlarm, (; s)) = (alarm = s.n ≥ 3,)
s_update(::TickAlarm, (; s)) = (n = s.n + 1,)

"""
    tick_alarmed()

A `TickAlarm` at `Relative(3)` feeding a stop request: a tick-detected stop,
which the continuous request publishes at the tick's own boundary (§6.3, §13.5).
"""
tick_alarmed() = Group((; counter = TickAlarm(),
                          stop = StopRequest(reason = "three ticks counted"));
                       local_wires = ("counter/alarm" => "stop/u",),
                       sample_times = (; counter = Relative(3)))

"""
`Overload` with its `y_state` removed: `tripped` is a mode field declared
public that no stage returns (§5.3, D-252), so the component runs no stage at
all.
"""
struct UnreturnedMode <: AbstractComponent
    level::Float64
end

m_init(::UnreturnedMode) = (tripped = false,)
x_init(::UnreturnedMode) = nothing
u_types(::UnreturnedMode) = (sig = Float64,)
y_types(::UnreturnedMode) = (tripped = Bool,)

"""
Exploder: the §13.6 specimen — `q̇ = 1` until its `arm` input goes true, then
its RHS throws `Exploded`. The throw escapes mid-integration, so the failing
step has published nothing: what the abnormal tail leaves as final is the
last completed boundary's snapshot, which is the §13.6 discard-and-promote
made observable.
"""
struct Exploder <: AbstractComponent end

"Exploder's own exception type, so the tests assert the retained cause's identity."
struct Exploded <: Exception end

x_init(::Exploder) = (q = 0.0,)
u_types(::Exploder) = (arm = Bool,)
y_types(::Exploder) = (q = Float64,)

y_state(::Exploder, (; x)) = (q = x.q,)
x_deriv(::Exploder, (; x, u)) = u.arm ? throw(Exploded()) : (q = one(x.q),)

# `hit` holds twice in every boundary past the last one it spent, so a firing
# budget of one is spent there and `out` clears it, counted in `spent`. With `on`
# false a boundary is clean. `last` starts below zero, so boundary zero counts too.
struct Relapser <: AbstractComponent end
x_init(::Relapser) = (q = 0.0,)
m_init(::Relapser) = (phase = 0, last = -1.0, spent = 0)
u_types(::Relapser) = (on = Bool,)
y_types(::Relapser) = (phase = Int,)
y_state(::Relapser, (; m)) = (phase = m.phase,)
x_deriv(::Relapser, (; x)) = (q = one(x.q),)
relapser_hit(::Relapser, (; x, m, u)) = (m.phase == 0 && u.on && x.q > m.last) || m.phase == 2
relapser_back(::Relapser, (; m)) = m.phase == 1
relapser_out(::Relapser, (; m)) = m.phase == 2
relapser_next(::Relapser, (; m)) = (m = (; m..., phase = m.phase + 1),)
relapser_clear(::Relapser, (; x, m)) = (m = (phase = 0, last = x.q, spent = m.spent + 1),)
state_events(::Relapser) = (hit = StateEvent(relapser_hit, relapser_next; localized = false),
                            back = StateEvent(relapser_back, relapser_next; localized = false),
                            out = StateEvent(relapser_out, relapser_clear; localized = false))

# --- the runtime-failure coverage set (§13.4) ----------------------------------
# One component per user-code surface the execution cursor names, each failing
# only when armed so the build probe — which runs every stage, guard, handler,
# update and projection once — passes.

"Tripwire's exception, so the tests assert the retained cause's identity."
struct Tripped <: Exception end

"The exception the mine family throws, likewise."
struct Detonated <: Exception end

"""
Tripwire: `q̇ = 1` until `t` reaches `t_trip` with `arm` true, when the RHS
throws `Tripped`. With `t_trip` at a half-step time the throw lands at RK4's
second stage evaluation, which is what makes the cursor's stage ordinal
observable.
"""
struct Tripwire <: AbstractComponent
    t_trip::Float64
end

x_init(::Tripwire) = (q = 0.0,)
u_types(::Tripwire) = (arm = Bool,)
y_types(::Tripwire) = (q = Float64,)

y_state(::Tripwire, (; x)) = (q = x.q,)
x_deriv(c::Tripwire, (; x, u, t)) = (u.arm && t ≥ c.t_trip) ? throw(Tripped()) : (q = one(x.q),)

"""
A state at unit rate that records each evaluation of the flow at `Float64` inside a substep: its
phase, its clock and the sweeps run for it, all off its own calls. `observe!` clears the record
and gives it the model's cursor, which tells a substep's calls from a boundary's.
"""
struct SweepCounter <: AbstractComponent
    cursor::Base.RefValue{Any}
    sweeps::Base.RefValue{Int}
    evaluations::Vector{@NamedTuple{phase::Symbol, t::Float64, sweeps::Int}}
end
SweepCounter() = SweepCounter(Ref{Any}(nothing), Ref(0), [])

function observe!(counter::SweepCounter, model)
    counter.cursor[] = model.executor.cursor
    counter.sweeps[] = 0
    empty!(counter.evaluations)
    counter
end
_in_substep((; cursor)::SweepCounter) = cursor[] !== nothing && cursor[].phase in (:start, :integrate)

x_init(::SweepCounter) = (q = 0.0,)
y_types(::SweepCounter) = (q = Float64,)
function y_state(c::SweepCounter, (; x))
    x.q isa Float64 && _in_substep(c) && (c.sweeps[] += 1)
    (q = x.q,)
end
function x_deriv(c::SweepCounter, (; x, t))
    if x.q isa Float64 && _in_substep(c)
        push!(c.evaluations, (; c.cursor[].phase, t, sweeps = c.sweeps[]))
        c.sweeps[] = 0
    end
    (q = one(x.q),)
end

# The sweeps of each substep of a method of `n_stages` stages that rejects nothing.
substep_sweeps((; evaluations)::SweepCounter, n_stages) =
    [sum(evaluation.sweeps for evaluation in substep) for substep in Iterators.partition(evaluations, n_stages)]

"""
Mine: a `Bool` input and a predicate-form event whose handler throws
`Detonated` — the failure inside an event round, at boundary resolution.
"""
struct Mine <: AbstractComponent end

m_init(::Mine) = (blown = false,)
x_init(::Mine) = nothing
u_types(::Mine) = (sig = Bool,)
y_types(::Mine) = (blown = Bool,)

y_state(::Mine, (; m)) = (blown = m.blown,)

mine_guard(::Mine, (; u)) = u.sig
mine_handler(::Mine, (; u, m)) = u.sig ? throw(Detonated()) : (m = (blown = true,),)
state_events(::Mine) = (blow = StateEvent(mine_guard, mine_handler; localized = false),)

"""
Landmine: a `Bouncer` whose sign-form guard throws `Detonated` when `t` is off
the grid. Arrival, validation and the boundary rounds all sit on the grid before
any `t*` has occurred, so the only evaluation that reaches the throw is a
localization trial.
"""
struct Landmine <: AbstractComponent
    rate::Float64
    level::Float64
    h::Float64          # the deployment's step, so the guard can tell the grid
end

x_init(::Landmine) = (q = 0.0,)
m_init(::Landmine) = (count = 0,)
y_types(::Landmine) = (q = Float64,)

y_state(::Landmine, (; x)) = (q = x.q,)
x_deriv(c::Landmine, (; x)) = (q = c.rate,)

function landmine_guard(c::Landmine, (; x, t))
    abs(t - round(t / c.h) * c.h) > 1e-9 && throw(Detonated())
    x.q - c.level
end
landmine_handler(::Landmine, (; x, m)) = (x = (q = 0.0,), m = (count = m.count + 1,))
state_events(::Landmine) = (blow = StateEvent(landmine_guard, landmine_handler; localized = true),)

"""
Sapper: the discrete-tier mine — `s_update` throws `Detonated` when its input is set,
so the failure lands in the tick updates, the boundary sequence's last block.
"""
struct Sapper <: AbstractComponent end

s_init(::Sapper) = (n = 0,)
u_types(::Sapper) = (sig = Bool,)
y_types(::Sapper) = (n = Int,)

y_state(::Sapper, (; s)) = (n = s.n,)
s_update(::Sapper, (; s, u)) = u.sig ? throw(Detonated()) : (n = s.n + 1,)

"""
Primer: `q̇ = 1` with a `x_projection` that throws `Detonated` once `q` reaches
`level` — the failure at the boundary's projection, between the integrate's
state write and its decode.
"""
struct Primer <: AbstractComponent
    level::Float64
end

x_init(::Primer) = (q = 0.0,)
y_types(::Primer) = (q = Float64,)

y_state(::Primer, (; x)) = (q = x.q,)
x_deriv(::Primer, (; x)) = (q = one(x.q),)
x_projection(c::Primer, x) = x.q ≥ c.level ? throw(Detonated()) : (q = x.q,)

"""
Interrupter: `q̇ = 1` whose RHS raises an `InterruptException` when armed — a
synchronous throw from model code, which §12.4's mask does not defer: the
stand-in for the throw Julia forces after repeated Ctrl-C, which the step's
catch wraps like any other (§13.4).
"""
struct Interrupter <: AbstractComponent end

x_init(::Interrupter) = (q = 0.0,)
u_types(::Interrupter) = (arm = Bool,)
y_types(::Interrupter) = (q = Float64,)

y_state(::Interrupter, (; x)) = (q = x.q,)
x_deriv(::Interrupter, (; x, u)) = u.arm ? throw(InterruptException()) : (q = one(x.q),)

"""
LastStage: `q̇ = 1` whose RHS raises an `InterruptException` when armed and past
`t = 0.09`, which in a first step of 0.1 is RK4's last stage alone: the stepper has
already written the step's end to the clock, so the cut step leaves the clock there with
`x` at a stage point (§13.4).
"""
struct LastStage <: AbstractComponent end

x_init(::LastStage) = (q = 0.0,)
u_types(::LastStage) = (arm = Bool,)
y_types(::LastStage) = (q = Float64,)

y_state(::LastStage, (; x)) = (q = x.q,)
x_deriv(::LastStage, (; x, u, t)) =
    u.arm && t > 0.09 ? throw(InterruptException()) : (q = one(x.q),)

# A ramp whose RHS throws a bare string past t = 0.15: the one throw the
# carrier's constructor refuses, so the model's flag clears and the `MethodError`
# propagates (§13.4, D-225, D-441).
struct BareThrower <: AbstractComponent end

x_init(::BareThrower) = (q = 0.0,)
y_types(::BareThrower) = (q = Float64,)

y_state(::BareThrower, (; x)) = (q = x.q,)
x_deriv(::BareThrower, (; x, t)) = t > 0.15 ? throw("bare") : (q = one(x.q),)

# The runtime's pending-SIGINT word: nonzero from the signal's delivery until
# an unmask raises it (§12.4).
sigint_pending() = unsafe_load(cglobal(:jl_signal_pending, Cint)) != 0

# The operator's Ctrl-C, sent by the process to itself: SIGINT, then a wait
# until the runtime holds it, so the caller's code runs on with it pending
# rather than in flight. Needs `Base.exit_on_sigint(false)`. Windows has no
# `kill`: there the C runtime's `raise` runs Julia's handler on the calling
# thread, which arms the same pending word. On Unix `raise` would target the
# calling thread, which blocks SIGINT, so `kill` addresses the process. Every
# caller sends inside a mask of the framework, where the safepoint after `raise`
# defers the signal as Unix's handler does: on Windows (1.13) a throw before
# any safepoint, with the signal freshly armed, crashes the process. The signal
# lands on thread 1's current task, in a single-threaded process the sender
# itself. While thread 1's task is parked masked, it lands on whichever task
# runs next there.
function interrupt_self()
    if Sys.iswindows()
        ccall(:raise, Cint, (Cint,), Cint(2))
        GC.safepoint()
    else
        ccall(:kill, Cint, (Cint, Cint), getpid(), Cint(2))
    end
    deadline = time() + 10.0
    while !sigint_pending() && time() < deadline
    end
    nothing
end

"""
SelfInterrupter: `q̇ = 1` whose RHS, at its first evaluation at or past
`t_signal`, sends the process a real SIGINT and returns with it pending — Ctrl-C
landing mid-step, which §12.4's mask defers to the step's unmask. With
`throws` set the same evaluation then throws `Exploded`: a step failing with
an interrupt pending (D-268). One signal per instance.
"""
struct SelfInterrupter <: AbstractComponent
    t_signal::Float64
    throws::Bool
    sent::Base.RefValue{Bool}
end
SelfInterrupter(t_signal; throws = false) = SelfInterrupter(t_signal, throws, Ref(false))

x_init(::SelfInterrupter) = (q = 0.0,)
y_types(::SelfInterrupter) = (q = Float64,)

y_state(::SelfInterrupter, (; x)) = (q = x.q,)
function x_deriv(c::SelfInterrupter, (; x, t))
    if !c.sent[] && t ≥ c.t_signal
        c.sent[] = true
        interrupt_self()
        c.throws && throw(Exploded())
    end
    (q = one(x.q),)
end

"""
Staller: `q̇ = 1` whose RHS, at its first evaluation with its input `stall`
positive, blocks its thread for that many seconds with `Libc.systemsleep` — a
step overrunning its pacing budget (§10.7). Armed by a staged root input, so
the stall lands inside the step whose drain applies it. One stall per
instance.
"""
struct Staller <: AbstractComponent
    fired::Base.RefValue{Bool}
end
Staller() = Staller(Ref(false))

x_init(::Staller) = (q = 0.0,)
u_types(::Staller) = (stall = Float64,)
y_types(::Staller) = (q = Float64,)

y_state(::Staller, (; x)) = (q = x.q,)
function x_deriv(c::Staller, (; x, u))
    if !c.fired[] && u.stall > 0
        c.fired[] = true
        Libc.systemsleep(u.stall)
    end
    (q = one(x.q),)
end

"""
Diverger: `q̇ = 1` until armed, then `q̇ = NaN` — the model that blows up. Its
`x_projection` refuses a nonfinite `q`, so a sweep running later than the integrate
would be beaten by the projection; the declared default `q = 0` passes it, which
is what the build probe needs.
"""
struct Diverger <: AbstractComponent end

x_init(::Diverger) = (q = 0.0,)
u_types(::Diverger) = (arm = Bool,)
y_types(::Diverger) = (q = Float64,)

y_state(::Diverger, (; x)) = (q = x.q,)
x_deriv(::Diverger, (; u)) = (q = u.arm ? NaN : 1.0,)
x_projection(::Diverger, x) = isfinite(x.q) ? x : throw(DomainError(x.q, "diverged"))

"""
Consumer: the innocent component downstream of a `Diverger`. Its stage-2 port
computes `sqrt` of its input, the lookup a diverged upstream would surface a
`DomainError` from — the error-locality inversion §13.4's sweep placement
exists to prevent. Its own state never diverges, so the sweep has one owner to
name.
"""
struct Consumer <: AbstractComponent end

x_init(::Consumer) = (p = 0.0,)
u_types(::Consumer) = (in = Float64,)
y_types(::Consumer) = (r = Float64,)

y_feedthrough(::Consumer, (; u)) = (r = sqrt(u.in),)
x_deriv(::Consumer, (; x)) = (p = zero(x.p),)

"""
LateDiverger: a `Bouncer` that diverges only *after* its own reset. The
sign-form guard localizes the crossing, the handler latches `blown`, and the
remainder substep from `t*` to the step's end integrates `q̇ = NaN` — the
nonfinite state a sweep placed at the step loop rather than at the seam would
miss.
"""
struct LateDiverger <: AbstractComponent
    rate::Float64
    level::Float64
end

x_init(::LateDiverger) = (q = 0.0,)
m_init(::LateDiverger) = (blown = false,)
y_types(::LateDiverger) = (q = Float64,)

y_state(::LateDiverger, (; x)) = (q = x.q,)
x_deriv(c::LateDiverger, (; m)) = (q = m.blown ? NaN : c.rate,)

late_diverger_guard(c::LateDiverger, (; x)) = x.q - c.level
late_diverger_handler(::LateDiverger, (; m)) = (m = (blown = true,),)
state_events(::LateDiverger) = (blow = StateEvent(late_diverger_guard, late_diverger_handler; localized = true),)

# --- the algebraic-cycle coverage set (§5.5, §13.8) ----------------------------
# A member whose stage 2 does not route one of its inputs, so that a loop
# through that input is refused all the same.

"""
Consumes `b` in `x_deriv` only: stage 2 routes `a` and not `b`, so a
loop closed through `b` is artificial by §5.4's test, the case of its last
paragraph.
"""
struct DerivativeFed <: AbstractComponent end

x_init(::DerivativeFed) = (q = 0.0,)
u_types(::DerivativeFed) = (a = Float64, b = Float64)
y_types(::DerivativeFed) = (y = Float64,)
y_feedthrough(::DerivativeFed, (; u)) = (y = 2u.a,)
x_deriv(::DerivativeFed, (; u)) = (q = u.b,)

# --- two gains held at `Float64`: a declared pin, a refused `Dual` (§8.2, §9.4) --

"""`Gain` with both ends pinned `Float64`."""
struct PinnedGain <: AbstractComponent end

x_init(::PinnedGain) = nothing
u_types(::PinnedGain) = (e = Pinned{Float64},)
y_types(::PinnedGain) = (out = Pinned{Float64},)
y_feedthrough(::PinnedGain, (; u)) = (out = 2u.e,)

"""`Gain` asserting its return `Float64`: fine at the nominal probe, a throw at any other scalar."""
struct TypedGain <: AbstractComponent end

x_init(::TypedGain) = nothing
u_types(::TypedGain) = (e = Float64,)
y_types(::TypedGain) = (out = Float64,)
y_feedthrough(::TypedGain, (; u)) = (out = (2u.e)::Float64,)

# --- the reference models -----------------------------------------------------

"""
    feedback_model(; k, feedback_port = "y")

Closed loop as a `Group`: `sum` differences the `"ref"` input face against the
plant's feedback port, `ctl` scales the error, the plant integrates it. `"y"` is
its one output face.

The default `feedback_port = "y"` closes the loop through the plant's *stage-1*
port, which carries no input dependence — so the loop is legal and the schedule
is `sum → ctl → plant`. Passing `"power"` closes it through a stage-2 port
instead, which is a genuine algebraic loop and must be rejected at build time
(§5.5).
"""
function feedback_model(; k = 4.0, ω = 2.0, ζ = 0.1, q₀ = SVector(0.0, 0.0),
                        feedback_port::String = "y")
    Group((plant = Plant(; ω, ζ, q₀), ctl = Gain(k), sum = Sum());
          local_wires = ("ctl/out" => "plant/u",
                   "sum/e" => "ctl/e",
                   "plant/$feedback_port" => "sum/b"),
          # `sum.a` is claimed by no wire: the obligation is handed up to this
          # face, and at the root a face is a root input — its cell seeded by
          # `probe_value` for the build's own probes, and its initial value
          # authored by the init service's condition (§6.1, §11.3, §14.6).
          input_wires = "ref" => "sum/a",
          output_wires = "plant/y" => "y")
end

"""
    vector_feedback_model(; k)

The same closed loop through a **stage-1 port**, an `SVector` one: `VectorPlant`
returns its whole state vector from `y_state`, `StateFeedback` reads it and
feeds the plant back. A stage-1 port carries no input dependence, so the loop
adds no edge and is legal (§5.3, §5.5).

With `ref = 0` this is `feedback_model(; k)`'s loop with `Sum` and `Gain` fused,
so the two trajectories agree step for step.
"""
vector_feedback_model(; k = 4.0, ω = 2.0, ζ = 0.1, q₀ = SVector(0.0, 0.0)) =
    Group((plant = VectorPlant(; ω, ζ, q₀), fb = StateFeedback(k));
          local_wires = ("plant/q" => "fb/q", "fb/u" => "plant/u"),
          output_wires = ("plant/q" => "q",))

"""
    sampled_loop(; kI, ω, ζ)

The sampled-data closed loop: a continuous plant under a discrete integrator's
zero-order-held command. `sum` differences the `"ref"` face against the plant's
stage-1 port, the discrete `ctl` accumulates that error at its own tick and holds
`u` between ticks, and the plant integrates it.

Its two output faces are the mixed-tier pair: `"y"` sourced from the continuous
plant, `"cmd"` from the discrete controller (§8.6 — an assembly is tier-neutral,
and a face's type and tier are its internal endpoint's).

The hold is not implemented anywhere: `ctl`'s entries are absent from the
interior sweep, so its cell simply cannot change between boundaries (§10.5).
"""
function sampled_loop(; kI = 3.0, ω = 2.0, ζ = 0.1)
    Group((plant = Plant(; ω, ζ), ctl = DiscreteAccumulator(kI), sum = Sum());
          local_wires = ("ctl/u" => "plant/u",
                   "sum/e" => "ctl/e",
                   "plant/y" => "sum/b"),
          input_wires = "ref" => "sum/a",
          output_wires = ("plant/y" => "y", "ctl/u" => "cmd"))
end

# --- the named two-level assembly ---------------------------------------------
# Class by declaration shape (§8.5): `local_wires` and nothing else, on a
# plain struct whose component-typed fields are its children.

"""
The sampled loop as a *named* assembly, holding its three children in concretely
declared fields. An ancestor reaches none of them: every signal leaving this
level does so through a face declared here (§6.1, D-207), which is why the
plant's `power` port is re-exported below beside `y` and `cmd`.

`ctl_rate` is §8.7's exposed-multiplier idiom: a deployment preference surfaces
as a constructor parameter, the declaration stays the assembly's own
`sample_times`, and the component type stays rate-agnostic — `ctl` reads its
period from its bundle's `Δt` and nowhere else.
"""
struct SampledLoop <: AbstractComponent
    plant::Plant
    ctl::DiscreteAccumulator
    sum::Sum
    ctl_rate::Relative           # inert parameter data, read by `sample_times`
end

SampledLoop(; kI = 3.0, ω = 2.0, ζ = 0.1, ctl_rate = Relative(1)) =
    SampledLoop(Plant(; ω, ζ), DiscreteAccumulator(kI), Sum(), ctl_rate)

local_wires(::SampledLoop) =
    ("ctl/u" => "plant/u", "sum/e" => "ctl/e", "plant/y" => "sum/b")
input_wires(::SampledLoop) = ("ref" => "sum/a",)
output_wires(::SampledLoop) =
    ("plant/y" => "y", "ctl/u" => "cmd", "plant/power" => "power")
sample_times(l::SampledLoop) = (ctl = l.ctl_rate,)

"""
    Vehicle(; k, kI, ω, ζ)

Two levels: the vehicle scales its own `"ref"` face and hands the product to the
loop's input face, and re-exports three of the loop's signals — each through the
loop's own face, one level at a time, the plant's `power` having acquired a face
on the loop's boundary to be re-exported through (§6.1, D-207).

Its faces are the mixed-tier set: `"y"` derives from the continuous plant, `"cmd"`
from the discrete controller, and neither is declared anywhere — a face's type and
tier are its ultimate internal endpoint's (§8.6).
"""
struct Vehicle <: AbstractComponent
    loop::SampledLoop
    trim::Gain
end

Vehicle(; k = 1.0, kI = 3.0, ω = 2.0, ζ = 0.1) = Vehicle(SampledLoop(; kI, ω, ζ), Gain(k))

local_wires(::Vehicle) = ("trim/out" => "loop/ref",)
input_wires(::Vehicle) = ("ref" => "trim/e",)
output_wires(::Vehicle) =
    ("loop/y" => "y", "loop/cmd" => "cmd", "loop/power" => "power")

"""
    routed_pair()

Two levels, for the face routes (§9.2, §13.7): the root's `"u"` face hands the
signal to `pair`'s own `"u"` face, which fans out to both gains, and the root
re-exports `a`'s output through `pair`'s `"y"` face, one level at a time
(§6.1, D-207).
"""
routed_pair() =
    Group((; pair = Group((a = Gain(2.0), b = Gain(3.0));
                          input_wires = "u" => ("a/e", "b/e"), output_wires = "a/out" => "y"));
          input_wires = "u" => "pair/u", output_wires = "pair/y" => "y")

"""
    pinned_fanout()

A root input's pin and its causes (§8.2, §13.7, D-168, D-468): `in` fans out to a
tolerant gain, a discrete consumer, which pins it by tier, and a `Pinned`
entry, which pins it by declaration; `free` feeds a tolerant gain alone.
"""
pinned_fanout() =
    Group((; g = Gain(2.0), acc = DiscreteAccumulator(1.0), p = PinnedGain(), h = Gain(3.0));
          input_wires = ("in" => ("g/e", "acc/e", "p/e"), "free" => "h/e"))

"""
    unticked_scope()

A rate scope with no base tick (§9.2, D-484): a `Relative` key on an assembly
that holds only continuous components, and no anchor anywhere. Deployed with no
`Δt_base`, it binds none, and its scope row has counts and no seconds.
"""
unticked_scope() =
    Group((; s = Group((; g = Gain(1.0)); input_wires = ("in" => "g/e",)));
          input_wires = ("in" => "s/in",), sample_times = (; s = Relative(2, 1)))

"""
    FannedLoops(n)

`n` sampled loops in one container field, under one `"ref"` face fanned out to
every loop. Its `transparent_container` counts the calls in
`FANNED_LOOPS_DERIVATIONS`: the child-list derivation asks it once per
derivation, so the counter reads how often a build or a service derived this
level's children (§9.7). The child-list tests read the counter.
"""
struct FannedLoops{L <: NamedTuple} <: AbstractComponent
    loops::L
end

const FANNED_LOOPS_DERIVATIONS = Ref(0)

FannedLoops(n::Int) =
    FannedLoops(NamedTuple{Tuple(Symbol(:l, i) for i in 1:n)}(Tuple(SampledLoop() for _ in 1:n)))

transparent_container(::FannedLoops) = (FANNED_LOOPS_DERIVATIONS[] += 1; nothing)
local_wires(::FannedLoops) = ()
input_wires(fanned::FannedLoops) =
    ("ref" => Tuple("loops/$key/ref" for key in keys(fanned.loops)),)

# An assembly whose type spells its children and its wires, as a `Group`'s does
# not. Its declarations are unspecialized, since the test counts theirs too.
struct FreshBank{U <: NamedTuple, I, O} <: AbstractComponent
    units::U
    input_entries::I
    output_entries::O
end
transparent_container(::FreshBank) = :units
local_wires(@nospecialize(b::FreshBank)) = ()
input_wires(@nospecialize(b::FreshBank)) = getfield(b, :input_entries)
output_wires(@nospecialize(b::FreshBank)) = getfield(b, :output_entries)

"""
    FreshSawtoothA(rate), FreshSawtoothB(rate)

`Sawtooth` twice over, with one guard and one handler between them, so the two
differ in their type alone. One test counts what `build` compiles for a new
component type and a new root type (§9.7), and no other test builds either: a
build elsewhere would compile them first. The argument keeps them out of the
`Dual` sweep, which builds every zero-argument fixture.
"""
struct FreshSawtoothA <: AbstractComponent
    rate::Float64
end

struct FreshSawtoothB <: AbstractComponent
    rate::Float64
end

const FreshSawtooth = Union{FreshSawtoothA,FreshSawtoothB}

x_init(::FreshSawtooth) = (q = 0.0,)
y_types(::FreshSawtooth) = (q = Float64,)

y_state(::FreshSawtooth, (; x)) = (q = x.q,)
x_deriv(c::FreshSawtooth, (; x)) = (q = c.rate,)

fresh_sawtooth_guard(::FreshSawtooth, (; x)) = x.q - 1.0
fresh_sawtooth_handler(::FreshSawtooth, (; x)) = (x = (q = x.q - 1.0,),)
state_events(::FreshSawtooth) =
    (wrap = StateEvent(fresh_sawtooth_guard, fresh_sawtooth_handler; localized = true),)

"""
    FreshWidth{N}(rate)

An integrator over one `SVector{N,Float64}`, published and read back, so each
width is a new state type and a new port type. One test counts what the probe
bundle and the expression builders compile for them (§9.7), at widths no other
test uses.
"""
struct FreshWidth{N} <: AbstractComponent
    rate::Float64
end

x_init(::FreshWidth{N}) where {N} = (q = zero(SVector{N,Float64}),)
y_types(::FreshWidth{N}) where {N} = (q = SVector{N,Float64},)

y_state(::FreshWidth, (; x)) = (q = x.q,)
x_deriv(c::FreshWidth, (; y)) = (q = c.rate .- y.q,)

"""A primitive that also holds a component, a field the flatten pass never descends into (§8.5)."""
struct OpaqueLeaf <: AbstractComponent
    hidden::Gain
end

x_init(::OpaqueLeaf) = (z = 0.0,)
x_deriv(::OpaqueLeaf, (; x)) = (z = -x.z,)

"""One `OpaqueLeaf` in a concretely declared field, so a path reaches the primitive with a segment to spare (§13.3)."""
struct OpaqueHold <: AbstractComponent
    c::OpaqueLeaf
end

local_wires(::OpaqueHold) = ()

# --- the condition-method idiom (§14.2) -----------------------------------------
# Methods of the framework's `condition` generic, one per component, shipped
# beside it. What the idiom buys is locality — the caller says "start the plant
# at this displacement", and only `Plant` knows displacement and rate pack into
# `q` — composed by *pull* from the structure's owner, never by a schema routing
# sub-specs down the tree (D-064).

"""The plant's own vocabulary: displacement and rate, which it packs into `q`."""
condition(::Plant; y = 0.0, v = 0.0) = set(x = (q = SVector(y, v),))

"""The integrator's: the held command, which it accumulates in `acc`."""
condition(::DiscreteAccumulator; cmd = 0.0) = set(s = (acc = cmd,))

"""
Composition by pull (§14.2): the owner of the structure names its children and
scopes their fragments with `at`, and `combine` collects the siblings. It
authors no root input — `ref` is this assembly's *input face*, which is a root
input only when `SampledLoop` is itself the root, so the level that knows is
the one that owns the boundary.
"""
condition(l::SampledLoop; y = 0.0, v = 0.0, cmd = 0.0) =
    combine(at("plant", condition(l.plant; y, v)), at("ctl", condition(l.ctl; cmd)))

"""
The second level, and the one that owns the root boundary: it pulls the loop's
fragment under `at("loop", …)` — deep paths are compiled derivatives of this
nesting, never written by hand — and authors the root input its own contract
declares.
"""
condition(vehicle::Vehicle; ref = 0.0, kw...) =
    combine(at("loop", condition(vehicle.loop; kw...)), set(u = (ref = ref,)))

# --- the multi-rate coverage set (§6.3) -----------------------------------------

"""
Zero-order hold: a stateless discrete pass-through. Its one cell takes a fresh
sample at its own ticks and holds in between, so the tick pattern and the
deterministic aging of a stagger are directly observable through cell reads.
"""
struct ZOH <: AbstractComponent end

s_init(::ZOH) = nothing
u_types(::ZOH) = (in = Float64,)
y_types(::ZOH) = (out = Float64,)
y_feedthrough(::ZOH, (; u)) = (out = u.in,)

"""Affine clock publisher: continuous, stateless, stage 1 — `out = c₀ + t`."""
struct Ramp <: AbstractComponent
    c₀::Float64
end

x_init(::Ramp) = nothing
y_types(::Ramp) = (out = Float64,)
y_state(c::Ramp, (; t)) = (out = c.c₀ + t,)

"""
The rate scope of the design document's worked example (§6.3, §9.2): `inner` at the scope
base, `outer` staggered at `Relative(5, 2)`. `outer` samples a signal handed in
through the `g` face, so what it reads between that producer's ticks is the ZOH
aging the example computes.
"""
struct FCS <: AbstractComponent
    inner::ZOH
    outer::ZOH
end

local_wires(::FCS) = ()
input_wires(::FCS) = ("in" => "inner/in", "g" => "outer/in")
output_wires(::FCS) = ("inner/out" => "y_inner", "outer/out" => "y_outer")
sample_times(::FCS) = (inner = Relative(1), outer = Relative(5, 2))

"""
    MultiRate()

The §9.2 worked example: three discrete components under two scopes, `fcs` on
the root grid and `gnss` anchored at `1//50`. Deployed at `Δt_base = 2 ms` the
compiled pairs are inner `(1, 0)`, outer `(5, 2)`, gnss `(10, 0)`, and one
hyperperiod is `H = lcm D₀(i) = 10` base ticks. The ramp source makes every sample
carry its own acquisition time, so the chart's dots — and the stagger's aging —
are readable off the cells.
"""
struct MultiRate <: AbstractComponent
    src::Ramp
    fcs::FCS
    gnss::ZOH
end

MultiRate(; c₀ = 1.0) = MultiRate(Ramp(c₀), FCS(ZOH(), ZOH()), ZOH())

local_wires(::MultiRate) =
    ("src/out" => "fcs/in", "src/out" => "gnss/in", "gnss/out" => "fcs/g")
output_wires(::MultiRate) =
    ("fcs/y_inner" => "inner", "fcs/y_outer" => "outer", "gnss/out" => "gnss")
sample_times(::MultiRate) = (fcs = Relative(1), gnss = Absolute(1//50))

# --- the instance-data coverage set (§4.4, §7.3, D-518) ------------------------
# A signal is isbits. Bulk data lives on the instance of each component that
# queries it: the function that builds the tree loads it once and hands the one
# object to each consumer. A parametric field is an isbits struct and stays a
# signal, which the walk opens as any struct, and a part of bulk data that
# varies travels as one beside the data the consumer holds.

"""One stable face over several concrete field types (§4.4, §8.2)."""
abstract type AbstractTerrain end

"""
Bulk data: a `2×2` heightmap beside the datum it is read against. It holds a
`Matrix`, so it is not isbits and never a port value; a consumer holds it.
"""
struct HeightField <: AbstractTerrain
    z::Matrix{Float64}
    h0::Float64
end

"""The loader the function that builds the tree calls once."""
height_field(; h0 = 1.0) = HeightField(fill(h0, 2, 2), h0)

"""A parametric field: an isbits handle that stays a signal (§4.4)."""
struct FlatTerrain{T} <: AbstractTerrain
    h0::T
end

"""
A parametric field whose datum `h0` follows the scalar and whose `slope` is
typed concretely, so it never does (§8.2, D-265). Isbits, so a signal; it is
also the varying part a consumer joins with the grid it holds.
"""
struct OffsetField{T}
    h0::T
    slope::Float64
end

"""
A consumer holding the grid it queries as instance data, joined inside its own
stage with the datum offset its input carries (§4.4, D-518).
"""
struct Query <: AbstractComponent
    terrain::HeightField
end

x_init(::Query) = nothing
u_types(::Query) = (datum = OffsetField{Float64},)
y_types(::Query) = (h = Float64,)
y_feedthrough(q::Query, (; u)) = (h = u.datum.h0 + q.terrain.h0 + size(q.terrain.z, 1),)

"""A mutable cache where a port value belongs — refused as `:mutable` (§4.3)."""
mutable struct Cache
    n::Float64
end

struct MutableSource <: AbstractComponent end

s_init(::MutableSource) = nothing
y_types(::MutableSource) = (c = Cache,)
y_feedthrough(::MutableSource, args) = (c = Cache(0.0),)

"""A mutable array declared as an entry, to surface as a root input."""
struct MatrixEntry <: AbstractComponent end

x_init(::MatrixEntry) = nothing
u_types(::MatrixEntry) = (m = Matrix{Float64},)
y_types(::MatrixEntry) = (n = Float64,)
y_feedthrough(::MatrixEntry, (; u)) = (n = float(length(u.m)),)

"""Builds the field from the clock, so at `T`."""
struct OffsetAtT <: AbstractComponent end

x_init(::OffsetAtT) = nothing
y_types(::OffsetAtT) = (terrain = OffsetField{Float64},)
y_feedthrough(::OffsetAtT, (; t)) = (terrain = OffsetField(t + 1.0, 0.5),)

"""
The reference instance-data model: one producer of the varying datum wired
into two consumers that hold one grid, loaded once (§4.4, D-518).
"""
function grid_model(grid = height_field())
    Group((; src = OffsetAtT(), left = Query(grid), right = Query(grid));
          local_wires = ("src/terrain" => "left/datum", "src/terrain" => "right/datum"))
end

"""Builds the field from a literal: a `Float64` field, lifted at every activation (D-518)."""
struct OffsetAtLiteral <: AbstractComponent end

x_init(::OffsetAtLiteral) = nothing
y_types(::OffsetAtLiteral) = (terrain = OffsetField{Float64},)
y_feedthrough(::OffsetAtLiteral, (; t)) = (terrain = OffsetField(1.0, 0.5),)

"""The same field from build-time data, declared frozen."""
struct PinnedOffsetSource <: AbstractComponent end

x_init(::PinnedOffsetSource) = nothing
y_types(::PinnedOffsetSource) = (terrain = Pinned{OffsetField{Float64}},)
y_feedthrough(::PinnedOffsetSource, (; t)) = (terrain = OffsetField(1.0, 0.5),)

"""The same field from a discrete producer, which pins wholesale with no marker."""
struct DiscreteOffsetSource <: AbstractComponent end

s_init(::DiscreteOffsetSource) = nothing
y_types(::DiscreteOffsetSource) = (terrain = OffsetField{Float64},)
y_feedthrough(::DiscreteOffsetSource, (; t)) = (terrain = OffsetField(1.0, 0.5),)

struct OffsetQuery <: AbstractComponent end

x_init(::OffsetQuery) = nothing
u_types(::OffsetQuery) = (terrain = OffsetField{Float64},)
y_types(::OffsetQuery) = (h = Float64,)
y_feedthrough(::OffsetQuery, (; u)) = (h = 2 * u.terrain.h0,)

offset_model(src) = Group((; src = src, q = OffsetQuery());
                          local_wires = ("src/terrain" => "q/terrain",))

"""Pins the field entry, so a walking field producer fails the walk clause."""
struct PinnedOffsetQuery <: AbstractComponent end

x_init(::PinnedOffsetQuery) = nothing
u_types(::PinnedOffsetQuery) = (terrain = Pinned{OffsetField{Float64}},)
y_types(::PinnedOffsetQuery) = (h = Float64,)
y_feedthrough(::PinnedOffsetQuery, (; u)) = (h = 2 * u.terrain.h0,)

# --- the component test rig (§13.7) ---------------------------------------------

"""
A leaf with an abstract entry beside a concrete one, so it cannot be the root
of a build alone (§8.2): `h` is the field's `h0` scaled by `k`.
"""
struct TerrainGain <: AbstractComponent end

x_init(::TerrainGain) = nothing
u_types(::TerrainGain) = (terrain = AbstractTerrain, k = Float64)
y_types(::TerrainGain) = (h = Float64,)
y_feedthrough(::TerrainGain, (; u)) = (h = u.terrain.h0 * u.k,)

"""
The rig over `TerrainGain`: a `Constant` stub holding an isbits field
satisfies the abstract entry inside the rig, and the concrete remainder
surfaces as root inputs (§13.7, D-518).
"""
struct TerrainRig <: AbstractComponent
    dut::TerrainGain
    stub::Constant{FlatTerrain{Float64}}
end

TerrainRig() = TerrainRig(TerrainGain(), Constant(FlatTerrain(1.5)))

local_wires(::TerrainRig) = ("stub/y" => "dut/terrain",)
input_wires(rig::TerrainRig) = (input_passthrough(rig, "dut"; except = ("terrain",))...,)

# --- the label port coverage set (§4.1, §4.3, §8.2, §9.3) -----------------------
# An enum is a port value (§4.1) and a pinned leaf (§8.2): one leaf of its own
# eltype, stored whole, never following the activation scalar. Its probe value
# is the first instance (§9.3, D-051). A `Symbol` is not isbits, so a port, a
# root input and a store each refuse it, and an enum is the label that replaces
# it (§4.3, §7.3, D-518).

@enum Gear up = 1 down = 2

"""A discrete producer of an enum port, whose cell holds the integer of the `Gear`."""
struct GearSelector <: AbstractComponent end

s_init(::GearSelector) = (n = 0,)
y_types(::GearSelector) = (gear = Gear,)

y_state(::GearSelector, (; s)) = (gear = iseven(s.n) ? up : down,)
s_update(::GearSelector, (; s)) = (n = s.n + 1,)

"""
A struct port with an enum leaf beside a walking one, returned from literals:
the constant-branch idiom at a mixed-leaf port, which embeds leaf by leaf at
a non-nominal activation (D-238).
"""
struct GearState{T}
    h::T
    gear::Gear
end

struct GearStateSource <: AbstractComponent end

x_init(::GearStateSource) = nothing
y_types(::GearStateSource) = (gs = GearState{Float64},)
y_feedthrough(::GearStateSource, (; t)) = (gs = GearState(1.0, down),)

"""
A consumer declaring an enum entry beside a `T` one: the enum pins, the real
walks. `code` republishes the enum as its `Int`, which is what a test reads to
tell which instance arrived.
"""
struct GearReader <: AbstractComponent end

x_init(::GearReader) = nothing
u_types(::GearReader) = (gear = Gear, x = Float64)
y_types(::GearReader) = (drag = Float64, code = Int)

y_feedthrough(::GearReader, (; u)) = (drag = u.gear === down ? 2 * u.x : u.x,
                                      code = Int(u.gear))

"""
An enum mode declared public and returned from stage 1: §11.2's remedy for the
missing event stream is declaring the mode field public, which the return
delivers.
"""
struct GearMode <: AbstractComponent end

m_init(::GearMode) = (gear = up,)
x_init(::GearMode) = nothing
y_types(::GearMode) = (gear = Gear, y = Float64)

y_state(::GearMode, (; m)) = (gear = m.gear, y = m.gear === up ? 0.0 : 1.0)

"""A discrete producer of a `Symbol` port, refused as `:symbol` (§4.3, D-518)."""
struct PhaseSelector <: AbstractComponent end

s_init(::PhaseSelector) = (n = 0,)
y_types(::PhaseSelector) = (phase = Symbol,)

y_state(::PhaseSelector, (; s)) = (phase = iseven(s.n) ? :idle : :armed,)
s_update(::PhaseSelector, (; s)) = (n = s.n + 1,)

"""A consumer of a `Symbol` entry; alone under a root, that entry is a root input refused as `:symbol`."""
struct PhaseReader <: AbstractComponent end

x_init(::PhaseReader) = nothing
u_types(::PhaseReader) = (phase = Symbol,)
y_types(::PhaseReader) = (armed = Bool,)

y_feedthrough(::PhaseReader, (; u)) = (armed = u.phase === :armed,)

"""
A `Symbol` mode declared public and returned from stage 1, refused as a store
field and as a port (§7.3, D-518).
"""
struct PhaseMode <: AbstractComponent end

m_init(::PhaseMode) = (phase = :idle,)
x_init(::PhaseMode) = nothing
y_types(::PhaseMode) = (phase = Symbol, y = Float64)

y_state(::PhaseMode, (; m)) = (phase = m.phase, y = m.phase === :idle ? 0.0 : 1.0)

# --- a container root input (§9.3, D-501) ---------------------------------------
# A root input the synthesis chain values from its parts, a complex level beside
# an enum, for the paths that write or read one: `stage!`, a condition, trim and
# the face reads.

const Knob = @NamedTuple{z::ComplexF64, gear::Gear}

"""A lag on a knob: ẋ = g·re(z) − x, the gain `g` 2 in gear `down` and 1 in `up`."""
struct KnobLag <: AbstractComponent end

x_init(::KnobLag) = (x = 0.0,)
u_types(::KnobLag) = (knob = Knob,)
y_types(::KnobLag) = (x = Float64,)

y_state(::KnobLag, (; x)) = (x = x.x,)
x_deriv(::KnobLag, (; x, u)) = (x = (u.knob.gear === down ? 2 : 1) * real(u.knob.z) - x.x,)

knob_lag() = fed(KnobLag(), :knob)

# The knob read back by its face and by one leaf, off a model's live cells.
read_knob(model::Model{T}) where {T} =
    gather_reads(_compile_reads(reads(knob = get_input("", :in), re = get_input("", "in.z.re")),
                                model.deployment.build, T), model.executor)

# --- the periphery's coverage set: devices and bindings (§11.3, §11.6) ----------

"""
    Pad(name)

A stub device: no hardware — the identity carrier for the roster. Mutable
deliberately, because identity is the instance (`===`, §11.3): an immutable
stub with equal fields would be egal to its twin, and two same-named `Pad`s
are meant to be two devices. Its loop body returns at once — §12.4(6)'s
voluntary exit, honest for a stub with nothing to wait on — so a rostered
`Pad` in a run is an identity holding a claim, its task already departed and
its staging cell writable from any task through the handle. A run beside one
attaches it with `required = false`, or its departure stops the run.
"""
mutable struct Pad <: AbstractDevice
    name::String
end
loop(::Pad, handle) = nothing

"""
    TailProbe()

A resource-bracket witness: `init!` and `shutdown!` append to `log`, and its
loop body waits on each snapshot until the run ends (§12.3, §12.4). Rostered
under `NoClaim()` it writes nothing, so it also makes a run yield every 1 ms
and in every wait of the pacer (§12.2, D-575), which a test spawning a run and
waiting on it needs on one thread.
"""
mutable struct TailProbe <: AbstractDevice
    log::Vector{Symbol}
end
TailProbe() = TailProbe(Symbol[])
init!(dev::TailProbe) = (push!(dev.log, :init); nothing)
shutdown!(dev::TailProbe) = (push!(dev.log, :shutdown); nothing)
function loop(dev::TailProbe, handle)
    while running(handle)
        wait_next_snapshot(handle)
    end
    nothing
end

"""
    Enumerated(faces...)

The returned claim source (§11.3): an input-side binding whose `claims` names
exactly the faces it was built with — the enumeration is the interface, and
the empty enumeration is the honest may-write-nothing degenerate, not a back
door (§11.6).
"""
struct Enumerated <: AbstractBinding
    faces::Vector{String}
end
Enumerated(faces::AbstractString...) = Enumerated(collect(String, faces))
is_input(::Enumerated) = true
claims(b::Enumerated) = b.faces

"""
    Greedy()

The computed claim source (§11.3): `is_greedy` declared, no `claims` of its
own — the framework computes the unclaimed complement at the attach point,
the shipped GUI binding's shape (§11.6, §11.7).
"""
struct Greedy <: AbstractBinding end
is_input(::Greedy) = true
is_greedy(::Greedy) = true

"""
    NoClaim()

The empty claim (§11.3): an input-side binding that may write nothing, for a
device rostered only for what it observes.
"""
struct NoClaim <: AbstractBinding end
is_input(::NoClaim) = true
claims(::NoClaim) = ()

"""
    Readout(; label = selector, ...)

The output side's coverage binding (§11.2, §11.6): `reads` names exactly the
labeled selectors it was built with — the enumeration is the interface — and
its `map_output` is the identity, the wire datum being the gather's
NamedTuple itself. A snapshot-consuming telemetry peer differs only in what
its own `map_output` does with the same NamedTuple.
"""
struct Readout{R<:NamedTuple} <: AbstractBinding
    r::R
end
Readout(; kw...) = Readout(NamedTuple(kw))
is_output(::Readout) = true
reads(b::Readout) = b.r
map_output(nt, ::Readout) = nt

# --- the trim coverage set (§14.7) ----------------------------------------------
# One nonlinear continuous component with a torque input, which is the smallest
# thing a trim problem can be posed on: a decision reaching it through a root
# input or through its own authored state, a residual read off `ẋ`, and a
# solution that is analytic in both directions (`u = g/l·sin θ` one way,
# `θ = asin(u·l/g)` the other, the box picking the branch).

"""Damped pendulum under a torque input: θ̈ = −(g/l)·sin θ − c·θ̇ + u."""
struct Pendulum <: AbstractComponent
    g_l::Float64
    c::Float64
end

Pendulum(; g_l = 9.81, c = 0.5) = Pendulum(g_l, c)

x_init(::Pendulum) = (θ = 0.0, ω = 0.0)
u_types(::Pendulum) = (u = Float64,)
y_types(::Pendulum) = (θ = Float64, ω = Float64)

y_state(::Pendulum, (; x)) = (θ = x.θ, ω = x.ω)
x_deriv(c::Pendulum, (; x, u)) = (θ = x.ω, ω = -c.g_l * sin(x.θ) - c.c * x.ω + u.u)

"""The pendulum's own vocabulary, in the condition-method idiom (§14.2)."""
condition(::Pendulum; θ = 0.0, ω = 0.0) = set(x = (θ = θ, ω = ω))

"""A component that ships no condition method: the owner's pull fails on it by name."""
struct Voiceless <: AbstractComponent end
x_init(::Voiceless) = (; a = 0.0)
x_deriv(::Voiceless, (; x)) = (; a = 0.0)

# --- the forgotten-import fixtures (§8.1, D-246) --------------------------------

"""
The forgotten-import fixtures (§8.1, D-246), one module per case because the
check reads the module: every bare definition below lands on a function of its
own module, which is the mistake `DeclarationShadowed` names. Qualified
`Redstone.f(…)` definitions are the ones that reach the framework.
"""
module ForgottenImport

"Every declaration bare: the whole inventory shadowed."
module Inventory
using Redstone
struct Leaf <: Redstone.AbstractComponent end
x_init(::Leaf) = (q = 0.0,)
y_types(::Leaf) = (y = Float64,)
y_state(::Leaf, (; x)) = (y = x.q,)
x_deriv(::Leaf, (; x)) = (q = -x.q,)
end

"A sound leaf whose update alone is bare: would have read as `StoreWithoutUpdate`."
module Update
using Redstone
struct Leaf <: Redstone.AbstractComponent end
Redstone.x_init(::Leaf) = (q = 0.0,)
Redstone.y_types(::Leaf) = (y = Float64,)
Redstone.y_state(::Leaf, (; x)) = (y = x.q,)
x_deriv(::Leaf, (; x)) = (q = -x.q,)
end

"A sound leaf whose events alone are bare: builds today with no events."
module Events
using Redstone
struct Leaf <: Redstone.AbstractComponent end
Redstone.x_init(::Leaf) = (q = 1.0,)
Redstone.y_types(::Leaf) = (y = Float64,)
Redstone.y_state(::Leaf, (; x)) = (y = x.q,)
Redstone.x_deriv(::Leaf, (; x)) = (q = -x.q,)
state_events(::Leaf) = (;)
end

"A sound assembly whose rate declaration alone is bare: builds today on the parent's grid."
module Rates
using Redstone
struct Leaf <: Redstone.AbstractComponent end
Redstone.x_init(::Leaf) = (q = 1.0,)
Redstone.y_types(::Leaf) = (y = Float64,)
Redstone.y_state(::Leaf, (; x)) = (y = x.q,)
Redstone.x_deriv(::Leaf, (; x)) = (q = -x.q,)
struct Assembly <: Redstone.AbstractComponent
    kid::Leaf
end
Redstone.local_wires(::Assembly) = ()
sample_times(::Assembly) = (kid = Redstone.Relative(2),)
end

"A sound requester whose reason alone is bare: builds today with the empty reason."
module Reason
using Redstone
struct Leaf <: Redstone.AbstractComponent end
Redstone.x_init(::Leaf) = nothing
Redstone.y_types(::Leaf) = (flag = Redstone.StopFlag,)
Redstone.y_state(::Leaf, _) = (flag = Redstone.NO_STOP,)
stop_reason(::Leaf) = "overload"
end

end

"""
A sound assembly whose boundary is computed over a shadowed child (§8.8):
`input_passthrough` classifies the child it names, so the parent's own
declarations must not be read before the child is walked (D-246).
"""
struct PassthroughOverForgotten <: AbstractComponent
    kid::ForgottenImport.Inventory.Leaf
end
local_wires(::PassthroughOverForgotten) = ()
input_wires(a::PassthroughOverForgotten) = input_passthrough(a, "kid")

# --- the descriptor's coverage set (§13.9) ---------------------------------------

"""
    KeyedGains()

Two gains in a keyed container field, `gains/a` and `gains/b`, and a third in
a tuple container, `pair/1` (§8.5): the two container memberships the
descriptor spells with `field` and `key` beside the name-transparent one a
`Group` exercises (§13.9).
"""
struct KeyedGains <: AbstractComponent
    gains::NamedTuple{(:a, :b), Tuple{Gain, Gain}}
    pair::Tuple{Gain}
end
KeyedGains() = KeyedGains((a = Gain(2.0), b = Gain(3.0)), (Gain(4.0),))
local_wires(::KeyedGains) = ("gains/a/out" => "gains/b/e", "gains/b/out" => "pair/1/e")
input_wires(::KeyedGains) = ("u" => "gains/a/e",)
output_wires(::KeyedGains) = ("pair/1/out" => "y",)

# `LateDoc()`: a leaf whose constructor docstring is registered before the
# type's own, so the `types` row must pick the type's (D-433), the docsystem's
# `Union{}` entry, not the first in registration order. A docstring here would
# register the `Union{}` entry first and hide the case.
struct LateDoc <: AbstractComponent end
"The constructor's docstring, registered first."
LateDoc(k::Real) = LateDoc()
@doc "The type's own docstring, registered second." LateDoc
x_init(::LateDoc) = nothing
y_types(::LateDoc) = (out = Float64,)
y_state(::LateDoc, _) = (out = 1.0,)

"""
    TupleOut()

A primitive emitting a tuple port, `Tuple{Float64, Float64}`, whose kind
marker is a `struct` with the positions `"1"` and `"2"` as its fields (D-433).
"""
struct TupleOut <: AbstractComponent end
x_init(::TupleOut) = nothing
y_types(::TupleOut) = (out = Tuple{Float64, Float64},)
y_state(::TupleOut, _) = (out = (1.0, 2.0),)

"""
    FreeSizeIn()

A leaf declaring a bare `StaticVector` input, its size a free parameter, which
a producer of any length satisfies (§8.2) and whose kind marker is abstract
(D-433, D-518).
"""
struct FreeSizeIn <: AbstractComponent end
x_init(::FreeSizeIn) = nothing
u_types(::FreeSizeIn) = (v = StaticVector,)
y_types(::FreeSizeIn) = (n = Float64,)
y_feedthrough(::FreeSizeIn, (; u)) = (n = float(length(u.v)),)

"""
    GreekGains()

`KeyedGains` with a non-ASCII container field, `ωs`, so a key is cut from its
segment by the field's characters, not its bytes.
"""
struct GreekGains <: AbstractComponent
    ωs::NamedTuple{(:a,), Tuple{Gain}}
end
GreekGains() = GreekGains((a = Gain(2.0),))
local_wires(::GreekGains) = ()
input_wires(::GreekGains) = ("u" => "ωs/a/e",)
output_wires(::GreekGains) = ("ωs/a/out" => "y",)

const INTERPOLATED_WIDTH = 80

"""Cut at $(INTERPOLATED_WIDTH) characters."""
struct Interpolated <: AbstractComponent end
x_init(::Interpolated) = nothing
y_types(::Interpolated) = (out = Float64,)
y_state(::Interpolated, _) = (out = 0.0,)

"""
    Pose3

A `FieldVector` pose, the usual way a StaticArrays user writes one: a static
array by supertype, with no parameter of its own, which the walk, the selectors
and the kind marker read as a struct of its fields, as any static array but an
`SArray` (§13.9, §14.4, D-507).
"""
struct Pose3 <: FieldVector{3, Float64}
    x::Float64
    y::Float64
    z::Float64
end

"""
    PoseOut()

A leaf emitting a `Pose3` port.
"""
struct PoseOut <: AbstractComponent end
x_init(::PoseOut) = nothing
y_types(::PoseOut) = (pose = Pose3,)
y_state(::PoseOut, _) = (pose = Pose3(1.0, 2.0, 3.0),)
