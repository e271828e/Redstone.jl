# The model's frame (§10.1, §10.2, §10.4, §10.5, D-317, D-445, D-446, D-449).
# It holds `frame!`, the loop that carries frame `k` from its top to the next
# through every boundary, and the localization of an event inside a step. The
# stepper seam begins in `stepper.jl`, and the boundary in `model.jl`.

# Design: §10.3, §10.4, §10.5, §13.4, §13.5, D-261, D-268, D-317, D-444, D-445,
# D-447, D-449, D-455, D-456, D-526, D-572.
"""
    frame!(model::Model, k::Int, hooks::FrameHooks = NoHooks()) -> Bool

Advance the model through [frame](@ref g-frame) `k`, from `tₖ₋₁` to `tₖ`, and
settle every [boundary](@ref g-boundary) in it.

`k` must be the frame after the clock's, which `frame!` does not check. A frame
starts with `frame_top!(hooks)`, before the model touches any state. It then
integrates from each [mandatory instant](@ref g-mandatory-instant) to the next.
A fixed-step method takes the fewest equal steps the deployment's `h_max`
allows. An adaptive method, such as [`BS3`](@ref), takes the steps its error
controller proposes, between the deployment's `h_min` and `h_max`, each the
distance to the next mandatory instant divided equally. At a
[due](@ref g-due) instant the discrete [components](@ref g-component) due there
run their stages and updates. A [localized](@ref g-localized) event adds a
boundary at its time [`t*`](@ref g-t), which under an adaptive method ends
its step. Every step end is a boundary, and the last is the frame top `tₖ`.
`settled!(hooks)` follows every boundary.

A `Model` at a `Dual` has no events and freezes its discrete components, and it
takes the same steps as at `Float64`.

`frame!` returns whether `settled!` asked to abandon the frame. A `true` before
the frame top leaves the rest of the frame unrun. The clock stays at that
boundary, where the [stores](@ref g-store) are, and the frame top is never
reached. See [`FrameHooks`](@ref) for the hooks, and [`NoHooks`](@ref) for a
model stepped on its own.

A model that is not consistent is refused as `ServiceLifecycle` before
`frame_top!(hooks)` runs. [`init!`](@ref) or [`restore!`](@ref) makes it
consistent, and a throw inside a frame or a door undoes that.

A model claimed by a [`Simulation`](@ref) is refused as `ArgumentInvalid`. A
throw inside the frame leaves the model not consistent and arrives as a
`StepError` with host `:loop`, an `InterruptException` included. Its `boundary`
is `k - 1`, the boundary the frame started from.

The clock limits how far a run goes, and only the frame that meets the limit
throws, with a `ClockLimit` as its cause. One reason is `:resolution`, a step so
short at the clock's magnitude that its end would read the same `Float64` as its
start. The other is `:range`, a frame past the last instant that the clock's
exact integers can count from the origin.
"""
frame!(model::Model, k::Int, hooks::FrameHooks = NoHooks()) = run_frame!(model, k, hooks, false)

# Design: §10.3, §12.6, §13.4, D-447, D-452, D-526.
# Only the loop that runs the frames can pass `continued`, and `frame!` never
# does. The two gates run before `_hosted`, so their refusals arrive bare and
# never as a `StepError` that marks the model not consistent.
"""
Run frame `k` as `frame!` does, where `continued` says that nothing wrote the
model since the last frame's top boundary.
"""
function run_frame!(model::Model, k::Int, hooks::FrameHooks, continued::Bool)
    _claimed_gate(model, hooks, :frame!)
    _assert_consistent(model, :frame!)
    _hosted(model, k - 1, :loop) do model
        clock, frame = model.exec.clock, model.deployment.lattice.frame
        # before the drain, and widened, since the caller's `k` is unchecked
        widemul(k, frame) ≤ clock.last_position ||
            _refuse_boundary(model, :range, _exact_instant(clock, widemul(k, frame)))
        _phase!(model.exec.cursor, :drain)
        wrote = frame_top!(hooks)
        wrote && discontinuity!(model.stepper)
        model.fresh = continued && !wrote
        _frame_steps!(model, k, hooks)
    end
end

# Design: §10.5, §13.4, D-572.
"""Throw the `ClockLimit` of a boundary at the exact `instant` that the clock cannot reach."""
@noinline function _refuse_boundary(model::Model, reason::Symbol, instant)
    _phase!(model.exec.cursor, :integrate)
    refuse(ClockLimit(reason = reason, t = _seconds(model.exec.clock.t), instant = instant))
end

# Design: §10.4, §10.5, D-445, D-446, D-449, D-452, D-455, D-456, D-460, D-572.
# A fixed step ends at its count's clock, never accumulated, and integrates by
# the distance between its clocks. A proposed step's end is its start plus its
# length. A `t*` ends its step early, and a fixed step's rest is taken next.
"""Take frame `k`'s spans, and return whether `settled!` asked to abandon the frame."""
function _frame_steps!(model::Model, k::Int, hooks::FrameHooks)
    exec, deployment = model.exec, model.deployment
    clock, lattice, rows = exec.clock, deployment.lattice, deployment.schedule.rows
    origin = (k - 1) * lattice.frame
    exec.has_localized && fill!(exec.events.loc_warned, false)   # one report per event per frame
    model.floor_reported = false                                  # one floor report per frame (D-460)
    localizations = 0                                             # the frame's, across its steps (D-446)
    position = 0
    while position < lattice.frame
        # Recomputed at each span and never cached, so a restore, an overlay or
        # `init!` has nothing to invalidate.
        (due, due_at) = _next_due(rows, lattice.base, origin + position)
        target = min(lattice.frame, due_at - origin)
        is_due = target == due_at - origin
        t_to = oftype(clock.t, _instant(clock, origin + target))
        clock.t < t_to ||
            _refuse_boundary(model, :resolution, _exact_instant(clock, origin + target))
        units = target - position
        steps = cld(units * denominator(lattice.bound), numerator(lattice.bound))
        i = 1
        spanned = false
        while !spanned
            t = clock.t
            # a model with no continuous state attempts no step and asks no proposal (D-156)
            proposal = isempty(exec.xbuf) ? nothing : propose(model.stepper)
            if proposal === nothing
                t_end = oftype(t, _instant(clock, origin + position, i, units, steps))
                t < t_end || _refuse_boundary(model, :resolution,
                    _exact_instant(clock, origin + position, i, units, steps))
                h = integrate_step!(model, t_end - t, t_to, k)
                # never by the clock, which an earlier step can round onto `t_to`,
                # and the ties of the steps after it would pass unseen
                ends_span = i == steps
            else
                # a rejection may take a shorter step than the one offered (D-452)
                h = integrate_step!(model, _shaped(model, proposal, t, t_to), t_to, k)
                t_end = h == t_to - t ? t_to : t + h
                t < t_end || _refuse_boundary(model, :resolution, _exact_sum(t, h))
                ends_span = t_end == t_to
            end
            clock.t = exec.has_localized ? _localize!(model, t, h, t_end, localizations) : t_end
            clock.t == t_end ? (i += 1; spanned = ends_span) : (localizations += 1)
            boundary!(model, is_due && spanned ? due : OFF_TICK)
            # Every settled boundary may end the frame (§13.5, D-261, D-317).
            settled!(hooks) && return true
            model.fresh = true
        end
        position = target
    end
    false
end

# Design: §10.4, D-261, D-317, D-446, D-452.
"""
Return the `t*` of the earliest event over the step of length `h` from `t`, its
state left in `xbuf`, or `t_end` where none localizes.
"""
function _localize!(model::Model, t, h, t_end, localizations::Int)
    exec, stepper, events = model.exec, model.stepper, model.exec.events
    (; triggered, σ, σ0, σ1) = events
    # The arrival sweep at the step's end, on the raw state (§10.4).
    _phase!(exec.cursor, :arrival)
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
            (triggered[i] && !events.loc_warned[i]) || continue
            events.loc_warned[i] = true   # at most one report per event per frame
            (path, name) = events.names[i]
            # the frame's own cell (§11.8, D-317): folded at the next frame top
            report_cell!(model.frame_diag,
                         ChatteringBudget(path, name, _seconds(t_end), budget, localizations))
        end
        return t_end
    end

    # The θ = 0 validation at xₙ, the start of the last attempt (§10.2, §10.4).
    copyto!(exec.xbuf, first(start_point(stepper)))
    exec.clock.t = t
    _phase!(exec.cursor, :validation)
    _sample_guards!(model)
    copyto!(σ0, σ)
    for i in eachindex(triggered)
        triggered[i] &= σ0[i] < 0
    end
    copyto!(exec.xbuf, end_point(stepper))
    any(triggered) || return t_end

    # ẋₙ₊₁, paid only past a validated trigger (§10.4). It stays in `ẋbuf`
    # through the trials, since only the flow writes it, as xₙ₊₁ stays in the
    # stepper's `end_point`.
    exec.clock.t = t + h
    _phase!(exec.cursor, :arrival)
    evaluate!(exec)

    # The boundary fires at the earliest validated crossing (§10.4).
    θ★ = 1.0
    for i in eachindex(triggered)
        triggered[i] && (θ★ = min(θ★, _crossing(model, i, σ0[i], σ1[i], t, h)))
    end
    # The clock strictly after the step's start (§10.4): `t + θ★·h` rounds onto
    # `t` once `θ★·h` is below half its ulp.
    t★ = max(t + θ★ * h, nextfloat(t))
    if θ★ ≥ 1.0 || t★ ≥ t_end
        # The crossing is the step's end (§10.4, D-446). `t + h` can fall an ulp
        # short of `t_end`, or `t★` round onto it.
        copyto!(exec.xbuf, end_point(stepper))
        return t_end
    end
    dense!(stepper, exec.xbuf, exec.ẋbuf, θ★, h)
    t★
end

# Design: §10.4.
"""Sweep the continuous entries and sample every guard at the buffer and the clock as they stand."""
function _sample_guards!(model::Model)
    exec = model.exec
    exec.bodies.sweep_1(); exec.bodies.sweep_2()
    _walk(exec.events.guards)
    nothing
end

# Design: §10.4, D-018, D-446.
# The caller enters it only with σ₀ not holding and σ₁ holding.
"""
Root-find event `i`'s crossing by ITP (Oliveira & Takahashi 2020) over trial
evaluations, and return the `θ` of the final bracket's holding end.
"""
function _crossing(model::Model, i::Int, σ₀::Float64, σ₁::Float64, t, h)
    (; exec, stepper) = model
    # The stop is a width in time (§10.4, D-446). Past 1 in θ no trial runs, and
    # the crossing folds into the step's end.
    tol = model.deployment.localization_tol * Float64(model.deployment.Δt_frame) / _seconds(h)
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
        _phase!(exec.cursor, :trial, j + 1)   # the trial ordinal, from 1 (§13.4)
        dense!(stepper, exec.xbuf, exec.ẋbuf, θ, h)
        exec.clock.t = t + θ * h
        _sample_guards!(model)
        σθ = exec.events.σ[i]
        σθ ≥ 0 ? (hi = θ; σhi = σθ) : (lo = θ; σlo = σθ)
        j += 1
    end
    hi
end
