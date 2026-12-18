# The calls left in a spin on `stop!(handle)` or `peek(view, handle, snapshot)`,
# run on a tree with both safepoints removed. Run from that tree's root:
#   julia --startup-file=no --project=test inspect_spin.jl
using Redstone, InteractiveUtils
import Redstone: AbstractDevice, AbstractBinding, Simulation, attach!, init!, set,
    stop!, latest, peek, port_views, is_input, claims, loop
mutable struct Spinner <: AbstractDevice
    @atomic done::Bool
end
struct Silent <: AbstractBinding end
is_input(::Silent) = true
claims(::Silent) = ()
loop(::Spinner, handle) = nothing
function spin_stop(dev, handle)
    while !(@atomic dev.done)
        stop!(handle)
    end
end
function spin_peek(dev, view, handle, snapshot)
    while !(@atomic dev.done)
        peek(view, handle, snapshot)
    end
end
sim = Simulation(Redstone.workload_loop(); Δt_frame = 1//1000)
dev = Spinner(false)
handle = attach!(sim, dev, Silent())
init!(sim, set(u = (disturbance = 0.0,)))
snapshot = latest(handle)
view = first(values(port_views(handle)))
for (name, f, types) in (("stop!", spin_stop, (typeof(dev), typeof(handle))),
                         ("peek", spin_peek, (typeof(dev), typeof(view), typeof(handle), typeof(snapshot))))
    println("== spin on ", name)
    s = sprint(io -> code_llvm(io, f, types; debuginfo = :none))
    for l in split(s, '\n')
        (occursin("call ", l) || occursin("safepoint", l)) && println(strip(l))
    end
end
