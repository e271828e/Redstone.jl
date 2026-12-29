# The termination sources (§13.5), the control plane (§12.1) and the pacer
# (§10.7). The control plane holds the atomic words any task may write, the
# publication wait (§12.3) and the join cap (§12.4). The pacer waits by a hybrid
# sleep-then-spin (§12.2). sim.jl defines the verbs over both, and `PacerStatus`
# lives in dataplane.jl.

# Design: §11.6, §12.4, §13.4, §13.5, §13.6, Appendix B, Appendix C, D-203,
# D-268, D-316, D-570.
"""
    TerminationSource

The abstract type of the typed source that ended a run.

A [`TerminationRecord`](@ref), which [`termination`](@ref) returns, holds one
in its `source` field. Each source is a struct whose fields say how the run
ended, and there are five.

- [`EndTimeReached`](@ref): the run stood at or past its `t_end` at a
  [step](@ref g-step)'s start.
- [`ModelRequestedStop`](@ref): an honoured [stop request](@ref g-stop-request)
  ended the run, and the source names the requester.
- [`ControlRequestedStop`](@ref): the calling code, a [device](@ref g-device) or
  Ctrl-C stopped the run, and the source names the issuer.
- [`DeviceDeparted`](@ref): a [`required`](@ref g-required) device left the run,
  and the source names the device and how it left.
- [`LoopError`](@ref): a failure inside the loop aborted the run, and the
  source holds the failure.

A caller tells them apart by type, as in
`termination(sim).source isa EndTimeReached`.
"""
abstract type TerminationSource end

# Design: §13.5, D-203.
"""
    EndTimeReached

The termination source of a run that stood at or past its `t_end` at a
[step](@ref g-step)'s start.

It carries no fields. The
[termination record](@ref g-termination-record)'s own `t` is the time reached,
and the bound is the record's `policy.t_end`. Read the record with
[`termination`](@ref).
"""
struct EndTimeReached <: TerminationSource end

# Design: §13.5, D-203, D-316.
"""
    ModelRequestedStop

The termination source of a run ended by an honoured
[stop request](@ref g-stop-request).

When several honoured requests hold at once, the source names the first in the
build's order of requesters. Read the record with [`termination`](@ref).

A source holds these fields.

- `path`: the path of the requester's [component](@ref g-component).
- `port`: the name of the requester's [port](@ref g-port).
- `reason`: the requester's reason.
"""
struct ModelRequestedStop <: TerminationSource
    path::String
    port::Symbol
    reason::String
end
ModelRequestedStop(requester::Requester) =
    ModelRequestedStop(requester.path, requester.port, requester.reason)

# Design: §12.1, §12.4, §13.5, D-203, D-268.
"""
    ControlRequestedStop

The termination source of a run stopped by the calling code, a
[device](@ref g-device) or Ctrl-C.

It carries the stop's `issuer`. The issuer is `:code` from `stop!(sim)`, the
requesting device's [roster](@ref g-roster) label from `stop!(handle)`, such as
`"device 1 (Pad)"`, or `:interrupt` for Ctrl-C. The first issuer wins, so an
earlier stop keeps its issuer. Read the record with [`termination`](@ref).

A [`required`](@ref g-required) device that leaves without calling `stop!` ends
the run as [`DeviceDeparted`](@ref).
"""
struct ControlRequestedStop <: TerminationSource
    issuer::Union{Symbol,String}
end

# Design: §11.6, §12.1, §12.4, §13.5, D-569, D-570, D-571.
"""
    DeviceDeparted

The termination source of a run that a [`required`](@ref g-required)
[device](@ref g-device) left.

The run needs such a device, so it stops once the device has left. A stop issued
earlier keeps its own source, a [`ControlRequestedStop`](@ref) of the device's own
`stop!(handle)` included. Read the record with [`termination`](@ref).

A source holds these fields.

- `device`: the device's [roster](@ref g-roster) label, such as `"device 1 (Pad)"`.
- `how`: `:returned` when its [`loop`](@ref) returned, `:crashed` when `loop` threw,
  `:init_failed` when its [`init!`](@ref) threw, or `:unavailable` when the run left it
  out, its task from an earlier run being still alive.

The error of a crash or of a failed `init!` is in the `DeviceCrash` diagnostic that the
framework reports into the device's [diagnostic cell](@ref g-diagnostic-cell).
"""
struct DeviceDeparted <: TerminationSource
    device::String
    how::Symbol        # :returned | :crashed | :init_failed | :unavailable
end

# Design: §12.4, §13.4, §13.5, §13.6, Appendix B, D-203.
"""
    LoopError

The termination source of a run aborted by a failure inside the loop.

`LoopError` is the abnormal source. A run ends with it when the loop fails. A
throw inside a [step](@ref g-step), whatever it throws, leaves the simulation
`errored`, and the previous [snapshot](@ref g-snapshot) is the run's final one.
The `ClockLimit` that [`step!`](@ref) names is such a throw. A fault outside
the step leaves the simulation `stopped` at its last settled
[boundary](@ref g-boundary). A single Ctrl-C never lands inside a step, so it
ends the run as a stop. The throw Julia forces after repeated Ctrl-C can cut a
step, and that step ends the run with a `LoopError` that wraps the
`InterruptException`.

`exception` holds the failure as the loop caught it. From inside a step it is a
wrapper whose `cause` is the raw error or the failed check's diagnostic, beside
the time and the place in the step where it was thrown. From outside the step
it is the raw exception.

By the time a caller can read the source, the [tail](@ref g-tail) has already
run. [`run!`](@ref) says how a failed run ends, and [`termination`](@ref) how
its record is read.
"""
struct LoopError <: TerminationSource
    exception::Any
end

# Design: §10.7, §11.3, §12.1, §12.3, §12.4, §12.6, §13.5, D-203, D-255, D-256,
# D-268, D-269, D-317, D-570, D-576.
"""
The simulation's control plane, the words any task may write and the wait on
publications.
"""
mutable struct Control
    # The stop word. Cleared at a run's top, ahead of its init bracket, so a
    # required device's failure there leaves a stop pending at the run's start.
    # Cleared at a door, and of a departure at the run's end.
    @atomic stop_source::Union{Nothing,ControlRequestedStop,DeviceDeparted}
    # Flips once the final snapshot is out, and device loops exit on it.
    @atomic stopped::Bool
    # Cleared by the tail, never at a run's start, so a `pause!` before `run!`
    # starts the run paused.
    @atomic paused::Bool
    @atomic pace::Float64     # §10.7's p; Inf is pacer-off, never a limit value
    @atomic margin::Float64   # the spin share of a wait, seconds (§10.7)
    wake::Threads.Condition
    # Never reset, since a waiter compares it with the last value it saw. Bumped
    # after the release-store of `latest` (see `publish!`).
    counter::Int
    # Spans the whole `run!` or `step!` call, tail included.
    @atomic running::Bool
    join_timeout::Float64     # §12.4's shutdown cap, seconds
end
Control(join_timeout::Float64) =
    Control(nothing, true, false, Inf, 0.004, Threads.Condition(), 0, false, join_timeout)

# Design: §12.1, §12.4, D-203.
# The notify wakes a loop parked in `wait_resume!`.
"""Write `source` into an empty stop word, the one path that sets it."""
function _request_stop!(control::Control, source::Union{ControlRequestedStop,DeviceDeparted})
    @atomicreplace control.stop_source nothing => source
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
        while (@atomic control.paused) && (@atomic control.stop_source) === nothing
            parked = true
            wait(control.wake)
        end
    finally
        unlock(control.wake)
    end
    parked
end

# Design: §10.7, D-586.
# Windows 11 ignores the request of a process whose window is minimized or covered, unless
# the process opts out. It counts requests and not the opt-out, so no run undoes the latter.
@static if Sys.iswindows()
    """
    Ask Windows for a timer of 1 ms, and return whether it granted that, which
    `_release_fine_timer` ends, and whether it honours the timer with the window hidden.
    """
    function _request_fine_timer()
        process = ccall((:GetCurrentProcess, "kernel32"), stdcall, Ptr{Cvoid}, ())
        # `PROCESS_POWER_THROTTLING_STATE`: version 1, the flags controlled and those on. A
        # write replaces both, so the process's other flags are read and kept.
        throttling = Ref((UInt32(1), UInt32(0), UInt32(0)))
        ccall((:GetProcessInformation, "kernel32"), stdcall, Cint,
              (Ptr{Cvoid}, Cint, Ptr{Cvoid}, UInt32), process, 4, throttling, 12)
        _, controlled, on = throttling[]
        # 4 is the flag that ignores requests for a timer
        throttling[] = (UInt32(1), controlled | UInt32(4), on & ~UInt32(4))
        opted_out = ccall((:SetProcessInformation, "kernel32"), stdcall, Cint,
                          (Ptr{Cvoid}, Cint, Ptr{Cvoid}, UInt32), process, 4, throttling, 12) != 0
        granted = ccall((:timeBeginPeriod, "winmm"), stdcall, UInt32, (UInt32,), 1) == 0
        granted, opted_out || Sys.windows_version() < v"10.0.22000"   # Windows 11's first build
    end
    _release_fine_timer() =
        (ccall((:timeEndPeriod, "winmm"), stdcall, UInt32, (UInt32,), 1); nothing)
else
    _request_fine_timer() = (true, true)
    _release_fine_timer() = nothing
end

# Design: §10.7, D-586.
# The answers are arguments so that a test gives them on any system.
"""Warn, once a session, of a timer of 1 ms that Windows refused or can ignore."""
function _warn_coarse_timer(granted::Bool, honoured_hidden::Bool)
    if !granted
        @warn "Windows refused a timer of 1 ms, so the waits of a paced run can end about 15 ms " *
              "late; a `margin` of 0.02 avoids that and can take a whole core" maxlog = 1
    elseif !honoured_hidden
        @warn "Windows can ignore the run's timer of 1 ms while the window is minimized or covered, " *
              "and the waits of a paced run can then end about 15 ms late; keep the window visible" maxlog = 1
    end
    nothing
end

# Design: §10.7, D-269, D-573.
# Passed to the loop and to each publication as an argument, never held in a
# field (`code_rules.md`, "Source").
"""One run's pacing schedule, with its anchor pair, its debt and its counts."""
mutable struct Pacer
    const lead::Float64  # the wall seconds of schedule between two waits
    pace::Float64        # the pace the anchor was set under; Inf while no step waits
    t_anchor::Float64
    τ_anchor::Float64
    τ_burst::Float64     # the anchor, or the last deadline waited for or missed
    debt::Float64
    peak_debt::Float64
    overruns::Int
    reanchors::Int
    forgiven::Float64
    waits::Int
    waited::Float64
    oversleeps::Int
    overslept::Float64
end
Pacer(lead::Float64) = Pacer(lead, Inf, 0.0, 0.0, 0.0, 0.0, 0.0, 0, 0, 0.0, 0, 0.0, 0, 0.0)

# Design: §10.7, D-574.
"""The debt past which a re-anchor forgives it, in seconds of wall time."""
const DEBT_LIMIT = 0.1

# Design: §10.7.
"""The pacer's monotonic wall clock τ, in seconds."""
_wall_now() = time_ns() / 1.0e9

# Design: §10.7, D-269, D-573.
# The run's first anchor alone; every later one goes through `reanchor!`.
"""Anchor the schedule of pace `p` at the time `t` and the wall time `now`."""
function anchor!(pacer::Pacer, t::Float64, p::Float64, now::Float64)
    pacer.pace = p
    pacer.t_anchor = t
    pacer.τ_anchor = pacer.τ_burst = now
    pacer.debt = 0.0
    nothing
end

# Design: §10.7, D-021.
function reanchor!(pacer::Pacer, t::Float64, p::Float64, now::Float64)
    pacer.forgiven += pacer.debt
    pacer.reanchors += 1
    anchor!(pacer, t, p, now)
end

# Design: §10.7, D-021, D-269, D-573, D-574.
# `now` is an argument so that a test gives the wall time.
"""
Book the step's start at `t`, reached at the wall time `now`, against its deadline, and
return the deadline where the loop waits for it, `nothing` where the step runs at once.
"""
function book_deadline!(pacer::Pacer, loop_diag::DiagCell, t::Float64, now::Float64)
    t == pacer.t_anchor && return nothing               # the anchor is this step's deadline
    deadline = pacer.τ_anchor + (t - pacer.t_anchor) / pacer.pace
    if now > deadline
        debt = now - deadline
        debt > pacer.debt && (pacer.overruns += 1)
        pacer.debt = debt
        pacer.peak_debt = max(pacer.peak_debt, debt)
        pacer.τ_burst = deadline
        if debt > DEBT_LIMIT
            reanchor!(pacer, t, pacer.pace, now)
            report_cell!(loop_diag, DebtReanchor(debt, t, now))
        end
        return nothing
    end
    pacer.debt = 0.0
    # The slack, a thousandth of the lead, takes the rounding of the two deadlines.
    deadline - pacer.τ_burst ≥ 0.999 * pacer.lead || return nothing   # the burst goes on
    pacer.τ_burst = deadline
end

# Design: §10.7, D-588.
"""Book a wait whose sleep ended at the wall time `now`, an oversleep if past `deadline`."""
function book_wake!(pacer::Pacer, deadline::Float64, now::Float64)
    now > deadline || return nothing
    pacer.oversleeps += 1
    pacer.overslept += now - deadline
    nothing
end

# Design: §10.7, §12.2, §12.4, D-021, D-027, D-269, D-573, D-575, D-588.
# With devices the wait serves their tasks, by its `sleep` or, where it is all spin,
# by a `yield`. The spin reads the clock after either.
function wait_deadline!(control::Control, pacer::Pacer, loop_diag::DiagCell, t::Float64,
                        rostered::Bool)
    p = @atomic control.pace
    p == pacer.pace || reanchor!(pacer, t, p, _wall_now())   # a live change, Inf too (D-021, D-269)
    isinf(p) && return nothing                          # pacer-off: no deadline, no debt (§10.7)
    now = _wall_now()
    deadline = book_deadline!(pacer, loop_diag, t, now)
    deadline === nothing && return nothing
    remaining = deadline - (@atomic control.margin) - now
    if remaining > 0
        sleep(remaining)                                # the coarse phase: yields, an unmask point
        book_wake!(pacer, deadline, _wall_now())
    elseif rostered
        yield()
    end
    while _wall_now() < deadline                        # the spin phase: never yields
        GC.safepoint()                                  # a safepoint, not a yield (§12.2, D-027)
    end
    pacer.waits += 1
    pacer.waited += _wall_now() - now
    nothing
end

# Design: §10.7, D-588.
PacerStatus(pacer::Pacer) =
    PacerStatus(pacer.pace, pacer.debt, pacer.peak_debt, pacer.overruns, pacer.reanchors,
                pacer.forgiven, pacer.waits, pacer.waited, pacer.oversleeps, pacer.overslept)
