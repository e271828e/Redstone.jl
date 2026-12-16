# The model's frame (§10.1, §10.2, §10.4, §10.5, D-317, D-445, D-446, D-449).
# It holds `frame!`, the loop that carries frame `k` from its top to the next
# through every boundary, and the localization of an event inside a step. The
# stepper seam begins in `stepper.jl`, and the boundary in `model.jl`.

# Design: §10.3, §10.4, §10.5, §13.4, §13.5, D-261, D-268, D-317, D-444, D-445,
# D-447, D-449, D-450, D-455, D-456, D-526.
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

A model claimed by a [`Simulation`](@ref) is refused as `ArgumentInvalid`, and
so is a `k` past the last frame the run may take. That is the last frame whose
positions the deployment's lattices index in an `Int` and whose clocks the
origin resolves in order. A throw inside the frame leaves the model not consistent
and arrives as a `StepError` with host `:loop`, an `InterruptException` included.
Its `boundary` is `k - 1`, the boundary the frame started from.
"""
frame!(model::Model, k::Int, hooks::FrameHooks = NoHooks()) = run_frame!(model, k, hooks, false)

# Design: §10.3, §12.6, §13.4, D-447, D-452, D-526.
# Only the loop that runs the frames can pass `continued`, and `frame!` never
# does. The two gates and the index bound run before `_hosted`, so their refusals
# arrive bare and never as a `StepError` that marks the model not consistent.
"""
Run frame `k` as `frame!` does, where `continued` says that nothing wrote the
model since the last frame's top boundary.
"""
function run_frame!(model::Model, k::Int, hooks::FrameHooks, continued::Bool)
    _claimed_gate(model, hooks, :frame!)
    _assert_consistent(model, :frame!)
    last_frame = _last_frame(model)
    k ≤ last_frame ||
        throw(DiagnosticError(ArgumentInvalid(call = :frame!, reason = :range, argument = :k,
                                              value = k, related = last_frame)))
    _hosted(model, k - 1, :loop) do model
        _phase!(model.exec.cursor, :drain)
        wrote = frame_top!(hooks)
        wrote && discontinuity!(model.stepper)
        _frame_steps!(model, k, hooks, continued && !wrote)
    end
end

# Design: §10.5, D-445, D-449, D-452, D-455, D-456, D-460.
# A fixed step's end clock comes from its count in the span, never accumulated,
# and the step integrates by the distance between its clocks. A proposed step
# integrates by its length, and its end's clock is the start's plus it.
"""
Take frame `k`'s spans, `fresh` saying the table is the last boundary's, and
return whether `settled!` asked to abandon the frame.
"""
function _frame_steps!(model::Model, k::Int, hooks::FrameHooks, fresh::Bool)
    exec, deployment = model.exec, model.deployment
    lattice, rows = deployment.lattice, deployment.schedule.rows
    origin = (k - 1) * lattice.frame
    # Recomputed at each due boundary and never cached, so a restore, an
    # overlay or `init!` has nothing to invalidate.
    (due, due_at) = _next_due(rows, lattice.base, origin)
    exec.has_localized && fill!(exec.events.loc_warned, false)   # one report per event per frame
    model.floor_reported = false                                  # one floor report per frame (D-460)
    localizations = 0                                             # the frame's, across its steps (D-446)
    position = 0
    while true
        target = min(lattice.frame, due_at - origin)
        is_top = target == lattice.frame
        is_due = target == due_at - origin
        t_to = is_top ? _grid_time(model, k) : _tick_time(model, due)
        units = target - position
        steps = cld(units * denominator(lattice.bound), numerator(lattice.bound))
        i = 0
        while true
            i += 1
            t = exec.clock.t
            # a model with no continuous state attempts no step and asks no proposal (D-156)
            proposal = isempty(exec.xbuf) ? nothing : propose(model.stepper)
            if proposal === nothing
                span_end = i == steps
                t_next = span_end ? t_to : _instant(exec.clock, origin + position, i, units, steps)
                h_step = oftype(t, t_next) - t
            else
                h_step = _shaped(model, proposal, t, t_to)
                span_end = h_step == t_to - t
                t_next = span_end ? oftype(t, t_to) : t + h_step
            end
            if exec.has_localized
                (abandoned, localizations, t_end, settled_end) =
                    _localized_step!(model, h_step, t_next, t_to, k, hooks, fresh, localizations,
                                     proposal !== nothing)
                abandoned && return true
                # a `t*` ended the step under a proposal, its boundary settled (D-460)
                settled_end && (fresh = true; continue)
            else
                h_accepted = integrate_step!(model, h_step, t_to, k, fresh)
                t_end = _step_end(t, h_step, h_accepted, t_next, t_to)
            end
            # a rejection may end the step short of where it was offered (D-452)
            proposal === nothing || (span_end = t_end == t_to)
            exec.clock.t = t_end
            if span_end && is_due
                run_boundary!(model, due)
            else
                run_boundary!(model, nothing)
            end
            # Every settled boundary may end the frame (§13.5, D-261, D-317).
            abandon = settled!(hooks)
            (span_end && is_top || abandon) && return abandon
            fresh = true
            span_end && break
        end
        is_due && ((due, due_at) = _next_due(rows, lattice.base, origin + target))
        position = target
    end
end

# Design: §10.4, D-261, D-317, D-446, D-452, D-455, D-460.
"""
Localize events over one step of length `h` to `t_to`, in the span that ends at
`t_limit`, and return `(abandoned, localizations, t_end, settled_end)`.
"""
function _localized_step!(model::Model, h, t_to, t_limit, k::Int, hooks::FrameHooks,
                          fresh::Bool, localizations::Int, proposing::Bool)
    exec = model.exec
    events, cursor = exec.events, exec.cursor
    n_events = length(events.prior)
    (x₀, _) = start_point(model.stepper)       # the seam's retained pair (§10.2):
    h′ = h                                     # x₀ = x(t_seg) after each attempt
    while true
        t_seg = exec.clock.t
        h_accepted = integrate_step!(model, h′, t_limit, k, fresh)
        if h_accepted != h′
            t_to = _step_end(t_seg, h′, h_accepted, t_to, t_limit)
            h′ = h_accepted
        end
        t_limit = t_to
        # The arrival sweep at the segment's end, on the raw state (§10.4).
        _phase!(cursor, :arrival)
        exec.bodies.sweep_1(); exec.bodies.sweep_2()
        _guards!(events, exec.table, exec.xbuf, exec.cursor)
        copyto!(events.σ1, events.σ)

        # The trigger, a directional edge (§2.3, §10.4).
        any_triggered = false
        for i in 1:n_events
            events.triggered[i] = events.localized[i] && !events.prior[i] &&
                                  events.σ1[i] ≥ 0
            any_triggered |= events.triggered[i]
        end
        any_triggered || return (false, localizations, t_to, false)

        # Budget exhaustion degrades and does not throw (§10.4).
        if localizations ≥ model.deployment.localization_budget
            for i in 1:n_events
                (events.triggered[i] && !events.loc_warned[i]) || continue
                events.loc_warned[i] = true   # at most one report per event per frame
                (path, name) = events.names[i]
                # the frame's own cell (§11.8, D-317): folded at the next frame top
                report_cell!(model.frame_diag,
                             ChatteringBudget(path, name, _seconds(t_to),
                                              model.deployment.localization_budget,
                                              localizations))
            end
            return (false, localizations, t_to, false)
        end

        # xₙ₊₁ stays in the trial buffer the step was committed from (D-452),
        # which the trials below never write.

        # The θ = 0 validation (§10.4).
        copyto!(exec.xbuf, x₀)
        exec.clock.t = t_seg
        _phase!(cursor, :validation)
        exec.bodies.sweep_1(); exec.bodies.sweep_2()
        _guards!(events, exec.table, exec.xbuf, exec.cursor)
        copyto!(events.σ0, events.σ)
        remaining = false
        for i in 1:n_events
            events.triggered[i] = events.triggered[i] && events.σ0[i] < 0
            remaining |= events.triggered[i]
        end
        if !remaining
            # epoch-caused only: fall through to the step's end
            copyto!(exec.xbuf, end_point(model.stepper))
            return (false, localizations, t_to, false)
        end

        # ẋₙ₊₁ at the arrival state, paid only past a validated trigger (§10.4).
        # It stays in `ẋbuf` through the trials, since only the flow writes it.
        copyto!(exec.xbuf, end_point(model.stepper))
        exec.clock.t = t_seg + h′
        _phase!(cursor, :arrival)        # never a stage: `evaluate!` counts within the phase
        evaluate!(model)

        # The boundary fires at the earliest validated crossing (§10.4).
        θ★ = 1.0
        for i in 1:n_events
            events.triggered[i] || continue
            θ★ = min(θ★, _crossing(model, i, events.σ0[i], events.σ1[i], t_seg, h′))
        end
        # The clock strictly after the segment's start (§10.4): `t_seg + θ★·h′`
        # rounds onto `t_seg` once `θ★·h′` is below half its ulp.
        t★ = max(t_seg + θ★ * h′, nextfloat(t_seg))
        if θ★ ≥ 1.0 || t★ ≥ t_to
            # Degenerate, the crossing at the step's end (§10.4, D-446). That is
            # a root at θ★ = 1, whose `t_seg + h′` can fall an ulp short of
            # `t_to`, or one whose clock rounds onto the end.
            copyto!(exec.xbuf, end_point(model.stepper))
            return (false, localizations, t_to, false)
        end

        # The t* boundary, where no tick is due (§10.4, §10.6, §11.2).
        dense!(model.stepper, exec.xbuf, exec.ẋbuf, θ★, h′)
        exec.clock.t = t★
        run_boundary!(model, nothing)

        # Every settled boundary may end the frame (§13.5, D-261, D-317, D-447).
        settled!(hooks) && return (true, localizations, t_to, false)
        localizations += 1
        # Under a proposal the `t*` ends the step (D-460).
        proposing && return (false, localizations, t★, true)
        fresh = true
        h′ = t_to - exec.clock.t               # the remainder, from `t*` (D-455)
    end
end

# Design: §10.4.
function _trial!(model::Model, θ::Float64, t_seg, h′)
    exec = model.exec
    dense!(model.stepper, exec.xbuf, exec.ẋbuf, θ, h′)
    exec.clock.t = t_seg + θ * h′
    exec.bodies.sweep_1(); exec.bodies.sweep_2()
    _guards!(exec.events, exec.table, exec.xbuf, exec.cursor)
    nothing
end

# Design: §10.4, D-018, D-446.
# The caller enters it only with σ₀ not holding and σ₁ holding.
"""
Root-find event `i`'s crossing by ITP (Oliveira & Takahashi 2020) over trial
evaluations, and return the `θ` of the final bracket's holding end.
"""
function _crossing(model::Model, i::Int, σ₀::Float64, σ₁::Float64, t_seg, h′)
    events = model.exec.events
    # The stop is a width in time (§10.4, D-446). Past 1 in θ no trial runs, and
    # the crossing folds into the segment's end.
    tol = model.deployment.localization_tol * Float64(model.deployment.Δt_frame) / _seconds(h′)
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
        _phase!(model.exec.cursor, :trial, j + 1)   # the trial ordinal, from 1 (§13.4)
        _trial!(model, θ, t_seg, h′)
        σθ = events.σ[i]
        σθ ≥ 0 ? (hi = θ; σhi = σθ) : (lo = θ; σlo = σθ)
        j += 1
    end
    hi
end
