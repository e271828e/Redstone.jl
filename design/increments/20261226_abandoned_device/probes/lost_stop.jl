# A `stop!` issued in the tail of a replay's halt, with and without a required device
# that left first.
using Redstone
import Redstone: AbstractDevice, AbstractBinding, Simulation, attach!, init!, loop, step!, run!, replay!, trace, stop!,
    running, wait_next_snapshot, is_input, claims, termination, lifecycle, set, DeviceDeparted, shutdown!
struct Quiet <: AbstractBinding end
is_input(::Quiet) = true
claims(::Quiet) = ()
struct Leaver <: AbstractDevice end
loop(::Leaver, handle) = (while running(handle); wait_next_snapshot(handle); end; nothing)
# Asks for a stop on its way out, once `ahead` devices have written the word, or after 2 s.
struct Late <: AbstractDevice; wait::Bool; end
function loop(dev::Late, handle)
    while running(handle); wait_next_snapshot(handle); end
    dev.wait && timedwait(() -> (@atomic handle.control.stop_source) !== nothing, 2.0; pollint = 0.001)
    stop!(handle); nothing
end
mutable struct Hung <: AbstractDevice; release::Channel{Int}; task::Any; end
loop(dev::Hung, handle) = (dev.task = current_task(); take!(dev.release); nothing)

rec = Simulation(Redstone.workload_loop(); Δt_frame = 1//100)
init!(rec, set(u = (disturbance = 0.0,)))
run!(rec; t_end = 0.1)
trc = trace(rec)
function halted(devs...; kw...)
    sim = Simulation(Redstone.workload_loop(); Δt_frame = 1//100, kw...)
    foreach(((dev, required),) -> attach!(sim, dev, Quiet(); required), devs)
    replay!(sim, trc); run!(sim)
    sim
end
report(name, sim) = println(rpad(name, 48), "word ", @atomic(sim.control.stop_source), "; step! ran ",
                            step!(sim; frames = 3), ", ", lifecycle(sim), ", ", (r = termination(sim)) === nothing ? nothing : r.source)
report("stop! alone in the tail", halted((Late(false), true)))
report("stop! after an optional departure", halted((Leaver(), false), (Late(false), true)))
report("stop! after a required departure", halted((Leaver(), true), (Late(true), true)))

hung = Hung(Channel{Int}(1), nothing)
sim = halted((hung, true); join_timeout = 0.2)
put!(hung.release, 1); timedwait(() -> istaskdone(hung.task), 5.0)
report("a required device abandoned at the halt", sim)

# allocation and inference of the loop's read of the word
bare = Simulation(Redstone.workload_loop(); Δt_frame = 1//100)
init!(bare, set(u = (disturbance = 0.0,)); log_signals = false, log_status = false)
step!(bare; frames = 1500)
advance(sim, n) = (step!(sim; frames = n); nothing)
advance(bare, 10)
println("bytes for 1000 and 2000 frames: ", @allocated(advance(bare, 1000)), " ", @allocated(advance(bare, 2000)))
@show only(Base.return_types(Redstone._advance!, (typeof(bare), Vector{String}, Int, Int, Nothing)))
