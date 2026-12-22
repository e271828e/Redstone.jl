# How often `publish!` finds `control.wake` held, and how long it then waits.
#   lock: Julia's `lock`, as today. spin: `trylock` retried around a safepoint, no yield.
#   julia -t auto --startup-file=no --project=test held.jl     (from the repository root)
include(joinpath(pwd(), "test", "repl.jl"))
using Printf
const R = Redstone
two_root_inputs() = Group((; s = Sum(sa = 1.0, sb = 1.0));
                    input_wires = ("a" => "s/a", "b" => "s/b"))
const SPIN = Ref(false)
const WAITS = Int[]                 # ns, one per publication that found the lock held
const PUBS = Ref(0)
@eval R function publish!(sim::Simulation, roster::Vector{RosterEntry},
                          pacer::Union{Nothing,Pacer} = nothing)
    plane, control, run = sim.data_plane, sim.control, sim.run
    snapshot = plane.pool[plane.next_pooled]
    snapshot.t, snapshot.frame, snapshot.boundary = sim.model.exec.clock.t, run.frame, run.boundary
    snapshot.counter = control.counter + 1
    capture_table!(snapshot.table, sim.model.exec.table)
    snapshot.status = FrameworkStatus(_status!(snapshot.status.writers, sim, roster),
                                      PacerStatus(pacer))
    run.boundary += 1
    _install!(plane, snapshot)
    log!(run.log, snapshot)
    Main.PUBS[] += 1
    if !trylock(control.wake)
        t0 = time_ns()
        if Main.SPIN[]
            while !trylock(control.wake); GC.safepoint(); end
        else
            lock(control.wake)
        end
        push!(Main.WAITS, Int(time_ns() - t0))
    end
    try
        control.counter += 1
        notify(control.wake)
    finally
        unlock(control.wake)
    end
    nothing
end
struct ReadOnly <: AbstractBinding end
R.is_input(::ReadOnly) = true
R.claims(::ReadOnly) = ()
mutable struct Waiter <: AbstractDevice; work_ns::Int; seed::UInt64; end
function R.loop(dev::Waiter, handle)
    while running(handle)
        wait_next_snapshot(handle)
        dev.seed = dev.seed * 6364136223846793005 + 1442695040888963407
        until = time_ns() + (dev.work_ns == 0 ? 0 : (dev.seed >> 33) % dev.work_ns)
        while time_ns() < until; GC.safepoint(); end
    end
end
const STOP = Threads.Atomic{Bool}(false)
render() = while !STOP[]
    t = time_ns(); while time_ns() - t < 10_000_000; GC.safepoint(); end
    yield()
end
function one(name, spin, seconds; devices, work_ns, h_max, pace, tasks)
    sim = Simulation(two_root_inputs(); Δt_frame = 1//1000, h_max)
    foreach(i -> attach!(sim, Waiter(work_ns, i), ReadOnly()), 1:devices)
    init!(sim, set(u = (a = 0.0, b = 0.0)); log_signals = false, log_status = false, trace = false)
    SPIN[] = spin; STOP[] = false
    spawned = [Threads.@spawn(render()) for _ in 1:tasks]
    run!(sim; t_end = 0.05, pace)                       # compiles
    init!(sim, set(u = (a = 0.0, b = 0.0)); log_signals = false, log_status = false, trace = false)
    empty!(WAITS); sizehint!(WAITS, 1_000_000); PUBS[] = 0
    run!(sim; t_end = seconds, pace)
    STOP[] = true; foreach(wait, spawned)
    w = sort(WAITS); p = latest(sim).status.pacer
    q(f) = isempty(w) ? 0.0 : w[clamp(ceil(Int, f * length(w)), 1, length(w))] / 1e3
    @printf("%-38s %-4s pubs %7d held %6d (%.3f%%) | wait us p50 %7.2f p99 %9.2f max %9.1f >100us %4d | overruns %5d peak debt ms %.3f\n",
            name, spin ? "spin" : "lock", PUBS[], length(w), 100length(w) / max(PUBS[], 1),
            q(.5), q(.99), q(1.0), count(>(100_000), w), p.overruns, 1e3 * p.peak_debt)
end
println("threads ", Threads.nthreads())
for (name, seconds, kw) in (
        ("1 kHz, 2 waiters", 5.0, (; devices = 2, work_ns = 0, h_max = 1//1000, pace = 1, tasks = 0)),
        ("1 kHz, 4 steps a frame, 2 waiters", 5.0, (; devices = 2, work_ns = 0, h_max = 1//4000, pace = 1, tasks = 0)),
        ("1 kHz, 4 steps, 4 waiters working", 5.0, (; devices = 4, work_ns = 1_000_000, h_max = 1//4000, pace = 1, tasks = 0)),
        ("the same beside 12 tasks of 10 ms", 20.0, (; devices = 4, work_ns = 1_000_000, h_max = 1//4000, pace = 1, tasks = 12)),
        ("unpaced, 4 steps, 2 waiters", 100.0, (; devices = 2, work_ns = 0, h_max = 1//4000, pace = Inf, tasks = 0))),
    spin in (false, true)
    one(name, spin, seconds; kw...)
end
