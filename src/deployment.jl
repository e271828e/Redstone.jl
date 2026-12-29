# The deployment (§9.1, §9.2, D-254), which fixes a `Build` to its grid before a
# `Model` materializes it, with its schedule and the algorithm tokens. Grid
# arithmetic is exact over `Rational{Int}`, and a float is refused.
# The file follows `build.jl` and `readers.jl`, and precedes `checkpoint.jl`,
# whose `ModelState.deployment` is a typed field. The steppers the tokens bind
# to, and `bind_stepper`, are `stepper.jl`'s and `rosenbrock.jl`'s.

# Design: D-459.
"""
Return `value` as a `Rational{Int}`, or record its refusal in `diags` and return
`nothing`.
"""
function _exact(name::Symbol, value::Union{Integer,Rational{<:Integer}},
                diags::Vector{Diagnostic})
    # (see `_as_type`)
    exact = _exact_or_nothing(() -> invokelatest(Rational{Int}, value)::Rational{Int})
    exact === nothing && push!(diags, _not_positive_finite(name, value))
    exact
end
function _exact(name::Symbol, value::AbstractFloat, diags::Vector{Diagnostic})
    push!(diags, DeploymentInvalid(parameter = name, reason = :inexact, value = value, text =
        "`$name` must be exact — an integer or a Rational (`$name = 1//100`): " *
        (name in (:h_max, :h_min, :h_max_start) ? "a span's step count is exact arithmetic" :
                                    "grid derivation is GCD arithmetic") *
        ", ill-defined over floats (§9.2, §10.5)"))
    nothing
end
function _exact(name::Symbol, value, diags::Vector{Diagnostic})
    push!(diags, DeploymentInvalid(parameter = name, reason = :not_a_quantity,
        value = typeof(value),
        text = "`$name` must be an integer or a Rational, got $(typeof(value))"))
    nothing
end

_not_positive_finite(parameter::Symbol, value) = _parameter_range(parameter, value,
    "must be positive and finite in `Rational{Int}`",
    parameter in (:h_min, :h_max_start) ? "§10.2" : parameter === :h_max ? "§10.5" : "§9.2")

# The value is shown through `invokelatest` (see `_as_type`).
"""A `DeploymentInvalid` `:range` for `value`, `must` saying what `parameter` takes."""
@noinline _parameter_range(parameter::Symbol, @nospecialize(value), must::String, citation::String) =
    DeploymentInvalid(parameter = parameter, reason = :range, value = value,
                      text = "`$parameter` $must, got $(invokelatest(sprint, print, value)::String) ($citation)")

# --- the typed schedule (§6.3, §8.7, §9.2, D-254) -------------------------------

# Design: §9.2.
"""One discrete component's row of the schedule, its `(D₀, Φ₀, Δt)` with its anchor."""
struct ScheduleEntry
    path::String
    anchor::Int                 # 0 is the base grid `A₀`
    D::Int
    Φ::Int
    Δt::Float64
    rates::Vector{RateLink}     # the `sample_times` links met on the way down
end

# Design: §12.7.
# Spelled field-wise with `hash`, since the `===` fallback would make two rows
# of two builds of one model unequal through `rates`.
Base.:(==)(a::ScheduleEntry, b::ScheduleEntry) =
    a.path == b.path && a.anchor == b.anchor && a.D == b.D && a.Φ == b.Φ &&
    a.Δt == b.Δt && a.rates == b.rates
Base.hash(entry::ScheduleEntry, seed::UInt) =
    hash(entry.rates, hash(entry.Δt, hash(entry.Φ, hash(entry.D,
        hash(entry.anchor, hash(entry.path, seed))))))

# Design: §6.3, §9.2.
"""
One rate scope's row, the assembly an explicit `sample_times` key opened,
resolved to its own `(D₀, Φ₀)`.
"""
struct ScopeEntry
    path::String
    key::Symbol
    anchor::Int
    D::Int
    Φ::Int
end

# Design: §6.3, §8.7, §9.2, D-254, D-261, D-478.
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

# Design: §9.2, D-261.
"""
Return the vectors of `D₀`, `Φ₀` and `Δt` over the components of `structure`,
with `(1, 0, 0.0)` for a component with no row.
"""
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

# --- the grid (§2.1, §10.5) -------------------------------------------------------

# Design: §2.1, §9.2, §10.5, D-229, D-457, D-572, D-578.
# Every value is formed in `Int128`, where each product of two `Int`s fits, and
# every factor is checked against `Int` before it multiplies.
"""
What a run counts its instants by, `(; unit, bound, steps, period)`, or the parameter,
`:Δt_base` or `:h_max`, on which the clock's integers cannot count them.
"""
function _grid(h_max::Rational{Int}, Δt_base::Union{Nothing,Rational{Int}},
               rows::Vector{ScheduleEntry}, proposing::Bool)
    # an adaptive method with nothing discrete counts nothing
    isempty(rows) && return (unit = proposing ? 0//1 : h_max, bound = 1//1, steps = 1, period = 1)
    fits(value) = value ≤ typemax(Int)
    unit, period = Δt_base::Rational{Int}, maximum(row -> row.D, rows)
    # room for the first span, from an origin of 0
    counts_a_span(steps) =
        _next_due(rows, 0) ≤ _last_position(steps, period, Int128(0), Int128(numerator(unit)))
    counts_a_span(1) || return :Δt_base
    # it reads `h_max` as a length and counts nothing by it
    proposing && return (; unit, bound = 1//1, steps = 1, period)
    longest_span = minimum(row -> row.D, rows)      # no two due instants lie farther apart
    # Past that span the bound changes nothing, and held there its numerator
    # fits where the product does.
    bound = min(Rational{Int128}(h_max) / unit, Rational{Int128}(longest_span))
    fits(denominator(bound)) && fits(longest_span * denominator(bound)) || return :h_max
    steps = cld(longest_span * denominator(bound), numerator(bound))      # the most of one span
    # The product keeps the clock's `scale·steps` and `origin·steps` in
    # `_instant` (table.jl) below `2^126` from any `Rational{Int}` origin.
    fits(steps * denominator(unit)) && counts_a_span(Int(steps)) || return :h_max
    (; unit, bound = Rational{Int}(bound), steps = Int(steps), period)
end

# Design: §10.5, D-457, D-572.
# The loop's arithmetic is unchecked and rests on this limit alone. Within it no
# sum of `_instant` passes `Int128`, at the most steps a span may take, and no
# tick of `_next_due`, up to a period past its position, passes `Int`.
"""
The last position, in units from the origin, that a run may reach, 0 where there
is none, `origin` and `unit` over the clock's common denominator.
"""
_last_position(steps::Int, period::Int, origin::Int128, unit::Int128) =
    iszero(unit) ? typemax(Int) :
    Int(clamp(fld(div(typemax(Int128), steps) - max(origin, 0), unit), 0, typemax(Int) - period))

# Design: §10.5, D-445.
# The clock's `last_position` keeps the result inside `Int`.
"""The first base tick past `tick` that some row's gate admits."""
function _next_due(rows::Vector{ScheduleEntry}, tick::Int)
    first_tick = tick + 1
    due = typemax(Int)
    for row in rows
        due = min(due, first_tick + mod(row.Φ - first_tick, row.D))
    end
    due
end

"""The last base tick at or before `tick` that some row's gate admits, 0 where there is none."""
_last_due(rows::Vector{ScheduleEntry}, tick::Int) =
    max(0, maximum(row -> tick - mod(tick - row.Φ, row.D), rows))

# Design: §9.2, D-229, D-445.
"""
Return `value` when it is positive and finite, or record a `:range` refusal in
`diags` and return `nothing`.
"""
function _positive_finite(parameter::Symbol, value, diags::Vector{Diagnostic})
    value === nothing && return nothing
    value > 0 && isfinite(value) && return value
    push!(diags, _not_positive_finite(parameter, value))
    nothing
end

# Design: §9.2, D-587.
# The exact quotient can leave `Rational{Int}`, where a `1//n` cannot. `Int128`
# holds the division.
"""An adaptive method's floor where none is given, `h_max / 10^6` rounded to a `1//n`."""
_default_floor(h_max::Rational{Int}) =
    1 // Int(clamp(round(Int128, 10^6 / Rational{Int128}(h_max)), 1, typemax(Int)))

# Design: §9.1, §9.2, §10.5, D-229, D-445, D-449, D-454, D-460, D-463, D-465,
# D-484, D-578, D-587, D-590.
"""
Return the bound `(; Δt_base, h_max, h_min, h_max_start, schedule)`, or record every
fault in `diags` and return `nothing`.
"""
function bind_schedule(build::Build, Δt_base, h_max, h_min, h_max_start, proposing::Bool,
                       diags::Vector{Diagnostic})
    count_on_entry = length(diags)
    h_max === nothing &&
        push!(diags, DeploymentInvalid(parameter = :h_max, reason = :missing, text =
            "deployment needs the longest step: `Simulation(…; h_max = 1//100)` — a " *
            "domain rate is not a framework default (§9.2)"))
    h_max_r = _positive_finite(:h_max,
        h_max === nothing ? nothing : _exact(:h_max, h_max, diags), diags)
    # The floor (D-460, D-463, D-587). The half is taken in `Int128`, since halving
    # a `Rational{Int}` with an odd numerator doubles its denominator, which can
    # leave `Int`.
    h_min_r = if h_min !== nothing
        _positive_finite(:h_min, _exact(:h_min, h_min, diags), diags)
    elseif proposing && h_max_r !== nothing
        _default_floor(h_max_r)
    end
    h_min_r === nothing || h_max_r === nothing ||
        Rational{Int128}(h_min_r) ≤ Rational{Int128}(h_max_r) / 2 ||
        push!(diags, DeploymentInvalid(parameter = :h_min, reason = :range, value = h_min_r,
            related = h_max_r, text =
            "the step floor h_min = $h_min_r is above half the step bound h_max = " *
            "$h_max_r — a step at the floor can be up to just under 2·h_min long, past the " *
            "bound (§9.2, §10.2)"))
    # The first step's bound, where given, lies from twice the floor, which `Int` may not
    # hold, to the step bound (D-463, D-590).
    h_max_start_r = if h_max_start !== nothing
        _positive_finite(:h_max_start, _exact(:h_max_start, h_max_start, diags), diags)
    elseif proposing
        h_max_r
    end
    outside(bound, fault) = push!(diags, DeploymentInvalid(parameter = :h_max_start, reason = :range,
        value = h_max_start_r, related = bound, text =
        "the first step's bound h_max_start = $h_max_start_r is $fault (§9.2, §10.2)"))
    if h_max_start !== nothing && h_max_start_r !== nothing
        h_max_r === nothing || h_max_start_r ≤ h_max_r ||
            outside(h_max_r, "above the step bound h_max = $h_max_r, which holds for every step")
        h_min_r === nothing || Rational{Int128}(h_max_start_r) ≥ 2 * Rational{Int128}(h_min_r) ||
            outside(h_min_r, "below twice the step floor h_min = $h_min_r — a step at the floor can be " *
                "up to just under 2·h_min long, past the bound, so lower " *
                "`h_min`, which is a millionth of `h_max` where it is not given")
    end

    structure = build.structure
    anchors = structure.anchors
    # The pool's attribution, for every refusal naming the grid (D-187, D-466).
    grid = _grid_report(anchors)

    # The base tick (D-484). A `nothing` base tick
    # can be a bound one, so the branch's refusal is read off the list's growth.
    base_on_entry = length(diags)
    unanchored = [entry.path for entry in structure.components
                  if entry.tier === DISCRETE && entry.timing.anchor == 0]
    Δt_r = if Δt_base !== nothing
        _positive_finite(:Δt_base, _exact(:Δt_base, Δt_base, diags), diags)
    elseif !isempty(unanchored)
        push!(diags, DeploymentInvalid(parameter = :Δt_base, reason = :unanchored,
            paths = unanchored, grid = grid, text =
            "deployment needs the base tick: $(_pathlist(unanchored)) is/are unanchored, " *
            "with period `Dₐ·Δt_base`, and a domain rate is not a framework default. " *
            "Pass it, `Simulation(…; Δt_base = …)`, or anchor the scope that holds " *
            "them with `Absolute` (§9.2)" * _grid_block(grid)))
        nothing
    else
        grid.admissible                                   # the coarsest admissible value
    end

    # The anchors' counts in base ticks, anchor 0 the base grid (§13.1, D-229).
    # An unbound base tick has no anchor to count.
    length(diags) == base_on_entry || return nothing
    anchors_on_entry = length(diags)
    D_anchors, Φ_anchors = [1], [0]
    for anchor in anchors
        D, Φ = _anchor_counts(anchor, Δt_r)
        off_grid(reason, value, fault) =
            push!(diags, DeploymentInvalid(parameter = :Δt_base, reason = reason, value = value,
                related = Δt_r, scope = anchor.scope, key = anchor.key, grid = grid, text =
                "$(_anchor_label(anchor.scope, anchor.key)): $fault Δt_base = $Δt_r (§9.1)" *
                _grid_block(grid)))
        D === nothing && off_grid(:anchor_period, anchor.Δt,
                                  "period $(anchor.Δt) is not an integer multiple of")
        Φ === nothing && off_grid(:anchor_offset, anchor.τ,
                                  "offset $(anchor.τ) does not land on the base grid at")
        push!(D_anchors, something(D, 1)); push!(Φ_anchors, something(Φ, 0))
    end
    length(diags) == anchors_on_entry || return nothing

    # The schedule (§6.3, D-454, D-459). The gate's truncated `rem` relies on
    # the canonical residue `0 ≤ Φ₀ < D₀` surviving composition.
    schedule = _exact_or_nothing() do
        rows = ScheduleEntry[]
        for entry in structure.components
            entry.tier === DISCRETE || continue
            D, Φ = _timing_counts(entry.timing, D_anchors, Φ_anchors)
            Δt = _nearest(Int128(D) * numerator(Δt_r), Int128(denominator(Δt_r)))   # table.jl's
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
    # A schedule past `Int` is `Δt_base`'s fault too, since a period then holds
    # too many base ticks.
    grid_counts = schedule === nothing ? :Δt_base : _grid(h_max_r, Δt_r, schedule.rows, proposing)
    grid_counts === :Δt_base && push!(diags, DeploymentInvalid(parameter = :Δt_base, reason = :range,
        value = Δt_r, text =
        "the clock's integers cannot count the schedule on the base tick Δt_base = $Δt_r" *
        (Δt_base === nothing ? ", which the anchors derive — coarsen the anchors' common divisor" :
         " — coarsen `Δt_base`") * " or shorten the longest period (§9.2, §10.5)"))
    grid_counts === :h_max && push!(diags, DeploymentInvalid(parameter = :h_max, reason = :range,
        value = h_max_r, related = Δt_r, text =
        "the clock's integers cannot count the steps of the bound h_max = $h_max_r between two " *
        "due instants on the base tick Δt_base = $Δt_r — coarsen `h_max` (§9.2, §10.5)"))
    grid_counts isa Symbol && return nothing
    (Δt_base = Δt_r, h_max = h_max_r, h_min = h_min_r, h_max_start = h_max_start_r,
     schedule = schedule)
end

# --- the integration algorithm (§10.2, D-442, D-449) ---------------------------

# Design: §10.2, D-442, D-449.
"""
The token that names an integration method, which `bind_stepper` (stepper.jl)
binds to a stepper at `Model` construction.
"""
abstract type AbstractAlgorithm end

# Design: §10.2, D-442, D-449.
"""
    RK4() -> RK4

The classical fourth-order Runge–Kutta method, the default algorithm.

Pass it as the `algorithm` keyword of [`Deployment`](@ref). It takes each span
between two [due instants](@ref g-due-instant) in the fewest equal
steps the deployment's `h_max` allows. With no discrete
[component](@ref g-component), every step is `h_max` long.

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

# Design: §10.2, §10.7, D-442, D-460, D-461, D-590.
"""
    BS3(; reltol = 1e-3, abstol = 1e-6) -> BS3

The Bogacki–Shampine method of order 3 with an embedded order-2 error
estimate, an adaptive method.

Pass it as the `algorithm` keyword of [`Deployment`](@ref). Each step's length is
proposed by an error controller and shaped by the deployment's bounds, `h_max`
and the [floor](@ref g-floor) `h_min`. A step passes when every state
component's error estimate is at most `abstol + reltol·max(|xₙ|, |xₙ₊₁|)`, over
the values alone.

The first step after `init!` has no error to propose from, so it is estimated from
two evaluations of the model where the run starts. It is no longer than the
deployment's `h_max_start`, which is `h_max` by default. A start at rest or in trim
that nothing drives yet gives the estimate nothing to go by, and the first
[attempt](@ref g-attempt) then takes all that `h_max_start` and the
[span](@ref g-span) allow. Its stages reach that far ahead, where the model's own code
may throw. Give such a start a short `h_max_start`.

With nothing discrete, the steps end at no regular instants. For a series at regular
ones, declare them to [`init!`](@ref), as in `land_at = 0:0.1:10`.

The method does not suit a [paced](@ref g-pacing) run, whose work per second it
bounds only by `1 / h_min` steps.

`abstol` is in the units of the state and has no universal value. A state
whose meaningful scale is far below `1e-6` integrates with no error control
under the default, so such a model sets its own `abstol`.

A tolerance that is not a positive finite real is refused as
`ArgumentInvalid`.

# Keywords

- `reltol`: the relative tolerance, dimensionless.
- `abstol`: the absolute tolerance, in the state's units.

See also [`DP5`](@ref), [`RK4`](@ref), [`Heun`](@ref).
"""
struct BS3 <: AbstractAlgorithm
    reltol::Float64
    abstol::Float64
    function BS3(reltol::Real, abstol::Real)
        _check_tolerances(:BS3, reltol, abstol)
        new(Float64(reltol), Float64(abstol))
    end
end
BS3(; reltol::Real = 1e-3, abstol::Real = 1e-6) = BS3(reltol, abstol)

# Design: §10.2, §10.4, D-461, D-582, D-589, D-590.
"""
    DP5(; reltol = 1e-3, abstol = 1e-6) -> DP5

The Dormand–Prince method of order 5 with an embedded order-4 error
estimate, an adaptive method.

Pass it as the `algorithm` keyword of [`Deployment`](@ref). It suits the offline
study of a smooth model at a tight tolerance. Each
[attempt](@ref g-attempt) evaluates the model seven times, to four under
[`BS3`](@ref), so it pays where the tolerance sets the steps, and not where
`h_max` or the next [due instant](@ref g-due-instant) does.

A step's length is proposed, shaped and tested as under [`BS3`](@ref), against the
same scale `abstol + reltol·max(|xₙ|, |xₙ₊₁|)`. Equal tolerances do not give the
two methods equal errors, since each tests its own estimate of a step's error.

The first step after `init!` is estimated as `BS3`'s is, under the deployment's
`h_max_start`. From a start at rest or in trim that nothing drives yet, the first
attempt takes all that `h_max_start` and the [span](@ref g-span) allow. Its stages
reach that far ahead, where the model's own code may throw, and they try states much
farther from the solution than `BS3`'s do. Give such a start a short `h_max_start`,
and a stiff model too, whose first step the estimate can make too long.

With nothing discrete, the steps end at no regular instants. For a series at regular
ones, declare them to [`init!`](@ref), as in `land_at = 0:0.1:10`.

A [localized](@ref g-localized) event adds an error of its own, which the
tolerance does not control. Under a tight one, set the deployment's
`localization_abstol` too.

The method does not suit a [paced](@ref g-pacing) run, whose work per second it
bounds only by `1 / h_min` steps.

`abstol` is in the units of the state and has no universal value. A state
whose meaningful scale is far below `1e-6` integrates with no error control
under the default, so such a model sets its own `abstol`.

A tolerance that is not a positive finite real is refused as
`ArgumentInvalid`.

# Keywords

- `reltol`: the relative tolerance, dimensionless.
- `abstol`: the absolute tolerance, in the state's units.

See also [`BS3`](@ref), [`RK4`](@ref), [`Heun`](@ref).
"""
struct DP5 <: AbstractAlgorithm
    reltol::Float64
    abstol::Float64
    function DP5(reltol::Real, abstol::Real)
        _check_tolerances(:DP5, reltol, abstol)
        new(Float64(reltol), Float64(abstol))
    end
end
DP5(; reltol::Real = 1e-3, abstol::Real = 1e-6) = DP5(reltol, abstol)

# Design: §10.2, §10.4, §13.4, §14.10, D-461, D-590, D-594, D-595, D-596, D-597, D-598, D-600.
"""
    Rodas5P(; reltol = 1e-3, abstol = 1e-6) -> Rodas5P

Steinebach's Rosenbrock method of order 5 with an embedded order-4 error
estimate, an implicit method for stiff models.

Pass it as the `algorithm` keyword of [`Deployment`](@ref). It suits a model with a state
much faster than the rest, whose explicit steps stability holds short. Where the transient
of that state does not matter, first try to replace the state by its steady value, and keep
an explicit method. Otherwise take the product of the fastest state's rate and the period
between [ticks](@ref g-tick). On models cheap to evaluate, the method pays against
[`BS3`](@ref) from a product of about 35 at 4 states, 90 at 12 and 190 at 50, on a run
whose ticks move the fast state hard at first and hardly later. The figure is up to twice
that where every tick moves it by many tolerances. It is lower where none does, and where
the model is dear to evaluate. At `reltol = 1e-6` it is about 100, 300 and 1000.

Each [attempt](@ref g-attempt) evaluates the model eight times and solves a dense linear
system eight times. The first attempt of a step also takes the Jacobian of the state's
derivative, by one evaluation at [`ServiceDual`](@ref) for every eight of the states and
the time. A stage that calls BLAS on a
workspace takes Julia's generic fallback in the Jacobian, which is slower. A model that
cannot be evaluated at a `Dual` is refused when its [`Model`](@ref) is constructed, with
the diagnostics that [`linearize`](@ref) gives it.

The Jacobian must be right for the method to be accurate. An output declared
[`Pinned`](@ref) carries no partials, so a dependence on the state or on the time through
it is missing there. The deployment warns `FrozenOutput` for each such output of a stage
that takes the state or an input that can carry partials. It says nothing of one that
follows the time, nor of a [`drop_partials`](@ref) inside a component. The steps can then
shorten, or the error can pass the tolerance, without a warning.

A function with no finite slope at a point gives partials there that are not finite, as
`norm(v)` does at rest, or the square root of an input or of the clock at zero. They are
read as zero, with those of the same derivative that they spoil, and the run warns
`NonfinitePartial` with the state whose derivative it is. The error test still holds the
steps to the tolerance, but they can be shorter than an explicit method's. A fast lag of
the speed of a body at rest took 8 times the attempts of [`BS3`](@ref) at `reltol = 1e-6`.

First set ForwardDiff's preference `nansafe_mode`, which keeps the partials that such a
function would spoil. That lag then took a sixth of `BS3`'s attempts. Put these lines in the
`Project.toml` of the project you run in, and start a new session.

```toml
[extras]
ForwardDiff = "f6369f11-7733-5829-9624-2563aa707210"

[preferences.ForwardDiff]
nansafe_mode = true
```

A `LocalPreferences.toml` beside it can hold the setting instead, under `[ForwardDiff]`,
and the `[extras]` line stays. The function's own partials can stay not finite, and the run
then still warns. Where the steps stay short, write a function that is smooth there, as
`sqrt(v⋅v + ε²)` is for `norm(v)`.

Close to such a point the partials are finite but very large, and nothing warns. A first
step from there can pass the tolerance. The angle `atan(w, u)` of a body that starts at
`1e-10` to `1e-14` of its speed did so by up to 15,000 times, where `BS3` stayed within
twice it. Start the model at the point itself or well away from it, or smooth the function.

A step's length is proposed, shaped and tested as under [`BS3`](@ref), against the same
scale `abstol + reltol·max(|xₙ|, |xₙ₊₁|)`, and the first step after `init!` is estimated
as `BS3`'s is. Equal tolerances do not give two methods equal errors.

A step can pass over the whole transient of a fast state. Its end is right, but a
[localized](@ref g-localized) event does not see an overshoot that rises and returns
inside it. Give such a model a shorter `h_max`. Where the rate of the fastest state times
`h_max` passes about `1e5`, give a lower `h_min` too, since its default follows `h_max`
and can be too long to resolve that state.

A jump in a forcing belongs in a discrete component's output or in an
[event](@ref g-state-event), which put it on a [boundary](@ref g-boundary). A stage that
compares `t` with the instant reads the wrong side of it on one of the two steps that meet
there.

A `Model` at a `Dual` takes the steps of its `Float64` twin, since the error test reads the
values alone. Its partials are the derivative of the computed run, as under an explicit
method. The Jacobian nests a second `Dual` in the model's scalar there, so a stage that
writes a pinned output drops both with [`drop_partials`](@ref).

The method does not suit a [paced](@ref g-pacing) run, whose work per second it
bounds only by `1 / h_min` steps.

`abstol` is in the units of the state and has no universal value. A state
whose meaningful scale is far below `1e-6` integrates with no error control
under the default, so such a model sets its own `abstol`.

A tolerance that is not a positive finite real is refused as
`ArgumentInvalid`.

# Keywords

- `reltol`: the relative tolerance, dimensionless.
- `abstol`: the absolute tolerance, in the state's units.

See also [`BS3`](@ref), [`DP5`](@ref), [`linearize`](@ref).
"""
struct Rodas5P <: AbstractAlgorithm
    reltol::Float64
    abstol::Float64
    function Rodas5P(reltol::Real, abstol::Real)
        _check_tolerances(:Rodas5P, reltol, abstol)
        new(Float64(reltol), Float64(abstol))
    end
end
Rodas5P(; reltol::Real = 1e-3, abstol::Real = 1e-6) = Rodas5P(reltol, abstol)

"""Throw one `ArgumentInvalid` for each tolerance of `method` that is not a positive finite real."""
function _check_tolerances(method::Symbol, reltol::Real, abstol::Real)
    diags = Diagnostic[]
    for (argument, value) in ((:reltol, reltol), (:abstol, abstol))
        value > 0 && isfinite(value) ||
            push!(diags, _out_of_range(method, argument, value,
                "`$argument` must be a positive finite real, a tolerance of `$method` — got",
                "§10.2, D-461"))
    end
    refuse_any(diags)
end

# Design: §10.2, D-460.
# No default. Under one, a token that forgot its method would deploy with no
# floor if it proposes, or hold a floor it never reads if it does not.
"""Whether the method proposes its steps' lengths, and so takes a floor."""
proposes(::RK4) = false
proposes(::Heun) = false
proposes(::BS3) = true
proposes(::DP5) = true
proposes(::Rodas5P) = true

# The token prints by its bare name, so a trace header or a mismatch message
# reads the same from any module. `==` and `hash` are the field-wise fallbacks.
Base.show(io::IO, algorithm::Union{RK4,Heun}) = print(io, nameof(typeof(algorithm)), "()")
Base.show(io::IO, algorithm::Union{BS3,DP5,Rodas5P}) =
    print(io, nameof(typeof(algorithm)), "(reltol = ", repr(algorithm.reltol),
          ", abstol = ", repr(algorithm.abstol), ")")

# --- the artifact (§9.1, §9.2, D-254) -------------------------------------------

# Design: §9.1, §9.2, §10.2, §10.4, §10.5, §10.6, §12.7, D-254, D-442, D-445,
# D-449, D-454, D-460, D-463, D-484, D-577, D-578, D-582, D-587, D-590.
"""
    Deployment(build::Build; h_max, Δt_base = nothing, h_min = nothing,
               h_max_start = nothing, algorithm = RK4(), firing_budget = 4,
               localization_reltol = nothing, localization_abstol = nothing,
               localization_budget = 8, attempt_budget = 7) -> Deployment
    Deployment(root::AbstractComponent; h_max, Δt_base = nothing,
               h_min = nothing, h_max_start = nothing, algorithm = RK4(),
               firing_budget = 4, localization_reltol = nothing,
               localization_abstol = nothing, localization_budget = 8,
               attempt_budget = 7) -> Deployment

The build fixed to its time quantities, an algorithm and event parameters,
with no scalar type.

`Deployment(root; kw...)` calls [`build`](@ref) first.

The time quantities are a step bound, a [base tick](@ref g-tick) and, for an
adaptive method, a step [floor](@ref g-floor) and a bound on a run's first step.

A deployment carries the build, the grid it settled, the [`Schedule`](@ref) and
the warnings its construction raised, read with [`warnings`](@ref).
[`Model`](@ref) materializes it at a scalar type, and one deployment backs many
models.

Two deployments compare equal when their step bound, base tick, step floor,
first step's bound, algorithm, event parameters, [attempt](@ref g-attempt)
budget and schedule agree, whatever their builds.
[`replay!`](@ref) checks this before re-driving a recording. The time
quantities are held and compared exact, as `Rational{Int}`, so two that round
to one `Float64` are different deployments.

`h_max` is the longest step under every method. No input lands and no stop is
read until a step ends, so it also bounds how long either waits, in simulated
time.

`Δt_base` comes from the keyword or from the tree's sample times, never from
`h_max`. A tree with a discrete [component](@ref g-component) that no
[`Absolute`](@ref) entry [anchors](@ref g-anchor) needs the keyword, and is
refused as `DeploymentInvalid` without it. Where every discrete component is
anchored, an absent `Δt_base` is the coarsest base tick the anchors' periods
and offsets admit. A tree with no discrete component and no anchor binds no
base tick, and the deployment's `Δt_base` is `nothing`. A given `Δt_base` is
checked against the anchors and kept as given, whatever the tree holds.

`h_min`, the floor of an adaptive method's steps, is a safeguard that few runs meet.
When absent under such a method, as [`BS3`](@ref), it is `h_max / 10^6`, rounded to
`1//n` with `n` whole, and the deployment holds that value. Give a lower one to a
model stable only under shorter steps, and a higher one to bound the work of a run
that stays at the floor. A `StepFloor` warning can mark a jump in a derivative that
no [localized](@ref g-localized) event declares.

`h_max_start` bounds the first step after `init!` under an adaptive method, so that a
long `h_max` does not expose the start of a run. When absent it is `h_max`, and the
deployment holds that value. The method estimates its first step from the model, and a
start at rest or in trim that nothing drives yet gives it nothing to go by. Give a
short bound there. A rough one serves, since each step can be up to ten times the last.
For the same reason it does not hold for a whole start, nor for a load that comes after
a quiet stretch, which only `h_max` guards against. Nothing brings the bound back
within a run.

A keyword outside its range is refused as `DeploymentInvalid`, and so is a
`Δt_base` that does not divide an anchor's period or offset. `Δt_base` and
`h_max` stand in no required ratio. A `Δt_base` on which the clock's integers
cannot count the schedule is refused as well, and so is an `h_max` whose steps
between two [due](@ref g-due) instants they cannot count, under a fixed-step
method. An `h_min` above half of `h_max` is refused under every method, since a
step at the floor can be up to just under twice `h_min` long. An `h_max_start` below
twice `h_min` is refused for the same reason, and one above `h_max` is refused too. A
short one beside a long `h_max` can therefore need an `h_min` below the default.
One throw reports the faults found together. Exhausting `firing_budget` warns
`FiringBudget`, and a step taken at the floor against its error test, or after
`attempt_budget` rejected attempts, warns `StepFloor`.

# Keywords

- `h_max`: the longest step in seconds, a `Rational` or an integer, required and
  refused as `DeploymentInvalid` when absent, given as a float, or past what
  `Rational{Int}` holds.
- `Δt_base`: the base tick period in seconds, taking the values `h_max` takes,
  required where a discrete component is unanchored.
- `h_min`: the floor of an adaptive method's steps in seconds, taking the
  values `h_max` takes, about a millionth of `h_max` when absent. A distance to a
  [due instant](@ref g-due-instant) shorter than it is one step.
  A fixed-step method leaves it unused.
- `h_max_start`: the longest first step of an adaptive method's run in seconds,
  taking the values `h_max` takes, from twice `h_min` to `h_max`, and `h_max` when
  absent. A fixed-step method leaves it unused, and so does a model with no continuous
  state.
- `algorithm`: the integration method, [`RK4`](@ref), [`Heun`](@ref),
  [`BS3`](@ref), [`DP5`](@ref) or [`Rodas5P`](@ref), bound to the state
  [buffer](@ref g-buffer) when the `Model` is built.
- `firing_budget`: how many times one event may fire at one
  [boundary](@ref g-boundary), an integer of at least 1.
- `localization_reltol`: the bracket width at which event localization stops, a
  positive finite fraction of the length of the step the crossing lies in. A
  fixed step counts whole where a `land_at` instant or `t_end` cuts it. It is
  `1e-6` where neither tolerance is given.
- `localization_abstol`: the same width in seconds, positive and finite, which
  replaces the relative one. Giving both is refused as `DeploymentInvalid`.
  An event fires up to this width past its crossing, and the error it leaves in
  the state grows with that delay. Give one where the method's tolerance is
  tighter than that error.
- `localization_budget`: how many event localizations one step admits, an
  integer of at least 1.
- `attempt_budget`: how many attempts an adaptive method's step may make
  before its next attempt is at the floor, an integer of at least 1.

See also [`build`](@ref), [`Model`](@ref), [`Simulation`](@ref).
"""
struct Deployment
    build::Build
    h_max::Rational{Int}          # the step bound (§10.5, D-449)
    Δt_base::Union{Nothing,Rational{Int}}   # the base tick, exact; `nothing` where none binds (§9.2, D-484)
    h_min::Union{Nothing,Rational{Int}}   # the step floor, a proposing method's (§10.2, D-460)
    h_max_start::Union{Nothing,Rational{Int}}   # the first step's bound, likewise (§10.2, D-590)
    algorithm::AbstractAlgorithm  # the method, bound at `Model` construction (D-442)
    firing_budget::Int            # per-event firings per boundary (§10.6)
    localization_reltol::Union{Nothing,Float64}   # the bracket's stop over the step's length (§10.4)
    localization_abstol::Union{Nothing,Float64}   # or in seconds, exactly one of the two held
    localization_budget::Int      # t* boundaries permitted per step (§10.4)
    attempt_budget::Int           # attempts per substep before the floor (§10.2, D-460)
    schedule::Schedule            # the bound per-component tick table (§9.2)
    warnings::Vector{Diagnostic}  # the warnings the constructor raised (§9.1, D-250)
end

function Deployment(build::Build; h_max = nothing, Δt_base = nothing, h_min = nothing,
                    h_max_start = nothing, algorithm = RK4(), firing_budget = 4,
                    localization_reltol = nothing, localization_abstol = nothing,
                    localization_budget = 8, attempt_budget = 7)
    # The event parameters and the algorithm, ahead of the grid (§9.1, D-229).
    diags = Diagnostic[]
    algorithm isa AbstractAlgorithm ||
        push!(diags, _parameter_range(:algorithm, algorithm,
            "must be an algorithm — `RK4()`, `Heun()`, `BS3()`, `DP5()` or `Rodas5P()`", "§10.2"))
    _is_count(firing_budget) ||
        push!(diags, _parameter_range(:firing_budget, firing_budget,
            "must be an integer ≥ 1 within `Int`", "§10.6"))
    for (parameter, value) in ((:localization_reltol, localization_reltol),
                               (:localization_abstol, localization_abstol))
        # (see `_as_type`)
        value === nothing || value isa Real && invokelatest(>, value, 0)::Bool &&
                invokelatest(isfinite, value)::Bool ||
            push!(diags, _parameter_range(parameter, value,
                "must be a positive and finite real", "§10.4"))
    end
    localization_reltol === nothing || localization_abstol === nothing ||
        push!(diags, DeploymentInvalid(parameter = :localization_abstol, reason = :both_given,
            value = localization_abstol, related = localization_reltol, text =
            "`localization_abstol` and `localization_reltol` are two forms of one bracket " *
            "width, in seconds and as a fraction of the step — give one (§10.4)"))
    _is_count(localization_budget) ||
        push!(diags, _parameter_range(:localization_budget, localization_budget,
            "must be an integer ≥ 1 within `Int`", "§10.4"))
    _is_count(attempt_budget) ||
        push!(diags, _parameter_range(:attempt_budget, attempt_budget,
            "must be an integer ≥ 1 within `Int`", "§10.2"))
    # The token's trait says whether the method needs a floor (D-460).
    proposing = algorithm isa AbstractAlgorithm && proposes(algorithm)
    bound = bind_schedule(build, Δt_base, h_max, h_min, h_max_start, proposing, diags)
    # One throw per call (§9.1, D-229).
    refuse_any(diags)
    raised_warnings = algorithm isa Rodas5P ? _frozen_outputs(build, algorithm) : Diagnostic[]
    for warning in raised_warnings
        @warn logline(warning)
    end
    abstol = localization_abstol === nothing ? nothing : Float64(localization_abstol)
    reltol = abstol === nothing ? Float64(something(localization_reltol, 1e-6)) : nothing
    Deployment(build, bound.h_max, bound.Δt_base, bound.h_min, bound.h_max_start, algorithm,
               Int(firing_budget), reltol, abstol, Int(localization_budget), Int(attempt_budget),
               bound.schedule, raised_warnings)
end

# Design: §8.2, §10.2, §14.10, D-599.
# The declared contract alone says it, so it derives no activation.
"""
A `FrozenOutput` for each port of a continuous component with a real leaf that follows no
scalar, from a stage that takes the state or an input that can carry partials.
"""
function _frozen_outputs(build::Build, algorithm::AbstractAlgorithm)
    diags = Diagnostic[]
    for (entry, ports) in zip(build.structure.components, build.outputs.components)
        entry.tier === CONTINUOUS || continue
        seeded = contract_at(entry.declared.outs, entry.tier, ServiceDual)
        for (stage, names) in ((y_state, ports.stage1), (y_feedthrough, ports.stage2))
            fields = bundle_names(stage, entry.declared, entry.tier, ())
            :x in fields || :u in fields && _partials_enter(entry.declared) || continue
            for port in names
                any(L -> L <: AbstractFloat, cell_types(seeded[port])) &&
                    push!(diags, FrozenOutput(path = entry.path, port = port, stage = nameof(stage),
                                              method = nameof(typeof(algorithm))))
            end
        end
    end
    diags
end

# An input with no concrete type takes whatever its producer sends, partials included.
"""Whether an input that a component's `y_feedthrough` takes can carry partials."""
_partials_enter(declared::Declared) =
    any(feedthrough_faces(declared)) do face
        _is_marker(declared.ins[face]) && return false
        seeded = retype_entry(ServiceDual, declared.ins[face])
        !isconcretetype(seeded) || any(L -> L <: ForwardDiff.Dual, cell_types(seeded))
    end

# Design: §9.2, D-254.
Deployment(root::AbstractComponent; kw...) = Deployment(build(root); kw...)

# Design: §12.7, D-442, D-449, D-454.
# The build is not compared, since a what-if replay re-drives a recording
# against a modified model of the same structure. `warnings` is not compared
# either, since it is a function of the rest.
Base.:(==)(a::Deployment, b::Deployment) =
    a.h_max == b.h_max && a.Δt_base == b.Δt_base && a.h_min == b.h_min &&
    a.h_max_start == b.h_max_start && a.algorithm == b.algorithm &&
    a.firing_budget == b.firing_budget &&
    a.localization_reltol == b.localization_reltol &&
    a.localization_abstol == b.localization_abstol &&
    a.localization_budget == b.localization_budget &&
    a.attempt_budget == b.attempt_budget && a.schedule == b.schedule
Base.hash(deployment::Deployment, seed::UInt) =
    hash(deployment.schedule, hash(deployment.attempt_budget,
        hash(deployment.localization_budget, hash(deployment.localization_abstol,
            hash(deployment.localization_reltol, hash(deployment.firing_budget,
                hash(deployment.algorithm, hash(deployment.h_max_start, hash(deployment.h_min,
                    hash(deployment.Δt_base, hash(deployment.h_max, seed)))))))))))

# Design: §9.2, §10.2, D-250, D-485, D-599.
"""
    warnings(deployment::Deployment) -> Vector{Diagnostic}

Return the warnings the deployment's construction raised.

Under [`Rodas5P`](@ref) it holds a `FrozenOutput` for each output that hides a dependence
from the method's Jacobian. Under every other method it is empty. The constructor logs
each warning once.
For a build's, a model's or a simulation's list, see the other methods of
`warnings`.
"""
warnings(deployment::Deployment) = deployment.warnings
