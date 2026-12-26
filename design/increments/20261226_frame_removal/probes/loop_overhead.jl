# What the loop does once a frame, taken once a step instead: the same 1 ms `RK4` steps under
# `run!`, unpaced and with no device, in 20 ms frames and in 1 ms ones.
# From the repo's root: julia --project=test <this file>
include("models.jl")
import Redstone: Simulation, RK4, init!, run!
chain(n) = Group(NamedTuple(Symbol("c", i) => VdP() for i in 1:n); local_wires = Tuple("c$i/p" => "c$(mod1(i + 1, n))/f" for i in 1:n))
const T_END = 20.0
one_run(sim) = (init!(sim; log_every = 1000); GC.gc(); t = time_ns(); run!(sim; t_end = T_END); (time_ns() - t) / (1000T_END))
for (label, root) in ("1 oscillator" => osc(), "20 oscillators" => chain(20), "100 oscillators" => chain(100))
    sims = [Simulation(root; Δt_frame, h_max = 1//1000, algorithm = RK4()) for Δt_frame in (1//50, 1//1000)]
    best = [Inf, Inf]
    for round in 1:9, i in (isodd(round) ? (1, 2) : (2, 1)); best[i] = min(best[i], one_run(sims[i])); end
    println(rpad(label, 16), " a step in 20 ms frames ", round(best[1]; digits = 1), " ns   in 1 ms frames ", round(best[2]; digits = 1),
            " ns   difference ", round(best[2] - best[1]; digits = 1), " ns   +", round(100 * (best[2] / best[1] - 1); digits = 1), " %")
end
