# place3.jl <where> <root> <lead> <load> <rep>: one paced run at 1 kHz, one RESULT line. After design/tools/bench/lateness.jl.
# Each step is stamped at its first derivative evaluation, which follows the pacer's wait, against its own deadline.
using Redstone, StaticArrays, Printf
import Redstone: AbstractComponent, x_init, y_types, y_state, x_deriv, Group, Simulation, init!, run!, latest, stop!,
    AbstractDevice, loop, running, wait_next_snapshot, attach!, AbstractBinding, is_input, claims,
    Pacer, _run_body!, _bind_policy
const WHERE, ROOT, LEAD, LOAD, REP = ARGS[1], ARGS[2], parse(Float64, ARGS[3]), parse(Int, ARGS[4]), ARGS[5]
const SECONDS = parse(Float64, get(ENV, "RUN_S", "10"))
const HZ, SPINS = 1000, 12_300

struct Wide{N} <: AbstractComponent end
x_init(::Wide) = (q = 0.0,)
y_types(::Wide{N}) where {N} = (v = SVector{N,Float64},)
y_state(::Wide{N}, (; x)) where {N} = (v = SVector{N,Float64}(ntuple(_ -> x.q, Val(N))),)
x_deriv(::Wide, _) = (q = 1.0,)

struct Compute <: AbstractComponent end
x_init(::Compute) = (q = 0.0,)
y_types(::Compute) = (q = Float64,)
y_state(::Compute, (; x)) = (q = x.q,)
x_deriv(::Compute, (; t)) = (t isa Float64 && ON[] && (note_start!(t); SINK[] += spin(SPINS)); (q = 0.0,))
const ON, SINK, PACER = Ref(false), Ref(UInt64(0)), Ref{Pacer}()

struct Stamp; wall::Float64; deadline::Float64; forgiven::Float64; core::Int16; prio::Int16; tid::Int16; end
const STAMPS = fill(Stamp(0, 0, 0, 0, 0, 0), ceil(Int, HZ * (SECONDS + 2)))
const CORE, INFO, INFO_N = Ref{Csize_t}(0), zeros(Int32, 28), Ref{Cuint}(28)
core() = (ccall(:pthread_cpu_number_np, Cint, (Ptr{Csize_t},), CORE); CORE[] % Int16)
function priority()                              # THREAD_EXTENDED_INFO's pth_curpri
    INFO_N[] = 28
    port = ccall(:pthread_mach_thread_np, Cuint, (Ptr{Cvoid},), ccall(:pthread_self, Ptr{Cvoid}, ()))
    ccall(:thread_info, Cint, (Cuint, Cint, Ptr{Int32}, Ptr{Cuint}), port, 5, INFO, INFO_N) == 0 ? INFO[10] % Int16 : Int16(-1)
end
# The last evaluation at a step's start is its own first stage. The step before made its last stage at the same instant.
function note_start!(t)
    wall = time_ns() / 1e9
    k = round(Int, t * HZ)
    (abs(t * HZ - k) < 1e-6 && k < length(STAMPS)) || return
    p = PACER[]
    STAMPS[k+1] = Stamp(wall, p.τ_anchor + (t - p.t_anchor) / p.pace, p.forgiven, core(), priority(), Threads.threadid())
    nothing
end
@noinline function spin(n)
    acc = UInt64(0)
    for _ in 1:n; acc += time_ns() & 0x1; GC.safepoint(); end
    acc
end

struct Mute <: AbstractBinding end
is_input(::Mute) = true
claims(::Mute) = ()
mutable struct Waiter <: AbstractDevice; n::Int; end
loop(dev::Waiter, handle) = while running(handle); wait_next_snapshot(handle); dev.n += 1; end
mutable struct Poller <: AbstractDevice; n::Int; end
function loop(dev::Poller, handle)
    while running(handle)
        latest(handle); dev.n += 1
        for _ in 1:500; ccall(:jl_cpu_pause, Cvoid, ()); end
        GC.safepoint()
    end
end

# `run!`'s own steps, with the pacer kept for the stamps.
function go(sim, t_end)
    policy = _bind_policy(sim, t_end, (), :run!)
    @atomic sim.control.stop_source = nothing
    @atomic sim.control.pace = 1.0
    @atomic sim.control.margin = 0.004
    PACER[] = Pacer(LEAD)
    _run_body!(sim, policy, typemax(Int), Inf, PACER[])
end
function start(sim, t_end)
    WHERE == "root" && return go(sim, t_end)
    WHERE == "default" && return Threads.@spawn :default go(sim, t_end)
    WHERE in ("int1", "int2") && return Threads.@spawn :interactive go(sim, t_end)
    task = Task(() -> go(sim, t_end)); task.sticky = true                      # sticky
    ccall(:jl_set_task_tid, Cint, (Any, Cint), task, Threads.nthreads(:interactive) + 3)
    schedule(task)
end
compute(seconds) = (t0 = time_ns(); while time_ns() - t0 < 1e9seconds; GC.safepoint(); end)

function main()
    Threads.nthreads(:interactive) == (WHERE == "int2" ? 2 : 1) || error("wrong thread layout")
    sim = Simulation(Group((; (Symbol(:w, i) => Wide{64}() for i in 1:160)..., compute = Compute())); h_max = 1 // HZ)
    waiters, poller = (Waiter(0), Waiter(0)), Poller(0)
    foreach(dev -> attach!(sim, dev, Mute()), (waiters..., poller))
    open!() = init!(sim; log_signals = false, log_status = false)
    open!(); run!(sim; t_end = 0.2)
    open!(); r = start(sim, 0.2); r isa Task && wait(r)
    compute(0.001); open!()
    foreach(w -> w.n = 0, waiters)
    procs = [run(`$(joinpath(@__DIR__, "spin")) $(ceil(Int, SECONDS) + 30)`; wait = false) for _ in 1:LOAD]
    sleep(1); GC.gc(); GC.gc(); collections = Base.gc_num().pause
    ON[] = true; t0 = time()
    r = start(sim, SECONDS)
    if r isa Task
        if ROOT == "busy"
            while !istaskdone(r) && time() - t0 < SECONDS; compute(0.2); sleep(0.05); end
        else
            timedwait(() -> istaskdone(r), SECONDS + 0.5; pollint = 0.25)
        end
        stop!(sim); wait(r)
    end
    ON[] = false; wall = time() - t0
    foreach(kill, procs); foreach(wait, procs)
    any(w -> w.totals.crash > 0, latest(sim).status.writers) && error("a device crashed")
    p = PACER[]; n = sim.model.steps
    s = STAMPS[1:n]; all(x -> x.wall > 0, s) || error("a step has no stamp")
    late = [1e3 * (s[k].wall - s[k].deadline + (k == 1 ? 0.0 : s[k].forgiven - s[k-1].forgiven)) for k in 1:n]   # ms
    haskey(ENV, "DUMP") && write(ENV["DUMP"], Float32.(late))
    pct(q) = sort(late)[clamp(ceil(Int, q * n), 1, n)]
    share(f) = 100count(f, s) / n
    prios = sort!([x => count(y -> y.prio == x, s) for x in unique(x.prio for x in s)]; by = last, rev = true)
    @printf("RESULT where=%s root=%s lead=%g load=%d rep=%s steps=%d wall=%.2f late200=%d late1ms=%d late_p50=%.3f late_p99=%.3f late_max=%.3f early=%.3f overruns=%d peak_debt_ms=%.2f reanchors=%d forgiven_s=%.3f oversleeps=%d waits=%d gcs=%d slow_core_pct=%.1f tids=%s prio=%s seen=%s reads=%d\n",
            WHERE, ROOT, LEAD, LOAD, REP, n, wall, count(>(0.2), late), count(>(1.0), late), pct(0.5), pct(0.99), maximum(late), minimum(late),
            p.overruns, 1e3p.peak_debt, p.reanchors, p.forgiven, p.oversleeps, p.waits, Base.gc_num().pause - collections,
            share(x -> x.core < 6), join(unique(x.tid for x in s), "/"),
            join((string(a, "x", b) for (a, b) in prios[1:min(end, 4)]), ","), join((w.n for w in waiters), "/"), poller.n)
end
main()
