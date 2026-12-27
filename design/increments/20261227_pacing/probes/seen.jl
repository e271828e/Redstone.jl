# How many snapshots of a paced run a waiting device sees, and at which place in the burst.
#     julia -t 1 --project=test <this file>      and again with -t auto
include("../../20261226_frame_removal/probes/models.jl")
import Redstone: Simulation, init!, run!, attach!, AbstractDevice, AbstractBinding, is_input, claims, running, wait_next_snapshot, latest, stage!, set, trace
struct C <: AbstractBinding end
is_input(::C) = true; claims(::C) = ("f",)
mutable struct S <: AbstractDevice; seen::Vector{Int}; end
Redstone.loop(d::S, h) = while running(h); s = wait_next_snapshot(h); (running(h) && s !== nothing) || continue; push!(d.seen, s.frame); stage!(h, "f" => 1e-3*s.frame); end
for kw in ((;), (margin = Inf,), (lead = 0.003,), (lead = 0,))
    d = S(Int[]); sim = Simulation(Group((; c = VdP()); input_wires = ("f" => "c/f",)); Δt_frame = 1//1000); attach!(sim, d, C())
    op() = init!(sim, set(u = (f = 0.0,)))
    op(); run!(sim; pace = 1, t_end = 0.2); op(); empty!(d.seen); run!(sim; pace = 1, t_end = 1.0, kw...)
    p = latest(sim).status.pacer
    burst = haskey(kw, :lead) ? max(1, round(Int, 1000kw.lead)) : 10
    println("-t ", Threads.nthreads(), " ", rpad(kw, 18), " snapshots seen ", length(d.seen), " of 1000, waits ", p.waits, " overruns ", p.overruns, ", by place in the burst (0 is the last before a wait): ",
        [k => count(f -> mod(f, burst) == k, d.seen) for k in 0:burst-1], "  frames with a batch ", length(trace(sim).batches))
end
