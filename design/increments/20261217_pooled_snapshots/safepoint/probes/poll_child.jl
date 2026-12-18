using Redstone
import Redstone: Simulation, init!, set, run!, stop!, lifecycle, latest
sim = Simulation(Redstone.workload_loop(); Δt_frame = 1//1000)
init!(sim, set(u = (disturbance = 0.0,)))
polls, done = Threads.Atomic{Int}(0), Threads.Atomic{Bool}(false)
function spin_latest(sim, polls, done)
    while !done[]
        latest(sim)
        Threads.atomic_add!(polls, 1)
    end
end
function spin_lifecycle(sim, polls)
    while lifecycle(sim) === :running
        Threads.atomic_add!(polls, 1)
    end
end
task = Threads.@spawn run!(sim; t_end = Inf)
while lifecycle(sim) !== :running
    sleep(0.001)
end
collector = Threads.@spawn begin
    while polls[] < 1000
        GC.safepoint()
    end
    GC.gc()
    stop!(sim)
    done[] = true
end
ARGS[1] == "latest" ? spin_latest(sim, polls, done) : spin_lifecycle(sim, polls)
wait(task)
wait(collector)
exit(0)
