using Redstone
import Redstone: AbstractDevice, AbstractBinding, Simulation, attach!, init!, set,
    run!, stop!, latest, binding, peek, port_views, loop, is_input, claims
mutable struct Spinner <: AbstractDevice
    const call::Symbol
    @atomic polls::Int
    @atomic done::Bool
end
struct Silent <: AbstractBinding end
is_input(::Silent) = true
claims(::Silent) = ()
function loop(dev::Spinner, handle)
    snapshot = latest(handle)
    while snapshot === nothing
        snapshot = latest(handle)
    end
    view = first(values(port_views(handle)))   # not live, since the claim is empty
    while !(@atomic dev.done)
        if dev.call === :binding
            binding(handle)
        elseif dev.call === :stop!
            stop!(handle)
        else
            peek(view, handle, snapshot)
        end
        @atomic dev.polls += 1
    end
end
sim = Simulation(Redstone.workload_loop(); Δt_frame = 1//1000)
spinner = Spinner(Symbol(ARGS[1]), 0, false)
attach!(sim, spinner, Silent())
init!(sim, set(u = (disturbance = 0.0,)))
task = Threads.@spawn run!(sim; t_end = Inf)
while (@atomic spinner.polls) < 1000
    sleep(0.001)
end
GC.gc()
@atomic spinner.done = true
stop!(sim)
wait(task)
exit(0)
