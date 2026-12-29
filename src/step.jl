# The model's step (§10.1, §10.2, §10.4, §10.5, D-317, D-445, D-446, D-449, D-577).
# It holds `step!`, the pass from one boundary that is not a `t*` to the next,
# its position in the schedule, and the localization of an event inside a
# substep. The stepper seam begins in `stepper.jl`, and the boundary in `model.jl`.

# Design: §10.3, §10.4, §10.5, §13.4, §13.5, D-261, D-268, D-317, D-444, D-445,
# D-447, D-449, D-455, D-456, D-526, D-572, D-577, D-578, D-579, D-581, D-590,
# D-591.
"""
    step!(model::Model, hooks::StepHooks = NoHooks(); land_at = Inf) -> Bool

Advance the model by one [step](@ref g-step), and settle every
[boundary](@ref g-boundary) in it.

A step starts with `step_start!(hooks)`, before the model touches any state, and
then integrates. A fixed-step method takes the distance from one
[due](@ref g-due) instant to the next in the fewest equal steps the deployment's
[`h_max`](@ref g-h_max) allows. An adaptive method, such as [`BS3`](@ref), takes
the step its error controller proposes, between the deployment's `h_min` and
`h_max`, the distance to the next due instant divided equally. A run's first step
is estimated from the model instead, and is no longer than `h_max_start`. With no
discrete [component](@ref g-component) a fixed step is `h_max` long and an
adaptive one is the proposal. At a due instant the discrete components due there
run their stages and updates.

A step that would end more than 4 ulps past `land_at` is cut there. An adaptive
method can reject the cut length, and the step can then end short of the instant.
An instant the clock has reached, to 4 ulps, has no effect. `NaN` is refused as
`ArgumentInvalid`.

A [localized](@ref g-localized) event adds a boundary at its time
[`t*`](@ref g-t), which divides the step and never ends it. The step closes at
the first boundary that is not a `t*`, no later than the end of the length it
opened with. `settled!(hooks)` follows every boundary.

A `Model` at a `Dual` has no events and freezes its discrete components, and it
takes the same steps as at `Float64`.

`step!` returns whether `settled!` asked to end the run. A `true` at a `t*`
leaves the rest of the step unrun, with the clock and the
[stores](@ref g-store) at that boundary, and the next call opens a new step
there. See [`StepHooks`](@ref) for the hooks, and [`NoHooks`](@ref) for a model
stepped on its own.

A model claimed by a [`Simulation`](@ref) is refused as `ArgumentInvalid`. A
throw inside the step leaves the model not consistent and arrives as a
`StepError` with host `:loop`, an `InterruptException` included. Its `t_entry` is
the time the step started from.

The clock limits how far a run goes, and only the step that meets the limit
throws, with a `ClockLimit` as its cause. One reason is `:resolution`, a step so
short at the clock's magnitude that its end would read the same `Float64` as its
start. The other is `:range`, a step toward an instant past the last one that the
clock's exact integers can count from the origin, refused before
`step_start!(hooks)`. That instant is the next due one, or a fixed step's end
where nothing is discrete.

# Keywords

- `land_at`: an instant the step does not cross, a real, or `Inf` for none.
"""
step!(model::Model, hooks::StepHooks = NoHooks(); land_at = Inf) =
    run_step!(model, hooks, _land_at_value(land_at), false)

# Design: §10.5, §13.1, D-229, D-579.
"""`land_at` as a `Float64`, or a thrown `ArgumentInvalid`."""
_land_at_value(land_at) = (land_at isa Real && !isnan(land_at)) ? Float64(land_at) :
    refuse(_out_of_range(:step!, :land_at, land_at,
        "`land_at` must be a real other than NaN — the instant the step does not cross, " *
        "Inf the default of none — got", "§10.5"))

# Design: §10.3, §12.6, §13.4, D-447, D-452, D-526, D-577, D-581.
# Only the loop that runs the steps can pass `continued`, and `step!` never
# does. The two gates run before `_hosted`, so their refusals arrive bare and
# never as a `StepError` that marks the model not consistent.
"""
Take a step as `step!` does, where `continued` says that nothing wrote the model
since the last step's end.
"""
function run_step!(model::Model, hooks::StepHooks, land_at::Float64, continued::Bool)
    _claimed_gate(model, hooks, :step!)
    _assert_consistent(model, :step!)
    _hosted(model, :loop) do model
        position = model.position
        # before the drain, so a step that cannot run applies no input
        position.i > position.steps && _open_span!(model, position.due)
        model.steps += 1
        _phase!(model.executor.cursor, :drain)
        wrote = step_start!(hooks)
        wrote && discontinuity!(model.stepper)
        model.fresh = continued && !wrote
        _integrate_step!(model, hooks, land_at)
    end
end

# Design: §10.5, §13.4, D-572.
"""Throw the `ClockLimit` of a boundary at the exact `instant` that the clock cannot reach."""
@noinline function _refuse_boundary(model::Model, reason::Symbol, instant)
    _phase!(model.executor.cursor, :integrate)
    refuse(ClockLimit(reason = reason, t = _seconds(model.executor.clock.t), instant = instant))
end

# --- the position in the schedule (§10.5) ---------------------------------------

# Design: §10.5, D-445, D-572, D-577, D-578.
"""Put the position at the start of the span from `start` to the next due instant."""
function _open_span!(model::Model, start::Int)
    (; position, executor) = model
    clock, rows = executor.clock, model.deployment.schedule.rows
    fixed = propose(model.stepper) === nothing
    # with nothing discrete, a fixed step is a span of its own and an adaptive span has no end
    due = !isempty(rows) ? _next_due(rows, start) : fixed ? start + 1 : typemax(Int)
    due ≤ clock.last_position ||
        _refuse_boundary(model, :range, _exact_instant(clock, due))
    position.start, position.due, position.i = start, due, 1
    if fixed
        bound = position.bound
        position.steps = cld((due - start) * denominator(bound), numerator(bound))
    else
        position.steps = 1
        position.t_due = isempty(rows) ? Inf : _instant(clock, due)
    end
    nothing
end

"""The clock at the end of the `i`-th of the span's equal steps."""
@inline _step_end(clock::Clock, position::Position, i::Int = position.i) =
    _instant(clock, position.start, i, position.due - position.start, position.steps)

# Design: §10.5, §12.6, D-274, D-581.
# It finds the first instant at or past the clock and stands past it only where
# the two are equal. An instant that ties with that one is therefore the next
# step's to refuse, as in the run, and none is skipped.
"""Recover the position from the clock, for the doors that set the clock."""
function _place!(model::Model)
    (; position, executor) = model
    clock, rows = executor.clock, model.deployment.schedule.rows
    t = _seconds(clock.t)
    before = max(0, _last_before(clock, t, 0, 1, 1))
    _open_span!(model, isempty(rows) ? before : _last_due(rows, before))
    # an adaptive span with no end leaves `i` at 1
    isempty(rows) && iszero(clock.unit) && return nothing
    (; start, due, steps) = position
    i = _last_before(clock, t, start, due - start, steps) + 1
    position.i = _step_end(clock, position, i) == t ? i + 1 : i
    nothing
end

# Design: D-456, D-458.
# In `BigInt`, since only a door calls it. An instant rounds onto `t` or past it
# from halfway to the float below, and the loop takes back a tie that rounds up.
"""
The last `i ≥ -1` whose instant, `start` and `i·units/steps` units from the origin,
reads a clock before `t`.
"""
function _last_before(clock::Clock, t::Float64, start::Int, units::Int, steps::Int)
    iszero(clock.unit) && return 0
    halfway = (Rational{BigInt}(t) + Rational{BigInt}(prevfloat(t))) / 2
    past_start = halfway * clock.scale - clock.origin - big(clock.unit) * start
    i = Int(clamp(fld(past_start * steps, big(clock.unit) * units), -1, clock.last_position))
    while i ≥ 0 && _instant(clock, start, i, units, steps) ≥ t
        i -= 1
    end
    i
end

# --- the step (§10.2, §10.4, §10.5) ----------------------------------------------

# Design: §10.4, §10.5, D-445, D-446, D-449, D-452, D-455, D-456, D-460, D-572,
# D-577, D-578, D-579, D-582, D-590.
# A fixed step ends at its count's clock, never accumulated, and integrates by
# the distance between its clocks. The substep that opens the step fixes the
# step's latest end, which no substep after a `t*` passes.
"""Take the substeps of one step, and return whether `settled!` asked to end the run."""
function _integrate_step!(model::Model, hooks::StepHooks, land_at::Float64)
    (; executor, position) = model
    clock, rows = executor.clock, model.deployment.schedule.rows
    fixed = propose(model.stepper) === nothing
    # `target` is the end that moves the position on once a boundary stands there
    target = oftype(clock.t, fixed ? _step_end(clock, position) : position.t_due)
    clock.t < target || _refuse_boundary(model, :resolution, _exact_instant(clock,
        position.start, position.i, position.due - position.start, position.steps))
    if fixed
        t_limit = _crosses(clock, target, land_at) ? oftype(target, land_at) : target
        step_length = executor.has_localized ? _fixed_length(clock, position) : 0.0
    else
        t_limit, step_length = target, 0.0
    end
    localizations = 0                                             # the step's (D-446)
    while true
        t = clock.t
        if fixed
            h, t_end = t_limit - t, t_limit
            integrate_substep!(model, h, t_end, t_limit)
        else
            # an unbounded proposal marks a run with no attempt behind it
            propose(model.stepper) == Inf && _start_stepper!(model, t_limit, land_at)
            (h, t_end) = _shaped(model, propose(model.stepper), t, t_limit)
            # past the shaping, which `land_at` never enters
            if _crosses(clock, t_end, land_at)
                t_end = oftype(t_end, land_at)
                h = t_end - t
            end
            # A rejection may take a shorter substep than the one offered, never a
            # longer one (D-579), so no retry crosses `land_at`.
            (h, t_end) = integrate_substep!(model, h, t_end, t_limit)
            t < t_end || _refuse_boundary(model, :resolution, _exact_sum(t, h))
            if localizations == 0
                t_limit, land_at, step_length = t_end, Inf, _seconds(h)
            end
        end
        clock.t = executor.has_localized ?
            _localize!(model, t, h, t_end, step_length, localizations) : t_end
        closes = clock.t == t_end
        closes && t_end == target && (position.i += 1)
        # A fixed span ends by its count, never by the clock, which an earlier
        # step can round onto the span's end.
        is_due = closes && position.i > position.steps && !isempty(rows)
        boundary!(model, is_due ? position.due : OFF_TICK)
        # Every settled boundary may end the run (§13.5, D-261, D-317).
        settled!(hooks) && return true
        closes && return false
        localizations += 1
        model.fresh = true
    end
end

# Design: §10.4, D-446, D-582.
# Never the distance between two clocks, which a cut, a restore at a `t*` or the
# clocks' rounding changes, and a localization takes other trials by any change.
"""The planned length in seconds of the fixed step the clock lies in."""
@inline _fixed_length(clock::Clock, position::Position) =
    _nearest(clock.unit * (position.due - position.start), clock.scale * position.steps)

# Design: §10.4, §10.5, D-579.
"""Whether a step from the clock to `t_end` crosses `land_at`, neither end within 4 ulps of it."""
@inline function _crosses(clock::Clock, t_end, land_at::Float64)
    # an infinite instant has no ulp to compare it by
    _seconds(clock.t) < land_at < _seconds(t_end) || return false
    t₀ = _origin_clock(clock.t₀)
    !_reached(_seconds(clock.t), land_at, t₀) && !_reached(land_at, _seconds(t_end), t₀)
end

# Design: §10.4, D-261, D-317, D-446, D-452, D-582, D-583.
"""
Return the `t*` of the earliest event over the substep of length `h` from `t`, past the step's
`localizations` earlier ones, its state left in `xbuf`, or `t_end` where none localizes.
"""
function _localize!(model::Model, t, h, t_end, step_length::Float64, localizations::Int)
    executor, stepper, events = model.executor, model.stepper, model.executor.events
    (; triggered, σ, σ0, σ1) = events
    # The arrival sweep at the substep's end, on the raw state (§10.4).
    _phase!(executor.cursor, :arrival)
    _sample_guards!(model)
    copyto!(σ1, σ)
    # The trigger, a directional edge (§2.3, §10.4).
    for i in eachindex(triggered)
        triggered[i] = events.localized[i] && !events.prior[i] && σ1[i] ≥ 0
    end
    any(triggered) || return t_end

    # Budget exhaustion degrades and does not throw (§10.4).
    budget = model.deployment.localization_budget
    if localizations ≥ budget
        for i in eachindex(triggered)
            (triggered[i] && _opens_episode!(events.unlocalized, i, model.steps)) || continue
            (path, name) = events.names[i]
            # the model's own cell (§11.8, D-317): folded at the next step's start
            report_cell!(model.step_diag,
                         ChatteringBudget(path, name, _seconds(t_end), budget, localizations))
        end
        return t_end
    end

    # The θ = 0 validation at xₙ, the start of the last attempt (§10.2, §10.4).
    copyto!(executor.xbuf, first(start_point(stepper)))
    executor.clock.t = t
    _phase!(executor.cursor, :validation)
    _sample_guards!(model)
    copyto!(σ0, σ)
    for i in eachindex(triggered)
        triggered[i] &= σ0[i] < 0
    end
    copyto!(executor.xbuf, end_point(stepper))
    any(triggered) || return t_end

    # ẋₙ₊₁, paid only past a validated trigger (§10.4). It stays in `ẋbuf`
    # through the trials, since only the flow writes it, as xₙ₊₁ stays in the
    # stepper's `end_point`.
    executor.clock.t = t + h
    _phase!(executor.cursor, :arrival)
    evaluate!(executor)

    # The boundary fires at the earliest validated crossing (§10.4).
    θ★ = 1.0
    for i in eachindex(triggered)
        triggered[i] && (θ★ = min(θ★, _crossing(model, i, σ0[i], σ1[i], t, h, step_length)))
    end
    # The clock strictly after the substep's start (§10.4): `t + θ★·h` rounds onto
    # `t` once `θ★·h` is below half its ulp.
    t★ = max(t + θ★ * h, nextfloat(t))
    if θ★ ≥ 1.0 || t★ ≥ t_end
        # The crossing is the substep's end (§10.4, D-446). `t + h` can fall an ulp
        # short of `t_end`, or `t★` round onto it.
        copyto!(executor.xbuf, end_point(stepper))
        return t_end
    end
    dense!(stepper, executor.xbuf, executor.ẋbuf, θ★, h)
    t★
end

# Design: §10.4, §10.6, D-583.
"""
Record a fault of the event or state `i` in the step `step` in `last_faults`, the last step
with a fault of each, and return whether it opens an episode.
"""
function _opens_episode!(last_faults::Vector{Int}, i::Int, step::Int)
    opens = last_faults[i] < step - 1
    last_faults[i] = step
    opens
end

# Design: §10.4.
"""Sweep the continuous entries and sample every guard at the buffer and the clock as they stand."""
function _sample_guards!(model::Model)
    executor = model.executor
    executor.bodies.sweep_1(); executor.bodies.sweep_2()
    _walk(executor.events.guards)
    nothing
end

# Design: §10.4, D-018, D-446, D-582.
# The caller enters it only with σ₀ not holding and σ₁ holding.
"""
Root-find event `i`'s crossing by ITP (Oliveira & Takahashi 2020) over trial
evaluations, and return the `θ` of the final bracket's holding end.
"""
function _crossing(model::Model, i::Int, σ₀::Float64, σ₁::Float64, t, h, step_length::Float64)
    (; executor, stepper, deployment) = model
    # The stop is a width in time (§10.4, D-446). Past 1 in θ no trial runs, and
    # the crossing folds into the substep's end.
    abstol = deployment.localization_abstol
    width = abstol === nothing ? deployment.localization_reltol::Float64 * step_length : abstol
    tol = width / _seconds(h)
    lo, hi = 0.0, 1.0
    σlo, σhi = σ₀, σ₁
    # ITP's constants over the unit bracket are κ₁ = 0.2, κ₂ = 2 and n₀ = 1.
    # Past `n_max` the projection radius is zero, and each iteration bisects.
    ε = tol / 2
    n_max = max(ceil(Int, -log2(tol)), 0) + 1
    j = 0
    while hi - lo > tol
        θ_mid = 0.5 * (lo + hi)
        (lo < θ_mid < hi) || break                       # the bracket is at float resolution
        θ_falsi = (lo * σhi - hi * σlo) / (σhi - σlo) # regula falsi, well-defined: σlo < 0 ≤ σhi
        direction = sign(θ_mid - θ_falsi)
        δ = 0.2 * (hi - lo)^2
        # truncate toward the midpoint
        θ_trunc = δ ≤ abs(θ_mid - θ_falsi) ? θ_falsi + direction * δ : θ_mid
        radius = max(ε * exp2(n_max - j) - 0.5 * (hi - lo), 0.0)
        # project into the minmax radius
        θ = abs(θ_trunc - θ_mid) ≤ radius ? θ_trunc : θ_mid - direction * radius
        (lo < θ < hi) || (θ = θ_mid)
        _phase!(executor.cursor, :trial, j + 1)   # the trial ordinal, from 1 (§13.4)
        dense!(stepper, executor.xbuf, executor.ẋbuf, θ, h)
        executor.clock.t = t + θ * h
        _sample_guards!(model)
        σθ = executor.events.σ[i]
        σθ ≥ 0 ? (hi = θ; σhi = σθ) : (lo = θ; σlo = σθ)
        j += 1
    end
    hi
end
