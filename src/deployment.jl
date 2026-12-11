# Deployment binding (§9.1, §9.2, D-254): the artifact the grid parameters fix,
# standing between the `Build` and the `Model`. Everything here post-dates
# the build's three steps and precedes materialization: it exists per
# `Deployment`, not per `Build` and not per scalar type. Grid arithmetic is
# exact — GCD over `Rational{Int}` — and floats are refused at the door.
#
# The file sits after `build.jl` and `readers.jl` because the binding consumes the
# `Build`, and before `checkpoint.jl` because `ModelState.deployment` is a typed field.
# The algorithm tokens live here, since the `Deployment` holds one in a typed
# field; the steppers they bind to, and `bind_stepper`, are `stepper.jl`'s.

# Records and returns `nothing` on its three refusing arms; the call's list
# carries it. An integer or a `Rational` of any integer type is taken at its
# value, refused as `:range` where `Rational{Int}` cannot hold it (D-459).
function _exact(name::Symbol, value::Union{Integer,Rational{<:Integer}},
                diags::Vector{Diagnostic})
    exact = _exact_or_nothing(() -> Rational{Int}(value))
    exact === nothing &&
        push!(diags, DeploymentInvalid(parameter = name, reason = :range, value = value))
    exact
end
_exact(name::Symbol, value::AbstractFloat, diags::Vector{Diagnostic}) =
    (push!(diags, DeploymentInvalid(parameter = name, reason = :inexact, value = value));
     nothing)
_exact(name::Symbol, value, diags::Vector{Diagnostic}) =
    (push!(diags, DeploymentInvalid(parameter = name, reason = :not_a_quantity,
                                    value = typeof(value))); nothing)

# --- the typed schedule (§6.3, §8.7, §9.2, D-254) -------------------------------

"""
One discrete component's row of the schedule (§9.2): its `(D₀, Φ₀, Δt)` with the
anchor it resolved against (0 is the base grid `A₀`) and its `rates`, the
`sample_times` links met on the way down.
"""
struct ScheduleEntry
    path::String
    anchor::Int
    D::Int
    Φ::Int
    Δt::Float64
    rates::Vector{RateLink}
end

# `rates` is a vector, so the `===` fallback would make two rows of two
# builds of one model unequal. Value equality is what §12.7's header check
# needs, so both are spelled field-wise here (`hash` alongside, consistently).
Base.:(==)(a::ScheduleEntry, b::ScheduleEntry) =
    a.path == b.path && a.anchor == b.anchor && a.D == b.D && a.Φ == b.Φ &&
    a.Δt == b.Δt && a.rates == b.rates
Base.hash(entry::ScheduleEntry, seed::UInt) =
    hash(entry.rates, hash(entry.Δt, hash(entry.Φ, hash(entry.D,
        hash(entry.anchor, hash(entry.path, seed))))))

"""
One rate scope's row (§6.3, §9.2): the assembly an explicit `sample_times` key
opened, resolved to its own `(D₀, Φ₀)` by the same multiply-add its members use.
"""
struct ScopeEntry
    path::String
    key::Symbol
    anchor::Int
    D::Int
    Φ::Int
end

# Design: §6.3, §8.7, §9.2, D-254, D-261, D-478. The per-component
# `(D₀, Φ₀, Δt)` the executor compiles over are derived from the rows at
# `compile`, never stored beside them (D-261). The component rows sit in walk order.
"""
    Schedule

The deployment's [tick](@ref g-tick) table, one row per discrete
[component](@ref g-component), in the build's order, and one per
[rate scope](@ref g-rate-scope).

A component row holds the component's path, the [anchor](@ref g-anchor) it
resolved against, its tick [divisor](@ref g-divisor) `D₀` and [phase](@ref g-phase)
`Φ₀` in [base ticks](@ref g-tick) under the fields `D` and `Φ`, and its period `Δt`
in seconds.
[`Deployment`](@ref) builds the schedule and carries it. A run reads every `Δt`
it uses from it.
"""
struct Schedule
    rows::Vector{ScheduleEntry}
    scopes::Vector{ScopeEntry}
end

Base.:(==)(a::Schedule, b::Schedule) = a.rows == b.rows && a.scopes == b.scopes
Base.hash(schedule::Schedule, seed::UInt) = hash(schedule.scopes, hash(schedule.rows, seed))

# The per-component `(D₀, Φ₀, Δt)` the executor compiles over, derived from the
# rows by path at `compile` (§9.2, D-261); a component with no row is the
# continuous tier's `(1, 0, 0.0)`.
function _gates(schedule::Schedule, structure::Structure)
    row_by_path = Dict(row.path => row for row in schedule.rows)
    D_c, Φ_c, Δt_c = Int[], Int[], Float64[]
    for entry in structure.components
        row = get(row_by_path, entry.path, nothing)
        push!(D_c, row === nothing ? 1 : row.D)
        push!(Φ_c, row === nothing ? 0 : row.Φ)
        push!(Δt_c, row === nothing ? 0.0 : row.Δt)
    end
    D_c, Φ_c, Δt_c
end

# --- the lattices (§2.1, §10.5, D-445, D-449) -----------------------------------

# Design: §10.5, D-445, D-449, D-479. The frame tops and the base ticks stand in
# no required ratio, so the loop reads them as integer multiples of one exact
# unit, `Δt_unit = gcd(Δt_frame, Δt_base)`: the nearest mandatory instant and
# every coincidence are integer comparisons, never float ones. A tree with no
# discrete component has no due instant, so `Δt_base` then constrains nothing,
# bound or not (D-484), and the unit is the frame. The bound `h_max` is no
# lattice: it stays a ratio to the unit, and a span's step count is one `cld`.
# The instants themselves are written by model.jl's grid, each from its own
# index and stride.
"""
The index-to-time map of a deployment's lattices (§2.1, §10.5, D-445, D-449):
the exact `unit`, the frame period and the base tick as whole units (`base`
is 0 when no discrete component exists), the step bound `bound` as an exact
ratio to the unit, `max_frame`, the last frame index whose positions and next
due index fit an `Int`, and `reach`, the clock bound's `2^50·δ` in seconds,
`δ` the least gap between two boundaries (D-450).
"""
struct Lattice
    unit::Rational{Int}
    frame::Int
    base::Int
    bound::Rational{Int}
    max_frame::Int
    reach::Float64
end

# The positions run on `Int`. Inside frame `k` the largest one the loop forms is a
# due index's, at most a period past the frame top, so `max_frame` bounds `k` by
# that margin. Everything is computed once, here, in `Int128`: the gcd of two
# `Int` rationals, each period in units and each product of two `Int`s fit it,
# and every factor is checked against `Int` before it multiplies. Returns
# `:Δt_base` when the unit or one frame's positions leave `Int`, and `:h_max`
# when a frame's step count, or that count times the unit's denominator, would,
# which `bind_schedule` refuses (§9.2, D-229). A span of `units` takes
# `cld(units·q, p)` steps, `bound = p/q`, so the products checked are the
# frame's `units·q` and its step count times the unit's denominator. The second
# keeps the clock's products `scale·steps` and `origin·steps` below `2^126`
# from any origin a `Rational{Int}` holds (store.jl's `_instant`). The origin's
# door checks the clock's whole formula (model.jl's `_clock_integers`, D-457),
# so this check refuses some bounds whose clocks `Int128` would carry from a
# zero origin.
function _lattice(Δt_frame::Rational{Int}, Δt_base::Union{Nothing,Rational{Int}}, h_max::Rational{Int},
                  h_min::Union{Nothing,Rational{Int}}, rows::Vector{ScheduleEntry})
    wide(value) = Rational{Int128}(value)
    fits(value) = value ≤ typemax(Int)
    unit = isempty(rows) ? wide(Δt_frame) : gcd(wide(Δt_frame), wide(Δt_base))
    frame = numerator(wide(Δt_frame) / unit)
    base = isempty(rows) ? Int128(0) : numerator(wide(Δt_base) / unit)
    (fits(denominator(unit)) && fits(frame) && fits(base)) || return :Δt_base
    max_frame = _max_frame(frame, base, (row.D for row in rows))   # structure.jl's, the trial's too
    max_frame ≥ 1 || return :Δt_base
    bound = wide(h_max) / unit
    (fits(numerator(bound)) && fits(denominator(bound)) &&
     fits(frame * denominator(bound))) || return :h_max
    frame_steps = cld(frame * denominator(bound), numerator(bound))
    fits(frame_steps * denominator(unit)) || return :h_max
    # The least gap between two boundaries (D-450): a unit between two mandatory
    # instants, and more than half the bound between two equal steps, since
    # `N = ⌈l / h_max⌉ ≥ 2` steps of a span `l` are each longer than `h_max / 2`.
    # A bound at the frame splits no span. Under a proposing method, `h_min`
    # passed in, the shaping rule cuts no step below the floor, and a span
    # shorter than it is one step at least a unit long (D-460).
    gap = h_min !== nothing ? min(unit, wide(h_min)) :
          frame_steps == 1 ? unit : min(unit, wide(h_max) / 2)
    Lattice(Rational{Int}(unit), Int(frame), Int(base), Rational{Int}(bound), Int(max_frame),
            exp2(50) * Float64(gap))
end

# A period checked on its own premise (§9.2, D-229, D-445): positive and finite,
# recorded under its parameter otherwise.
function _positive_finite(parameter::Symbol, value, diags::Vector{Diagnostic})
    value === nothing && return nothing
    value > 0 && isfinite(value) && return value
    push!(diags, DeploymentInvalid(parameter = parameter, reason = :range, value = value))
    nothing
end

"""
Deployment binding (§9.1, §9.2): `Δt_frame`, `Δt_base` and the step bound
`h_max`, each a premise of its own, then the anchors against `Δt_base`, the
`Schedule` and the lattices. `Δt_base` comes from the keyword or from the
anchors, never from `Δt_frame` (D-484). Absent, it is refused as
`:unanchored` where an unanchored discrete component exists, derived as
`gcd(pool)` where an anchor exists, and left unbound otherwise. Given, it is
checked against the pool whatever the structure holds. `h_max` is resolved
to the lesser of itself and `Δt_frame`, and to `Δt_frame` when absent, since
a bound at the frame splits no span (D-449). Returns the bound grid:
`Δt_frame`, `Δt_base` and the resolved `h_max`, each exact (D-454), `Δt_base`
`nothing` where none binds, the `Schedule` (§9.2's typed artifact) and the
`Lattice`.

Every check whose premise holds runs, and the pass records into the call's list
and returns `nothing` on any fault; the caller owns the one throw per
`Deployment` call (§9.1, D-229). Nothing relates the three quantities, and the
anchor loop reads `Δt_base` alone (D-445, D-449). The lattices come last,
every check above their premise: a unit too fine to index one frame in an
`Int`, or under which a component's period in units leaves `Int`, is
`Δt_base`'s `:range`, `Δt_frame` its related value, and a bound
whose step counts or exact steps leave `Int` is `h_max`'s (§10.5, D-445).
Under a derived `Δt_base` the first is `Δt_frame`'s `:range`, the derived
value related (D-486).

The floor `h_min` takes the door `h_max` takes, and is required where the
method proposes, `proposing` the token's trait. One above half the resolved
`h_max` is `:range` with `h_max` as its related value, since a step at the
floor can be up to just under `2·h_min` long (D-463). Under a proposing
method it enters the lattices' least gap, so the doors refuse a run whose
clock cannot resolve it (D-450, D-460). A fixed-step method leaves it unused.
"""
function bind_schedule(build::Build, Δt_frame, Δt_base, h_max, h_min, proposing::Bool,
                       diags::Vector{Diagnostic})
    count_on_entry = length(diags)
    Δt_frame === nothing &&
        push!(diags, DeploymentInvalid(parameter = :Δt_frame, reason = :missing))
    Δt_frame_r = _positive_finite(:Δt_frame,
        Δt_frame === nothing ? nothing : _exact(:Δt_frame, Δt_frame, diags), diags)
    # The step bound, exact and positive on its own premise, then resolved
    # against the frame when both are sound (D-449).
    h_max_r = _positive_finite(:h_max,
        h_max === nothing ? nothing : _exact(:h_max, h_max, diags), diags)
    h_max === nothing && (h_max_r = Δt_frame_r)
    Δt_frame_r === nothing || h_max_r === nothing || (h_max_r = min(h_max_r, Δt_frame_r))
    # The floor, through the same door, required by a proposing method and
    # refused above half the resolved bound (D-460, D-463). The half is taken
    # in `Int128`, since halving a `Rational{Int}` with an odd numerator
    # doubles its denominator, which can leave `Int`.
    proposing && h_min === nothing &&
        push!(diags, DeploymentInvalid(parameter = :h_min, reason = :missing))
    h_min_r = _positive_finite(:h_min,
        h_min === nothing ? nothing : _exact(:h_min, h_min, diags), diags)
    h_min_r === nothing || h_max_r === nothing ||
        Rational{Int128}(h_min_r) ≤ Rational{Int128}(h_max_r) / 2 ||
        push!(diags, DeploymentInvalid(parameter = :h_min, reason = :range, value = h_min_r,
                                       related = h_max_r))

    structure = build.structure
    anchors = structure.anchors
    # The attribution over the constraint pool — every anchor's period and every
    # nonzero offset (§9.1) — computed once, ahead of the branch, and handed to
    # every refusal that names the grid (§9.2, D-187, D-466). The build's trial
    # binding fits its arithmetic in `Int` (D-465), so the call needs no catch.
    grid = _grid_report(anchors)

    # The Δt_base branch is its own premise, and never reads `Δt_frame` (D-484):
    # the keyword reads only itself, and its absence reads the tiers and the
    # anchors. Absent, an unanchored discrete component refuses; otherwise the
    # base tick is `gcd(pool)`, which is `nothing` for an empty pool, where no
    # component is discrete and nothing binds. A `nothing` base tick is then a
    # bound one, so the branch's refusal is read off the list's growth.
    base_on_entry = length(diags)
    unanchored = [entry.path for entry in structure.components
                  if entry.tier === DISCRETE && entry.timing.anchor == 0]
    Δt_r = if Δt_base !== nothing
        _positive_finite(:Δt_base, _exact(:Δt_base, Δt_base, diags), diags)
    elseif !isempty(unanchored)
        push!(diags, DeploymentInvalid(parameter = :Δt_base, reason = :unanchored,
                                       paths = unanchored, grid = grid))
        nothing
    else
        grid.admissible                                   # the coarsest admissible value
    end

    # Per anchor, one exact division pair; anchor 0 is the base grid itself. The
    # loop collects into the call's list (§13.1): every anchor the chosen base
    # grid cannot express is named, so the coarsest admissible value is chosen
    # against the whole list. It reads `Δt_base` alone (D-229). A count of base
    # ticks past `Int` is refused as its anchor, never as a raw `OverflowError`
    # (`_anchor_counts`, structure.jl's, the trial binding's too). An unbound
    # base tick has no anchor to count.
    length(diags) == base_on_entry || return nothing
    anchors_on_entry = length(diags)
    D_anchors, Φ_anchors = [1], [0]
    for anchor in anchors
        D, Φ = _anchor_counts(anchor, Δt_r)
        D === nothing &&
            push!(diags, DeploymentInvalid(parameter = :Δt_base, reason = :anchor_period,
                                          value = anchor.Δt, related = Δt_r,
                                          scope = anchor.scope, key = anchor.key, grid = grid))
        Φ === nothing &&
            push!(diags, DeploymentInvalid(parameter = :Δt_base, reason = :anchor_offset,
                                          value = anchor.τ, related = Δt_r,
                                          scope = anchor.scope, key = anchor.key, grid = grid))
        push!(D_anchors, something(D, 1)); push!(Φ_anchors, something(Φ, 0))
    end
    length(diags) == anchors_on_entry || return nothing

    # Per component, one multiply-add; the canonical residue 0 ≤ Φ₀ < D₀ survives
    # composition (§6.3), which is what the gate's truncated rem relies on. The
    # rate scopes resolve by the same law, off the timing the fold left them.
    # The law runs in checked `Int`, and a schedule it cannot hold is `nothing`:
    # `Φ₀ < D₀`, so a divisor past `Int` counts a period in base ticks, and so in
    # units, past it, the lattices' refusal below (D-459). `_timing_counts` is the
    # trial binding's law too (structure.jl). A row's `Δt` is the float nearest
    # its exact period `D₀·Δt_base` (D-454), the product of two `Int`s in `Int128`.
    schedule = _exact_or_nothing() do
        rows = ScheduleEntry[]
        for entry in structure.components
            entry.tier === DISCRETE || continue
            D, Φ = _timing_counts(entry.timing, D_anchors, Φ_anchors)
            Δt = _nearest(Int128(D) * numerator(Δt_r), Int128(denominator(Δt_r)))   # store.jl's
            # the rates vector itself: the structure is immutable, so no copy
            push!(rows, ScheduleEntry(entry.path, entry.timing.anchor, D, Φ, Δt, entry.rates))
        end
        scopes = [ScopeEntry(scope.path, scope.key, scope.timing.anchor,
                             _timing_counts(scope.timing, D_anchors, Φ_anchors)...)
                  for scope in structure.scopes]
        Schedule(rows, scopes)
    end
    # Every other premise's fault is on the list by now.
    length(diags) == count_on_entry || return nothing
    # The lattices' premise is all of the above. A unit too fine to index one
    # frame in an `Int`, a period in units past it, or a bound too fine to count
    # a frame's steps in one, joins the event parameters' faults in the one throw.
    lattice = schedule === nothing ? :Δt_base :
              _lattice(Δt_frame_r, Δt_r, h_max_r, proposing ? h_min_r : nothing, schedule.rows)
    if lattice === :Δt_base
        # A derived base tick is the coarsest the pool admits, and the structure
        # binds at `Δt_frame = gcd(pool)` (D-465). The frame is then the one
        # keyword that repairs the refusal, which names it (D-486).
        push!(diags, Δt_base === nothing ?
                     DeploymentInvalid(parameter = :Δt_frame, reason = :range,
                                       value = Δt_frame_r, related = Δt_r) :
                     DeploymentInvalid(parameter = :Δt_base, reason = :range,
                                       value = Δt_r, related = Δt_frame_r))
        return nothing
    elseif lattice === :h_max
        push!(diags, DeploymentInvalid(parameter = :h_max, reason = :range,
                                       value = h_max_r, related = Δt_frame_r))
        return nothing
    end
    (Δt_frame = Δt_frame_r, Δt_base = Δt_r, h_max = h_max_r, h_min = h_min_r,
     schedule = schedule, lattice = lattice)
end

# --- the integration algorithm (§10.2, D-442, D-449) ---------------------------

# Design: §10.2, D-442, D-449. A token names the method and carries what the
# deployment fixes for it, which for a fixed-step method is nothing: the step
# bound is the deployment's `h_max`, under every method. The stepper it binds to
# at `Model` construction owns scratch sized by the state and typed by the
# scalar, which the deployment does not know; `bind_stepper` (stepper.jl) builds
# it.
abstract type AbstractAlgorithm end

# Design: §10.2, D-442, D-449.
"""
    RK4() -> RK4

The classical fourth-order Runge–Kutta method, the default algorithm.

Pass it as the `algorithm` keyword of [`Deployment`](@ref). It takes each span
between two [mandatory instants](@ref g-mandatory-instant) in the fewest equal
steps the deployment's `h_max` allows, one step when the deployment sets no
bound.

For the second-order method, see [`Heun`](@ref).
"""
struct RK4 <: AbstractAlgorithm end

# Design: §10.2, D-442, D-449.
"""
    Heun() -> Heun

Heun's second-order method, the explicit trapezoidal rule.

Pass it as the `algorithm` keyword of [`Deployment`](@ref). It steps as
[`RK4`](@ref) does, in equal steps no longer than the deployment's `h_max`.
"""
struct Heun <: AbstractAlgorithm end

# Design: §10.2, §10.7, D-442, D-460, D-461. The tolerances are the identity of the choice, so
# the token holds them and the deployment compares them as part of the value.
# The controller's constants are the backend's, fixed in stepper.jl and never
# keywords. Each tolerance is refused at the token, so no deployment holds a
# token that cannot run. If the error test rejects the first attempt, the
# backend's proposal for the retry is at most the step over which the initial
# derivative changes the state by `0.8·reltol^(1/3)` of its scale,
# `max(|xᵢ|, abstol/reltol)`. A zero derivative sets no such limit.
"""
    BS3(; reltol = 1e-3, abstol = 1e-6) -> BS3

The Bogacki–Shampine method of order 3 with an embedded order-2 error
estimate, an adaptive method.

Pass it as the `algorithm` keyword of [`Deployment`](@ref), which then needs
`h_min`, the [floor](@ref g-floor) of its steps. Each step's length is
proposed by an error controller and shaped by the deployment's bounds
`h_min` and `h_max`. A step passes when every state component's error estimate
is at most `abstol + reltol·max(|xₙ|, |xₙ₊₁|)`, over the values alone.

The first [attempt](@ref g-attempt) after `init!` has no error to propose
from, so it takes all that `h_max` and the
[span](@ref g-mandatory-instant) allow. That attempt runs whole, so under a
coarse [frame](@ref g-frame), set `h_max`. Without it that attempt's stages
reach up to a frame ahead, where the model's own code may throw.

The method does not suit a [paced](@ref g-pacing) run, whose work per frame
it bounds only by `Δt_frame / h_min` steps.

`abstol` is in the units of the state and has no universal value. A state
whose meaningful scale is far below `1e-6` integrates with no error control
under the default, so such a model sets its own `abstol`.

A tolerance that is not a positive finite real is refused as
`ArgumentInvalid`.

# Keywords

- `reltol`: the relative tolerance, dimensionless.
- `abstol`: the absolute tolerance, in the state's units.

See also [`RK4`](@ref), [`Heun`](@ref).
"""
struct BS3 <: AbstractAlgorithm
    reltol::Float64
    abstol::Float64
    function BS3(reltol::Real, abstol::Real)
        diags = Diagnostic[]
        for (argument, value) in ((:reltol, reltol), (:abstol, abstol))
            value > 0 && isfinite(value) ||
                push!(diags, ArgumentInvalid(call = :BS3, reason = :range, argument = argument,
                                             value = value))
        end
        isempty(diags) || throw(DiagnosticError(diags))
        new(Float64(reltol), Float64(abstol))
    end
end
BS3(; reltol::Real = 1e-3, abstol::Real = 1e-6) = BS3(reltol, abstol)

# Design: §10.2, D-460.
# Whether a method proposes its steps' lengths, read by the `Deployment`
# constructor, which then requires `h_min`. No default: a proposing method that
# forgot it would deploy with no floor, and a fixed-step one would be refused
# for a floor it never reads.
proposes(::RK4) = false
proposes(::Heun) = false
proposes(::BS3) = true

# The token prints as it is spelled, by its bare name, so a trace header or a
# mismatch message reads the same from any module. `==` and `hash` are the
# fallbacks': a token is an immutable value, compared field by field.
Base.show(io::IO, algorithm::Union{RK4,Heun}) = print(io, nameof(typeof(algorithm)), "()")
Base.show(io::IO, algorithm::BS3) =
    print(io, "BS3(reltol = ", repr(algorithm.reltol), ", abstol = ", repr(algorithm.abstol), ")")

# --- the artifact (§9.1, §9.2, D-254) -------------------------------------------

# Design: §9.1, §9.2, §10.2, §10.4, §10.6, §12.7, D-254, D-442, D-443, D-449, D-454,
# D-460, D-463, D-484.
# `Δt_base` comes from the keyword or from GCD derivation over the anchors'
# constraint pool, never from `Δt_frame`, and is `nothing` where neither gives
# one (D-484). `Δt_frame` is required because a domain rate is not a framework
# default, and so is `Δt_base` under an unanchored discrete component. The
# algorithm, the step bound and the three event parameters are
# trajectory-determining: each validates on its own terms, and nothing relates
# the bound to either period (§10.2, D-449). The bound is recorded resolved,
# the lesser of itself and `Δt_frame`, so an absent bound and any bound at or
# above the frame deploy as one value. The defaults: a legitimate re-enable is
# one or two firings deep and a toggling FSM pair chatters without bound, so 4
# separates them; the event time is only as accurate as the O(h⁴) interpolant,
# so a tolerance tighter than 1e-6 buys nothing while each trial evaluation
# costs a full sweep; a multi-event frame needs three or four localizations and
# chattering needs tens, so 8; a step's error test fails at most seven times
# before the floor, the limit of error-test failures per step SUNDIALS' CVODE
# and ARKODE keep, so 7. The `Lattice` is the loop's index-to-time map, derived
# here from the exact periods once (§10.5, D-445).
"""
    Deployment(build::Build; Δt_frame, Δt_base = nothing, h_max = nothing,
               h_min = nothing, algorithm = RK4(), firing_budget = 4,
               localization_tol = 1e-6, localization_budget = 8,
               attempt_budget = 7) -> Deployment
    Deployment(root::AbstractComponent; Δt_frame, Δt_base = nothing,
               h_max = nothing, h_min = nothing, algorithm = RK4(),
               firing_budget = 4, localization_tol = 1e-6,
               localization_budget = 8, attempt_budget = 7) -> Deployment

The build fixed to its time quantities, an algorithm and event parameters,
with no scalar type.

`Deployment(root; kw...)` calls [`build`](@ref) first.

The time quantities are a [frame](@ref g-frame) period, a
[base tick](@ref g-tick), a step bound and, for an adaptive method, a step
[floor](@ref g-floor).

A deployment carries the build, the grid it settled, the [`Schedule`](@ref) and
the warnings its construction raised, read with [`warnings`](@ref).
[`Model`](@ref) materializes it at a scalar type, and one deployment backs many
models.

Two deployments compare equal when their frame period, base tick, step bound,
step floor, algorithm, event parameters, [attempt](@ref g-attempt) budget
and schedule agree,
whatever their builds.
[`replay!`](@ref) checks this before re-driving a recording. The time
quantities are held and compared exact, as `Rational{Int}`, so two that round
to one `Float64` are different deployments. The bound is recorded as the lesser
of `h_max` and `Δt_frame`, so a deployment with no `h_max` and one whose
`h_max` is at or above the frame compare equal.

`Δt_base` comes from the keyword or from the tree's sample times, never from
`Δt_frame`. A tree with a discrete [component](@ref g-component) that no
[`Absolute`](@ref) entry [anchors](@ref g-anchor) needs the keyword, and is
refused as `DeploymentInvalid` without it. Where every discrete component is
anchored, an absent `Δt_base` is the coarsest base tick the anchors' periods
and offsets admit. A tree with no discrete component and no anchor binds no
base tick, and the deployment's `Δt_base` is `nothing`. A given `Δt_base` is
checked against the anchors and kept as given, whatever the tree holds.

A keyword outside its range is refused as `DeploymentInvalid`, and so is a
`Δt_base` that does not divide an anchor's period or offset.
[`Δt_frame`](@ref g-dt_frame), `Δt_base` and `h_max` stand in no required
ratio. A `Δt_base` whose exact common unit with `Δt_frame` is too fine to count
one frame in an `Int` is refused as well, and so is an `h_max` too fine to
count one frame's steps in one. An adaptive method, such as [`BS3`](@ref),
needs `h_min`, refused as `DeploymentInvalid` when absent or above half of
`h_max`, since a step at the floor can be up to just under twice `h_min`
long.
One throw reports the faults found together. Exhausting `firing_budget` warns
`FiringBudget`, and a step taken at the floor against its error test, or after
`attempt_budget` rejected attempts, warns `StepFloor`.

# Keywords

- `Δt_frame`: the frame period in seconds, a `Rational` or an integer,
  required and refused as `DeploymentInvalid` when absent, given as a float, or
  past what `Rational{Int}` holds.
- `Δt_base`: the base tick period in seconds, taking the values `Δt_frame`
  takes, required where a discrete component is unanchored.
- `h_max`: the longest step in seconds, taking the values `Δt_frame` takes and
  refused alike, or `nothing` for no bound below the frame.
- `h_min`: the floor of an adaptive method's steps in seconds, taking the
  values `h_max` takes. A distance to a
  [mandatory instant](@ref g-mandatory-instant) shorter than it is one step.
  A fixed-step method leaves it unused.
- `algorithm`: the integration method, [`RK4`](@ref), [`Heun`](@ref) or
  [`BS3`](@ref), bound to the state [buffer](@ref g-buffer) when the `Model`
  is built.
- `firing_budget`: how many times one event may fire at one
  [boundary](@ref g-boundary), an integer of at least 1.
- `localization_tol`: the positive finite relative bracket width, as a
  fraction of `Δt_frame`, at which event localization stops.
- `localization_budget`: how many event localizations one frame admits, an
  integer of at least 1.
- `attempt_budget`: how many attempts an adaptive method's step may make
  before its next attempt is at the floor, an integer of at least 1.

See also [`build`](@ref), [`Model`](@ref), [`Simulation`](@ref).
"""
struct Deployment
    build::Build
    Δt_frame::Rational{Int}       # the frame period, exact (§9.2, D-443, D-454)
    Δt_base::Union{Nothing,Rational{Int}}   # the base tick, exact; `nothing` where none binds (§9.2, D-484)
    h_max::Rational{Int}          # the step bound, resolved against the frame (§10.5, D-449)
    h_min::Union{Nothing,Rational{Int}}   # the step floor, a proposing method's (§10.2, D-460)
    algorithm::AbstractAlgorithm  # the method, bound at `Model` construction (D-442)
    firing_budget::Int            # per-event firings per boundary (§10.6)
    localization_tol::Float64     # relative bracket-width stop (§10.4)
    localization_budget::Int      # t* boundaries permitted per frame (§10.4)
    attempt_budget::Int           # attempts per step before the floor (§10.2, D-460)
    schedule::Schedule            # the bound per-component tick table (§9.2)
    lattice::Lattice              # the loop's index-to-time map (§10.5, D-445)
    warnings::Vector{Diagnostic}  # the warnings the constructor raised (§9.1, D-250)
end

function Deployment(build::Build; Δt_frame = nothing, Δt_base = nothing, h_max = nothing,
                    h_min = nothing, algorithm = RK4(), firing_budget = 4,
                    localization_tol = 1e-6, localization_budget = 8, attempt_budget = 7)
    # The event parameters and the algorithm validate on their own terms, ahead
    # of the grid; all of it lands in one list and one throw (§9.1, D-229).
    diags = Diagnostic[]
    algorithm isa AbstractAlgorithm ||
        push!(diags, DeploymentInvalid(parameter = :algorithm, reason = :range, value = algorithm))
    firing_budget isa Integer && firing_budget ≥ 1 ||
        push!(diags, DeploymentInvalid(parameter = :firing_budget, reason = :range, value = firing_budget))
    localization_tol isa Real && localization_tol > 0 && isfinite(localization_tol) ||
        push!(diags, DeploymentInvalid(parameter = :localization_tol, reason = :range, value = localization_tol))
    localization_budget isa Integer && localization_budget ≥ 1 ||
        push!(diags, DeploymentInvalid(parameter = :localization_budget, reason = :range, value = localization_budget))
    attempt_budget isa Integer && attempt_budget ≥ 1 ||
        push!(diags, DeploymentInvalid(parameter = :attempt_budget, reason = :range, value = attempt_budget))
    # The token's trait says whether the method needs a floor (D-460).
    proposing = algorithm isa AbstractAlgorithm && proposes(algorithm)
    bound = bind_schedule(build, Δt_frame, Δt_base, h_max, h_min, proposing, diags)
    # One throw per call (§9.1, D-229).
    isempty(diags) || throw(DiagnosticError(diags))
    # Derivation prints nothing and raises no warning (§9.2, D-484, D-485). The
    # list stays the home of a deployment warning, which no diagnostic is today
    # (D-250), so a completed constructor carries it empty and logs nothing.
    Deployment(build, bound.Δt_frame, bound.Δt_base, bound.h_max, bound.h_min,
               algorithm, Int(firing_budget), Float64(localization_tol),
               Int(localization_budget), Int(attempt_budget), bound.schedule,
               bound.lattice, Diagnostic[])
end

# The root's form, *defined as* the composition, as `Model`'s and `Simulation`'s
# are (§9.2, D-254).
Deployment(root::AbstractComponent; kw...) = Deployment(build(root); kw...)

# §12.7's header check is the consumer, and a what-if replay re-drives a
# recording against a *modified model of the same structure*, so **the build is
# not compared**: comparing it would refuse what the spec admits. `lattice`
# and `warnings` are not compared either — both are functions of the
# rest. The three periods compare exact, so two that round
# to one `Float64` are two deployments (D-454). The algorithm compares as a
# value (D-442), and the bound resolved, so no `h_max` and one at or above the
# frame deploy alike (D-449). The floor and the attempt budget compare whatever
# the method, as `localization_budget` does in a model with no localized event.
Base.:(==)(a::Deployment, b::Deployment) =
    a.Δt_frame == b.Δt_frame && a.Δt_base == b.Δt_base && a.h_max == b.h_max &&
    a.h_min == b.h_min && a.algorithm == b.algorithm && a.firing_budget == b.firing_budget &&
    a.localization_tol == b.localization_tol &&
    a.localization_budget == b.localization_budget &&
    a.attempt_budget == b.attempt_budget && a.schedule == b.schedule
Base.hash(deployment::Deployment, seed::UInt) =
    hash(deployment.schedule, hash(deployment.attempt_budget,
        hash(deployment.localization_budget, hash(deployment.localization_tol,
            hash(deployment.firing_budget, hash(deployment.algorithm,
                hash(deployment.h_min, hash(deployment.h_max, hash(deployment.Δt_base,
                    hash(deployment.Δt_frame, seed))))))))))

# Design: §9.2, D-250, D-485. The constructor produces an artifact, so its
# warnings live on it. No diagnostic is a deployment warning today, so the
# list stays empty and the constructor logs nothing.
"""
    warnings(deployment::Deployment) -> Vector{Diagnostic}

Return the warnings the deployment's construction raised.

No construction raises a warning today, so the list is empty, and the
constructor logs nothing.
For a build's, a model's or a simulation's list, see the other methods of
`warnings`.
"""
warnings(deployment::Deployment) = deployment.warnings
