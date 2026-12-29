# --- the device contract and its tasks (§11.6, §11.1, §12.4; increment 12) ------
# The handle, the wrapper, the pre-spawn bracket and the tail. Every device
# below lives at top level for `code_rules.md`'s local-scope reason, and every
# timing-sensitive assertion is a property check with generous slack, never a
# tight wall-clock equality: single-threaded schedulers must pass.

# A one-shot input device: stages once through its handle, requests the stop,
# and records the contract calls in order on whatever task runs them.
mutable struct OneShot <: AbstractDevice
    v::Float64
    fired::Bool
    log::Vector{Symbol}
end
OneShot(v) = OneShot(v, false, Symbol[])
init!(dev::OneShot) = (push!(dev.log, :init); nothing)
shutdown!(dev::OneShot) = (push!(dev.log, :shutdown); nothing)
function loop(dev::OneShot, handle)
    dev.fired && return nothing
    dev.fired = true
    push!(dev.log, :loop)
    stage!(handle, "a" => dev.v)
    stop!(handle)
    nothing
end

# A boundary-driven consumer: the §12.3 wait as its whole wait structure.
mutable struct Collector <: AbstractDevice
    seen::Vector{Tuple{Float64,Int}}    # (t, boundary ordinal) per observed snapshot
    log::Vector{Symbol}
end
Collector() = Collector(Tuple{Float64,Int}[], Symbol[])
function loop(dev::Collector, handle)
    while true
        # returns on publication or on the stop wake
        snapshot = wait_next_snapshot(handle)
        snapshot === nothing || push!(dev.seen, (Float64(snapshot.t), snapshot.boundary))
        running(handle) || break                  # record first: the stop wake carries the final world
    end
    push!(dev.log, :returned)
    nothing
end

# A crasher: the wrapper's catch path, with shutdown! still guaranteed.
mutable struct Crasher <: AbstractDevice
    log::Vector{Symbol}
end
Crasher() = Crasher(Symbol[])
shutdown!(dev::Crasher) = (push!(dev.log, :shutdown); nothing)
loop(dev::Crasher, handle) = (push!(dev.log, :loop); error("boom"))

# A failed acquisition: the §12.4 initialization bracket's customer.
mutable struct BadInit <: AbstractDevice
    log::Vector{Symbol}
end
BadInit() = BadInit(Symbol[])
init!(dev::BadInit) = (push!(dev.log, :init); error("no hardware"))
shutdown!(dev::BadInit) = (push!(dev.log, :shutdown); nothing)
loop(dev::BadInit, handle) = (push!(dev.log, :loop); nothing)

# The same with a release that fails too (D-567).
struct UnsafeInit <: AbstractDevice end
init!(::UnsafeInit) = error("no hardware")
shutdown!(::UnsafeInit) = error("the motor did not disarm")
loop(::UnsafeInit, handle) = nothing

# The taught obligation violated: no running check, a blocking call with no
# unblock! override — the join-timeout path's customer. It blocks until the
# test releases it.
mutable struct Stubborn <: AbstractDevice
    release::Channel{Int}
    log::Vector{Symbol}
end
Stubborn() = Stubborn(Channel{Int}(1), Symbol[])
shutdown!(dev::Stubborn) = (push!(dev.log, :shutdown); nothing)
loop(dev::Stubborn, handle) = (take!(dev.release); push!(dev.log, :woke); nothing)

# A body that outlasts the join timeout until the test releases it, then runs
# `act` on its handle. Its `unblock!` frees nothing.
mutable struct Straggler <: AbstractDevice
    const act::Any
    const release::Channel{Int}
    const log::Vector{Any}
    @atomic inits::Int
end
Straggler(act = Returns(nothing)) = Straggler(act, Channel{Int}(1), [], 0)
init!(dev::Straggler) = (@atomic dev.inits += 1; nothing)
unblock!(::Straggler) = nothing
shutdown!(dev::Straggler) = (push!(dev.log, :shutdown); nothing)
loop(dev::Straggler, handle) = (take!(dev.release); push!(dev.log, dev.act(handle)); nothing)

# A simulation whose first run abandoned `dev`, at the door of a second, with the
# handle and the task left behind.
function abandoned_session(dev; required = false, others = (), join_timeout = 0.5)
    sim = Simulation(two_root_inputs(); h_max = 1//10, join_timeout)
    handle = attach!(sim, dev, Enumerated("a"); required)
    foreach(other -> attach!(sim, other, Enumerated()), others)
    init!(sim, set(u = (a = 0.0, b = 0.0)))
    run!(sim; t_end = 0.1)
    init!(sim, set(u = (a = 0.0, b = 0.0)))
    (sim, handle, @atomic handle.abandoned)
end
release!(dev::Straggler, task) = (put!(dev.release, 1); timedwait(() -> istaskdone(task), 10.0) === :ok)

# Whether a wait on `handle` returns, where a run is open and nothing is published.
# The stop frees a wait that parked, so a regression fails rather than hangs.
function wait_returns(sim, handle)
    waiter = Threads.@spawn wait_next_snapshot(handle)
    returned = timedwait(() -> istaskdone(waiter), 10.0) === :ok
    returned || _finish!(sim)
    returned
end

# The reason `call` is refused for, or what it returned.
refusal_reason(call) =
    try call() catch err; err isa DiagnosticError{DeviceContractMismatch} ? err.carried.reason : rethrow() end

# A logging backend that throws `err` at a warning holding `text`. By default it
# raises from the run's-end residue, in place of a forced interrupt landing in
# the residue's presentation, which no test can place there (§12.4).
struct RaisingBackend <: Base.CoreLogging.AbstractLogger
    text::String
    err::Exception
end
RaisingBackend() = RaisingBackend("past the final snapshot", InterruptException())
Base.CoreLogging.min_enabled_level(::RaisingBackend) = Base.CoreLogging.Debug
Base.CoreLogging.shouldlog(::RaisingBackend, args...) = true
Base.CoreLogging.catch_exceptions(::RaisingBackend) = false
Base.CoreLogging.handle_message(backend::RaisingBackend, level, text, args...; kw...) =
    occursin(backend.text, string(text)) && throw(backend.err)

# A logging backend that calls `fn` on each message, on the task that logs it.
struct CallingBackend <: Base.CoreLogging.AbstractLogger
    fn::Any
end
Base.CoreLogging.min_enabled_level(::CallingBackend) = Base.CoreLogging.Debug
Base.CoreLogging.shouldlog(::CallingBackend, args...) = true
Base.CoreLogging.catch_exceptions(::CallingBackend) = false
Base.CoreLogging.handle_message(backend::CallingBackend, level, text, args...; kw...) =
    (backend.fn(string(text)); nothing)

# The obligation met: a blocking wait made interruptible by unblock! (§12.4(3)).
# `entered` says the body is past its `running` check, so its `take!` will
# raise once the channel closes, parked by then or not. `teardown` is how long
# its `shutdown!` takes, in seconds.
mutable struct Blocked <: AbstractDevice
    ch::Channel{Int}
    entered::Threads.Atomic{Bool}
    teardown::Float64
    log::Vector{Symbol}
end
Blocked(teardown = 0.0) = Blocked(Channel{Int}(1), Threads.Atomic{Bool}(false), teardown, Symbol[])
unblock!(dev::Blocked) = (close(dev.ch); nothing)
shutdown!(dev::Blocked) = (dev.teardown > 0 && sleep(dev.teardown); push!(dev.log, :shutdown); nothing)
function loop(dev::Blocked, handle)
    while running(handle)
        dev.entered[] = true
        try
            take!(dev.ch)                       # blocks; unblock! closes → raises here
        catch
            break                             # the raise is shutdown, not a crash
        end
    end
    nothing
end

# The same obligation met with no catch of its own: the raise unblock! provokes
# leaves the body, and the wrapper files it as shutdown, not a crash (§12.4(3)).
# `entered` is `Blocked`'s.
mutable struct Raising <: AbstractDevice
    ch::Channel{Int}
    entered::Threads.Atomic{Bool}
    log::Vector{Symbol}
end
Raising() = Raising(Channel{Int}(1), Threads.Atomic{Bool}(false), Symbol[])
unblock!(dev::Raising) = (close(dev.ch); nothing)
shutdown!(dev::Raising) = (push!(dev.log, :shutdown); nothing)
function loop(dev::Raising, handle)
    while running(handle)
        dev.entered[] = true
        take!(dev.ch)                           # blocks; unblock! closes → raises out of the body
    end
    nothing
end

# The operator's Ctrl-C landing inside a loop body: the wrapper's one
# discrimination (§11.6, D-132) — a stop forwarded, never a crash.
mutable struct Interrupting <: AbstractDevice
    log::Vector{Symbol}
end
Interrupting() = Interrupting(Symbol[])
shutdown!(dev::Interrupting) = (push!(dev.log, :shutdown); nothing)
loop(dev::Interrupting, handle) = (push!(dev.log, :loop); throw(InterruptException()))

# The operator's Ctrl-C landing inside init!: the bracket's discrimination
# (§12.4, D-268) — a stop, never a crash.
mutable struct InitInterrupted <: AbstractDevice
    log::Vector{Symbol}
end
InitInterrupted() = InitInterrupted(Symbol[])
init!(dev::InitInterrupted) = (push!(dev.log, :init); throw(InterruptException()))
shutdown!(dev::InitInterrupted) = (push!(dev.log, :shutdown); nothing)
loop(dev::InitInterrupted, handle) = (push!(dev.log, :loop); nothing)

# A device whose `init!` parks on a hook until an interrupt cuts it short, its
# calls counted, so the test can land one interrupt inside the bracket and a
# second escaping it (§11.6, §12.4). Clearing `hold` under the hook's lock and
# notifying frees the caller when a regression leaves it parked.
mutable struct HookedInit <: AbstractDevice
    hook::Threads.Condition
    hold::Bool
    inits::Int
    shutdowns::Int
end
HookedInit() = HookedInit(Threads.Condition(), true, 0, 0)
function init!(dev::HookedInit)
    dev.inits += 1
    lock(dev.hook)
    try
        dev.hold && wait(dev.hook)
    finally
        unlock(dev.hook)
    end
    nothing
end
shutdown!(dev::HookedInit) = (dev.shutdowns += 1; nothing)
loop(dev::HookedInit, handle) = nothing

# A body ignoring the predicate, blocked until the test releases it, whose
# first unblock! hangs on a condition the test holds: the tail parks the calling
# task there, where the operator's second interrupt finds it (§12.4, D-268). A
# later one returns, so a tail that repeats it fails the test rather than hangs.
mutable struct Wedged <: AbstractDevice
    release::Channel{Int}
    hook::Threads.Condition
    hold::Bool
    task::Union{Nothing,Task}
    log::Vector{Symbol}
end
Wedged() = Wedged(Channel{Int}(1), Threads.Condition(), true, nothing, Symbol[])
shutdown!(dev::Wedged) = (push!(dev.log, :shutdown); nothing)
function loop(dev::Wedged, handle)
    dev.task = current_task()
    take!(dev.release)
    push!(dev.log, :released)
    nothing
end
function unblock!(dev::Wedged)
    lock(dev.hook)
    try
        dev.hold && (dev.hold = false; wait(dev.hook))
    finally
        unlock(dev.hook)
    end
    nothing
end

# A device whose `shutdown!` parks on a hook while `hold` is set, its calls
# counted, for an interrupt landing in a release on the calling task (§11.6, D-268).
mutable struct HookedShutdown <: AbstractDevice
    hook::Threads.Condition
    hold::Bool
    shutdowns::Int
end
HookedShutdown(hold) = HookedShutdown(Threads.Condition(), hold, 0)
function shutdown!(dev::HookedShutdown)
    dev.shutdowns += 1
    lock(dev.hook)
    try
        dev.hold && wait(dev.hook)
    finally
        unlock(dev.hook)
    end
    nothing
end
loop(dev::HookedShutdown, handle) = nothing

# How many interrupt masks the calling thread holds. The error past zero ends the
# loop, and leaving the `try` puts the masks back.
function mask_depth()
    n = Ref(0)
    try
        while true
            Base.sigatomic_end()
            n[] += 1
        end
    catch
    end
    n[]
end

# The depth in each `Compiling` hook's generator, and in one called unmasked. The
# compiler holds a mask of its own, so only the difference tells.
const COMPILE_DEPTH = Dict{Symbol,Int}()
@generated compiled_unmasked() = (COMPILE_DEPTH[:unmasked] = mask_depth(); nothing)

# A device the operator's SIGINT reaches while its `hook` compiles, so ahead of
# the hook's first statement (§12.4). The generator runs in the compilation, once
# per type, so each instance carries a fresh `K`.
mutable struct Compiling{hook,K} <: AbstractDevice
    log::Vector{Symbol}
end
Compiling(hook) = Compiling{hook,gensym()}(Symbol[])
init!(::Compiling{:shutdown!}) = error("no hardware")
@generated function shutdown!(dev::Compiling{hook}) where {hook}
    hook === :shutdown! && (COMPILE_DEPTH[hook] = mask_depth(); interrupt_self())
    :(push!(dev.log, :shutdown); nothing)
end
@generated function unblock!(dev::Compiling{hook}) where {hook}
    hook === :unblock! && (COMPILE_DEPTH[hook] = mask_depth(); interrupt_self())
    :(push!(dev.log, :unblock); nothing)
end
function loop(dev::Compiling, handle)
    while running(handle)
        wait_next_snapshot(handle)
    end
    nothing
end

# A blocked device whose `unblock!` the operator's Ctrl-C cuts, as it would a hang,
# so its body stays blocked until the test releases it (§12.4).
mutable struct CutUnblock <: AbstractDevice
    release::Channel{Int}
    unblocks::Int
    log::Vector{Symbol}
end
CutUnblock() = CutUnblock(Channel{Int}(1), 0, Symbol[])
unblock!(dev::CutUnblock) = (dev.unblocks += 1; throw(InterruptException()))
shutdown!(dev::CutUnblock) = (push!(dev.log, :shutdown); nothing)
loop(dev::CutUnblock, handle) = (take!(dev.release); nothing)

# Hooks that throw on the way out, `unblock!` on the calling task and
# `shutdown!` on the device's own (§13.6).
struct ThrowingHooks <: AbstractDevice end
unblock!(::ThrowingHooks) = error("the socket was closed already")
shutdown!(::ThrowingHooks) = error("the port was closed already")
loop(::ThrowingHooks, handle) = nothing

# A device that fails at every step of leaving: its loop throws, and so does
# its `shutdown!` (§12.4, D-567).
struct CrashingUnsafe <: AbstractDevice end
loop(::CrashingUnsafe, handle) = error("lost link")
shutdown!(::CrashingUnsafe) = error("the motor did not disarm")

# The same failures, held until the test releases the body, so past a join timeout.
mutable struct LateUnsafe <: AbstractDevice
    release::Channel{Int}
    task::Union{Nothing,Task}
end
LateUnsafe() = LateUnsafe(Channel{Int}(1), nothing)
loop(dev::LateUnsafe, handle) = (dev.task = current_task(); take!(dev.release); error("lost link"))
shutdown!(::LateUnsafe) = error("the motor did not disarm")

# A device that leaves at the stop, so its `shutdown!` throws in the tail.
struct TailUnsafe <: AbstractDevice end
loop(::TailUnsafe, handle) = (while running(handle); wait_next_snapshot(handle) end; nothing)
shutdown!(::TailUnsafe) = error("the motor did not disarm")

# The same behind a flood of bad datums, as a broken link may cause both (D-568).
struct FloodedUnsafe <: AbstractDevice end
function loop(::FloodedUnsafe, handle)
    while running(handle)
        wait_next_snapshot(handle)
    end
    foreach(k -> report!(handle, MalformedDatum("datum $k")), 1:DIAG_RING+4)
end
shutdown!(::FloodedUnsafe) = error("the motor did not disarm")

# A device abandoned at the join timeout that holds the lock on `wake` until the
# run's end waits for it, and reports a crash under it (§11.8, D-567).
mutable struct LastReporter <: AbstractDevice
    sim::Simulation
    caller::Task                 # the task that calls `run!`
    parked::Bool                 # whether it was found waiting for the lock
end
LastReporter(sim) = LastReporter(sim, current_task(), false)
function loop(dev::LastReporter, handle)
    while running(handle)
        wait_next_snapshot(handle)
    end
    wake = dev.sim.control.wake
    lock(wake)
    try
        dev.parked = timedwait(() -> parked_in(dev.caller, wake.lock.cond_wait), 5.0) === :ok
        report!(only(dev.sim.data_plane.roster), DeviceCrash(ErrorException("the last one"), false))
    finally
        unlock(wake)
    end
    nothing
end

# The operator's Ctrl-C landing inside a `shutdown!`, which it cuts (§12.4).
struct CutShutdown <: AbstractDevice end
loop(::CutShutdown, handle) = nothing
shutdown!(::CutShutdown) = throw(InterruptException())

# `Exploder`'s throw held at a gate: from `t = 0.2` on, past the build's probe
# and boundary zero, the evaluation marks `armed`, waits for the observer's
# `go`, then throws, so the observer picks what the calling task meets on the
# failing step's way out (§12.4, §13.6).
struct GatedExploder <: AbstractComponent
    armed::Threads.Atomic{Bool}
    go::Channel{Nothing}
end
GatedExploder() = GatedExploder(Threads.Atomic{Bool}(false), Channel{Nothing}(1))
x_init(::GatedExploder) = (q = 0.0,)
y_types(::GatedExploder) = (q = Float64,)
y_state(::GatedExploder, (; x)) = (q = x.q,)
function x_deriv(c::GatedExploder, (; x, t))
    t ≥ 0.2 || return (q = one(x.q),)
    c.armed[] = true
    take!(c.go)
    throw(Exploded())
end

# A device with no loop method at all: the error-throwing fallback's customer.
mutable struct Loopless <: AbstractDevice end
mutable struct NarrowLoop <: AbstractDevice end   # `loop` on the handle type itself
loop(::NarrowLoop, ::DeviceHandle) = nothing
mutable struct BindingLoop <: AbstractDevice end  # `loop` on the binding the handle's type carries
loop(::BindingLoop, ::DeviceHandle{<:Enumerated}) = nothing
# Two `loop` methods, one narrowed on the device and one on the binding, neither the
# more specific. The binding is this test's own, so the second reaches no other device.
struct TwiceLooped <: AbstractBinding end
is_input(::TwiceLooped) = true
is_greedy(::TwiceLooped) = true
mutable struct AmbiguousLoop <: AbstractDevice end
loop(::AmbiguousLoop, handle) = nothing
loop(::AbstractDevice, ::DeviceHandle{TwiceLooped}) = nothing

# Spawn the stop of `sim`'s run for once `dev`'s body has entered, and return
# whether it did. A device that started after the stop would leave by its
# `running` check and never block, so the run must outlast its start. The
# wait is bounded: a device that never enters fails the test, never hangs it.
stop_once_entered(sim, dev) = Threads.@spawn begin
    entered = timedwait(() -> dev.entered[], 10.0; pollint = 0.001) === :ok
    stop!(sim)
    entered
end

# Run `sim` with its logs dropped, and return what `run!` threw, or `nothing`. An
# interrupt it lets out would pass through every testset and end the file.
quiet_run!(sim; kw...) =
    last(Test.collect_test_logs(() -> try run!(sim; kw...); nothing catch err err end))

# Every diagnostic of kind `K` that `who`'s cell reported in the run, published or
# in the residue. The run keeps a whole log, `log_max = Inf` (§11.8).
reported_by(sim, who, K) =
    [d for records in ([writer_status(status, who) for status in status_series(sim).status],
                       filter(r -> r.who == who, termination(sim).residue))
       for record in records for d in record.recent if d isa K]

# How many log lines `kind` of `who` took, at the failure and from the residue.
warning_counts(logs, kind, who) = (count(l -> startswith(string(l.message), "$kind from $who: "), logs),
                           count(l -> startswith(string(l.message), "$kind from $who, past"), logs))

# Issue a stop against a paused run and wait for the run to leave `:running`
# (§12.1). A stop that fails to wake the pause is followed by a `resume!`, so
# the regression fails the assertion rather than hanging the suite.
function stop_while_paused(sim, request)
    request()
    ended = timedwait(() -> lifecycle(sim) !== :running, 10.0) === :ok
    ended || resume!(sim)
    ended
end

# Run a paused simulation and return whether it ended with no `resume!` (§12.1).
# A departure holds the stop word, so a watchdog's `stop!` would not free a run
# that ignores it. A `resume!` does, and `t_end` ends the run a step later.
function ends_while_paused!(sim)
    returned = Threads.Atomic{Bool}(false)
    watchdog = Threads.@spawn timedwait(() -> returned[], 10.0) === :ok || (resume!(sim); false)
    try
        run!(sim; t_end = 0.1)
    finally
        returned[] = true
    end
    fetch(watchdog)
end

# One `pause!`/`resume!` round, the flag read back through `paused` after each.
pause_round(sim) = (pause!(sim); was_paused = paused(sim); resume!(sim); (was_paused, paused(sim)))

# Is `task` parked in `waited_on`'s wait? Read under the lock, which a notify
# needs, so the answer holds while the caller keeps the lock.
parked_in(task, waited_on) =
    (lock(waited_on); try task.queue === waited_on.waitq finally unlock(waited_on) end)

# Throw the operator's interrupt, or `thrown`, into `task` once it is parked on
# `waited_on`, as Ctrl-C lands in a blocked wait (§12.4): `true` when thrown, `false` when
# the task never parked. The lock held across the check and the throw is what
# confines the throw to a parked task; no timing is involved. The check under
# it reads the queue directly, since a task's own condition takes a
# non-reentrant lock. The throw also reaches a masked park, which a real SIGINT
# never does, so a probe of one tests a path the operator cannot take.
function interrupt_parked(task, waited_on, thrown = InterruptException())
    timedwait(() -> parked_in(task, waited_on), 10.0) === :ok || return false
    lock(waited_on)
    try
        task.queue === waited_on.waitq || return false
        schedule(task, thrown; error = true)
    finally
        unlock(waited_on)
    end
    true
end

# The same throw into `task` parked in a join of the tail (§12.4), whose timer only
# Base's table of live handles names. The timer fires every 10 ms, so a throw that
# just misses the park is tried again.
function interrupt_joining(task)
    timedwait(10.0; pollint = 0.001) do
        timers = lock(() -> [h for h in keys(Base.uvhandles) if h isa Timer], Base.preserve_handle_lock)
        i = findfirst(timer -> parked_in(task, timer.cond), timers)
        i !== nothing && interrupt_parked(task, timers[i].cond)
    end === :ok
end

# A `Staller` under the root input `in`, its paced loop compiled by a short
# fast-paced run and then re-initialized, so a pacing test measures the wait and
# never the JIT (§10.7). Staging `in` afterwards arms the stall for step 1.
function warm_staller(devices...)
    sim = Simulation(fed(Staller(), "stall"); h_max = 1//100)
    init!(sim, set(u = (in = 0.0,)))
    run!(sim; t_end = 0.03, pace = 1.0e6)
    foreach(dev -> attach!(sim, dev, NoClaim()), devices)
    init!(sim, set(u = (in = 0.0,)))
    sim
end

# Wall seconds `run!` takes under the keywords given.
timed_run!(sim; kw...) = (start = time_ns(); run!(sim; kw...); (time_ns() - start) / 1.0e9)

# The `DebtReanchor`s the loop's own records carried across a run's retained boundaries.
loop_reanchors(sim) =
    [d for status in status_series(sim).status for d in writer_status(status, "loop").recent
     if d isa DebtReanchor]

# A pacer anchored at `t = 0` and at the wall time `τ₀`, with its cell. The tests that
# hold one give every wall time themselves, so no count of theirs rests on the clock.
# `τ₀` is no round number, so the deadlines round as a run's do.
const τ₀ = 1.0e5 + 1/3
function anchored_pacer(lead; p = 1.0)
    pacer = Pacer(lead)
    anchor!(pacer, 0.0, p, τ₀)
    pacer, DiagCell(EMPTY_DIAG)
end

# The starts among the first `n` of `Δt`-second steps whose deadline is waited for, where
# the loop is never late.
function waited_starts(lead, Δt, n; p = 1.0)
    pacer, cell = anchored_pacer(lead; p)
    [k for k in 0:n if book_deadline!(pacer, cell, Float64(k * Δt), τ₀) !== nothing]
end

# A stage that takes 1 ms or more of its thread at every call.
drag(u) = (Libc.systemsleep(0.001); u)

# The turns a task on the loop's own thread got while the loop ran, one a yield: the
# steps taken by then, and the wall time in nanoseconds, the call's own ahead of them. A
# rostered device is a `Pad`, not required, which shares no lock with the loop.
function turns_beside(sim; kw...)
    steps, times, done = Int[], [time_ns()], Ref(false)
    witness = @async while !done[]
        (@atomic sim.control.stopped) || (push!(steps, sim.model.steps); push!(times, time_ns()))
        yield()
    end
    run!(sim; kw...)
    done[] = true
    wait(witness)
    steps, times
end

begin_fine_timer() = ccall((:timeBeginPeriod, "winmm"), stdcall, UInt32, (UInt32,), 1)
end_fine_timer() = ccall((:timeEndPeriod, "winmm"), stdcall, UInt32, (UInt32,), 1)
# The requests for a timer of 1 ms that the process holds open. Windows alone counts them,
# and refuses to end one more than there are. Each is ended to count it, then made again.
function open_fine_timers()
    Sys.iswindows() || return 0
    held = 0
    while held < 100 && end_fine_timer() == 0     # bounded, should Windows never refuse
        held += 1
    end
    foreach(_ -> begin_fine_timer(), 1:held)
    held
end
# The power flags that the process controls on Windows, and those of them that are on.
function power_flags()
    flags = Ref((UInt32(1), UInt32(0), UInt32(0)))
    process = ccall((:GetCurrentProcess, "kernel32"), stdcall, Ptr{Cvoid}, ())
    ccall((:GetProcessInformation, "kernel32"), stdcall, Cint,
          (Ptr{Cvoid}, Cint, Ptr{Cvoid}, UInt32), process, 4, flags, 12)
    Int.(flags[][2:3])
end
function power_flags!(controlled, on)
    flags = Ref((UInt32(1), UInt32(controlled), UInt32(on)))
    process = ccall((:GetCurrentProcess, "kernel32"), stdcall, Ptr{Cvoid}, ())
    ccall((:SetProcessInformation, "kernel32"), stdcall, Cint,
          (Ptr{Cvoid}, Cint, Ptr{Cvoid}, UInt32), process, 4, flags, 12) != 0
end
const FINE_TIMERS_SEEN = Ref(0)
watch_fine_timers(u) = (FINE_TIMERS_SEEN[] = open_fine_timers(); u)   # a stage inside the run

# One round of the pacing knobs, each read back after its write.
knob_round(sim) = (pace!(sim, 2.0); margin!(sim, 0.01); (pace(sim), margin(sim)))

# --- the panel kit (§11.7, D-270; increment 53) ----------------------------------
# A two-level model whose ports resolve three ways: `ctl/e` to the root input
# `in`, `inner/g/e` through `inner`'s face to `gain_in`, and `inner/c/u` to
# `ctl`'s output across the wire.
panel_model() = Group((; inner = Group((; c = Pendulum(), g = Gain(2.0));
                                       input_wires = ("u" => "c/u", "e" => "g/e"),
                                       output_wires = ("c/θ" => "θ",)),
                         ctl = DiscreteAccumulator(1.0));
                      local_wires = ("ctl/u" => "inner/u",),
                      input_wires = ("in" => "ctl/e", "gain_in" => "inner/e"))

# One root input fanned out to two ports.
fanned_gains() = Group((; a = Gain(1.0), b = Gain(1.0)); input_wires = ("in" => ("a/e", "b/e"),))

# The incumbent's record off the latest snapshot once it reads `:done`, else
# `nothing`.
orphan_record(sim, view) =
    (record = incumbent_status(view, latest(sim)); orphaned(record) ? record : nothing)

# Several functions, since Julia 1.13 miscompiles one past 10,000 basic blocks
# (llvm/llvm-project#138208).
function test_devices()
    devices_waits_and_pauses()
    devices_paced_deadlines()
    devices_pacing_debt()
    devices_loop_yields()
    devices_live_pace()
    devices_windows_timer()
    devices_pacing_verbs()
    devices_departures()
    devices_failed_init()
    devices_interrupted_init()
    devices_abandoned_tasks()
    devices_spinning_loops()
    devices_residue()
    devices_interrupted_joins()
    devices_interrupted_unblocks()
    devices_shutdown_hooks()
    devices_contract_refusals()
    devices_detached_handles()
    devices_port_views()
end

function devices_waits_and_pauses()
    @testset "a device stages through its handle from its own task, and its stop! comes ahead of its departure (§11.6, §12.4)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        dev = OneShot(0.7)
        handle = attach!(sim, dev, Enumerated("a"))
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        run_to_device_stop!(sim)                         # ends by the device's stop
        @test dev.log[1:3] == [:init, :loop, :shutdown]
        # the sticky status, read off the handle
        @test !running(handle)
        # The body called `stop!` and then returned, and the first source stands.
        @test termination(sim).source === ControlRequestedStop("device 1 (OneShot)")
        # The staged batch was applied by a drain the stop did not beat, or still
        # pends in the cell — exactly one of the two, timing's choice — and init!
        # clears whatever pends with the trajectory it predates (§12.6).
        @test (signal(sim, "", :a) === 0.7) ⊻
              (staged_batch(handle.writer) !== nothing)
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        @test staged_batch(handle.writer) === nothing
    end

    @testset "wait_next_snapshot observes ordered boundaries and wakes on the stop (§12.3, §12.4)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        dev = Collector()
        attach!(sim, dev, Enumerated())          # the may-write-nothing degenerate: a pure reader
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        run!(sim; t_end = 1.0)
        @test dev.log == [:returned]             # exited through the woken wait, before the join
        @test !isempty(dev.seen)                 # at least one boundary observed in ten steps
        @test issorted([b for (_, b) in dev.seen])       # never a stale wake: newest-wins only
        @test issorted([t for (t, _) in dev.seen])
        # While stopped the wait returns at once instead of parking (§12.3's
        # predicate routes on the sticky status): re-read through the handle.
        snapshot = wait_next_snapshot(sim.data_plane.roster[1].handle)
        @test snapshot.counter == latest(sim).counter
    end

    @testset "a wait never returns a publication the device received from an earlier one (§12.3)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        handle = attach!(sim, Collector(), Enumerated())
        init!(sim, set(u = (a = 0.0, b = 0.0)))  # boundary zero, unseen by the handle
        control = sim.control
        @atomic control.stopped = false          # as inside a run, so a wait can park
        # The interleaving staged by hand: the next publication has stored
        # `latest` and waits for the lock to count it, when a wait ends on the
        # old count and reads the newer snapshot.
        before = latest(sim)
        lock(control.wake)
        publisher = Threads.@spawn publish!(sim)
        local received
        stored = false
        try
            stored = timedwait(() -> latest(sim) !== before, 10.0) === :ok
            received = wait_next_snapshot(handle)
        finally
            unlock(control.wake)
        end
        published = timedwait(() -> istaskdone(publisher), 10.0) === :ok
        @test stored && published
        @test received.counter == latest(sim).counter && received.boundary == before.boundary + 1
        # The next wait parks: the publication it would return has been received.
        waiter = Threads.@spawn wait_next_snapshot(handle)
        settled = timedwait(() -> istaskdone(waiter) || parked_in(waiter, control.wake), 10.0) === :ok
        @test settled && !istaskdone(waiter)
        publish!(sim)
        woken = timedwait(() -> istaskdone(waiter), 10.0) === :ok
        # The stop's wake, which also frees a waiter the publication missed,
        # returns the latest snapshot though the device has received it.
        @atomic control.stopped = true
        lock(() -> notify(control.wake), control.wake)
        @test woken && fetch(waiter).counter == latest(sim).counter &&
              fetch(waiter).boundary == before.boundary + 2
        @test wait_next_snapshot(handle).counter == latest(sim).counter
    end

    @testset "the writers' status takes no lock a device holds (§12.2, §12.3)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        attach!(sim, Collector(), Enumerated())
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        statuses = latest(sim).status.writers
        settled = false
        lock(sim.control.wake)
        try
            reader = Threads.@spawn Redstone._status!(statuses, sim)
            settled = timedwait(() -> istaskdone(reader), 10.0) === :ok
        finally
            unlock(sim.control.wake)
        end
        @test settled
    end

    @testset "a wait allocates nothing once the counter passes the boxed-Int cache (§12.3, D-537)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//1000)
        handle = attach!(sim, Pad("a"), Enumerated("a"); required = false)
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        run!(sim; t_end = 0.6)                   # 601 publications
        # Stopped, the wait returns at once, and it records a count past 511.
        wait_next_snapshot(handle)
        handle.last_seen = sim.control.counter - 1
        @test allocated_bytes(wait_next_snapshot, handle) == 0
        @test handle.last_seen == sim.control.counter == 601
    end

    @testset "the boundary ordinal rides in the snapshot (§12.3)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        init!(sim, set(u = (a = 0.0, b = 0.0)))  # boundary zero: ordinal 0
        run!(sim; t_end = 0.5)
        @test latest(sim).boundary == 5
        @test latest(sim).t ≈ 0.5
        @test series(sim, reads()).boundary[1] == 0

        # A second trajectory restarts the ordinal at boundary zero (D-230); the
        # §12.3 wait counter keeps counting across it, never re-armed.
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        @test latest(sim).boundary == 0
        run!(sim; t_end = 0.5)
        @test latest(sim).boundary == 5
        @test series(sim, reads()).boundary[1] == 0
        @test sim.control.counter == 12
    end

    @testset "stop! from any task ends the run at a step's end (§12.1, §12.4)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        attach!(sim, Pad("p"), Enumerated("a"); required = false)  # a rostered device keeps the loop yielding (§12.2)
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        stopper = Threads.@spawn (sleep(0.05); stop!(sim))
        run!(sim; t_end = 1.0e6)
        wait(stopper)
        @test sim.model.steps < 10^7             # truncated, and stopped is sticky:
        @test !running(sim.data_plane.roster[1].handle)
        # One channel, and the record names who spoke (§13.5, D-203): stop!(sim)
        # is calling code from any task, issuer :code.
        @test termination(sim).source === ControlRequestedStop(:code)
        # A fresh trajectory owes nothing to this stop: init! clears the word.
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        @test step!(sim; steps = 3) == 3
        @test sim.model.steps == 3
    end

    @testset "pause! from another task parks the loop at a step's start, and resume! lets it advance (§12.1)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        attach!(sim, Pad("p"), Enumerated("a"); required = false)  # a rostered device keeps the loop yielding (§12.2)
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        loop_task = current_task()               # a rostered device keeps the loop here (§11.1)
        observer = Threads.@spawn begin
            timedwait(() -> latest(sim).boundary > 0, 10.0)   # the run under way
            pause!(sim)
            # the step in flight completes, then the loop parks at the next one's start
            parked = timedwait(() -> parked_in(loop_task, sim.control.wake), 10.0) === :ok
            first_read = latest(sim)
            # the last publication is the boundary the loop is parked at
            consistent = first_read.boundary == sim.model.steps && first_read.t == sim.model.executor.clock.t
            state_read = (paused(sim), lifecycle(sim))
            second_read = latest(sim)
            still_parked = parked_in(loop_task, sim.control.wake)
            resume!(sim)
            advanced = timedwait(() -> latest(sim).boundary > second_read.boundary, 10.0) === :ok
            stop!(sim)
            (parked && still_parked, first_read.boundary, second_read.boundary, consistent, state_read,
             advanced)
        end
        run!(sim; t_end = 1.0e6)
        (parked, first_boundary, second_boundary, consistent, state_read, advanced) = fetch(observer)
        @test parked                             # parked in the pause block across both reads
        @test first_boundary > 0 && second_boundary == first_boundary
        @test consistent
        @test state_read == (true, :running)     # read, and set, while the run holds the freeze
        @test advanced
        @test termination(sim).source === ControlRequestedStop(:code)
        @test !paused(sim)
    end

    @testset "a stop issued while paused ends the run at that boundary, with no further step (§12.1, §12.4(2))" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        handle = attach!(sim, Pad("p"), Enumerated("a"); required = false)
        loop_task = current_task()               # a rostered device keeps the loop here (§11.1)
        for (request, issuer) in ((() -> stop!(sim), :code), (() -> stop!(handle), "device 1 (Pad)"))
            init!(sim, set(u = (a = 0.0, b = 0.0)))
            observer = Threads.@spawn begin
                timedwait(() -> latest(sim).boundary > 0, 10.0)   # the run under way
                pause!(sim)
                parked = timedwait(() -> parked_in(loop_task, sim.control.wake), 10.0) === :ok
                frozen = latest(sim).boundary
                (parked, frozen, stop_while_paused(sim, request))
            end
            run!(sim; t_end = 1.0e6)
            (parked, frozen, ended) = fetch(observer)
            @test parked && ended
            @test frozen > 0 && sim.model.steps == frozen && latest(sim).boundary == frozen
            @test termination(sim).source === ControlRequestedStop(issuer)
            @test !paused(sim)                   # the tail cleared the flag
        end
    end

    @testset "pause! before run! starts the run paused at its first step's start, and the tail clears the flag (§12.1)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        attach!(sim, Pad("p"), Enumerated("a"); required = false)
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        pause!(sim)
        loop_task = current_task()               # a rostered device keeps the loop here (§11.1)
        observer = Threads.@spawn begin
            parked = timedwait(() -> parked_in(loop_task, sim.control.wake), 10.0) === :ok
            (parked, latest(sim).boundary, stop_while_paused(sim, () -> stop!(sim)))
        end
        logs, _ = Test.collect_test_logs() do
            run!(sim; t_end = 1.0)               # ten steps, were the flag ignored
        end
        (parked, parked_at, ended) = fetch(observer)
        @test parked && parked_at == 0 && ended
        @test sim.model.steps == 0
        @test termination(sim).source === ControlRequestedStop(:code)
        @test !paused(sim)
        # No step's start drained the thread budget's warning where one device and
        # the loop are tight, so the run's-end sweep presents it (§12.2, §11.8).
        tight = threads_for_run() < 2
        @test count(l -> l.level ≥ Base.CoreLogging.Warn, logs) == Int(tight)
        @test count(d isa ThreadBudget for residue in termination(sim).residue
                    for d in residue.recent) == Int(tight)
        # No run start clears the flag, and the tail left none: the next
        # trajectory advances without a resume!.
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        @test step!(sim; steps = 3) == 3
    end

    @testset "step! blocks while paused until a resume! from another task, then advances in full (§12.1)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        pause!(sim)
        resumer = Threads.@spawn begin
            sleep(0.2)
            parked_at = latest(sim).boundary     # step! is parked at its first step's start
            resume!(sim)
            parked_at
        end
        @test step!(sim; steps = 5) == 5
        @test fetch(resumer) == 0
        @test sim.model.steps == 5 && !paused(sim)
        @test lifecycle(sim) === :initialized
    end

    @testset "an interrupt in the pause wait ends the run stopped at that boundary (§12.1, §12.4, D-268)" begin
        # Delivered through `schedule`, which the mask does not see: this
        # exercises the interrupt arm at a step's start. A real signal's delivery
        # into the pause is covered by the review's probe, not here.
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        attach!(sim, Pad("p"), Enumerated("a"); required = false)
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        pause!(sim)                              # the run parks at its first step's start
        loop_task = current_task()               # a rostered device keeps the loop here (§11.1)
        observer = Threads.@spawn begin
            sent = interrupt_parked(loop_task, sim.control.wake)
            sent || stop!(sim)                   # a regression fails below rather than hangs
            sent
        end
        logs, _ = Test.collect_test_logs() do
            run!(sim; t_end = 1.0e6)
        end
        @test fetch(observer)
        @test lifecycle(sim) === :stopped
        @test termination(sim).source === ControlRequestedStop(:interrupt)
        @test sim.model.steps == 0 && latest(sim).boundary == 0  # no step in flight
        @test !paused(sim)                       # the tail cleared the flag
        # No step's start drained the thread budget's warning where one device and
        # the loop are tight, so the run's-end sweep presents it (§12.2, §11.8).
        tight = threads_for_run() < 2
        @test count(l -> l.level ≥ Base.CoreLogging.Warn, logs) == Int(tight)
        @test count(d isa ThreadBudget for residue in termination(sim).residue
                    for d in residue.recent) == Int(tight)
    end

    @testset "an interrupt in the failed step's `_finish!` on the calling task keeps its StepError (§12.4, §13.4, D-268)" begin
        # The armed step waits at its gate until the observer holds `wake`, so
        # the throw's `_finish!` parks on it and the interrupt lands there.
        # Rostered, the failure is logged and `run!` returns; deviceless, rethrown.
        for rostered in (true, false)
            comp = GatedExploder()
            sim = Simulation(single(comp); h_max = 1//10)
            rostered && attach!(sim, TailProbe(), NoClaim())
            init!(sim)
            caller = current_task()
            wake = sim.control.wake
            observer = Threads.@spawn begin
                armed = timedwait(() -> comp.armed[], 10.0) === :ok
                lock(wake)
                try
                    put!(comp.go, nothing)       # always, so a regression fails rather than hangs
                    armed && interrupt_parked(caller, wake.lock.cond_wait)
                finally
                    unlock(wake)
                end
            end
            logs, thrown = Test.collect_test_logs() do
                try
                    run!(sim; t_end = 5.0)
                    nothing
                catch err
                    err
                end
            end
            @test fetch(observer)
            @test rostered ? thrown === nothing : thrown isa StepError{Exploded}
            @test lifecycle(sim) === :errored
            source = termination(sim).source
            @test source isa LoopError && source.exception isa StepError{Exploded}
            rostered || @test source isa LoopError && source.exception === thrown
            @test count(l -> l.level == Base.CoreLogging.Error, logs) == Int(rostered)
        end
    end

    @testset "a fault of the loop outside a step leaves the run `:stopped` at its last boundary, the fault on its record (§12.6, §13.6)" begin
        # Thrown into the pause block, where no step is open.
        sim = Simulation(feedback_model(); h_max = 1//10)
        init!(sim, set(u = (ref = 0.0,)))
        step!(sim; steps = 2)
        pause!(sim)
        caller = current_task()
        fault = ErrorException("stray")
        sender = Threads.@spawn begin
            sent = interrupt_parked(caller, sim.control.wake, fault)
            sent || stop!(sim)                   # a regression fails below rather than hangs
            sent
        end
        @test failure(() -> run!(sim; t_end = 5.0)) === fault
        @test fetch(sender)
        @test lifecycle(sim) === :stopped && sim.model.consistent
        @test sim.model.steps == 2 && checkpoint(sim).state.t == 0.2
        @test termination(sim).source isa LoopError && termination(sim).source.exception === fault
    end

    @testset "paused reads the flag in every lifecycle state, and the verbs refuse none (§12.1, D-268)" begin
        # `:running` is read, and both verbs issued, from another task above.
        sim = Simulation(fed(Exploder(), "arm"); h_max = 1//10)
        @test lifecycle(sim) === :built && pause_round(sim) == (true, false)
        init!(sim, set(u = (in = false,)))
        @test lifecycle(sim) === :initialized && pause_round(sim) == (true, false)
        step!(sim; steps = 1, t_end = 0.1)
        @test lifecycle(sim) === :stopped && pause_round(sim) == (true, false)
        init!(sim, set(u = (in = false,)))
        stage!(sim, "in" => true)                # armed: step 1 throws (§13.6)
        @test_throws StepError step!(sim; t_end = 5.0)
        @test lifecycle(sim) === :errored && pause_round(sim) == (true, false)
    end
end

function devices_paced_deadlines()
    @testset "paced and unpaced runs are bit-identical, whatever the lead (§10.7, D-573)" begin
        # 2 ms budgets at pace 5, five to a burst at the default lead
        runs = map(((;), (pace = 5,), (pace = 5, lead = 0))) do pacing
            sim = Simulation(feedback_model(); h_max = 1//100)
            init!(sim, set(u = (ref = 1.0,)))
            stage!(sim, "ref" => 2.0)            # a traced batch, so the traces carry one
            run!(sim; t_end = 0.2, pacing...)    # twenty steps
            sim
        end
        unpaced = first(runs)
        for paced in runs[2:end]
            @test latest(paced).status.pacer.pace == 5 && latest(paced).status.pacer.waits > 0
            @test same_trajectory(logged_cells(paced), logged_cells(unpaced))
            @test trace(paced).last_drain === trace(unpaced).last_drain === 0.19
            @test trace(paced).last_boundary === trace(unpaced).last_boundary === 0.2
            @test trace(paced).batches == trace(unpaced).batches
        end
    end

    @testset "the deadline law's long-run rate: every step after the anchor waits for its deadline (§10.7)" begin
        sim = warm_staller()
        elapsed = timed_run!(sim; t_end = 0.05, pace = 0.5)   # five steps, 20 ms apiece
        record = latest(sim).status.pacer
        @test elapsed ≥ 4 * 0.01 / 0.5           # the first step has no wait (D-269)
        # A hiccup turns a wait into an overrun, and one past a budget makes
        # the next step a repayment, neither a wait nor an overrun (D-269).
        # Without an overrun, every step after the anchor waits.
        @test record.waits == 4 || record.overruns > 0
        @test record.waits + record.overruns ≤ 4 && record.waited > 0
        @test record.pace == 0.5
    end

    @testset "pace = Inf is pacer-off: no deadline, no debt, no warning however long a step stalls (§10.7)" begin
        sim = warm_staller()
        stage!(sim, "in" => 0.15)                # past the 100 ms that a paced run repays
        run!(sim; t_end = 0.1)
        @test all(status.pacer === PacerStatus(nothing) for status in status_series(sim).status)
        @test latest(sim).status.pacer.pace == Inf
        @test isempty(loop_reanchors(sim))
        @test writer_status(latest(sim), "loop").totals.reanchor == 0
    end

    @testset "a paced loop waits once its lead has passed on the schedule since the burst opened (§10.7, D-573)" begin
        # A burst is the lead rounded up to whole steps, and the first step's
        # deadline is the anchor.
        @test waited_starts(0.01, 1//1000, 40) == 10:10:40
        @test waited_starts(0.01, 3//1000, 40) == 4:4:40
        @test waited_starts(0.01, 1//200, 40) == 2:2:40
        @test waited_starts(0.01, 1//100, 40) == waited_starts(0.01, 1//50, 40) == 1:40
        @test waited_starts(0.0, 1//1000, 40) == 1:40
        # The lead is wall time, so at pace 2 a burst spans twice the simulated time.
        @test waited_starts(0.01, 1//1000, 40; p = 2.0) == 20:20:40
    end

    @testset "a burst opens at the deadline last waited for or missed, and at an anchor (§10.7, D-573)" begin
        waited(pacer, cell, ks) = [k for k in ks if book_deadline!(pacer, cell, k / 1000, τ₀) !== nothing]
        (pacer, cell) = anchored_pacer(0.01)
        @test book_deadline!(pacer, cell, 0.004, τ₀ + 0.005) === nothing   # late by 1 ms
        @test pacer.overruns == 1
        @test waited(pacer, cell, 5:30) == [14, 24]
        (pacer, cell) = anchored_pacer(0.01)
        @test isempty(waited(pacer, cell, 1:4))
        reanchor!(pacer, 0.005, 1.0, τ₀ + 0.001)
        @test waited(pacer, cell, 5:30) == [15, 25]
        @test book_deadline!(pacer, cell, 0.035, τ₀) ≈ τ₀ + 0.001 + 0.03   # the deadline itself
    end

    @testset "run! takes the lead, 10 ms by default, and a margin of 4 ms (§10.7, D-573, D-576)" begin
        sim = warm_staller()
        records = map(((;), (lead = 0,))) do lead
            init!(sim, set(u = (in = 0.0,)))
            run!(sim; t_end = 0.5, pace = 10, lead...)   # fifty steps of 1 ms
            latest(sim).status.pacer
        end
        @test margin(sim) == 0.004               # the default of `run!`, which overwrites `Control`'s
        # A hiccup turns a wait into an overrun. The last boundary ends the run ahead of a wait.
        @test records[1].waits ≤ 4               # whatever the machine does
        @test records[1].waits == 4 || records[1].overruns > 0
        @test records[2].waits == 49 || records[2].overruns > 0
    end

    @testset "a sleep that ends past the deadline is an oversleep, and no debt (§10.7, D-588)" begin
        pacer, _ = anchored_pacer(0.0)
        book_wake!(pacer, τ₀, τ₀ - 0.001)            # the spin covers the rest
        book_wake!(pacer, τ₀, τ₀)
        @test pacer.oversleeps == 0 && pacer.overslept == 0
        book_wake!(pacer, τ₀, nextfloat(τ₀))         # no threshold
        book_wake!(pacer, τ₀, τ₀ + 0.002)
        book_wake!(pacer, τ₀, τ₀ + 0.003)
        @test pacer.debt == 0 && pacer.overruns == 0
        reanchor!(pacer, 0.0, 1.0, τ₀)               # which keeps both totals
        @test pacer.oversleeps == 3
        @test pacer.overslept ≈ 0.005 atol = 1e-9
        status = PacerStatus(pacer)
        @test status.oversleeps == 3 && status.overslept == pacer.overslept
    end

    @testset "a wait books its sleep against the deadline, and one that is all spin has none (§10.7, D-588)" begin
        sim = warm_staller()
        records = map((0, 0.08, Inf)) do margin
            init!(sim, set(u = (in = 0.0,)))
            run!(sim; t_end = 0.03, pace = 0.1, margin)   # three steps, 100 ms apiece
            latest(sim).status.pacer
        end
        @test all(record.waits > 0 for record in records)
        # `sleep` never ends early, so with no margin each one ends past the deadline.
        @test records[1].oversleeps == records[1].waits
        @test 0 < records[1].overslept < records[1].waited
        # The margin covers what `sleep` overshoots, unless every wait stalls for 80 ms.
        @test records[2].oversleeps < records[2].waits
        @test records[3].oversleeps == 0 && records[3].overslept == 0
    end
end

function devices_pacing_debt()
    @testset "an overrun leaves debt that later steps repay (§10.7)" begin
        (pacer, cell) = anchored_pacer(0.01)
        h = 0.02
        book_deadline!(pacer, cell, h, τ₀ + 3h)      # step 1 took 3h against an h budget
        @test pacer.overruns == 1 && pacer.debt ≈ 2h
        book_deadline!(pacer, cell, 2h, τ₀ + 3h)     # a quiet step repays one budget
        @test pacer.overruns == 1 && pacer.debt ≈ h && pacer.peak_debt ≈ 2h
        book_deadline!(pacer, cell, 3h, τ₀ + 5h)     # the debt grows again: another overrun
        @test pacer.overruns == 2 && pacer.debt ≈ 2h
        @test book_deadline!(pacer, cell, 6h, τ₀ + 5h) ≈ τ₀ + 6h   # repaid whole, and ahead
        @test pacer.debt == 0 && pacer.peak_debt ≈ 2h
        @test pacer.reanchors == 0 && pacer.forgiven == 0
        @test isempty(_take!(cell).ring)
    end

    @testset "a step's start ahead of its deadline clears the debt, in mid-burst too (§10.7)" begin
        (pacer, cell) = anchored_pacer(0.01)
        book_deadline!(pacer, cell, 0.001, τ₀ + 0.0015)
        @test pacer.debt ≈ 0.0005
        @test book_deadline!(pacer, cell, 0.002, τ₀ + 0.0018) === nothing
        @test pacer.debt == 0 && pacer.overruns == 1
    end

    @testset "a run that starts past `t = 0` is anchored where it starts, so its first step never waits (§10.7, D-269)" begin
        sim = warm_staller()
        step!(sim; steps = 3)
        run!(sim; t_end = 0.05, pace = 1)
        history = status_series(sim)
        @test history.status[findfirst(==(4), history.boundary)].pacer.waits == 0
    end

    @testset "debt past 100 ms of wall time is forgiven by a re-anchor and a warning, whatever the step and the pace (§10.7, §11.8, D-574)" begin
        for h in (0.001, 0.02, 1.0), p in (1.0, 4.0)
            (pacer, cell) = anchored_pacer(0.01; p)
            book_deadline!(pacer, cell, h, τ₀ + h / p + 0.099)
            @test pacer.reanchors == 0 && pacer.debt ≈ 0.099 && isempty(_take!(cell).ring)
            now = τ₀ + 2h / p + 0.101
            @test book_deadline!(pacer, cell, 2h, now) === nothing
            @test pacer.reanchors == 1 && pacer.forgiven ≈ 0.101 && pacer.debt == 0
            @test pacer.pace == p && pacer.t_anchor == 2h && pacer.τ_anchor == now   # the anchor moved to now
            warning = only(_take!(cell).ring)
            @test warning isa DebtReanchor && warning.forgiven == pacer.forgiven
            @test warning.t == 2h && warning.τ == now    # the step's start that saw it
            book_deadline!(pacer, cell, 3h, now)         # the next one counts from the new anchor
            @test pacer.reanchors == 1 && pacer.overruns == 2 && pacer.debt == 0
        end
    end
end

function devices_loop_yields()
    @testset "with devices the loop yields at its first step's start, and then 1 ms after its last yield (§12.2, D-575)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        attach!(sim, Pad("p"), NoClaim(); required = false)
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        (steps, times) = turns_beside(sim; t_end = 2000.0)    # 20 000 steps of well under 1 ms
        @test first(steps) == 0 && length(steps) > 1
        @test all(≥(1_000_000), diff(times[2:end]))
        # Each step takes over 1 ms, so each start yields.
        slow = Simulation(fed(Fn{Float64}(drag)); h_max = 1//10)
        attach!(slow, Pad("p"), NoClaim(); required = false)
        init!(slow, set(u = (in = 0.0,)))
        @test first(turns_beside(slow; t_end = 1.0)) == 0:9
    end

    @testset "with devices each wait gives them a turn, by its sleep or by a yield where it is all spin (§12.2, D-575)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//1000)
        attach!(sim, Pad("p"), NoClaim(); required = false)
        # At `margin = Inf` every wait is all spin, and at `margin = 0` every wait sleeps.
        # Past the first burst the interval alone passes over the starts that wait, since
        # each comes microseconds after a yield.
        for pacing in ((lead = 0, margin = Inf), (;), (margin = 0,))
            init!(sim, set(u = (a = 0.0, b = 0.0)))
            (steps, _) = turns_beside(sim; t_end = 0.1, pace = 1, pacing...)
            history = status_series(sim)
            waits = [status.pacer.waits for status in history.status]
            waited = [history.boundary[i] for i in 1:length(waits)-1 if waits[i+1] > waits[i]]
            # A late loop misses its deadlines and waits less, down to no start at all.
            @test !isempty(waited) || last(history.status).pacer.overruns > 0
            @test issubset(waited, steps)
        end
    end

    @testset "without devices the loop yields 10 ms after its last yield, its start included (§12.2, D-535)" begin
        sim = Simulation(fed(Fn{Float64}(drag)); h_max = 1//10)
        # 40 steps of over 1 ms, then 2, which end before the interval has passed.
        for t_end in (4.0, 0.2)
            init!(sim, set(u = (in = 0.0,)))
            (steps, times) = turns_beside(sim; t_end)
            @test all(≥(10_000_000), diff(times))
            t_end == 4.0 && @test !isempty(steps)
        end
        # A wait that is all spin yields no more often.
        spinning = Simulation(two_root_inputs(); h_max = 1//1000)
        init!(spinning, set(u = (a = 0.0, b = 0.0)))
        (_, times) = turns_beside(spinning; t_end = 0.05, pace = 1, lead = 0, margin = Inf)
        @test all(≥(10_000_000), diff(times))
    end
end

function devices_live_pace()
    @testset "a forgiven debt's warning reaches the loop's record (§10.7, §11.8)" begin
        sim = warm_staller()
        stage!(sim, "in" => 0.15)                # step 1 stalls 150 ms against a 10 ms budget
        run!(sim; t_end = 0.1, pace = 1)
        record = latest(sim).status.pacer
        # A later stall on the machine may add a re-anchor, so the count is a
        # floor here; the hand-driven test above pins it.
        warning = first(loop_reanchors(sim))
        @test writer_status(latest(sim), "loop").totals.reanchor ≥ 1
        @test warning.forgiven > 0.1 && warning.t == 0.01   # the step's start that saw it
        @test record.reanchors ≥ 1 && record.forgiven ≥ warning.forgiven
        @test record.waits > 0                   # the remaining steps wait normally
    end

    @testset "a live pace! re-anchors and applies forward (§10.7, §12.1)" begin
        sim = warm_staller(TailProbe())         # the loop yields every 1 ms and in every wait (§12.2, D-575)
        task = Threads.@spawn run!(sim; t_end = 1.0e6, pace = 1)
        started = timedwait(() -> latest(sim).boundary ≥ 2, 10.0; pollint = 0.001) === :ok
        pace!(sim, 100)
        landed = timedwait(() -> latest(sim).status.pacer.pace == 100, 10.0; pollint = 0.001) === :ok
        stop!(sim)
        wait(task)
        @test started && landed
        @test latest(sim).status.pacer.reanchors ≥ 1
        @test pace(sim) == 100 && latest(sim).status.pacer.pace == 100
        @test termination(sim).source === ControlRequestedStop(:code)
    end

    @testset "a live switch to pace = Inf re-anchors and clears the debt (§10.7, D-269)" begin
        sim = warm_staller(TailProbe())         # the loop yields every 1 ms and in every wait (§12.2, D-575)
        # Past the switch the loop free-runs until the stop below, so the test
        # task's timing sets the run's length, and a thinned log would drop the
        # two boundaries read below (§11.2).
        init!(sim, set(u = (in = 0.0,)); log_max = Inf)
        task = Threads.@spawn run!(sim; t_end = 1.0e6, pace = 1)
        started = timedwait(() -> lifecycle(sim) === :running &&   # anchored at pace 1
                                  latest(sim).status.pacer.pace == 1, 10.0; pollint = 0.001) === :ok
        pace!(sim, Inf)
        landed = timedwait(() -> latest(sim).status.pacer.pace == Inf, 10.0; pollint = 0.001) === :ok
        stop!(sim)
        wait(task)
        history = status_series(sim)
        i = findfirst(k -> history.boundary[k] > 0 && history.status[k].pacer.pace == Inf,
                      eachindex(history.boundary))
        (before, after) = (history.status[i-1].pacer, history.status[i].pacer)
        @test started && landed
        @test history.boundary[i] == history.boundary[i-1] + 1 && before.pace == 1
        @test after.debt == 0
        @test after.reanchors == before.reanchors + 1
        @test after.forgiven == before.forgiven + before.debt   # the cleared debt, counted
    end

    # The switch with debt outstanding, which the spawned run above cannot time.
    @testset "the switch to pace = Inf forgives outstanding debt, counted (§10.7, D-269)" begin
        (pacer, cell) = anchored_pacer(0.01)
        control, h = Control(5.0), 0.02
        book_deadline!(pacer, cell, h, τ₀ + 3h)       # step 1 took 3h against an h budget
        @test pacer.overruns == 1 && pacer.debt ≈ 2h && pacer.forgiven == 0
        @atomic control.pace = Inf
        wait_deadline!(control, pacer, cell, 2h, false)
        @test pacer.pace == Inf && pacer.debt == 0
        @test pacer.reanchors == 1 && pacer.forgiven == pacer.peak_debt
        @test pacer.overruns == 1 && pacer.waits == 0
        wait_deadline!(control, pacer, cell, 3h, false)      # pacer-off: nothing moves
        @test pacer.reanchors == 1 && pacer.debt == 0
        @test isempty(_take!(cell).ring)              # a deliberate re-anchor warns nothing
    end

    @testset "un-pause re-anchors and clears the debt (§10.7, §12.1)" begin
        sim = warm_staller(TailProbe())
        task = Threads.@spawn run!(sim; t_end = 1.0e6, pace = 1)
        started = timedwait(() -> latest(sim).boundary ≥ 2, 10.0; pollint = 0.001) === :ok
        pause!(sim)
        parked = timedwait(() -> parked_in(task, sim.control.wake), 10.0; pollint = 0.001) === :ok
        before = latest(sim)                     # the boundary the loop is parked at
        resume!(sim)
        advanced = timedwait(() -> latest(sim).boundary > before.boundary, 10.0; pollint = 0.001) === :ok
        stop!(sim)
        wait(task)
        history = status_series(sim)
        after = history.status[findfirst(==(before.boundary + 1), history.boundary)]
        @test started && parked && advanced
        @test after.pacer.reanchors == before.status.pacer.reanchors + 1
        @test after.pacer.debt == 0
    end

    @testset "a stop issued during a wait lands at the next step's end (§12.1, D-269)" begin
        sim = warm_staller(TailProbe())
        task = Threads.@spawn run!(sim; t_end = 1.0e6, pace = 0.01)  # 1 s budgets
        started = timedwait(() -> latest(sim).boundary ≥ 1, 10.0; pollint = 0.001) === :ok
        seen = latest(sim).boundary
        stop!(sim)
        wait(task)
        @test started
        @test lifecycle(sim) === :stopped
        @test termination(sim).source === ControlRequestedStop(:code)
        @test latest(sim).boundary ≤ seen + 1       # at most the step the wait held
    end

    @testset "margin tunes the wait, never the arithmetic (§10.7, §12.1)" begin
        sim = warm_staller()
        logs = map((Inf, 0.0)) do seconds           # pure spin, then pure sleep
            init!(sim, set(u = (in = 0.0,)))
            @test timed_run!(sim; t_end = 0.05, pace = 1, margin = seconds) ≥ 4 * 0.01
            @test margin(sim) == seconds
            logged_cells(sim)
        end
        @test same_trajectory(logs[1], logs[2])

        # retuned mid-run: legal, and no re-anchor
        attach!(sim, TailProbe(), NoClaim())
        init!(sim, set(u = (in = 0.0,)))
        task = Threads.@spawn run!(sim; t_end = 1.0e6, pace = 1)
        started = timedwait(() -> latest(sim).boundary ≥ 2, 10.0; pollint = 0.001) === :ok
        margin!(sim, 0.0)
        boundary = latest(sim).boundary
        advanced = timedwait(() -> latest(sim).boundary ≥ boundary + 2, 10.0; pollint = 0.001) === :ok
        margin!(sim, Inf)
        stop!(sim)
        wait(task)
        @test started && advanced
        @test margin(sim) == Inf
        # A stall on the machine past 100 ms re-anchors with its warning,
        # so the count is held against the loop's own and never against zero.
        snapshot = latest(sim)
        @test snapshot.status.pacer.reanchors == writer_status(snapshot, "loop").totals.reanchor
    end
end

function devices_windows_timer()
    @testset "on Windows a run holds one request for a timer of 1 ms, and releases it on every way out (§10.7, D-586)" begin
        # A request of the test's own, so that a release too many shows. Elsewhere none is made.
        Sys.iswindows() && begin_fine_timer()
        before, held = open_fine_timers(), Int(Sys.iswindows())
        sim = Simulation(fed(Fn{Float64}(watch_fine_timers)); h_max = 1//10)
        for (advance!, expected) in ((() -> run!(sim; t_end = 0.2), held),
                                     (() -> run!(sim; t_end = 0.2, pace = 10), held),
                                     (() -> step!(sim; steps = 2), 0))   # `step!` never waits
            init!(sim, set(u = (in = 0.0,)))
            FINE_TIMERS_SEEN[] = -1
            advance!()
            @test FINE_TIMERS_SEEN[] == before + expected
            @test open_fine_timers() == before
        end
        failing = Simulation(fed(Exploder(), "arm"); h_max = 1//10)
        init!(failing, set(u = (in = true,)))
        @test_throws StepError run!(failing; t_end = 0.2)
        @test open_fine_timers() == before
        sigint_raising() do
            interrupted = Simulation(single(SelfInterrupter(0.12)); h_max = 1//10)
            init!(interrupted)
            run!(interrupted; t_end = 5.0)
            @test termination(interrupted).source === ControlRequestedStop(:interrupt)
            @test open_fine_timers() == before
        end
        Sys.iswindows() && end_fine_timer()
    end

    # Windows 11 brought the flag in with its first build.
    Sys.iswindows() && Sys.windows_version() >= v"10.0.22000" &&
    @testset "a run has Windows honour its timer with the window hidden, and keeps the process's other power flag (§10.7, D-586)" begin
        found = power_flags()
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        # Flag 4 ignores requests for a timer, and flag 1 slows the process down.
        for (set_before, after) in (((0, 0), (4, 0)), ((4, 4), (4, 0)), ((1, 0), (5, 0)), ((1, 1), (5, 1)))
            @test power_flags!(set_before...)
            init!(sim, set(u = (a = 0.0, b = 0.0)))
            run!(sim; t_end = 0.1)
            @test power_flags() == after
        end
        power_flags!(found...)
    end

    @testset "a timer of 1 ms that Windows refuses or can ignore is warned of (§10.7, D-586)" begin
        @test_logs _warn_coarse_timer(true, true)
        @test_logs (:warn, r"refused a timer of 1 ms") _warn_coarse_timer(false, true)
        @test_logs (:warn, r"refused a timer of 1 ms") _warn_coarse_timer(false, false)
        @test_logs (:warn, r"while the window is minimized") _warn_coarse_timer(true, false)
    end
end

function devices_pacing_verbs()
    @testset "step! never waits, whatever pace the control plane holds (§12.6, D-269)" begin
        sim = warm_staller()
        pace!(sim, 1.0e-3)                       # a 10 s budget, were step! paced
        @test step!(sim; steps = 3) == 3
        @test pace(sim) == 1.0e-3
        @test all(status.pacer === PacerStatus(nothing) for status in status_series(sim).status)
    end

    @testset "the pacing keywords and verbs validate, and every lifecycle state admits the verbs (§12.1, D-269, D-573)" begin
        sim = Simulation(fed(Exploder(), "arm"); h_max = 1//10)
        @test (pace(sim), margin(sim)) == (Inf, 0.004)   # the control plane's defaults
        @test lifecycle(sim) === :built && knob_round(sim) == (2.0, 0.01)
        init!(sim, set(u = (in = false,)))
        @test lifecycle(sim) === :initialized && knob_round(sim) == (2.0, 0.01)
        step!(sim; steps = 2)
        refusals = Any[(:pace, p) for p in (0, -1, NaN, "1", big"1e-400")]
        push!(refusals, (:margin, -1))
        append!(refusals, (:lead, value) for value in (-1, Inf, NaN, big(10.0)^400, "1"))
        verbs = (pace = (:pace!, pace!), margin = (:margin!, margin!))   # `lead` has none
        for (argument, value) in refusals
            calls = Any[(:run!, () -> run!(sim; t_end = 0.2, argument => value))]
            haskey(verbs, argument) &&
                push!(calls, (first(verbs[argument]), () -> last(verbs[argument])(sim, value)))
            for (call, attempt) in calls
                d = carried(@test_throws DiagnosticError{ArgumentInvalid} attempt())
                @test d.call === call && d.reason === :range
                @test d.argument === argument && isequal(d.value, value)
            end
        end
        @test (pace(sim), margin(sim)) == (2.0, 0.01)    # every refusal precedes the write
        @test lifecycle(sim) === :initialized
        @test pace!(sim, Inf) === nothing && margin!(sim, Inf) === nothing   # Inf admitted by both
        step!(sim; steps = 1, t_end = 0.1)
        @test lifecycle(sim) === :stopped && knob_round(sim) == (2.0, 0.01)
        init!(sim, set(u = (in = false,)))
        stage!(sim, "in" => true)                # armed: step 1 throws (§13.6)
        @test_throws StepError step!(sim; t_end = 5.0)
        @test lifecycle(sim) === :errored && knob_round(sim) == (2.0, 0.01)
    end
end

function devices_departures()
    @testset "a crash is caught, shutdown! runs, the run continues, claims persist (§12.4(6))" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        dev = Crasher()
        attach!(sim, dev, Enumerated("a"); required = false)
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        logs, _ = Test.collect_test_logs() do
            run!(sim; t_end = 0.5)
        end
        @test sim.model.steps == 5               # the run reached t_end regardless
        @test dev.log == [:loop, :shutdown]      # the bracket held on the crash path
        @test crash_accounted(sim, logs, "device 1 (Crasher)")
        # Death is not detach: the claim stands, and the harness cannot take the face.
        stage!(sim, "a" => 9.0)
        entry = only((@atomic harness(sim).diag.batch).ring)
        @test entry isa ClaimedFaceEntry && entry.incumbent == "device 1 (Crasher)"
    end

    @testset "a required device that returns stops the run, and any other leaves it running (§11.6, §12.4(6))" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        dev = Pad("p")
        attach!(sim, dev, Enumerated("a"))       # required by default
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        run_to_device_stop!(sim)
        @test lifecycle(sim) === :stopped
        @test termination(sim).source === DeviceDeparted("device 1 (Pad)", :returned)
        detach!(sim, dev)
        attach!(sim, dev, Enumerated("a"); required = false)
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        run!(sim; t_end = 0.5)
        @test sim.model.steps == 5 && termination(sim).source === EndTimeReached()
    end

    @testset "a required device that leaves ends a paused run at that boundary (§12.1, §12.4(6))" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        attach!(sim, Pad("p"), Enumerated("a"))
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        pause!(sim)
        @test ends_while_paused!(sim)
        @test sim.model.steps == 0 && !paused(sim)
        @test termination(sim).source === DeviceDeparted("device 1 (Pad)", :returned)
    end

    @testset "run! drops a stop! issued before it, and an interrupt keeps one already pending (§12.1, §12.4)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        stop!(sim)
        @test _interrupt_source(sim, String[]) === ControlRequestedStop(:code)
        run!(sim; t_end = 0.3)
        @test sim.model.steps == 3 && termination(sim).source === EndTimeReached()
    end

    @testset "a required device that crashes stops the run (§12.4(6))" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        attach!(sim, Crasher(), Enumerated("a"))
        init!(sim, set(u = (a = 0.0, b = 0.0)); log_max = Inf)
        logs, _ = Test.collect_test_logs() do
            run_to_device_stop!(sim)
        end
        @test termination(sim).source === DeviceDeparted("device 1 (Crasher)", :crashed)
        @test only(reported_by(sim, "device 1 (Crasher)", DeviceCrash)).required
        @test crash_accounted(sim, logs, "device 1 (Crasher)")
    end

    @testset "a mid-run crash and a failed shutdown! are published, and logged as they happen (§11.8, §12.4, D-567)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        who = "device 1 (CrashingUnsafe)"
        attach!(sim, CrashingUnsafe(), Enumerated(); required = false)
        init!(sim, set(u = (a = 0.0, b = 0.0)); log_max = Inf)
        # The run ends once a snapshot carries both, so neither is in the residue.
        observer = Threads.@spawn begin
            published = timedwait(10.0; pollint = 0.001) do
                snapshot = latest(sim)
                totals = writer_status(snapshot, who).totals
                totals.crash == 1 && totals.hook_failure == 1
            end
            stop!(sim)
            published === :ok
        end
        logs, _ = Test.collect_test_logs(() -> run!(sim; t_end = 1.0e9))
        @test fetch(observer)
        @test only(reported_by(sim, who, DeviceCrash)).cause == ErrorException("lost link")
        failure = only(reported_by(sim, who, DeviceHookFailure))
        @test failure.hook === :shutdown! && failure.cause == ErrorException("the motor did not disarm")
        @test isempty(termination(sim).residue)
        @test warning_counts(logs, "DeviceCrash", who) == (1, 0)
        @test warning_counts(logs, "DeviceHookFailure", who) == (1, 0)
        # each with its backtrace, the cause first
        lines = filter(l -> occursin(who, string(l.message)), logs)
        @test [first(l.kwargs[:exception]).msg for l in lines] == ["lost link", "the motor did not disarm"]
        @test all(l -> !isempty(last(l.kwargs[:exception])), lines)
    end

    @testset "a wrapper logs a crash after shutdown! and the stop it requests (§12.4, D-567)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        who = "device 1 (Crasher)"
        dev = Crasher()
        attach!(sim, dev, Enumerated())
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        seen = []                                # what held as the wrapper logged
        backend = CallingBackend() do text
            startswith(text, "DeviceCrash from $who: ") &&
                push!(seen, (copy(dev.log), (@atomic sim.control.stop_source) !== nothing ||
                                            @atomic sim.control.stopped))
        end
        Base.CoreLogging.with_logger(() -> run_to_device_stop!(sim), backend)
        @test seen == [([:loop, :shutdown], true)]
        @test termination(sim).source === DeviceDeparted(who, :crashed)
    end

    @testset "a run's stop clears a departure from the stop word and lets none in after it (§12.1, §12.4, D-570)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        handle = attach!(sim, Pad("p"), Enumerated())
        control, departure = sim.control, DeviceDeparted("device 1 (Pad)", :returned)
        @atomic control.stopped = false          # as inside a run
        _request_departure!(handle, :returned)
        @test (@atomic control.stop_source) === departure
        _finish!(sim)
        @test (@atomic control.stop_source) === nothing
        _request_departure!(handle, :returned)
        @test (@atomic control.stop_source) === nothing
        stop!(sim)
        _finish!(sim)                            # an interrupted tail repeats it
        @test (@atomic control.stop_source) === ControlRequestedStop(:code)
    end

    @testset "a departure and the run's stop wait for each other, and none stays in the word (§12.1, §12.4, D-570)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        handle = attach!(sim, Pad("p"), Enumerated())
        control, departure = sim.control, DeviceDeparted("device 1 (Pad)", :returned)
        wake = control.wake
        # The departure parks on the lock and finds the run stopped.
        @atomic control.stopped = false
        lock(wake)
        leaver = Threads.@spawn _request_departure!(handle, :returned)
        leaver_parked = timedwait(() -> parked_in(leaver, wake.lock.cond_wait), 10.0) === :ok
        @atomic control.stopped = true
        unlock(wake)
        wait(leaver)
        @test leaver_parked && (@atomic control.stop_source) === nothing
        # The stop parks on it, and clears the departure written meanwhile.
        @atomic control.stopped = false
        lock(wake)
        finisher = Threads.@spawn _finish!(sim)
        finisher_parked = timedwait(() -> parked_in(finisher, wake.lock.cond_wait), 10.0) === :ok
        _request_departure!(handle, :returned)
        written = @atomic control.stop_source
        unlock(wake)
        wait(finisher)
        @test finisher_parked && written === departure
        @test (@atomic control.stop_source) === nothing
    end

    @testset "the run's last take waits for a report under way, and a later one is only logged (§11.8, D-567)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        attach!(sim, Pad("p"), Enumerated("a"))
        entry = only(sim.data_plane.roster)
        crash = (DeviceCrash(ErrorException("x"), false), [])
        wake, last_take, to_log = sim.control.wake, Ref(false), []
        # The report parks on the lock the run's end holds, and finds the flag set.
        lock(wake)
        reporter = Threads.@spawn _report_failure!(to_log, entry, crash, last_take)
        parked = timedwait(() -> parked_in(reporter, wake.lock.cond_wait), 10.0) === :ok
        last_take[] = true
        unlock(wake)
        wait(reporter)
        @test parked
        @test (@atomic entry.handle.writer.diag.batch) === EMPTY_DIAG
        @test only(to_log) === crash
    end

    @testset "the run's end waits for a report under way before its last take (§11.8, D-567)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10, join_timeout = 0.2)
        dev = LastReporter(sim)
        attach!(sim, dev, Enumerated())
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        @test quiet_run!(sim; t_end = 0.3) === nothing
        @test dev.parked
        kinds = Set(typeof(d) for r in termination(sim).residue for d in r.recent)
        @test kinds == Set([DeviceJoinTimeout, DeviceCrash])
    end

    @testset "a failure after an abandoned join is logged, and the next run does not count it (§11.8, §12.4, D-567)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10, join_timeout = 0.2)
        who = "device 1 (LateUnsafe)"
        dev = LateUnsafe()
        attach!(sim, dev, Enumerated())
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        logger = Test.TestLogger()               # held, since the task logs here after the run
        Base.CoreLogging.with_logger(() -> run!(sim; t_end = 0.3), logger)
        @test only(only(termination(sim).residue).recent) isa DeviceJoinTimeout
        @test timedwait(() -> dev.task !== nothing, 10.0) === :ok
        put!(dev.release, 1)
        @test timedwait(() -> istaskdone(dev.task), 10.0) === :ok
        @test warning_counts(logger.logs, "DeviceCrash", who) == (1, 0)
        @test warning_counts(logger.logs, "DeviceHookFailure", who) == (1, 0)
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        step!(sim)
        @test sum(writer_status(latest(sim), who).totals) == 0
    end

    @testset "a shutdown! that fails in the tail is in the residue, which alone logs it (§12.4, D-567)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        who = "device 1 (TailUnsafe)"
        attach!(sim, TailUnsafe(), Enumerated())
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        logs, _ = Test.collect_test_logs(() -> run!(sim; t_end = 0.3))
        failure = only(only(r for r in termination(sim).residue if r.who == who).recent)
        @test failure isa DeviceHookFailure && failure.hook === :shutdown!
        @test warning_counts(logs, "DeviceHookFailure", who) == (0, 1)
    end

    @testset "a shutdown! that fails in the tail keeps its cause behind a full ring (§11.8, D-568)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        who = "device 1 (FloodedUnsafe)"
        attach!(sim, FloodedUnsafe(), Enumerated())
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        logs, _ = Test.collect_test_logs(() -> run!(sim; t_end = 0.3))
        record = only(r for r in termination(sim).residue if r.who == who)
        @test last(record.recent).cause == ErrorException("the motor did not disarm")
        @test record.suppressed.malformed == sum(record.suppressed) == 4
        @test warning_counts(logs, "DeviceHookFailure", who) == (0, 1)
    end

    @testset "a shutdown! that an interrupt cuts is reported with the interrupt as its cause (§12.4, D-567)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        attach!(sim, CutShutdown(), Enumerated())
        init!(sim, set(u = (a = 0.0, b = 0.0)); log_max = Inf)
        Test.collect_test_logs(() -> run_to_device_stop!(sim))
        @test termination(sim).source === ControlRequestedStop(:interrupt)
        failure = only(reported_by(sim, "device 1 (CutShutdown)", DeviceHookFailure))
        @test failure.hook === :shutdown! && failure.cause isa InterruptException
    end
end

function devices_failed_init()
    @testset "a failed init! is bracketed: shutdown!, no task, claims persist (§12.4)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        dev = BadInit()
        attach!(sim, dev, Enumerated("a"); required = false)
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        logs, _ = Test.collect_test_logs(() -> run!(sim; t_end = 0.5))
        @test warning_counts(logs, "DeviceCrash", "device 1 (BadInit)") == (1, 0)   # as it happens (D-567)
        @test dev.log == [:init, :shutdown]      # loop never ran: no task was spawned
        @test sim.model.steps == 5               # not required: the run proceeds without it
        # The report was written pre-spawn, addressed by the entry (§12.4), so it
        # deterministically makes the first step's fold: the first step's
        # snapshot carries the delta, the terminal status the totals.
        status = writer_status(latest(sim), "device 1 (BadInit)")
        @test status.totals.crash == 1
        crash = only(writer_status(status_series(sim).status[2], "device 1 (BadInit)").recent)
        @test crash isa DeviceCrash && crash.cause isa ErrorException &&
              crash.required === false
        # Dead from boundary zero, with no marking machinery (§12.4): the cell was
        # never heartbeated — stale against any clock — and with no task of its
        # own inside the run it reads `:done` (§12.2).
        @test stale(status) && status.task_state === :done
        stage!(sim, "a" => 9.0)                  # claims persist: death is not detach
        @test only((@atomic harness(sim).diag.batch).ring) isa ClaimedFaceEntry
        # Where the device is required the stop is already pending at the loop's start:
        # the run advances zero steps and ends through the same tail — no step's
        # start ever folds the report, so only the run's-end sweep can present it.
        sim2 = Simulation(two_root_inputs(); h_max = 1//10)
        attach!(sim2, BadInit(), Enumerated("a"))
        init!(sim2, set(u = (a = 0.0, b = 0.0)))
        logs, _ = Test.collect_test_logs() do
            run!(sim2; t_end = 0.5)
        end
        @test sim2.model.steps == 0
        @test warning_counts(logs, "DeviceCrash", "device 1 (BadInit)") == (0, 1)   # once
        # The same crash is recorded, not just presented (D-203): the residue
        # carries the device's record, and the source names it.
        record = termination(sim2)
        @test record.source === DeviceDeparted("device 1 (BadInit)", :init_failed)
        writer_residue = only(residue for residue in record.residue
                              if residue.who == "device 1 (BadInit)")
        @test only(writer_residue.recent) isa DeviceCrash
    end

    @testset "a failed init! whose shutdown! fails too reports and logs both, the cause first (§12.4, D-567)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        who = "device 1 (UnsafeInit)"
        attach!(sim, UnsafeInit(), Enumerated(); required = false)
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        logs, _ = Test.collect_test_logs(() -> run!(sim; t_end = 0.3))
        totals = writer_status(latest(sim), who).totals
        @test totals.crash == totals.hook_failure == 1 && sum(totals) == 2
        lines = filter(l -> occursin(who, string(l.message)), logs)
        @test [first(l.kwargs[:exception]).msg for l in lines] == ["no hardware", "the motor did not disarm"]
        @test all(l -> !isempty(last(l.kwargs[:exception])), lines)
    end

    @testset "a logging backend that throws at a failed init! does not end the run (§12.4, D-567)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        probe = TailProbe()
        foreach(dev -> attach!(sim, dev, Enumerated(); required = false), (BadInit(), probe))
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        backend = RaisingBackend("DeviceCrash from", ErrorException("the log is full"))
        Base.CoreLogging.with_logger(() -> run!(sim; t_end = 0.3), backend)
        @test sim.model.steps == 3 && termination(sim).source === EndTimeReached()
        @test probe.log == [:init, :shutdown]
    end

    @testset "report! by roster entry files a crash in that entry's cell alone, with no beat (§12.4)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        attach!(sim, Pad("p"), Enumerated("a"); required = false)
        attach!(sim, Pad("q"), Enumerated("b"); required = false)
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        run!(sim; t_end = 0.2)
        @test lifecycle(sim) === :stopped
        entry, bystander = sim.data_plane.roster
        heartbeat = _heartbeat(entry.handle.writer.diag)
        report!(entry, DeviceCrash(ErrorException("x"), false))
        crash = only((@atomic entry.handle.writer.diag.batch).ring)
        @test crash isa DeviceCrash && crash.cause isa ErrorException && crash.required === false
        @test _heartbeat(entry.handle.writer.diag) == heartbeat   # a beat would claim life
        @test (@atomic bystander.handle.writer.diag.batch) === EMPTY_DIAG
        # The framework files a crash and a failed hook by entry, and nothing else.
        @test_throws MethodError report!(entry, MalformedDatum("x"))
    end
end

function devices_interrupted_init()
    @testset "an interrupt inside init! is the operator's stop: released, no crash, no task (§12.4, D-268)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        dev = InitInterrupted()
        probe = TailProbe()
        attach!(sim, dev, Enumerated("a"))
        attach!(sim, probe, Enumerated())
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        logs, _ = Test.collect_test_logs() do
            run!(sim; t_end = 0.5)
        end
        @test dev.log == [:init, :shutdown]      # released; no task, so its loop never ran
        @test probe.log == [:init, :shutdown]    # the other entry still initialized, then the tail
        @test sim.model.steps == 0          # the stop was pending at the first step's start
        @test lifecycle(sim) === :stopped
        @test termination(sim).source === ControlRequestedStop(:interrupt)
        status = writer_status(latest(sim), "device 1 (InitInterrupted)")
        @test status.totals.crash == 0 && status.task_state === :none
        @test !any(d isa DeviceCrash for residue in termination(sim).residue for d in residue.recent)
        # No crash presented, nor any warning but the thread budget's where two
        # devices and the loop are tight: no step's start drained it, so the
        # run's-end sweep presents it (§12.2, §11.8).
        tight = threads_for_run() < 3
        @test count(l -> l.level ≥ Base.CoreLogging.Warn, logs) == Int(tight)
        @test count(d isa ThreadBudget for residue in termination(sim).residue
                    for d in residue.recent) == Int(tight)
    end

    @testset "an interrupt escaping the init bracket still releases every device whose init! began (§11.6, §12.4, D-268)" begin
        # The first interrupt cuts the hooked `init!`, and the bracket catches it,
        # releases the device and drops it from `live`; its stop request then
        # parks on `wake`, which the observer holds, and a second interrupt there
        # escapes the bracket into `run!`'s arm.
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        probe = TailProbe()
        dev = HookedInit()
        attach!(sim, probe, Enumerated())
        attach!(sim, dev, Enumerated())
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        caller = current_task()
        wake = sim.control.wake
        observer = Threads.@spawn begin
            sent = 0
            send(waited_on) = interrupt_parked(caller, waited_on) && (sent += 1; true)
            ok = timedwait(() -> parked_in(caller, dev.hook), 10.0) === :ok
            lock(wake)
            try
                ok = ok && send(dev.hook) && send(wake.lock.cond_wait)
            finally
                unlock(wake)
            end
            if !ok                               # a regression fails below rather than hangs
                lock(dev.hook)
                try
                    dev.hold = false
                    notify(dev.hook)
                finally
                    unlock(dev.hook)
                end
                stop!(sim)
            end
            sent
        end
        _, thrown = Test.collect_test_logs() do
            try
                run!(sim; t_end = 0.5)
                nothing
            catch err
                err
            end
        end
        @test fetch(observer) == 2
        @test thrown === nothing
        @test probe.log == [:init, :shutdown]    # listed before the escape, so the arm released it
        @test dev.inits == 1 && dev.shutdowns == 1   # the bracket's release alone: dropped before the arms
        @test lifecycle(sim) === :stopped
        @test termination(sim).source === ControlRequestedStop(:interrupt)
    end

    @testset "an interrupt just ahead of the init bracket's shutdown! leaves it to run, once (§11.6, §12.4, D-268)" begin
        sigint_raising() do
            sim = Simulation(two_root_inputs(); h_max = 1//10)
            dev, probe = Compiling(:shutdown!), TailProbe()
            foreach(dev -> attach!(sim, dev, Enumerated()), (dev, probe))
            init!(sim, set(u = (a = 0.0, b = 0.0)))
            logs, _ = Test.collect_test_logs() do
                run!(sim; t_end = 0.5)
            end
            compiled_unmasked()
            @test COMPILE_DEPTH[:shutdown!] > COMPILE_DEPTH[:unmasked]   # compiled under the mask
            @test dev.log == [:shutdown]
            @test probe.log == [:init, :shutdown]    # the bracket went on to the entry after it
            @test !any(occursin("was interrupted", string(l.message)) for l in logs)
            @test sim.model.steps == 0 && lifecycle(sim) === :stopped
            @test termination(sim).source === ControlRequestedStop(:interrupt)
            @test count(d isa DeviceCrash for r in termination(sim).residue for d in r.recent) == 1
            @test !sigint_pending()
        end
    end

    @testset "an interrupt that cuts a release on the calling task repeats that release and no other (§11.6, §12.4, D-268)" begin
        # Two interrupts escape the init bracket as above, so the tail releases
        # both devices listed before it. A third cuts the second's `shutdown!`,
        # and a fourth the stop request that follows the cut.
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        released, cut, opening = HookedShutdown(false), HookedShutdown(true), HookedInit()
        foreach(dev -> attach!(sim, dev, Enumerated()), (released, cut, ThrowingHooks(), opening))
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        caller = current_task()
        wake = sim.control.wake
        observer = Threads.@spawn begin
            sent = 0
            send(waited_on) = interrupt_parked(caller, waited_on) && (sent += 1; true)
            for dev in (opening, cut)
                timedwait(() -> parked_in(caller, dev.hook), 10.0) === :ok || break
                lock(wake)
                try
                    dev.hold = false             # the repeated `shutdown!` returns
                    send(dev.hook) && send(wake.lock.cond_wait) || break
                finally
                    unlock(wake)
                end
            end
            if sent < 4                          # a regression fails below rather than hangs
                stop!(sim)
                for dev in (opening, cut)
                    dev.hold = false
                    lock(dev.hook)
                    try notify(dev.hook) finally unlock(dev.hook) end
                end
            end
            sent
        end
        @test quiet_run!(sim; t_end = 0.5) === nothing
        @test fetch(observer) == 4
        @test released.shutdowns == 1            # settled before the cut
        @test cut.shutdowns == 2
        @test opening.shutdowns == 1             # the bracket's own
        # The repeat succeeded, so the cut is no failure. The throw after it is one.
        failed = [(r.who, d.hook) for r in termination(sim).residue for d in r.recent
                  if d isa DeviceHookFailure]
        @test failed == [("device 3 (ThrowingHooks)", :shutdown!)]
        @test lifecycle(sim) === :stopped
        @test termination(sim).source === ControlRequestedStop(:interrupt)
    end
end

function devices_abandoned_tasks()
    @testset "a body ignoring the predicate is abandoned under join_timeout, by name (§12.4(5))" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10, join_timeout = 0.2)
        dev = Stubborn()
        attach!(sim, dev, Enumerated())
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        # A join that waited for the straggler returns only once this guard
        # releases it, so a regression fails below rather than hangs.
        guard = Timer(_ -> put!(dev.release, 1), 30.0)
        t0 = time()
        # The abandonment is written to the loop's own cell and presented by the
        # run's-end sweep, the record's renderer (§12.4(5), D-203).
        @test_logs (:warn, r"DeviceJoinTimeout from loop, past the final snapshot's account:.*Stubborn") #=
            =# match_mode=:any run!(sim; t_end = 0.3)
        close(guard)
        @test time() - t0 < 15.0                 # abandoned at the cap, not the guard's 30 s
        @test :woke ∉ dev.log                    # the straggler had not returned when run! did
        # Recorded, not just loud (D-203): the termination record's residue holds
        # the structured kind, by name, with the cap and the final boundary.
        writer_residue = only(residue for residue in termination(sim).residue
                              if residue.who == "loop")
        timeout = only(d for d in writer_residue.recent if d isa DeviceJoinTimeout)
        @test timeout.who == "device 1 (Stubborn)" && timeout.timeout == 0.2
        @test timeout.t == termination(sim).t ≈ 0.3 &&
              timeout.boundary == latest(sim).boundary
        # Abandonment is not a kill: release the straggler inside this testset —
        # its wrapper still runs shutdown! — rather than leave it parked across
        # process teardown.
        put!(dev.release, 1)
        @test timedwait(() -> dev.log == [:woke, :shutdown], 10.0) === :ok
    end

    @testset "a run leaves out a device whose old task is alive, and reports it (§12.4, D-571)" begin
        dev, probe, who = Straggler(), TailProbe(), "device 1 (Straggler)"
        (sim, handle, task) = abandoned_session(dev; others = (probe,))
        empty!(probe.log)
        logs, _ = Test.collect_test_logs(() -> run!(sim; t_end = 0.3))
        @test (@atomic dev.inits) == 1 && isempty(dev.log)      # neither hook ran again
        @test sim.model.steps == 3 && termination(sim).source === EndTimeReached()
        @test probe.log == [:init, :shutdown]                   # the others run as ever
        @test only(reported_by(sim, who, DeviceUnavailable)) === DeviceUnavailable(false)
        @test warning_counts(logs, "DeviceUnavailable", who) == (1, 0)
        @test orphaned(writer_status(status_series(sim).status[2], who))
        # Once the task ends the device runs again, and nothing was reset for it.
        @test release!(dev, task) && dev.log == [nothing, :shutdown]
        put!(dev.release, 1)
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        run!(sim; t_end = 0.1)
        @test (@atomic dev.inits) == 2 && isempty(reported_by(sim, who, DeviceUnavailable))
        @test timedwait(() -> length(dev.log) == 4, 10.0) === :ok
    end

    @testset "a required device that a run leaves out stops it before its first step (§12.4, §13.5, D-571)" begin
        dev, probe, who = Straggler(), TailProbe(), "device 1 (Straggler)"
        (sim, handle, task) = abandoned_session(dev; required = true, others = (probe,))
        empty!(probe.log)
        logs, _ = Test.collect_test_logs(() -> run!(sim; t_end = 0.3))
        @test sim.model.steps == 0 && (@atomic dev.inits) == 1
        @test termination(sim).source === DeviceDeparted(who, :unavailable)
        @test probe.log == [:init, :shutdown]
        @test only(reported_by(sim, who, DeviceUnavailable)) === DeviceUnavailable(true)
        @test warning_counts(logs, "DeviceUnavailable", who) == (0, 1)
        @test release!(dev, task)
    end

    @testset "an old task acts on no later run, and its exit neither stops one nor reads as a crash (§11.6, §12.4, D-571)" begin
        act(handle) = (before = latest(handle).counter; wait_next_snapshot(handle);
                       [running(handle), refusal_reason(() -> stage!(handle, "a" => 5.0)),
                        refusal_reason(() -> report!(handle, MalformedDatum("x"))),
                        refusal_reason(() -> stop!(handle)), latest(handle).counter ≥ before])
        for (acts, seen) in ((act, [false, :abandoned, :abandoned, :abandoned, true]),
                             (handle -> error("woken late"), nothing))
            dev = Straggler(acts)
            lines = Channel{String}(Inf)
            backend = CallingBackend(text -> put!(lines, text))
            # the task keeps the logger of the run that spawned it
            (sim, handle, task) = Base.CoreLogging.with_logger(() -> abandoned_session(dev), backend)
            releaser = Threads.@spawn begin
                opened = timedwait(() -> lifecycle(sim) === :running && !(@atomic sim.control.stopped), 10.0) === :ok
                ended = release!(dev, task)
                still_open = lifecycle(sim) === :running
                stop!(sim)
                opened && ended && still_open
            end
            Test.collect_test_logs(() -> run!(sim; t_end = 1.0e9))
            @test fetch(releaser)
            @test termination(sim).source === ControlRequestedStop(:code)
            @test signal(sim, "", :a) === 0.0
            @test dev.log == (seen === nothing ? [:shutdown] : [seen, :shutdown])
            close(lines)
            @test !any(startswith("DeviceCrash"), collect(lines))
        end
    end

    @testset "an interrupt that lands in an old task stops the run in progress (§12.4, D-571)" begin
        dev = Straggler()
        (sim, handle, task) = abandoned_session(dev)
        interrupter = Threads.@spawn begin
            opened = timedwait(() -> lifecycle(sim) === :running && !(@atomic sim.control.stopped), 10.0) === :ok
            opened && interrupt_parked(task, dev.release.cond_take)
        end
        Test.collect_test_logs(() -> run_to_device_stop!(sim; limit = 20.0))
        @test fetch(interrupter)
        @test termination(sim).source === ControlRequestedStop(:interrupt)
        @test timedwait(() -> istaskdone(task), 10.0) === :ok && dev.log == [:shutdown]
    end

    @testset "a cap below the join's shortest poll still names and holds the device (§12.4(5), D-571)" begin
        dev = Straggler()
        (sim, handle, task) = abandoned_session(dev; join_timeout = 0.0005)
        @test task isa Task && refusal_reason(() -> stop!(handle)) === :abandoned
        @test release!(dev, task)
    end

    @testset "two devices abandoned by one run are each held by their own task, attached again too (§11.6, D-571)" begin
        devs = (Straggler(), Straggler())
        (sim, _, first_task) = abandoned_session(devs[1]; others = devs[2:2])
        second_task = @atomic sim.data_plane.roster[2].handle.abandoned
        stop!(sim); step!(sim)                        # closes the run (§12.1)
        foreach(dev -> detach!(sim, dev), devs)
        handles = [attach!(sim, dev, Enumerated()) for dev in devs]
        reasons() = [refusal_reason(() -> stop!(handle)) for handle in handles]
        @test reasons() == [:abandoned, :abandoned]
        @test release!(devs[1], first_task) && reasons() == [nothing, :abandoned]
        @test release!(devs[2], second_task) && reasons() == [nothing, nothing]
    end

    @testset "a device attached again keeps its old task, by instance, until that ends (§11.6, D-571)" begin
        dev = Straggler()
        (sim, old_handle, task) = abandoned_session(dev)
        stop!(sim); step!(sim)                        # closes the run (§12.1)
        detach!(sim, dev)
        handle = attach!(sim, dev, Enumerated("a"))
        fresh_handle = attach!(sim, Straggler(), Enumerated())
        @test refusal_reason(() -> stage!(handle, "a" => 1.0)) === :abandoned
        @test refusal_reason(() -> stop!(fresh_handle)) === nothing
        @test release!(dev, task)
        @test refusal_reason(() -> stage!(handle, "a" => 1.0)) === nothing
        @test refusal_reason(() -> stage!(old_handle, "a" => 1.0)) === :detached
    end

    @testset "a device that an old task holds writes no departure and parks in no wait (§11.6, §12.1, §12.4, D-571)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        handle = attach!(sim, Pad("p"), Enumerated())
        release = Channel{Int}(1)
        @atomic handle.abandoned = Threads.@spawn take!(release)
        @atomic sim.control.stopped = false           # as inside a later run
        _request_departure!(handle, :returned)
        @test (@atomic sim.control.stop_source) === nothing
        @test wait_returns(sim, handle)               # no publication, so nothing unseen
        put!(release, 1)
        wait(@atomic handle.abandoned)
        _request_departure!(handle, :returned)
        @test (@atomic sim.control.stop_source) === DeviceDeparted("device 1 (Pad)", :returned)
        @atomic sim.control.stopped = true
    end
end

function devices_spinning_loops()
    # In a process of its own, since a hang stops the process that would report
    # it. The collection waits for the device's first reading, since compiling
    # `loop` on the device's task passes safepoints that the spin lacks.
    @testset "a loop that polls its handle without a pause lets a collection in (§11.6, D-539)" begin
        script = """
            using Redstone
            import Redstone: AbstractDevice, AbstractBinding, Simulation, attach!, init!, set,
                run!, stop!, latest, running, loop, is_input, claims
            mutable struct Poller <: AbstractDevice
                @atomic last::Float64
            end
            struct Silent <: AbstractBinding end
            is_input(::Silent) = true
            claims(::Silent) = ()
            function loop(dev::Poller, handle)
                while running(handle)
                    snapshot = latest(handle)
                    snapshot === nothing && continue
                    @atomic dev.last = snapshot.t
                end
            end
            sim = Simulation(Redstone.workload_loop(); h_max = 1//1000)
            poller = Poller(0.0)
            attach!(sim, poller, Silent())
            init!(sim, set(u = (disturbance = 0.0,)))
            task = Threads.@spawn run!(sim; t_end = Inf)
            while (@atomic poller.last) < 0.1
                sleep(0.001)
            end
            GC.gc()
            stop!(sim)
            wait(task)
            exit(0)
            """
        julia = filter(flag -> !startswith(flag, "--code-coverage"), Base.julia_cmd().exec)
        child = run(`$julia --threads=3,1 --project=$(Base.active_project()) -e $script`; wait = false)
        returned = timedwait(() -> process_exited(child), 120.0) === :ok
        returned || kill(child, Base.SIGKILL)
        wait(child)
        @test returned && success(child)
    end

    # As above, one child per call, the two at once. Each call stores no
    # heartbeat, so its own safepoint is the only one in the spin.
    @testset "a loop that spins on `binding` or `stop!` alone lets a collection in (§11.6, D-539)" begin
        script = """
            using Redstone
            import Redstone: AbstractDevice, AbstractBinding, Simulation, attach!, init!, set,
                run!, stop!, binding, loop, is_input, claims
            mutable struct Spinner <: AbstractDevice
                const call::Symbol
                @atomic polls::Int
                @atomic done::Bool
            end
            struct Silent <: AbstractBinding end
            is_input(::Silent) = true
            claims(::Silent) = ()
            function loop(dev::Spinner, handle)
                while !(@atomic dev.done)
                    dev.call === :binding ? binding(handle) : stop!(handle)
                    @atomic dev.polls += 1
                end
            end
            sim = Simulation(Redstone.workload_loop(); h_max = 1//1000)
            spinner = Spinner(Symbol(ARGS[1]), 0, false)
            attach!(sim, spinner, Silent())
            init!(sim, set(u = (disturbance = 0.0,)))
            task = Threads.@spawn run!(sim; t_end = Inf)
            while (@atomic spinner.polls) < 1000
                sleep(0.001)
            end
            GC.gc()
            @atomic spinner.done = true
            stop!(sim)
            wait(task)
            exit(0)
            """
        julia = filter(flag -> !startswith(flag, "--code-coverage"), Base.julia_cmd().exec)
        children = [run(`$julia --threads=3,1 --project=$(Base.active_project()) -e $script $call`; wait = false)
                    for call in ("binding", "stop!")]
        for child in children
            returned = timedwait(() -> process_exited(child), 120.0) === :ok
            returned || kill(child, Base.SIGKILL)
            wait(child)
            @test returned && success(child)
        end
    end
end

function devices_residue()
    @testset "a throw out of the residue's presentation finds the run terminal and its record written (§12.4)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10, join_timeout = 0.2)
        dev = Stubborn()
        attach!(sim, dev, Enumerated())
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        guard = Timer(_ -> put!(dev.release, 1), 30.0)
        # The abandoned join is the residue, and the backend raises from its
        # warning, inside the masked bookkeeping.
        @test_throws InterruptException Base.CoreLogging.with_logger(RaisingBackend()) do
            run!(sim; t_end = 0.3)
        end
        close(guard)
        put!(dev.release, 1)                     # ahead of the assertions, so a failure parks nothing
        @test timedwait(() -> dev.log == [:woke, :shutdown], 10.0) === :ok
        @test lifecycle(sim) === :stopped
        record = termination(sim)
        @test record !== nothing && record.source isa EndTimeReached
        @test record !== nothing &&
              any(d -> d isa DeviceJoinTimeout,
                  only(residue for residue in record.residue if residue.who == "loop").recent)
    end

    @testset "a stepped run writes its record ahead of the residue's presentation too (§12.4)" begin
        # Boundary zero exhausts the firing budget, and a stop issued before
        # the first step's start leaves that report for the run's-end sweep.
        stepped = Simulation(Group((; chat = Chatterer(), trig = Trigger(0.5));
                                   input_wires = ("in" => "trig/sig",)); h_max = 1//10)
        init!(stepped, set(u = (in = 1.0,)))
        stop!(stepped)
        @test_throws InterruptException Base.CoreLogging.with_logger(RaisingBackend()) do
            step!(stepped; steps = 1)
        end
        @test lifecycle(stepped) === :stopped
        record = termination(stepped)
        @test record !== nothing && record.source isa ControlRequestedStop
        @test record !== nothing && any(d -> d isa FiringBudget, only(record.residue).recent)

        # A stepped run that ends on a loop error presents its residue as well.
        # The first step's start folds boundary zero's report into the loop's
        # account, and the step then throws before any snapshot carries it.
        errored = Simulation(Group((; chat = Chatterer(), trig = Trigger(0.5), wire = Tripwire(0.05));
                                   input_wires = ("in" => "trig/sig", "arm" => "wire/arm"));
                             h_max = 1//10)
        init!(errored, set(u = (in = 1.0, arm = true)))
        err = @test_logs (:warn, r"FiringBudget from loop, past the final snapshot's account") #=
            =# match_mode=:any failure(() -> step!(errored; steps = 1))
        @test err isa StepError && lifecycle(errored) === :errored
        @test any(d -> d isa FiringBudget, only(termination(errored).residue).recent)
    end
end

function devices_interrupted_joins()
    @testset "an interrupt in the joins collapses them, the device named (§12.4, D-394, D-564)" begin
        # The first interrupt cuts the `unblock!` and leaves the join its time, so
        # the second finds the calling task parked there.
        sim = Simulation(two_root_inputs(); h_max = 1//10, join_timeout = 30.0)
        dev = Wedged()
        attach!(sim, dev, Enumerated())
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        tail_task = current_task()               # the tail runs on the calling task
        observer = Threads.@spawn begin
            sent = interrupt_parked(tail_task, dev.hook)
            # a regression fails below rather than hangs
            sent || (lock(dev.hook); try notify(dev.hook) finally unlock(dev.hook) end)
            sent && interrupt_joining(tail_task)
        end
        t0 = time()
        logs, _ = Test.collect_test_logs() do
            run!(sim; t_end = 0.3)
        end
        @test fetch(observer)
        @test time() - t0 < 15.0                 # the collapse, not the 30 s cap
        @test lifecycle(sim) === :stopped        # escalation never reclassifies the run
        # one warning, the residue's own: the interrupt was not warned past as
        # an `unblock!` throw
        @test count(l -> l.level == Base.CoreLogging.Warn, logs) == 1
        writer_residue = only(residue for residue in termination(sim).residue
                              if residue.who == "loop")
        timeout = only(d for d in writer_residue.recent if d isa DeviceJoinTimeout)
        @test timeout.who == "device 1 (Wedged)" && timeout.timeout == 30.0
        @test :released ∉ dev.log                # abandoned, still blocked, when run! returned
        # Abandonment is not a kill: release the straggler inside this testset.
        @test timedwait(() -> dev.task !== nothing, 10.0) === :ok
        put!(dev.release, 1)
        wait(dev.task)
        @test dev.log == [:released, :shutdown]
    end

    @testset "repeated interrupts in the tail still name every device, and each once (§12.4, D-394, D-564)" begin
        # The first interrupt cuts the first device's `unblock!`. The tail resumes at
        # its head, on `wake`, which the observer holds, and the second lands there.
        # Both come ahead of the joins, so the third finds them with their time.
        sim = Simulation(two_root_inputs(); h_max = 1//10, join_timeout = 30.0)
        devs = (Wedged(), Stubborn())
        foreach(dev -> attach!(sim, dev, Enumerated()), devs)
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        caller = current_task()
        wake = sim.control.wake
        observer = Threads.@spawn begin
            timedwait(() -> parked_in(caller, devs[1].hook), 10.0) === :ok || return false
            lock(wake)
            sent = try
                interrupt_parked(caller, devs[1].hook) && interrupt_parked(caller, wake.lock.cond_wait)
            finally
                unlock(wake)
            end
            sent && interrupt_joining(caller)
        end
        t0 = time()
        @test quiet_run!(sim; t_end = 0.3) === nothing
        @test fetch(observer)
        @test time() - t0 < 15.0                 # neither join took the 30 s cap
        @test lifecycle(sim) === :stopped && termination(sim).source === EndTimeReached()
        loop_residue = only(r for r in termination(sim).residue if r.who == "loop")
        @test [d.who for d in loop_residue.recent if d isa DeviceJoinTimeout] ==
              ["device 1 (Wedged)", "device 2 (Stubborn)"]
        foreach(dev -> put!(dev.release, 1), devs)   # abandonment is not a kill
        @test timedwait(() -> all(dev -> last(dev.log, 1) == [:shutdown], devs), 10.0) === :ok
    end
end

function devices_interrupted_unblocks()
    @testset "an interrupt that cuts an unblock! skips that one alone, and so does the next (§12.4)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10, join_timeout = 30.0)
        cuts, blocked = (CutUnblock(), CutUnblock()), (Blocked(), Blocked())
        foreach(dev -> attach!(sim, dev, Enumerated()), (cuts[1], blocked[1], cuts[2], blocked[2]))
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        caller = current_task()
        observer = Threads.@spawn interrupt_joining(caller)   # ends the joins of the two left blocked
        t0 = time()
        @test quiet_run!(sim; t_end = 0.3) === nothing
        @test fetch(observer)
        @test time() - t0 < 15.0                 # no join took the 30 s cap
        @test all(dev -> dev.unblocks == 1, cuts)
        @test all(dev -> !isopen(dev.ch), blocked)
        @test lifecycle(sim) === :stopped && termination(sim).source === EndTimeReached()
        loop_residue = only(r for r in termination(sim).residue if r.who == "loop")
        named = [d.who for d in loop_residue.recent if d isa DeviceJoinTimeout]
        @test allunique(named) && ["device 1 (CutUnblock)", "device 3 (CutUnblock)"] ⊆ named
        # An unblocked device leaves by itself, named or not.
        @test timedwait(() -> all(dev -> dev.log == [:shutdown], blocked), 10.0) === :ok
        foreach(dev -> put!(dev.release, 1), cuts)   # abandonment is not a kill
        @test timedwait(() -> all(dev -> dev.log == [:shutdown], cuts), 10.0) === :ok
    end

    @testset "an interrupt that cuts an unblock! leaves the joins their time (§12.4, D-564)" begin
        # The slow `shutdown!` starts at its device's `unblock!`, after the cut, so a
        # tail that drops the time returns ahead of it and names the device.
        sim = Simulation(two_root_inputs(); h_max = 1//10, join_timeout = 30.0)
        cut, slow = CutUnblock(), Blocked(0.5)
        foreach(dev -> attach!(sim, dev, Enumerated(); required = false), (cut, slow))
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        put!(cut.release, 1)                     # its body returns, so only `slow` is waited for
        @test quiet_run!(sim; t_end = 0.3) === nothing
        @test cut.unblocks == 1
        @test slow.log == [:shutdown]            # shut down by the time `run!` returned
        @test !any(d isa DeviceJoinTimeout for r in termination(sim).residue for d in r.recent)
        @test lifecycle(sim) === :stopped && termination(sim).source === EndTimeReached()
    end

    @testset "an interrupt just ahead of an unblock! leaves it to run, once, and the joins their time (§12.4, D-564)" begin
        sigint_raising() do
            sim = Simulation(two_root_inputs(); h_max = 1//10, join_timeout = 30.0)
            devs = (Compiling(:unblock!), Blocked(0.5))
            foreach(dev -> attach!(sim, dev, Enumerated()), devs)
            init!(sim, set(u = (a = 0.0, b = 0.0)))
            @test quiet_run!(sim; t_end = 0.3) === nothing
            compiled_unmasked()
            @test COMPILE_DEPTH[:unblock!] > COMPILE_DEPTH[:unmasked]   # compiled under the mask
            @test count(==(:unblock), devs[1].log) == 1
            @test !isopen(devs[2].ch)
            @test all(dev -> count(==(:shutdown), dev.log) == 1, devs)   # joined
            @test !any(d isa DeviceJoinTimeout for r in termination(sim).residue for d in r.recent)
            @test lifecycle(sim) === :stopped && termination(sim).source === EndTimeReached()
            @test !sigint_pending()
        end
    end

    @testset "an interrupt pending as the tail starts costs the devices neither their unblock! nor their join (§12.4, D-268)" begin
        # A real SIGINT, held by the failing step's mask through the loop's end.
        sigint_raising() do
            sim = Simulation(single(SelfInterrupter(0.22; throws = true)); h_max = 1//10,
                             join_timeout = 30.0)
            dev = Blocked()
            attach!(sim, dev, NoClaim())
            init!(sim)
            @test quiet_run!(sim; t_end = 5.0) === nothing
            @test !isopen(dev.ch)                # unblocked
            @test dev.log == [:shutdown]         # joined
            @test lifecycle(sim) === :errored
            @test termination(sim).source isa LoopError &&
                  termination(sim).source.exception isa StepError{Exploded}
            @test !any(d isa DeviceJoinTimeout for r in termination(sim).residue for d in r.recent)
            @test !sigint_pending()              # consumed, the run having ended
        end
    end
end

function devices_shutdown_hooks()
    @testset "a throwing hook is reported by name, and the tail goes on to the devices after it (§13.6, D-567)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10, join_timeout = 30.0)
        dev = Blocked()
        attach!(sim, ThrowingHooks(), Enumerated())
        attach!(sim, dev, Enumerated(); required = false)
        init!(sim, set(u = (a = 0.0, b = 0.0)); log_max = Inf)
        logs, _ = Test.collect_test_logs(() -> run!(sim; t_end = 1.0e6))
        who = "device 1 (ThrowingHooks)"
        @test sort([d.hook for d in reported_by(sim, who, DeviceHookFailure)]) == [:shutdown!, :unblock!]
        # `unblock!` throws in the tail, so the residue alone logs it, after the record
        @test count(l -> occursin("DeviceHookFailure from $who, past", string(l.message)) &&
                         occursin("`unblock!` threw", string(l.message)), logs) == 1
        @test count(l -> occursin("`unblock!` threw", string(l.message)), logs) == 1
        @test !isopen(dev.ch) && dev.log == [:shutdown]
        # the wrapper went on past the throw to its stop
        @test lifecycle(sim) === :stopped
        @test termination(sim).source === DeviceDeparted("device 1 (ThrowingHooks)", :returned)
        @test !any(d isa DeviceJoinTimeout for r in termination(sim).residue for d in r.recent)

        # The warnings themselves throw, the wrapper's after its stop and the
        # residue's after the record.
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        backend = RaisingBackend("DeviceHookFailure from", ErrorException("the log is full"))
        @test_throws ErrorException Base.CoreLogging.with_logger(() -> run!(sim; t_end = 1.0e6), backend)
        @test lifecycle(sim) === :stopped
        @test termination(sim).source === DeviceDeparted("device 1 (ThrowingHooks)", :returned)
    end

    @testset "a device's stop! ends a paused step! through the tail, its task never spawned (§12.1, §12.6)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        probe = TailProbe()
        handle = attach!(sim, probe, Enumerated())
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        step!(sim)
        pause!(sim)
        caller = current_task()
        observer = Threads.@spawn begin
            parked = timedwait(() -> parked_in(caller, sim.control.wake), 10.0) === :ok
            parked && stop_while_paused(sim, () -> stop!(handle))
        end
        @test step!(sim; steps = 5) == 0
        @test fetch(observer)
        @test lifecycle(sim) === :stopped && sim.model.steps == 1
        @test termination(sim).source === ControlRequestedStop("device 1 (TailProbe)")
        @test !paused(sim)                       # the tail cleared the flag
        @test isempty(probe.log)                 # neither initialized nor released
    end

    @testset "unblock! makes the blocking call return: a clean exit, no timeout (§12.4(3))" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10, join_timeout = 30.0)
        dev = Blocked()
        attach!(sim, dev, Enumerated())
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        t0 = time()
        stopper = stop_once_entered(sim, dev)
        logs, _ = Test.collect_test_logs() do
            run!(sim; t_end = 1.0e6)
        end
        @test fetch(stopper)
        @test time() - t0 < 15.0                 # joined promptly, well inside the cap
        @test !any(occursin("DeviceJoinTimeout", string(l.message)) for l in logs)
        @test isempty(termination(sim).residue)  # nothing landed past the account (D-203)
        @test dev.log == [:shutdown]
    end

    @testset "the raise unblock! provokes is shutdown, not a crash (§12.4(3))" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10, join_timeout = 30.0)
        dev = Raising()
        attach!(sim, dev, Enumerated())
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        stopper = stop_once_entered(sim, dev)
        logs, _ = Test.collect_test_logs() do
            run!(sim; t_end = 1.0e6)
        end
        @test fetch(stopper)
        @test !any(occursin("DeviceCrash", string(l.message)) for l in logs)
        @test isempty(termination(sim).residue)
        @test writer_status(latest(sim), "device 1 (Raising)").totals.crash == 0
        @test dev.log == [:shutdown]
    end

    @testset "an interrupt leaving a loop body is a stop, never a crash (§11.6, D-132)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10, join_timeout = 30.0)
        dev = Interrupting()
        attach!(sim, dev, Enumerated())
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        logs, _ = Test.collect_test_logs() do
            run_to_device_stop!(sim)
        end
        @test lifecycle(sim) === :stopped
        @test termination(sim).source === ControlRequestedStop(:interrupt)
        @test writer_status(latest(sim), "device 1 (Interrupting)").totals.crash == 0
        @test !any(occursin("DeviceCrash", string(l.message)) for l in logs)
        @test isempty(termination(sim).residue)
        @test dev.log == [:loop, :shutdown]      # shutdown! on this exit path too
        # The interrupt already holds the stop word, and the departure's later
        # request loses the first-writer CAS (§11.6).
        sim2 = Simulation(two_root_inputs(); h_max = 1//10, join_timeout = 30.0)
        attach!(sim2, Interrupting(), Enumerated())
        init!(sim2, set(u = (a = 0.0, b = 0.0)))
        run_to_device_stop!(sim2)
        @test termination(sim2).source === ControlRequestedStop(:interrupt)
    end
end

function devices_contract_refusals()
    @testset "a device with no loop method is refused at attach!, by kind (§11.6)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        d = carried(@test_throws DiagnosticError{DeviceContractMismatch} attach!(sim, Loopless(), Enumerated()))
        @test d.reason === :no_loop && d.device == "Loopless"
        @test isempty(sim.data_plane.roster)               # the rejection consumed no id
        # a `loop` declared on `DeviceHandle` itself is the method the wrapper calls
        @test attach!(sim, NarrowLoop(), Enumerated()) isa DeviceHandle
        # and so is one narrowed on the binding's type, which the handle's carries
        @test attach!(sim, BindingLoop(), Enumerated()) isa DeviceHandle
    end

    @testset "a device whose `loop` is ambiguous is refused at attach! by an error that names the candidates (§11.6)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        text = sprint(showerror, failure(() -> attach!(sim, AmbiguousLoop(), TwiceLooped())))
        @test occursin("ambiguous", text)
        @test occursin(r"loop\(::\S*AmbiguousLoop, handle\)", text)
        @test occursin(r"loop\(::\S*AbstractDevice, ::\S*DeviceHandle\{\S*TwiceLooped\}\)", text)
        @test isempty(sim.data_plane.roster)
    end

    @testset "gather without an output side is a contract misuse, by kind (§11.6)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        handle = attach!(sim, Pad("p"), Enumerated("a"))
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        d = carried(@test_throws DiagnosticError{DeviceContractMismatch} gather(handle, latest(sim)))
        @test d.reason === :no_output_side && d.device == "device 1 (Pad)"
    end
end

function devices_detached_handles()
    @testset "a detached handle acts on no run, its reads stay legal (§11.6, D-244, D-571)" begin
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        dev = Pad("p")
        handle = attach!(sim, dev, Enumerated("a"))
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        stage!(handle, "a" => 1.0)                    # attached: the ordinary path
        stop!(sim); step!(sim)                        # closes the run (§12.1)
        detach!(sim, dev)
        d = carried(@test_throws DiagnosticError{DeviceContractMismatch} stage!(handle, "a" => 2.0))
        @test d.reason === :detached && d.device == "device 1 (Pad)"
        d = carried(@test_throws DiagnosticError{DeviceContractMismatch} report!(handle, MalformedDatum(ErrorException("x"))))
        @test d.reason === :detached
        @test latest(handle).counter == latest(sim).counter   # the read takes the newest publication
        d = carried(@test_throws DiagnosticError{DeviceContractMismatch} stop!(handle))
        @test d.reason === :detached
        # as inside a later run
        @atomic sim.control.stopped = false
        @test running(handle) === false && wait_next_snapshot(handle) === latest(handle)
        @test wait_returns(sim, handle)          # with nothing left unseen
        @atomic sim.control.stopped = true
        # A fresh attachment is a fresh handle; the retired one stays refused.
        handle2 = attach!(sim, dev, Enumerated("a"))
        @test handle2 !== handle
        stage!(handle2, "a" => 3.0)
        @test_throws DiagnosticError{DeviceContractMismatch} stage!(handle, "a" => 4.0)
    end

    @testset "join_timeout is validated and never trajectory-determining (§12.4, D-198)" begin
        # It is a keyword of the materialization, not a deployment parameter, so it
        # is an `ArgumentInvalid` (D-256).
        err = failure(() -> Simulation(two_root_inputs(); h_max = 1//10, join_timeout = 0))
        d = only(diagnostics(err))
        @test err isa DiagnosticError && d isa ArgumentInvalid && d.call === :Simulation
        @test d.argument === :join_timeout && d.reason === :range
        err = failure(() -> Simulation(two_root_inputs(); h_max = 1//10, join_timeout = "5"))
        d = only(diagnostics(err))
        @test err isa DiagnosticError && d isa ArgumentInvalid && d.argument === :join_timeout
        trajectories = map((5.0, 0.01)) do cap
            sim = Simulation(two_root_inputs(); h_max = 1//10, join_timeout = cap)
            attach!(sim, Pad("p"), Enumerated("a"); required = false)
            init!(sim, set(u = (a = 0.0, b = 0.0)))
            run!(sim; t_end = 0.5)
            signal(sim, "s", :e)
        end
        @test trajectories[1] === trajectories[2]
    end
end

function devices_port_views()
    @testset "port views resolve every port across levels, and liveness follows the claim (§11.7)" begin
        sim = Simulation(panel_model(); h_max = 1//10, Δt_base = 1//10)
        enumerated_handle = attach!(sim, Pad("a"), Enumerated("in"))
        alone_views = port_views(enumerated_handle)   # before the second claim exists
        greedy_handle = attach!(sim, Pad("b"), Greedy())
        views = port_views(enumerated_handle)
        # Three primitive inputs, `inner`'s two faces, the root's two, five produced cells.
        @test length(views) == 12
        view = views[("ctl", :e)]
        @test view.live && view.source == ("", :in) && view.incumbent == "device 1 (Pad)"
        view = views[("inner/g", :e)]
        @test !view.live && view.source == ("", :gain_in) &&
              view.incumbent == "device 2 (Pad)"
        # An assembly's face shares the producer and the verdict of the port behind it.
        face_view = views[("inner", :e)]
        @test (face_view.source, face_view.live, face_view.incumbent) ==
              (view.source, view.live, view.incumbent)
        @test views[("inner", :u)].source == ("ctl", :u) && !views[("inner", :u)].live
        # A root input's own view is its source, live for the handle claiming it.
        view = views[("", :in)]
        @test view.live && view.source == ("", :in) && view.incumbent == "device 1 (Pad)"
        @test !views[("", :gain_in)].live && views[("", :gain_in)].incumbent == "device 2 (Pad)"
        view = views[("inner/c", :u)]
        @test !view.live && view.source == ("ctl", :u) && view.incumbent == ""
        produced = [("ctl", :u), ("inner", :θ), ("inner/c", :θ), ("inner/c", :ω), ("inner/g", :out)]
        @test all(k -> !views[k].live && views[k].source == k && views[k].incumbent == "", produced)
        greedy_views = port_views(greedy_handle)
        @test greedy_views[("inner/g", :e)].live
        @test greedy_views[("ctl", :e)].incumbent == "device 1 (Pad)"
        # Baked before the second attach, the incumbent is the harness (D-270).
        @test alone_views[("inner/g", :e)].incumbent == "harness"
        # Fan-out: two ports on one root input share liveness and source.
        fan_sim = Simulation(fanned_gains(); h_max = 1//10)
        fan_views = port_views(attach!(fan_sim, Pad("f"), Greedy()))
        @test fan_views[("a", :e)].live && fan_views[("b", :e)].live
        @test fan_views[("a", :e)].source == fan_views[("b", :e)].source
    end

    @testset "a root's exported output reads as a produced port, its root inputs keeping the harness (§11.7, D-270)" begin
        root = Group((; g = Gain(2.0)); input_wires = ("in" => "g/e",), output_wires = ("g/out" => "out",))
        sim = Simulation(root; h_max = 1//10)
        handle = attach!(sim, Pad("a"), NoClaim())
        init!(sim, set(u = (in = 3.0,)))
        views = port_views(handle)
        out_view = views[("", :out)]
        @test !out_view.live && out_view.source == ("", :out) && out_view.incumbent == ""
        @test incumbent_status(out_view, latest(sim)) === nothing
        @test signal(latest(sim), out_view.source...) ≈ 6.0
        in_view = views[("", :in)]
        @test in_view.incumbent == "harness"
        @test incumbent_status(in_view, latest(sim)).who == "harness"
    end

    @testset "a device's staged write sits in its own cell until the drain, and a view's source reads the snapshot (§11.4, §11.7)" begin
        sim = Simulation(panel_model(); h_max = 1//10, Δt_base = 1//10)
        enumerated_handle = attach!(sim, Pad("a"), Enumerated("in"); required = false)
        greedy_handle = attach!(sim, Pad("b"), Greedy(); required = false)
        init!(sim, set(u = (in = 1.0, gain_in = 2.0)))
        views = port_views(enumerated_handle)
        stage!(enumerated_handle, "in" => 3.0)
        @test staged_batch(enumerated_handle.writer).staged === (3.0,)
        @test staged_batch(greedy_handle.writer) === nothing
        @test [signal(latest(sim), views[key].source...)
               for key in (("ctl", :e), ("inner/g", :e), ("inner/g", :out))] == [1.0, 2.0, 4.0]
        run!(sim; t_end = 0.3)
        @test staged_batch(enumerated_handle.writer) === nothing   # the drain took it
        @test signal(latest(sim), views[("ctl", :e)].source...) === 3.0
    end

    @testset "a write staged while paused waits in the cell, and reaches the snapshot after the un-pause drain (§11.4, §12.1)" begin
        sim = Simulation(panel_model(); h_max = 1//10, Δt_base = 1//10)
        handle = attach!(sim, Pad("a"), Enumerated("in"); required = false)
        init!(sim, set(u = (in = 1.0, gain_in = 2.0)))
        view = port_views(handle)[("ctl", :e)]
        loop_task = current_task()               # a rostered device keeps the loop here (§11.1)
        observer = Threads.@spawn begin
            timedwait(() -> latest(sim).boundary > 0, 10.0)
            pause!(sim)
            parked = timedwait(() -> parked_in(loop_task, sim.control.wake), 10.0) === :ok
            stage!(handle, "in" => 7.0)
            held = staged_batch(handle.writer)
            held_back = signal(latest(sim), "", :in)
            resume!(sim)
            applied = timedwait(() -> signal(latest(sim), "", :in) == 7.0, 10.0) === :ok
            after = staged_batch(handle.writer)
            stop!(sim)
            (parked, held, held_back, applied, after)
        end
        run!(sim; t_end = 1.0e6)
        (parked, held, held_back, applied, after) = fetch(observer)
        @test parked
        @test held.staged === (7.0,)
        @test held_back === 1.0                  # the snapshot waits for the drain
        @test applied
        @test after === nothing
    end

    @testset "incumbent_status joins the view to the writer record, and orphaned reads the task state (§11.7, §12.2)" begin
        sim = Simulation(panel_model(); h_max = 1//10, Δt_base = 1//10)
        handle = attach!(sim, Pad("a"), Enumerated("in"))
        attach!(sim, Pad("b"), Greedy())
        init!(sim, set(u = (in = 1.0, gain_in = 2.0)))
        views = port_views(handle)
        record = incumbent_status(views[("inner/g", :e)], latest(sim))
        @test record.who == "device 2 (Pad)" && record.task_state === :none
        @test !orphaned(record)                       # outside a run, not a dead task
        @test incumbent_status(views[("inner/c", :u)], latest(sim)) === nothing
        # A step under `step!` spawns no task and is no run (§12.6): still `:none`.
        step!(sim)
        record = incumbent_status(views[("inner/g", :e)], latest(sim))
        @test latest(sim).boundary == 1 && record.task_state === :none && !orphaned(record)
        alone_sim = Simulation(panel_model(); h_max = 1//10, Δt_base = 1//10)
        alone_handle = attach!(alone_sim, Pad("a"), Enumerated("in"))
        init!(alone_sim, set(u = (in = 1.0, gain_in = 2.0)))
        harness_record = incumbent_status(port_views(alone_handle)[("inner/g", :e)], latest(alone_sim))
        @test harness_record.who == "harness" && !orphaned(harness_record)

        # During a run that requires neither device: the Pad's loop returns at
        # once, the Crasher's throws. The wrapper catches the crash, so both tasks
        # end `:done`, and the crash count tells them apart.
        run_sim = Simulation(panel_model(); h_max = 1//10, Δt_base = 1//10)
        run_handle = attach!(run_sim, Pad("a"), Enumerated("in"); required = false)
        attach!(run_sim, Crasher(), Enumerated("gain_in"); required = false)
        init!(run_sim, set(u = (in = 1.0, gain_in = 2.0)))
        run_views = port_views(run_handle)
        observer = Threads.@spawn begin
            returned = timedwait(() -> orphan_record(run_sim, run_views[("ctl", :e)]) !== nothing,
                                 10.0) === :ok
            crashed = timedwait(10.0) do
                latest_record = orphan_record(run_sim, run_views[("inner/g", :e)])
                latest_record !== nothing && latest_record.totals.crash ≥ 1
            end === :ok
            records = (orphan_record(run_sim, run_views[("ctl", :e)]),
                       orphan_record(run_sim, run_views[("inner/g", :e)]))
            stop!(run_sim)
            (returned && crashed, records)
        end
        Test.collect_test_logs() do
            run!(run_sim; t_end = 1.0e6)
        end
        (seen, (pad_record, crasher_record)) = fetch(observer)
        @test seen
        @test pad_record.who == "device 1 (Pad)" && pad_record.task_state === :done
        @test pad_record.totals.crash == 0
        @test crasher_record.who == "device 2 (Crasher)" && crasher_record.task_state === :done
        @test crasher_record.totals.crash == 1
        @test stale(crasher_record; now = crasher_record.heartbeat + 3.0)
        @test !stale(crasher_record; now = crasher_record.heartbeat + 1.0)

        # No live task of its own inside a run reads `:done` too (§12.2): the
        # Pad's body returns at once, and the BadInit's `init!` throws so no
        # task is spawned. `run!` returns only when the loop ends, so the
        # observer stops the sim.
        dead_sim = Simulation(panel_model(); h_max = 1//10, Δt_base = 1//10)
        dead_handle = attach!(dead_sim, Pad("p"), Enumerated("in"); required = false)
        attach!(dead_sim, BadInit(), Enumerated("gain_in"); required = false)
        init!(dead_sim, set(u = (in = 1.0, gain_in = 2.0)))
        dead_views = port_views(dead_handle)
        observer = Threads.@spawn begin
            seen = timedwait(10.0) do
                orphan_record(dead_sim, dead_views[("ctl", :e)]) !== nothing &&
                    orphan_record(dead_sim, dead_views[("inner/g", :e)]) !== nothing
            end === :ok
            records = (orphan_record(dead_sim, dead_views[("ctl", :e)]),
                       orphan_record(dead_sim, dead_views[("inner/g", :e)]))
            stop!(dead_sim)
            (seen, records)
        end
        Test.collect_test_logs() do
            run!(dead_sim; t_end = 1.0e6)
        end
        (seen, (dead_record, init_record)) = fetch(observer)
        @test seen
        @test dead_record.who == "device 1 (Pad)" && dead_record.task_state === :done
        @test dead_record.totals.crash == 0
        @test init_record.who == "device 2 (BadInit)" && init_record.task_state === :done
        @test init_record.totals.crash == 1 && orphaned(init_record)
    end
end
