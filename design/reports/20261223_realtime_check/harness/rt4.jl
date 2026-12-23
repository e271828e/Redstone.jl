# rt4.jl: rt3.jl of design/reports/20261222_lateness_campaign, ported so that one file runs on 4d330e95 and on
# the streamlined tree. NEW tells them apart by a name the campaign added. Added keys:
#   alg=rk4|bs3      the method
#   small=<n>        n pairs of cheap components beside the cells: an oscillator and a discrete controller each
#   event=bool|localized event_at=5 event_period=0.01 events=1   units whose event first fires at event_at and
#                    then every period, neither warm-up reaching it
#   device=hil40     waits for each boundary and stages 40 faces, in two calls of 32 and 8, which allocate nothing
#   device=sig4      waits for each boundary and reads 4 signals by path off its snapshot
#   cold=on          no warm-up: the measured run is the process's first
# `hits` counts the calls of the replaced methods, so a variant that did not take effect shows as 0.
#   device=wake   two devices that wait for each boundary and one that reads `latest` in a hot loop
#   device=spin   a device that spins and stages nothing
#   wake=today|try|poll|none   how a waiting device learns of a boundary (see `replace_wake!`)
#   sched=<bytes> sched_fit=on|off   a young collection in the pacer's wait (see `schedule_collections!`)
#   load=<n>      busy processes beside the measured run (spin.c)
#   iters=<n>     the compute's count, in place of a calibration
#   spawn=on|pin  `run!` on a spawned task, not the root one; pin keeps it on thread 2
#   prio=on       sample the scheduler priority of the loop's thread at each frame's first stamp
# Each stamp also holds the loop thread's CPU time and its core, so a long frame can be told apart
# as time off the core or a slow core.
# One paced run, one result line.
#   julia -t auto --startup-file=no --project=<repo>/test rt.jl <repo> key=value...
# Keys: cells (10240), hz (1000), seconds (20), log (off|on|small),
#       device (none|tail|gui|churn|gui+churn|noisy), churn_mb (20, MB/s the churn device allocates),
#       busy (0.5, the fraction of a frame the model computes), safepoint (on|off),
#       tol_us (200), label.
# A prototype's own keywords: `init:<name>=<julia expr>` and `run:<name>=<julia expr>`, each
# evaluated in Main after the fixtures load and passed to the measured `init!` or `run!`,
# as in  init:log='reads(q = get_output("stamp", :q))'  or  run:collect=true.
# It reads no framework internals beyond `latest(sim).status.pacer` and `sim.run.frame`,
# so it runs unchanged on every prototype worktree.
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff, JSON, Statistics
const NEW = isdefined(Redstone, :_take_batch!)
const HITS = Ref(0)
const COMPILE0 = Ref(UInt64(0)); compile_ns() = Base.cumulative_compile_time_ns()[1]
const REPO = ARGS[1]
include(joinpath(REPO, "test", "imports.jl")); include(joinpath(REPO, "test", "fixtures.jl"))
const OPT = Dict{String,String}(split(a, "=", limit = 2)[1] => split(a, "=", limit = 2)[2] for a in ARGS[2:end])
opt(k, d) = get(OPT, k, d)

# --- the model: `cells` Float64 cells in 64-wide ports, plus one stamping component ---
struct Wide{N} <: AbstractComponent end
x_init(::Wide) = (q = 0.0,)
y_types(::Wide{N}) where {N} = (v = SVector{N,Float64},)
y_state(::Wide{N}, (; x)) where {N} = (v = SVector{N,Float64}(ntuple(_ -> x.q, Val(N))),)
x_deriv(::Wide, (; x)) = (q = 1.0,)

# Stamps wall time at every derivative and output evaluation, into preallocated memory.
const STAMP_T = Float64[]; const STAMP_W = UInt64[]; const STAMP_KIND = UInt8[]
# The current priority of the calling thread, THREAD_EXTENDED_INFO's pth_curpri.
const PRIO_ON = Ref(false); const PRIO = zeros(Int, 128); const PRIO_BUF = zeros(Int32, 28); const PRIO_N = Ref{Cuint}(28)
function note_priority!()
    PRIO_N[] = 28
    port = ccall(:pthread_mach_thread_np, Cuint, (Ptr{Cvoid},), ccall(:pthread_self, Ptr{Cvoid}, ()))
    ccall(:thread_info, Cint, (Cuint, Cint, Ptr{Int32}, Ptr{Cuint}), port, 5, PRIO_BUF, PRIO_N) == 0 &&
        (PRIO[clamp(PRIO_BUF[10], 0, 127) + 1] += 1)
    nothing
end
const STAMP_C = UInt64[]; const STAMP_P = UInt8[]
thread_cpu_ns() = ccall(:clock_gettime_nsec_np, UInt64, (Cint,), 16)      # CLOCK_THREAD_CPUTIME_ID
const CORE = Ref{Csize_t}(0)
core() = (ccall(:pthread_cpu_number_np, Cint, (Ptr{Csize_t},), CORE); CORE[] % UInt8)
const STAMP_N = Ref(0); const STAMP_ON = Ref(false)
# The loop's thread, noted at each stamp, which runs on the loop's task: the first
# id and stickiness, then a count of moves to another thread.
const LOOP_TID = Ref(0); const LOOP_STICKY = Ref(false); const LOOP_MOVES = Ref(0)
@inline function note_loop_thread!()
    tid = Threads.threadid()
    if LOOP_TID[] == 0
        LOOP_TID[] = tid; LOOP_STICKY[] = current_task().sticky
    elseif tid != LOOP_TID[]
        LOOP_MOVES[] += 1; LOOP_TID[] = tid
    end
    nothing
end
@inline function stamp!(t, kind::UInt8)
    STAMP_ON[] || return nothing
    note_loop_thread!()
    i = STAMP_N[] + 1
    i > length(STAMP_T) && return nothing
    @inbounds STAMP_T[i] = t; @inbounds STAMP_W[i] = time_ns(); @inbounds STAMP_KIND[i] = kind
    @inbounds STAMP_C[i] = thread_cpu_ns(); @inbounds STAMP_P[i] = core()
    PRIO_ON[] && kind == 0x02 && note_priority!()
    STAMP_N[] = i
    nothing
end
struct Stamp <: AbstractComponent end
x_init(::Stamp) = (q = 0.0,)
y_types(::Stamp) = (q = Float64,)
y_state(::Stamp, (; x, t)) = (t isa Float64 && stamp!(t, 0x01); (q = x.q,))
# The model's stand-in compute: each derivative call spins a fixed count of iterations,
# calibrated to a quarter of `busy` of the frame, allocating nothing. A count, not a
# time, so a pause inside the compute lengthens it. It polls the safepoint as it spins,
# the conservative case: a collection another thread asks for can then stop the loop
# anywhere in its compute. `safepoint=off` drops the poll, and the collector must wait
# for the loop instead.
const BURN_ITERS = Ref(0); const BURN_POLL = Ref(true); const BURN_SINK = Ref(UInt64(0))
@noinline function spin(n::Int, poll::Bool)
    acc = UInt64(0)
    for _ in 1:n
        acc += time_ns() & 0x1
        poll && GC.safepoint()
    end
    acc
end
@inline burn!() = (STAMP_ON[] && (BURN_SINK[] += spin(BURN_ITERS[], BURN_POLL[])); nothing)
function calibrate(target_ns, poll)
    spin(1000, poll)
    best = Inf
    for _ in 1:20
        t0 = time_ns(); spin(100_000, poll); best = min(best, (time_ns() - t0) / 100_000)
    end
    round(Int, target_ns / best)
end
x_deriv(::Stamp, (; x, t)) = (t isa Float64 && (stamp!(t, 0x02); burn!()); (q = 0.0,))

# Four root inputs for the staging device, `sink=on` or a device named `hil`.
struct Sink <: AbstractComponent end
x_init(::Sink) = nothing
u_types(::Sink) = (a = Float64, b = Float64, c = SVector{3,Float64}, d = Float64)
y_types(::Sink) = (y = Float64,)
y_feedthrough(::Sink, (; u)) = (y = u.a + u.b + u.c[1] + u.d,)

# A unit whose event first fires at `at` seconds and then every `period`: G = Bool for a plain event, Float64 for a localized one.
struct Tripper{G} <: AbstractComponent
    at::Float64
    period::Float64
end
x_init(u::Tripper) = (q = -u.at,)
m_init(::Tripper) = (n = 0,)
y_types(::Tripper) = (n = Int,)
y_state(::Tripper, (; m)) = (n = m.n,)
x_deriv(::Tripper, _) = (q = 1.0,)
tripped(u, (; x, m)) = (TRIPS[] += STAMP_ON[]; (x = (q = x.q - u.period,), m = (n = m.n + 1,)))
state_events(::Tripper{Bool}) = (trip = StateEvent((_, (; x)) -> x.q >= 0.0, tripped),)
state_events(::Tripper{Float64}) = (trip = StateEvent((_, (; x)) -> x.q, tripped),)
const TRIPS = Ref(0)

struct Tank <: AbstractComponent end
x_init(::Tank) = (q = 0.0,)
u_types(::Tank) = (u = Float64,)
y_types(::Tank) = (q = Float64,)
y_state(::Tank, (; x)) = (q = x.q,)
x_deriv(::Tank, (; x, u)) = (q = u.u - x.q,)

struct Osc <: AbstractComponent; w::Float64; end
x_init(::Osc) = (r = SVector(1.0, 0.0),)
y_types(::Osc) = (r = SVector{2,Float64},)
y_state(::Osc, (; x)) = (r = x.r,)
x_deriv(o::Osc, (; x)) = (r = SVector(-o.w * x.r[2], o.w * x.r[1]),)
struct Ctl{N} <: AbstractComponent; k::Float64; end      # N tells types apart
s_init(::Ctl) = (n = 0, e = 0.0)
u_types(::Ctl) = (r = SVector{2,Float64},)
y_types(::Ctl) = (c = Float64,)
y_state(c::Ctl, (; s)) = (c = c.k * s.e,)
s_update(::Ctl, (; s, u)) = (n = s.n + 1, e = u.r[1])

function model(cells, sink; small = 0, events = 0, event = Bool, at = 5.0, period = 0.01, tanks = 0)
    comps = Pair{Symbol,Any}[Symbol(:w, i) => Wide{64}() for i in 1:cells ÷ 64]
    push!(comps, :stamp => Stamp())
    inputs = Pair{String,String}[]; wires = Pair{String,String}[]; rates = Pair{Symbol,Any}[]
    if sink
        push!(comps, :sink => Sink()); append!(inputs, [k => "sink/$k" for k in ("a", "b", "c", "d")])
    end
    for i in 1:small
        push!(comps, Symbol(:o, i) => Osc(1 + i / 100), Symbol(:d, i) => Ctl{i % 8}(0.5))
        push!(wires, "o$i/r" => "d$i/r"); push!(rates, Symbol(:d, i) => Absolute((1, 2, 5, 10)[mod1(i, 4)] // 1000))
    end
    for i in 1:events; push!(comps, Symbol(:e, i) => Tripper{event}(at, period)); end
    for i in 1:tanks; push!(comps, Symbol(:t, i) => Tank()); push!(inputs, "i$i" => "t$i/u"); end
    Group((; comps...); input_wires = Tuple(inputs), local_wires = Tuple(wires), sample_times = (; rates...))
end

# The collector's stamps, from gcstamp.c beside this file.
const GCLIB = Base.Libc.Libdl.dlopen(joinpath(@__DIR__, "libgcstamp.dylib"))
GCS(s) = Base.Libc.Libdl.dlsym(GCLIB, s)
function gc_stamps!(on::Bool)
    on && ccall(GCS(:gcstamp_reset), Cvoid, (Ptr{Cvoid},), cglobal(:jl_hrtime))
    ccall(:jl_gc_set_cb_pre_gc, Cvoid, (Ptr{Cvoid}, Cint), GCS(:gcstamp_pre), on)
    ccall(:jl_gc_set_cb_post_gc, Cvoid, (Ptr{Cvoid}, Cint), GCS(:gcstamp_post), on)
end

# --- the stand-in for a GUI bridge: 60 Hz, holds the snapshot, encodes a slice as JSON ---
mutable struct BridgeStandIn <: AbstractDevice
    renders::Int
    bytes::Int
end
function loop(dev::BridgeStandIn, handle)
    held = nothing
    while running(handle)
        sleep(1 / 60)
        snapshot = latest(handle)
        snapshot === nothing && continue
        held = snapshot                                   # a front end holds what it draws
        block = getfield(snapshot.table.blocks, Symbol("Core.Float64"))
        slice = Dict{String,Any}("t" => snapshot.t, "frame" => snapshot.frame,
                                 "values" => block[1:min(256, length(block))])
        dev.bytes += sizeof(JSON.json(slice))
        dev.renders += 1
    end
    nothing
end

# A device that allocates at a steady rate at phases unrelated to the frame, as a bridge
# serializing whole snapshots would: 64 kB pieces, dropped at once.
mutable struct Churn <: AbstractDevice
    mb_per_s::Float64
    pieces::Int
end
function loop(dev::Churn, handle)
    per_ms = max(1, round(Int, dev.mb_per_s * 1e6 / 65536 / 1000))
    sink = Vector{UInt8}[]
    while running(handle)
        sleep(0.001)
        for _ in 1:per_ms
            push!(sink, Vector{UInt8}(undef, 65536)); dev.pieces += 1
        end
        empty!(sink)
    end
    nothing
end

# A device that reports one `MalformedDatum` at every boundary it sees, for the
# paced promotion figure of the status log (decision 8).
mutable struct Noisy <: AbstractDevice
    reports::Int
end
function loop(dev::Noisy, handle)
    while running(handle)
        wait_next_snapshot(handle)
        running(handle) || break
        report!(handle, MalformedDatum("a boundary's report")); dev.reports += 1
    end
    nothing
end

# The shape of a hardware-in-the-loop device: at every boundary it waits for the
# snapshot and stages its four inputs. It allocates nothing of its own.
mutable struct Hil <: AbstractDevice
    stages::Int
end
function loop(dev::Hil, handle)
    while running(handle)
        snapshot = wait_next_snapshot(handle)
        running(handle) || break
        snapshot === nothing && continue
        t = Float64(snapshot.t)
        stage!(handle, "a" => t, "b" => 2t, "c" => SVector(t, t, t), "d" => -t); dev.stages += 1
    end
    nothing
end

# Forty faces at every boundary. A splat past 32 pairs allocates at its caller on either tree, so two calls.
mutable struct Hil40 <: AbstractDevice
    stages::Int
end
const FACES40 = ntuple(i -> "i$i", Val(40))
function loop(dev::Hil40, handle)
    while running(handle)
        snapshot = wait_next_snapshot(handle)
        running(handle) || break
        snapshot === nothing && continue
        t = Float64(snapshot.t)
        stage!(handle, ntuple(i -> FACES40[i] => t + i, Val(32))...)
        stage!(handle, ntuple(i -> FACES40[32+i] => t - i, Val(8))...); dev.stages += 1
    end
    nothing
end
# A device that reads four signals by path at every boundary, off its own snapshot.
mutable struct Sig4 <: AbstractDevice
    reads::Int
    sum::Float64
end
function loop(dev::Sig4, handle)
    while running(handle)
        snapshot = wait_next_snapshot(handle)
        running(handle) || break
        snapshot === nothing && continue
        dev.sum += signal(snapshot, "stamp", :q)::Float64 + signal(snapshot, "stamp", :q)::Float64 +
                   signal(snapshot, "stamp", :q)::Float64 + signal(snapshot, "stamp", :q)::Float64
        dev.reads += 4
    end
    nothing
end

# A device that stages its four inputs in a hot loop, never waiting (staging's
# garbage, accepting figure 4). On the ruled cell `count=on` replaces `_drain!`
# by a copy that counts the frame tops that found a stage in flight.
# It counts its passes on the loop's thread and its moves between threads, kept
# from its last call of `loop`, the measured run's.
mutable struct HotStager <: AbstractDevice
    @atomic stages::Int
    on_loop::Int
    changes::Int
end
function loop(dev::HotStager, handle)
    k = 0.0; on_loop = 0; changes = 0; last_tid = Threads.threadid()
    while running(handle)
        k += 1.0
        stage!(handle, "a" => k, "b" => 2k, "c" => SVector(k, k, k), "d" => -k); @atomic dev.stages += 1
        tid = Threads.threadid()
        on_loop += tid == LOOP_TID[]
        tid == last_tid || (changes += 1; last_tid = tid)
    end
    dev.on_loop = on_loop; dev.changes = changes
    nothing
end
# The hot stager's shape without the staging.
mutable struct Spinner <: AbstractDevice
    @atomic passes::Int
end
function loop(dev::Spinner, handle)
    while running(handle)
        for _ in 1:20; ccall(:jl_cpu_pause, Cvoid, ()); end
        @atomic dev.passes += 1
        GC.safepoint()
    end
    nothing
end
# The polling device of wake_stalls.jl: it reads the newest snapshot over and over.
mutable struct HotReader <: AbstractDevice
    reads::Int
end
function loop(dev::HotReader, handle)
    while running(handle)
        latest(handle); dev.reads += 1
        for _ in 1:500; ccall(:jl_cpu_pause, Cvoid, ()); end
        GC.safepoint()
    end
    nothing
end
# A waiting device that counts the boundaries it saw.
mutable struct Waiter <: AbstractDevice
    seen::Int
end
function loop(dev::Waiter, handle)
    while running(handle)
        wait_next_snapshot(handle); dev.seen += 1
    end
    nothing
end

const WAKE_COUNT = Threads.Atomic{Int}(0)     # wake=poll: the count the devices read
const WAKE_MISSED = Ref(0)                    # wake=try: boundaries whose wake was skipped
# try: the loop takes the lock only if it is free, and otherwise skips the wake.
# poll: the loop bumps an atomic count, and a device reads it on a 1 ms sleep.
# none: the loop wakes nobody, and a waiting device parks until the run stops.
function replace_wake!(way::Symbol)
    tail = way === :try ? quote
            control.counter += 1
            if trylock(control.wake)
                try; notify(control.wake); finally; unlock(control.wake); end
            else
                Main.WAKE_MISSED[] += 1
            end
        end : quote
            control.counter += 1
            Main.WAKE_COUNT[] = control.counter
        end
    signature = NEW ? :(publish!(sim::Simulation, pacer::Union{Nothing,Pacer} = nothing)) :
                      :(publish!(sim::Simulation, roster::Vector{RosterEntry}, pacer::Union{Nothing,Pacer} = nothing))
    status = NEW ? :(_status!(snapshot.status.writers, sim)) : :(_status!(snapshot.status.writers, sim, roster))
    @eval Redstone function $(signature.args[1])($(signature.args[2:end]...))
        Main.HITS[] += 1
        plane, control, run = sim.data_plane, sim.control, sim.run
        snapshot = plane.pool[plane.next_pooled]
        snapshot.t, snapshot.frame, snapshot.boundary = sim.model.exec.clock.t, run.frame, run.boundary
        snapshot.counter = control.counter + 1
        capture_table!(snapshot.table, sim.model.exec.table)
        snapshot.status = FrameworkStatus($status, PacerStatus(pacer))
        run.boundary += 1
        _install!(plane, snapshot)
        log!(run.log, snapshot)
        $tail
        nothing
    end
    way === :try && return
    body = way === :poll ? quote
            while Main.WAKE_COUNT[] <= handle.last_seen && !(@atomic control.stopped)
                sleep(0.001)
            end
            handle.last_seen = Main.WAKE_COUNT[]
        end : quote
            lock(control.wake)
            try
                while !(@atomic control.stopped); wait(control.wake); end
            finally
                unlock(control.wake)
            end
        end
    cell = NEW ? :(handle.writer.diag) : :(handle.diag_cell)
    @eval Redstone function wait_next_snapshot(handle::DeviceHandle)
        _beat!($cell)
        control = handle.control
        $body
        snapshot = latest(handle)
        snapshot === nothing || (handle.last_seen = max(handle.last_seen, snapshot.counter))
        snapshot
    end
end

const SCHED_BYTES = Ref(0); const SCHED_FIT = Ref(true)
const SCHED_LAST = Ref(0); const SCHED_RAN = Ref(0); const SCHED_UNFIT = Ref(0)
const SCHED_PAUSES = fill(0.0, 8)             # the last requested collections, seconds
# A young collection at the head of the wait, once `sched` bytes were allocated since the last one it
# asked for and, under sched_fit=on, once the wait covers 1.25 times the longest of the last eight.
function maybe_collect!(remaining::Float64)
    bytes = Int(Base.gc_bytes())
    bytes - SCHED_LAST[] >= SCHED_BYTES[] || return nothing
    if SCHED_FIT[] && remaining < 1.25 * maximum(SCHED_PAUSES)
        SCHED_UNFIT[] += 1
        # one entry decays, so a single long pause cannot end the schedule for good
        SCHED_PAUSES[1 + SCHED_UNFIT[] % 8] *= 0.99
        return nothing
    end
    t0 = time_ns(); GC.gc(false); SCHED_RAN[] += 1
    SCHED_PAUSES[1 + SCHED_RAN[] % 8] = (time_ns() - t0) / 1e9
    SCHED_LAST[] = bytes
    nothing
end
function schedule_collections!()
    @eval Redstone function wait_deadline!(control::Control, pacer::Pacer, loop_diag::DiagCell, t::Float64,
                                           h::Float64)
        Main.HITS[] += 1
        p = @atomic control.pace
        p == pacer.pace || reanchor!(pacer, t, p)
        isinf(p) && return nothing
        t == pacer.t_anchor && return nothing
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
        Main.maybe_collect!(deadline - now)
        remaining = deadline - (@atomic control.margin) - _wall_now()
        remaining > 0 && sleep(remaining)
        while _wall_now() < deadline
            GC.safepoint()
        end
        pacer.waits += 1
        pacer.waited += _wall_now() - now
        nothing
    end
end

# A device that starts staging its four inputs at every boundary `late_s` seconds
# into the measured run, through a body reached by a dynamic call: the body and
# the `stage!` it calls compile then, on the device's task, inside the paced run,
# unless `precompile=on` compiled `stage!`'s call shape before the run.
mutable struct LateStager <: AbstractDevice
    from_t::Float64
    body::Any
    started_ns::UInt64
    first_stage_ms::Float64
    stages::Int
end
function loop(dev::LateStager, handle)
    while running(handle)
        snapshot = wait_next_snapshot(handle)
        running(handle) || break
        snapshot === nothing && continue
        STAMP_ON[] && Float64(snapshot.t) ≥ dev.from_t || continue
        dev.started_ns = time_ns()
        return dev.body(dev, handle, snapshot)
    end
    nothing
end
function late_body(dev::LateStager, handle, snapshot)
    t = Float64(snapshot.t)
    stage!(handle, "a" => t, "b" => 2t, "c" => SVector(t, t, t), "d" => -t); dev.stages += 1
    dev.first_stage_ms = (time_ns() - dev.started_ns) / 1e6     # the dispatch, compile and stage
    while running(handle)
        snapshot = wait_next_snapshot(handle)
        running(handle) || break
        snapshot === nothing && continue
        t = Float64(snapshot.t)
        stage!(handle, "a" => t, "b" => 2t, "c" => SVector(t, t, t), "d" => -t); dev.stages += 1
    end
    nothing
end
const LATE_SHAPE = (Pair{String,Float64}, Pair{String,Float64}, Pair{String,SVector{3,Float64}},
                    Pair{String,Float64})

const SKIP_TOPS = Int[]           # the frame top of each skip, capacity reserved before the run
const SKIPS = zeros(Int, 2)       # tried, skipped: the loop's task alone writes them
function count_drains!()
    NEW && return @eval Redstone function _take_batch!(writer::Writer, waits::Bool)
        fill!(writer.taken.touched, false)
        waits || (Main.HITS[] += 1)
        waits || !writer.is_device || (Main.SKIPS[1] += 1)
        while true
            old, taken = @atomicreplace :acquire :monotonic writer.word CELL_PENDING => CELL_BUSY
            taken && break
            waits || !writer.is_device || old != CELL_BUSY ||
                (Main.SKIPS[2] += 1; push!(Main.SKIP_TOPS, Main.SKIPS[1]))
            waits && (@atomic :monotonic writer.word) != CELL_EMPTY || return false
            yield()
        end
        writer.pending, writer.taken = writer.taken, writer.pending
        @atomic :release writer.word = CELL_EMPTY
        true
    end
    @eval Redstone function _drain!(table, writer::Writer, trc, writer_index::Int)
        cell = writer.cell
        Main.SKIPS[1] += 1; Main.HITS[] += 1
        old, taken = GC.@preserve cell unsafe_replace!(_cell_address(cell), CELL_PENDING, CELL_BUSY,
                                                       :acquire, :monotonic)
        taken || (old == CELL_BUSY && (Main.SKIPS[2] += 1; push!(Main.SKIP_TOPS, (Main.SKIPS[1] + 1) ÷ 2));
                  return false)
        batch = _held_batch(cell)
        _leave!(cell, CELL_EMPTY)
        _record_and_apply!(table, writer.addrs, batch, trc, writer_index)
        true
    end
end

pct(v, q) = isempty(v) ? NaN : sort(v)[clamp(ceil(Int, q * length(v)), 1, length(v))]

# A device that crashed, or a stand-in that never rendered, ends the process with an
# error, so a run without its device's load cannot pass for one with it.
function check_devices(sim, dev, when)
    for record in latest(sim).status.writers
        record.totals.crash == 0 && continue
        causes = [sprint(showerror, d.cause) for d in record.recent if hasproperty(d, :cause)]
        error("DEVICE CRASH $when: writer $(record.who), $(record.totals.crash) crash(es): ",
              first(join(causes, " | "), 600))
    end
    dev === nothing || dev.renders > 0 || error("DEVICE IDLE $when: the GUI stand-in never rendered")
end

# One call shape for the paced warm-up and the measured run, so nothing compiles in the second.
# spawn=pin keeps the spawned task on thread 2, so it differs from the root task's run in its thread alone.
function paced!(sim, t_end, kw)
    opt("spawn", "off") == "off" && return run!(sim; pace = 1, t_end, kw...)
    OPT["spawn"] == "on" && return fetch(Threads.@spawn run!(sim; pace = 1, t_end, kw...))
    task = Task(() -> run!(sim; pace = 1, t_end, kw...))
    task.sticky = true
    ccall(:jl_set_task_tid, Cint, (Any, Cint), task, 1)
    fetch(schedule(task))
end

function main()
    cells = parse(Int, opt("cells", "10240")); hz = parse(Int, opt("hz", "1000"))
    seconds = parse(Float64, opt("seconds", "20")); tol = parse(Float64, opt("tol_us", "200"))
    logmode = opt("log", "off"); device = opt("device", "none")
    busy = parse(Float64, opt("busy", "0.5")); BURN_POLL[] = opt("safepoint", "on") == "on"
    BURN_ITERS[] = haskey(OPT, "iters") ? parse(Int, OPT["iters"]) : calibrate(busy * 1e9 / hz / 4, BURN_POLL[])
    SCHED_BYTES[] = parse(Int, opt("sched", "0")); SCHED_FIT[] = opt("sched_fit", "on") == "on"

    # the base tree takes the bare `log`, the run log's tree the two switches
    off = opt("api", "new") == "old" ? (; log = false) : (; log_signals = false, log_status = false)
    initkw = logmode == "off" ? off : logmode == "small" ? (; log_max = 4096) : (;)
    extra(prefix) = NamedTuple(Symbol(k[length(prefix)+1:end]) => Core.eval(Main, Meta.parse(v))
                               for (k, v) in OPT if startswith(k, prefix))
    initkw = merge(initkw, extra("init:")); runkw = extra("run:")
    sink = occursin("hil", device) || occursin("hot", device) || occursin("late", device) ||
           opt("sink", "off") == "on"
    small = parse(Int, opt("small", "0")); event = opt("event", "off")
    events = event == "off" ? 0 : parse(Int, opt("events", "1"))
    tanks = device == "hil40" ? 40 : 0; device == "hil40" && (sink = false)
    root = model(cells, sink; small, events, tanks, event = event == "localized" ? Float64 : Bool,
                 at = parse(Float64, opt("event_at", "5")), period = parse(Float64, opt("event_period", "0.01")))
    method = opt("alg", "rk4") == "bs3" ? (; algorithm = BS3(), h_min = 1 // 10^7) : (;)
    base_step = small > 0 ? (; Δt_base = 1 // hz) : (;)
    sim = Simulation(root; Δt_frame = 1 // hz, method..., base_step...)
    zero_inputs = sink ? (a = 0.0, b = 0.0, c = SVector(0.0, 0.0, 0.0), d = 0.0) :
                  tanks > 0 ? (; (Symbol(:i, i) => 0.0 for i in 1:tanks)...) : (;)
    cond = isempty(zero_inputs) ? () : (set(u = zero_inputs),)
    dev = nothing
    device == "tail" && attach!(sim, TailProbe(), NoClaim())
    occursin("gui", device) && (dev = BridgeStandIn(0, 0); attach!(sim, dev, NoClaim()))
    noisy = occursin("noisy", device) ? Noisy(0) : nothing
    noisy === nothing || attach!(sim, noisy, NoClaim())
    hil = device == "hil40" ? Hil40(0) : occursin("hil", device) ? Hil(0) : nothing
    hil === nothing || attach!(sim, hil, hil isa Hil40 ? Enumerated(FACES40...) : Enumerated("a", "b", "c", "d"))
    sig = occursin("sig4", device) ? Sig4(0, 0.0) : nothing
    sig === nothing || attach!(sim, sig, NoClaim())
    hot = occursin("hot", device) ? HotStager(0, 0, 0) : nothing
    hot === nothing || attach!(sim, hot, Enumerated("a", "b", "c", "d"))
    spinner = device == "spin" ? Spinner(0) : nothing
    spinner === nothing || attach!(sim, spinner, NoClaim())
    waiters = device == "wake" ? (Waiter(0), Waiter(0)) : ()
    foreach(w -> attach!(sim, w, NoClaim()), waiters)
    reader = device == "wake" ? HotReader(0) : nothing
    reader === nothing || attach!(sim, reader, NoClaim())
    occursin("churn", device) && attach!(sim, Churn(parse(Float64, opt("churn_mb", "20")), 0), NoClaim())
    late_dev = occursin("late", device) ? LateStager(parse(Float64, opt("late_s", "5")), late_body, 0, NaN, 0) :
           nothing
    late_handle = late_dev === nothing ? nothing : attach!(sim, late_dev, Enumerated("a", "b", "c", "d"))
    if opt("cold", "off") == "off"
        init!(sim, cond...; initkw...); run!(sim; t_end = 0.2, runkw...)              # compile, unpaced
        check_devices(sim, nothing, "in the unpaced warm-up")
        init!(sim, cond...; initkw...); paced!(sim, 0.2, runkw)    # compile, paced
        check_devices(sim, dev, "in the paced warm-up")
    end
    late_dev === nothing || opt("precompile", "off") == "off" ||
        precompile(stage!, (typeof(late_handle), LATE_SHAPE...)) || error("PRECOMPILE FAILED")
    init!(sim, cond...; initkw...)
    frames = round(Int, seconds * hz)
    resize!(STAMP_T, 16 * frames); resize!(STAMP_W, 16 * frames); resize!(STAMP_KIND, 16 * frames)
    resize!(STAMP_C, 16 * frames); resize!(STAMP_P, 16 * frames)
    foreach(v -> fill!(v, 0), (STAMP_T, STAMP_W, STAMP_KIND, STAMP_C, STAMP_P))   # map the pages now
    STAMP_N[] = 0
    empty!(SKIP_TOPS); sizehint!(SKIP_TOPS, 2frames)
    nload = parse(Int, opt("load", "0"))
    procs = [run(`$(joinpath(@__DIR__, "spin")) $(ceil(Int, seconds) + 30)`; wait = false) for _ in 1:nload]
    nload > 0 && sleep(1)
    WAKE_MISSED[] = 0; foreach(w -> w.seen = 0, waiters); reader === nothing || (reader.reads = 0)
    fill!(PRIO, 0); PRIO_ON[] = opt("prio", "off") == "on"
    SCHED_RAN[] = 0; SCHED_UNFIT[] = 0; fill!(SCHED_PAUSES, 0.0)
    GC.gc(); GC.gc()
    SCHED_LAST[] = Int(Base.gc_bytes())
    g0 = Base.gc_num(); b0 = Base.gc_bytes()
    hil === nothing || (hil.stages = 0)
    hot === nothing || (@atomic hot.stages = 0)
    sig === nothing || (sig.reads = 0)
    fill!(SKIPS, 0); HITS[] = 0; TRIPS[] = 0
    LOOP_TID[] = 0; LOOP_MOVES[] = 0
    gc_stamps!(true)
    STAMP_ON[] = true; GC.enable_logging(true)
    Base.cumulative_compile_timing(true); COMPILE0[] = compile_ns()
    paced!(sim, seconds, runkw)
    compiled_ms = (compile_ns() - COMPILE0[]) / 1e6
    GC.enable_logging(false); STAMP_ON[] = false
    gc_stamps!(false)
    g1 = Base.gc_num(); b1 = Base.gc_bytes()
    foreach(kill, procs); foreach(wait, procs)
    d = Base.GC_Diff(g1, g0)
    pacer = latest(sim).status.pacer
    done = sim.run.frame
    check_devices(sim, dev, "in the measured run")

    # per frame: its start is the first stamp strictly inside its span, RK4's second
    # stage (the evaluations at the top time run before the pacer's wait), its end
    # the first output stamp at the next top, just ahead of publication
    h = 1 / hz
    starts = fill(typemax(UInt64), done); ends = fill(typemax(UInt64), done)
    si = zeros(Int, done); ei = zeros(Int, done)      # the stamps behind `starts` and `ends`
    for i in 1:STAMP_N[]
        k = STAMP_T[i] * hz
        r = round(Int, k)
        if abs(k - r) < 1e-6
            STAMP_KIND[i] == 0x01 && 1 ≤ r ≤ done && STAMP_W[i] < ends[r] && (ends[r] = STAMP_W[i]; ei[r] = i)
        else
            f = floor(Int, k) + 1
            1 ≤ f ≤ done && starts[f] == typemax(UInt64) && (starts[f] = STAMP_W[i]; si[f] = i)
        end
    end
    ok = [k for k in 1:done if starts[k] != typemax(UInt64)]
    # lateness against the schedule, the anchor estimated as the tightest start,
    # re-anchored as the pacer does past five frames of debt
    offs = [starts[k] / 1e9 - (k - 1) * h for k in ok]
    anchor = minimum(offs[1:min(end, 200)])
    late = Float64[]; shifts = 0
    for o in offs
        l = o - anchor
        l < 0 && (anchor = o; l = 0.0)
        l > 5h && (anchor = o; shifts += 1)
        push!(late, l * 1e6)
    end
    compute = [(ends[k] - starts[k]) / 1e3 for k in ok if ends[k] != typemax(UInt64) && ends[k] > starts[k]]
    # A stall, from one frame's start to the next one's. The loop computes and then spins, so its thread
    # is on a core the whole time unless it parks or loses the core. `stall_off` counts the frames whose
    # thread was off its core more than 100 us. `stall_slow` counts those that computed more than 100 us
    # longer than the median and were off it 50 us at most: a slow core, or a pause at a safepoint
    # that spins. `ecore` is the frames whose compute started on a core other than the commonest.
    p50c = pct(compute, 0.5)
    span(a, b) = (Int(STAMP_W[b]) - Int(STAMP_W[a]) - (Int(STAMP_C[b]) - Int(STAMP_C[a]))) / 1e3
    us(x) = round(x, digits = 1)
    offs_us = Float64[]; slow = 0; off_n = 0; hit = 0; stall_lines = String[]
    cores = Dict{Int,Int}(); moves = 0
    for m in eachindex(ok)
        k = ok[m]; a = si[k]
        cores[STAMP_P[a]] = get(cores, STAMP_P[a], 0) + 1
        b = m < length(ok) && ok[m+1] == k + 1 ? si[k+1] : ei[k]
        (b == 0 || b <= a) && continue
        STAMP_P[a] == STAMP_P[b] || (moves += 1)
        off = span(a, b); push!(offs_us, off)
        comp = ei[k] > a ? (ends[k] - starts[k]) / 1e3 : NaN
        o = off > 100; s = !o && comp - p50c > 100 && off <= 50
        off_n += o; slow += s
        o || comp - p50c > 100 || (m > 1 && late[m] > 100 && late[m-1] <= 100) || continue
        hit += 1
        length(stall_lines) < 24 && push!(stall_lines, string(k, ":", round(Int, late[m]), ":", round(comp; digits = 0), ":",
                                          round(Int, off), ":", STAMP_P[a], ">", STAMP_P[b]))
    end
    isempty(stall_lines) || println("LATE stall frame:late:compute:off:cores ", join(stall_lines, " "))
    haskey(OPT, "dump") && open(OPT["dump"], "w") do io      # one line a frame, for the tabulator
        println(io, "frame,late_us,compute_us,off_us,core,core_next")
        for m in eachindex(ok)
            k = ok[m]; a = si[k]; b = m < length(ok) && ok[m+1] == k + 1 ? si[k+1] : ei[k]
            b > a && println(io, k, ",", us(late[m]), ",", ei[k] > a ? us((ends[k] - starts[k]) / 1e3) : NaN, ",",
                             us(span(a, b)), ",", STAMP_P[a], ",", STAMP_P[b])
        end
    end
    core_text = join((string(c, "x", n) for (c, n) in sort!(collect(cores); by = last, rev = true)), ",")
    worst = [string(ok[i], ":", round(Int, late[i])) for i in eachindex(late) if late[i] > 1000]
    isempty(worst) || println("LATE frame:us ", join(worst[1:min(end, 24)], " "))
    # Each collection against the schedule. `gc_phase` counts collections by where in
    # its frame's period one starts, in ten bins from one scheduled start to the next.
    # The frame's work fills the first `busy` of the period and the wait the rest.
    # `gc_cover` counts the collections under way at a scheduled start. A late frame is
    # `late_cover` when a pause overlaps the span from its scheduled start to its start,
    # `late_prev` when one ran in the period before and ended ahead of the scheduled
    # start, `late_chain` when the frame before it was late too, and `late_other` if none.
    ngc = Int(min(ccall(GCS(:gcstamp_npre), Cint, ()), ccall(GCS(:gcstamp_npost), Cint, ()), 65536))
    pres = copy(unsafe_wrap(Array, ccall(GCS(:gcstamp_pres), Ptr{UInt64}, ()), ngc)) ./ 1e9
    posts = copy(unsafe_wrap(Array, ccall(GCS(:gcstamp_posts), Ptr{UInt64}, ()), ngc)) ./ 1e9
    st = [starts[k] / 1e9 for k in ok]; sched = st .- late ./ 1e6
    hist = zeros(Int, 10); cover = 0
    for i in 1:ngc
        j = searchsortedlast(st, pres[i])
        j == 0 && continue
        j < length(st) && pres[i] ≥ sched[j+1] && (j += 1)
        hist[clamp(floor(Int, 10 * (pres[i] - sched[j]) / h) + 1, 1, 10)] += 1
        j < length(st) && pres[i] < sched[j+1] < posts[i] && (cover += 1)
    end
    late_n = 0; late_cover = 0; late_prev = 0; late_chain = 0
    for m in eachindex(late)
        late[m] > tol || continue
        late_n += 1
        if any(i -> pres[i] < st[m] && posts[i] > sched[m], 1:ngc); late_cover += 1
        elseif any(i -> sched[m] - h ≤ pres[i] && posts[i] ≤ sched[m], 1:ngc); late_prev += 1
        elseif m > 1 && late[m-1] > tol; late_chain += 1
        end
    end
    m_worst = argmax(late); k_worst = ok[m_worst]
    worst_t = (starts[k_worst] - starts[ok[1]]) / 1e9
    worst_compute = ends[k_worst] != typemax(UInt64) && ends[k_worst] > starts[k_worst] ?
                    (ends[k_worst] - starts[k_worst]) / 1e3 : NaN
    counted = opt("count", "off") == "on"
    worst_skip = counted ? string(k_worst in SKIP_TOPS) : "na"
    near_skips = counted ? string(count(k -> abs(k - k_worst) <= 2, SKIP_TOPS)) : "na"
    pause_us = (posts .- pres) .* 1e6
    println("RESULT label=", opt("label", "base"), " tree=", basename(REPO), " api=", NEW ? "new" : "old", " compiled_ms=", us(compiled_ms),
            " hits=", HITS[], " trips=", TRIPS[], " small=", small, " alg=", opt("alg", "rk4"), " cold=", opt("cold", "off"),
            " forgiven_us=", us(pacer.forgiven * 1e6), sig === nothing ? "" : string(" sig_reads=", sig.reads), " cells=", cells, " hz=", hz, " log=", logmode,
            " device=", device, " busy=", busy, " threads=", Threads.nthreads(), " gcthreads=", Threads.ngcthreads(), " frames=", done,
            " B_per_frame=", round(Int, (b1 - b0) / done),
            " gcs=", d.pause, " full=", d.full_sweep, " gc_total_ms=", round(d.total_time / 1e6, digits = 2),
            " heap_mb=", round(Int, Base.gc_live_bytes() / 2^20), " maxrss_mb=", round(Int, Sys.maxrss() / 2^20),
            " late_p50_us=", us(pct(late, 0.5)), " late_p99_us=", us(pct(late, 0.99)),
            " late_p999_us=", us(pct(late, 0.999)), " late_max_us=", us(maximum(late)),
            " late_over_tol=", count(>(tol), late), " tol_us=", tol,
            " compute_p50_us=", us(pct(compute, 0.5)), " compute_max_us=", us(maximum(compute)),
            " overruns=", pacer.overruns, " peak_debt_us=", us(pacer.peak_debt * 1e6),
            " reanchors=", pacer.reanchors, " shifts=", shifts,
            " gc_stamped=", ngc, " gc_phase=", join(hist, ","), " gc_cover=", cover,
            " late_cover=", late_cover, " late_prev=", late_prev, " late_chain=", late_chain,
            " late_other=", late_n - late_cover - late_prev - late_chain,
            " pause_cb_p50_us=", us(pct(pause_us, 0.5)), " pause_cb_max_us=", isempty(pause_us) ? NaN : us(maximum(pause_us)),
            " load=", nload, " wake=", opt("wake", "today"), " spawn=", opt("spawn", "off"), " iters=", BURN_ITERS[],
            " sched=", SCHED_BYTES[], " sched_fit=", opt("sched_fit", "on"), " sched_ran=", SCHED_RAN[], " sched_unfit=", SCHED_UNFIT[],
            " stall_hit=", hit, " stall_off=", off_n, " stall_slow=", slow, " off_p50_us=", us(pct(offs_us, 0.5)),
            " off_max_us=", us(maximum(offs_us)), " prio=", join((string(p - 1, "x", PRIO[p]) for p in sortperm(PRIO; rev = true)[1:4] if PRIO[p] > 0), ","), " core_moves=", moves, " cores=", core_text,
            isempty(waiters) ? "" : string(" seen=", join((w.seen for w in waiters), ","), " reads=", reader.reads, " wake_missed=", WAKE_MISSED[]),
            spinner === nothing ? "" : string(" spins=", spinner.passes),
            hil === nothing ? "" : string(" stages=", hil.stages),
            late_dev === nothing ? "" : string(" late_s=", late_dev.from_t, " precompile=", opt("precompile", "off"),
                                               " stages=", late_dev.stages,
                                               " first_stage_ms=", round(late_dev.first_stage_ms; digits = 2)),
            hot === nothing ? "" : string(" hot_stages=", hot.stages, " drains_tried=", SKIPS[1], " drains_skipped=", SKIPS[2],
                                          " hot_on_loop_thread=", hot.on_loop, " hot_thread_changes=", hot.changes),
            " loop_tid=", LOOP_TID[], " loop_sticky=", LOOP_STICKY[], " loop_moves=", LOOP_MOVES[],
            " worst_frame=", k_worst, " worst_t_s=", round(worst_t; digits = 3), " worst_late_us=", us(late[m_worst]),
            " worst_compute_us=", us(worst_compute), " worst_top_skipped=", worst_skip, " skips_within_2=", near_skips,
            dev === nothing ? "" : string(" renders=", dev.renders),
            noisy === nothing ? "" : string(" reports=", noisy.reports))
end

# At top level, so `main` starts in a world that holds the counting `_drain!`.
opt("count", "off") == "on" && count_drains!()
opt("wake", "today") == "today" || replace_wake!(Symbol(OPT["wake"]))
parse(Int, opt("sched", "0")) > 0 && schedule_collections!()
main()
