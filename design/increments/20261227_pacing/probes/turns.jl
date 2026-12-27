# How often a device gets its turn in a paced run, by the yield interval, with the loop on the main task or spawned.
#     julia -t auto --project=test <this file> main|spawn
include("../../20261226_frame_removal/probes/models.jl")
import Redstone: Simulation, init!, run!, set, attach!, AbstractDevice, AbstractBinding, is_input, claims, running, wait_next_snapshot, latest
const place = ARGS[1]
struct Nocl <: AbstractBinding end
is_input(::Nocl) = true
claims(::Nocl) = ()
mutable struct Sleeper <: AbstractDevice; n::Int; th::Int; end
function Redstone.loop(d::Sleeper, h); while running(h); sleep(0.002); d.n += 1; d.th = Threads.threadid(); end; end
mutable struct Snap <: AbstractDevice; n::Int; th::Int; end
function Redstone.loop(d::Snap, h); while running(h); s = wait_next_snapshot(h); (running(h) && s !== nothing) || continue; d.n += 1; d.th = Threads.threadid(); end; end
# stands for a frame's compute
struct Busy <: AbstractComponent end
const NS = Ref(0); const LT = Ref(0)
x_init(::Busy) = (q = 0.0,)
y_types(::Busy) = (q = Float64,)
y_state(::Busy, (; x)) = (q = x.q,)
x_deriv(::Busy, (; t)) = (t isa Float64 && NS[] > 0 && (LT[] = Threads.threadid(); e = time_ns() + NS[]; while time_ns() < e; GC.safepoint(); end); (q = 0.0,))
function row(dev, compute_ms; kw...)
    sim = Simulation(Group((; b = Busy())); Δt_frame = 1//1000)
    attach!(sim, dev, Nocl())
    NS[] = 0; init!(sim); run!(sim; pace = 1, t_end = 0.2)
    init!(sim); dev.n = 0; NS[] = round(Int, compute_ms*1e6/4)
    go() = run!(sim; pace = 1, t_end = 4.0, kw...)
    place == "main" ? go() : wait(Threads.@spawn go())
    p = latest(sim).status.pacer
    println("  ", rpad(nameof(typeof(dev)), 8), " compute ", compute_ms, " ms ", rpad(string((; kw...)), 36), " a turn every ", lpad(round(4000/dev.n; digits=2), 6), " ms  (device thread ", dev.th, ", loop thread ", LT[], ", overruns ", p.overruns, ")")
end
println("== -t ", Threads.nthreads(:default), ",", Threads.nthreads(:interactive), "  loop ", place, "  the REPL and scripts run on the I/O thread, 1")
for ns in (0, 100_000, 500_000, 900_000, 1_000_000, 2_000_000)
    Core.eval(Redstone, :(const DEVICE_YIELD_INTERVAL_NS = $ns))
    println(" interval ", ns/1e6, " ms")
    @eval begin
        row(Sleeper(0,0), 0.8; lead = 0)
        row(Snap(0,0), 0.8; lead = 0)
        row(Snap(0,0), 0.05; lead = 0)
    end
end
Core.eval(Redstone, :(const DEVICE_YIELD_INTERVAL_NS = 1_000_000))
println(" default lead, interval 1 ms")
@eval begin
    row(Sleeper(0,0), 0.05); row(Sleeper(0,0), 0.8)
    row(Snap(0,0), 0.05); row(Snap(0,0), 0.8); row(Snap(0,0), 0.05; margin = Inf); row(Snap(0,0), 0.05; lead = 0.003)
end
