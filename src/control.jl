# The control plane (§12.1) and the pacer (§10.7). The control plane holds the
# atomic words any task may write, the publication wait (§12.3) and the join
# cap (§12.4). The pacer waits by a hybrid sleep-then-spin (§12.2). sim.jl
# defines the verbs over both, and `PacerStatus` lives in dataplane.jl.

# Design: §10.7, §11.3, §12.1, §12.3, §12.4, §12.6, §13.5, D-203, D-255, D-256,
# D-268, D-269, D-317.
"""
The simulation's control plane, the words any task may write and the wait on
publications.
"""
mutable struct Control
    # Cleared at a run's top, ahead of its init bracket, so a `should_abort`
    # failure there leaves a stop pending at the run's start. Cleared at a door.
    @atomic stop_issuer::Union{Nothing,Symbol,String}
    # Flips once the final snapshot is out, and device loops exit on it.
    @atomic stopped::Bool
    # Cleared by the tail, never at a run's start, so a `pause!` before `run!`
    # starts the run paused.
    @atomic paused::Bool
    @atomic pace::Float64     # §10.7's p; Inf is pacer-off, never a limit value
    @atomic margin::Float64   # §10.7's one knob, seconds
    wake::Threads.Condition
    # Never reset, since a waiter compares it with the last value it saw. Bumped
    # after the release-store of `latest` (see `publish!`).
    counter::Int
    # Spans the whole `run!` or `step!` call, tail included.
    @atomic running::Bool
    join_timeout::Float64     # §12.4's shutdown cap, seconds
end
Control(join_timeout::Float64) =
    Control(nothing, true, false, Inf, 0.003, Threads.Condition(), 0, false, join_timeout)

# Design: §12.1, §12.4, D-203.
# The notify wakes a loop parked in `wait_resume!`.
"""Write `issuer` into an empty stop word, the one path that sets it."""
function _request_stop!(control::Control, issuer::Union{Symbol,String})
    @atomicreplace control.stop_issuer nothing => issuer
    lock(control.wake)
    try
        notify(control.wake)
    finally
        unlock(control.wake)
    end
    nothing
end

# Design: §10.7, §12.1, §12.4.
# An unmask point. An interrupt delivered inside the wait raises out of it.
"""
Park while the simulation is paused and no stop is pending, and return whether
it parked.
"""
function wait_resume!(control::Control)
    (@atomic control.paused) || return false
    parked = false
    lock(control.wake)
    try
        while (@atomic control.paused) && (@atomic control.stop_issuer) === nothing
            parked = true
            wait(control.wake)
        end
    finally
        unlock(control.wake)
    end
    parked
end

# Design: §10.7, D-269.
# Passed to the loop and to each publication as an argument, never held in a
# field (`code_rules.md`, "Source").
"""One run's pacing schedule, with its anchor pair, its debt and its counts."""
mutable struct Pacer
    pace::Float64        # the pace the anchor was set under; Inf while no frame waits
    t_anchor::Float64
    τ_anchor::Float64
    debt::Float64
    peak_debt::Float64
    overruns::Int
    reanchors::Int
    forgiven::Float64
    waits::Int
    waited::Float64
end
Pacer() = Pacer(Inf, 0.0, 0.0, 0.0, 0.0, 0, 0, 0.0, 0, 0.0)

# Design: §10.7.
"""The pacer's monotonic wall clock τ, in seconds."""
_wall_now() = time_ns() / 1.0e9

# Design: §10.7, D-269.
# The run's first anchor alone; every later one goes through `reanchor!`.
function anchor!(pacer::Pacer, t::Float64, p::Float64)
    pacer.pace = p
    pacer.t_anchor = t
    pacer.τ_anchor = _wall_now()
    pacer.debt = 0.0
    nothing
end

# Design: §10.7, D-021.
function reanchor!(pacer::Pacer, t::Float64, p::Float64)
    pacer.forgiven += pacer.debt
    pacer.reanchors += 1
    anchor!(pacer, t, p)
end

# Design: §10.7, §12.2, §12.4, D-021, D-027, D-269.
function wait_deadline!(control::Control, pacer::Pacer, loop_diag::DiagCell, t::Float64,
                        h::Float64)
    p = @atomic control.pace
    p == pacer.pace || reanchor!(pacer, t, p)           # a live pace change, Inf too (D-021, D-269)
    isinf(p) && return nothing                          # pacer-off: no deadline, no debt (§10.7)
    t == pacer.t_anchor && return nothing               # the anchor is this frame's deadline
    deadline = pacer.τ_anchor + (t - pacer.t_anchor) / p
    now = _wall_now()
    if now > deadline
        debt = now - deadline
        debt > pacer.debt && (pacer.overruns += 1)
        pacer.debt = debt
        pacer.peak_debt = max(pacer.peak_debt, pacer.debt)
        if pacer.debt > 5 * h / p
            forgiven = pacer.debt
            reanchor!(pacer, t, p)
            report_cell!(loop_diag, DebtReanchor(forgiven, t, pacer.τ_anchor))
        end
        return nothing
    end
    pacer.debt = 0.0
    remaining = deadline - (@atomic control.margin) - now
    remaining > 0 && sleep(remaining)                   # the coarse phase: yields, an unmask point
    while _wall_now() < deadline                        # the spin phase: never yields
        GC.safepoint()                                  # a safepoint, not a yield (§12.2, D-027)
    end
    pacer.waits += 1
    pacer.waited += _wall_now() - now
    nothing
end

# Design: §10.7.
PacerStatus(pacer::Pacer) =
    PacerStatus(pacer.pace, pacer.debt, pacer.peak_debt, pacer.overruns, pacer.reanchors,
                pacer.forgiven, pacer.waits, pacer.waited)
