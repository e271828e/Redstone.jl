using Redstone
import Redstone: AbstractDevice, AbstractBinding, Simulation, attach!, init!, set,
    run!, stop!, latest, running, loop, is_input, claims
mutable struct Poller <: AbstractDevice
    @atomic last::Float64
end
struct Silent <: AbstractBinding end
is_input(::Silent) = true
claims(::Silent) = ()
function loop(dev::Poller, handle)
    while running(handle)
        snapshot = latest(handle)
        snapshot === nothing && continue
        @atomic dev.last = snapshot.t
    end
end
sim = Simulation(Redstone.workload_loop(); Δt_frame = 1//1000)
poller = Poller(0.0)
attach!(sim, poller, Silent())
init!(sim, set(u = (disturbance = 0.0,)))
task = Threads.@spawn run!(sim; t_end = Inf)
while (@atomic poller.last) < 0.1
    sleep(0.001)
end
GC.gc()
stop!(sim)
wait(task)
exit(0)
