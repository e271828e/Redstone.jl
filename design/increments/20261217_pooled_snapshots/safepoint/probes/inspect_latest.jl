using Redstone, InteractiveUtils
import Redstone: Simulation, init!, set, latest
sim = Simulation(Redstone.workload_loop(); Δt_frame = 1//1000)
init!(sim, set(u = (disturbance = 0.0,)))
function spin_latest(sim, polls, done)
    while !done[]
        latest(sim)
        Threads.atomic_add!(polls, 1)
    end
end
s = sprint(io -> code_llvm(io, spin_latest, (typeof(sim), Threads.Atomic{Int}, Threads.Atomic{Bool}); debuginfo = :none))
for l in split(s, '\n')
    (occursin("call ", l) || occursin("safepoint", l)) && println(strip(l))
end
