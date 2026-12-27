# What a stream of pace changes gains a paced run, at leads of 10 ms and 0.
#     julia -t auto --project=test <this file>
include("../../20261226_frame_removal/probes/models.jl")
import Redstone: Simulation, init!, run!, latest, pace!, stop!, Pacer, anchor!, reanchor!, book_deadline!, DiagCell, EMPTY_DIAG, pause!, resume!
struct Busy <: AbstractComponent end
const NS = Ref(0)
x_init(::Busy) = (q = 0.0,)
y_types(::Busy) = (q = Float64,)
y_state(::Busy, (; x)) = (q = x.q,)
x_deriv(::Busy, (; t)) = (t isa Float64 && NS[] > 0 && (e = time_ns() + NS[]; while time_ns() < e; GC.safepoint(); end); (q = 0.0,))
function go(lead, period; act = :pace, wall = 2.0)
    sim = Simulation(Group((; b = Busy())); Δt_frame = 1//1000)
    init!(sim); run!(sim; pace = 1, t_end = 0.05); init!(sim)
    t = Threads.@spawn run!(sim; pace = 1, lead, t_end = 1e6)
    while latest(sim).frame < 3; yield(); end
    t0, s0, n = time_ns(), Float64(latest(sim).t), 0
    while time_ns() - t0 < wall*1e9
        n += 1
        if act === :pace; pace!(sim, 1.0 + 1e-6n)
        elseif act === :pause; pause!(sim); sleep(0.002); resume!(sim); end
        next = time_ns() + period*1e9
        while time_ns() < next; yield(); end
    end
    el = (time_ns()-t0)/1e9; adv = Float64(latest(sim).t) - s0
    stop!(sim); wait(t)
    println("lead $lead, a $act change every $(1e3period) ms: $(n) changes, simulated $(round(adv;digits=2)) s in $(round(el;digits=2)) s of wall")
end
println("threads ", Threads.nthreads(:default), "+", Threads.nthreads(:interactive))
for ns in (0, 125_000), p in (0.005, 1/60), lead in (0.01, 0); NS[] = ns; print("compute ", 4ns/1e6, " ms  "); go(lead, p); end
