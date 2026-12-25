# The deployment (§9.1, §9.2, D-254), which fixes a `Build` to its grid before a
# `Model` materializes it, with its schedule, its lattices and the algorithm
# tokens. Grid arithmetic is exact over `Rational{Int}`, and a float is refused.
# The file follows `build.jl` and `readers.jl`, and precedes `checkpoint.jl`,
# whose `ModelState.deployment` is a typed field. The steppers the tokens bind
# to, and `bind_stepper`, are `stepper.jl`'s.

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
        (name in (:h_max, :h_min) ? "a span's step count is exact arithmetic" :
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
    parameter === :h_min ? "§10.2" : parameter === :h_max ? "§10.5" : "§9.2")

# The value is shown through `invokelatest` (see `_as_type`).
"""A `DeploymentInvalid` `:range` for `value`, `must` saying what `parameter` takes."""
@noinline _parameter_range(parameter::Symbol, @nospecialize(value), must::String, citation::String) =
    DeploymentInvalid(parameter = parameter, reason = :range, value = value,
                      text = "`$parameter` $must, got $(invokelatest(string, value)::String) ($citation)")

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

# --- the lattices (§2.1, §10.5, D-445, D-449) -----------------------------------

# Design: §2.1, §10.5, D-445, D-449, D-450, D-479, D-484.
"""The index-to-time map of a deployment's lattices, counted in its exact `unit`."""
struct Lattice
    unit::Rational{Int}
    frame::Int              # the frame period in units
    base::Int               # the base tick in units, 0 with nothing discrete
    bound::Rational{Int}    # the step bound as a ratio to the unit
    max_frame::Int          # the last frame whose positions all fit `Int`
    reach::Float64          # `2^50·δ` in seconds, δ the least boundary gap
end

# Design: §9.2, D-229, D-457.
# Every value is formed in `Int128`, where the gcd and each product of two
# `Int`s fit, and every factor is checked against `Int` before it multiplies.
"""
Return the `Lattice`, or `:Δt_base` or `:h_max` for the parameter under which a
count leaves `Int`.
"""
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
    # This check keeps the clock's products `scale·steps` and `origin·steps` in
    # `_instant` (table.jl) below `2^126` from any `Rational{Int}` origin.
    fits(frame_steps * denominator(unit)) || return :h_max
    # The least gap between two boundaries (D-450, D-460). It holds while a span
    # splits into equal steps each over `h_max / 2`, none when the bound is the
    # frame, and the shaping rule cuts no step below `h_min`.
    gap = h_min !== nothing ? min(unit, wide(h_min)) :
          frame_steps == 1 ? unit : min(unit, wide(h_max) / 2)
    Lattice(Rational{Int}(unit), Int(frame), Int(base), Rational{Int}(bound), Int(max_frame),
            exp2(50) * Float64(gap))
end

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

# Design: §9.1, §9.2, §10.5, D-229, D-445, D-449, D-450, D-454, D-460, D-463,
# D-465, D-484, D-486.
"""
Return the bound `(; Δt_frame, Δt_base, h_max, h_min, schedule, lattice)`, or
record every fault in `diags` and return `nothing`.
"""
function bind_schedule(build::Build, Δt_frame, Δt_base, h_max, h_min, proposing::Bool,
                       diags::Vector{Diagnostic})
    count_on_entry = length(diags)
    Δt_frame === nothing &&
        push!(diags, DeploymentInvalid(parameter = :Δt_frame, reason = :missing, text =
            "deployment needs the frame period: `Simulation(…; Δt_frame = 1//100)` — a " *
            "domain rate is not a framework default (§9.2)"))
    Δt_frame_r = _positive_finite(:Δt_frame,
        Δt_frame === nothing ? nothing : _exact(:Δt_frame, Δt_frame, diags), diags)
    # The step bound, resolved against the frame (D-449).
    h_max_r = _positive_finite(:h_max,
        h_max === nothing ? nothing : _exact(:h_max, h_max, diags), diags)
    h_max === nothing && (h_max_r = Δt_frame_r)
    Δt_frame_r === nothing || h_max_r === nothing || (h_max_r = min(h_max_r, Δt_frame_r))
    # The floor (D-460, D-463). The half is taken in `Int128`, since halving a
    # `Rational{Int}` with an odd numerator doubles its denominator, which can
    # leave `Int`.
    proposing && h_min === nothing &&
        push!(diags, DeploymentInvalid(parameter = :h_min, reason = :missing, text =
            "an adaptive algorithm needs the step floor: `Simulation(…; h_min = 1//10^6)` " *
            "— a domain rate is not a framework default (§9.2, §10.2)"))
    h_min_r = _positive_finite(:h_min,
        h_min === nothing ? nothing : _exact(:h_min, h_min, diags), diags)
    h_min_r === nothing || h_max_r === nothing ||
        Rational{Int128}(h_min_r) ≤ Rational{Int128}(h_max_r) / 2 ||
        push!(diags, DeploymentInvalid(parameter = :h_min, reason = :range, value = h_min_r,
            related = h_max_r, text =
            "the step floor h_min = $h_min_r is above half the step bound h_max = " *
            "$h_max_r, resolved against the frame — a step at the floor can be " *
            "up to just under 2·h_min long, past the bound (§9.2, §10.2)"))

    structure = build.structure
    anchors = structure.anchors
    # The pool's attribution, for every refusal naming the grid (D-187, D-466).
    grid = _grid_report(anchors)

    # The base tick, which never reads `Δt_frame` (D-484). A `nothing` base tick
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
    # A schedule past `Int` is the lattices' `:Δt_base`, since `Φ₀ < D₀` puts a
    # period in units past it too.
    lattice = schedule === nothing ? :Δt_base :
              _lattice(Δt_frame_r, Δt_r, h_max_r, proposing ? h_min_r : nothing, schedule.rows)
    if lattice === :Δt_base
        # Under a derived base tick, the refusal names the frame, the one
        # keyword that repairs it (D-465, D-486).
        push!(diags, Δt_base === nothing ?
            DeploymentInvalid(parameter = :Δt_frame, reason = :range, value = Δt_frame_r,
                related = Δt_r, text =
                "Δt_unit = gcd(Δt_frame, Δt_base) for Δt_frame = $Δt_frame_r and the " *
                "Δt_base = $Δt_r the anchors derive, is too fine to index one frame, " *
                "or to count a component's period, in an `Int` — choose a `Δt_frame` that " *
                "shares a coarser divisor with it (§9.2, §10.5)") :
            DeploymentInvalid(parameter = :Δt_base, reason = :range, value = Δt_r,
                related = Δt_frame_r, text =
                "Δt_unit = gcd(Δt_frame, Δt_base) for Δt_base = $Δt_r " *
                "and Δt_frame = $Δt_frame_r, is too fine to index one frame, or to count " *
                "a component's period, in an `Int` — " *
                "coarsen `Δt_base` or `Δt_frame` (§9.2, §10.5)"))
        return nothing
    elseif lattice === :h_max
        push!(diags, DeploymentInvalid(parameter = :h_max, reason = :range, value = h_max_r,
            related = Δt_frame_r, text =
            "the step bound h_max = $h_max_r is too fine to count the steps of one " *
            "frame of Δt_frame = $Δt_frame_r in an `Int` — coarsen `h_max` (§9.2, §10.5)"))
        return nothing
    end
    (Δt_frame = Δt_frame_r, Δt_base = Δt_r, h_max = h_max_r, h_min = h_min_r,
     schedule = schedule, lattice = lattice)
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

# Design: §10.2, §10.7, D-442, D-460, D-461.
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
                push!(diags, _out_of_range(:BS3, argument, value,
                    "`$argument` must be a positive finite real, a tolerance of `BS3` — got",
                    "§10.2, D-461"))
        end
        refuse_any(diags)
        new(Float64(reltol), Float64(abstol))
    end
end
BS3(; reltol::Real = 1e-3, abstol::Real = 1e-6) = BS3(reltol, abstol)

# Design: §10.2, D-460.
# No default. Under one, a token that forgot its method would deploy with no
# floor if it proposes, or be refused for a floor it never reads if it does not.
"""Whether the method proposes its steps' lengths, and so requires `h_min`."""
proposes(::RK4) = false
proposes(::Heun) = false
proposes(::BS3) = true

# The token prints by its bare name, so a trace header or a mismatch message
# reads the same from any module. `==` and `hash` are the field-wise fallbacks.
Base.show(io::IO, algorithm::Union{RK4,Heun}) = print(io, nameof(typeof(algorithm)), "()")
Base.show(io::IO, algorithm::BS3) =
    print(io, "BS3(reltol = ", repr(algorithm.reltol), ", abstol = ", repr(algorithm.abstol), ")")

# --- the artifact (§9.1, §9.2, D-254) -------------------------------------------

# Design: §9.1, §9.2, §10.2, §10.4, §10.5, §10.6, §12.7, D-254, D-442, D-443,
# D-445, D-449, D-454, D-460, D-463, D-484.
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
    # The event parameters and the algorithm, ahead of the grid (§9.1, D-229).
    diags = Diagnostic[]
    algorithm isa AbstractAlgorithm ||
        push!(diags, _parameter_range(:algorithm, algorithm,
            "must be an algorithm — `RK4()`, `Heun()` or `BS3()`", "§10.2"))
    _is_count(firing_budget) ||
        push!(diags, _parameter_range(:firing_budget, firing_budget,
            "must be an integer ≥ 1 within `Int`", "§10.6"))
    # (see `_as_type`)
    localization_tol isa Real && invokelatest(>, localization_tol, 0)::Bool &&
            invokelatest(isfinite, localization_tol)::Bool ||
        push!(diags, _parameter_range(:localization_tol, localization_tol,
            "must be a positive and finite real", "§10.4"))
    _is_count(localization_budget) ||
        push!(diags, _parameter_range(:localization_budget, localization_budget,
            "must be an integer ≥ 1 within `Int`", "§10.4"))
    _is_count(attempt_budget) ||
        push!(diags, _parameter_range(:attempt_budget, attempt_budget,
            "must be an integer ≥ 1 within `Int`", "§10.2"))
    # The token's trait says whether the method needs a floor (D-460).
    proposing = algorithm isa AbstractAlgorithm && proposes(algorithm)
    bound = bind_schedule(build, Δt_frame, Δt_base, h_max, h_min, proposing, diags)
    # One throw per call (§9.1, D-229).
    refuse_any(diags)
    # No diagnostic is a deployment warning, so the list is empty (§9.2, D-250,
    # D-484, D-485).
    Deployment(build, bound.Δt_frame, bound.Δt_base, bound.h_max, bound.h_min,
               algorithm, Int(firing_budget), Float64(localization_tol),
               Int(localization_budget), Int(attempt_budget), bound.schedule,
               bound.lattice, Diagnostic[])
end

# Design: §9.2, D-254.
Deployment(root::AbstractComponent; kw...) = Deployment(build(root); values(kw)...)

# Design: §12.7, D-442, D-449, D-454.
# The build is not compared, since a what-if replay re-drives a recording
# against a modified model of the same structure. `lattice` and `warnings` are
# not compared either, since both are functions of the rest.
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

# Design: §9.2, D-250, D-485.
"""
    warnings(deployment::Deployment) -> Vector{Diagnostic}

Return the warnings the deployment's construction raised.

No construction raises a warning today, so the list is empty, and the
constructor logs nothing.
For a build's, a model's or a simulation's list, see the other methods of
`warnings`.
"""
warnings(deployment::Deployment) = deployment.warnings
