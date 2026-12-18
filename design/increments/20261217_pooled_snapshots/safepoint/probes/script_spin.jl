# usage: script_spin.jl latest|lifecycle function|toplevel
using Redstone
import Redstone: Simulation, init!, set, run!, stop!, lifecycle, latest
const which_read, where_spin = ARGS[1], ARGS[2]
sim = Simulation(Redstone.workload_loop(); Δt_frame = 1//1000)
init!(sim, set(u = (disturbance = 0.0,)))
spin_latest(sim) = while latest(sim).t < 3.0 end
spin_lifecycle(sim) = while lifecycle(sim) === :running end
task = Threads.@spawn run!(sim; t_end = 3, pace = 1)
while lifecycle(sim) !== :running; sleep(0.001); end
const origin = time(); stamps = zeros(2)
collector = Threads.@spawn begin; while time() < origin + 1.0; GC.safepoint(); end; stamps[1] = time() - origin; GC.gc(); stamps[2] = time() - origin; end
t0 = time()
if where_spin == "function"
    which_read == "latest" ? spin_latest(sim) : spin_lifecycle(sim)
elseif which_read == "latest"
    while latest(sim).t < 3.0 end
else
    while lifecycle(sim) === :running end
end
spin_end = time() - origin
wait(task); wait(collector)
println("GC.gc asked at ", round(stamps[1]; digits = 3), " s, returned at ", round(stamps[2]; digits = 3), " s; spin ended at ", round(spin_end; digits = 3), " s; run ", lifecycle(sim), " t=", latest(sim).t)
exit(0)
