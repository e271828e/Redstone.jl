# A required device leaving a paused run, a replaying run, and a run whose `init!` fails in a replay.
using Redstone
import Redstone: AbstractDevice, AbstractBinding, Simulation, attach!, init!, loop, run!, replay!, trace, stop!, pause!,
    is_input, claims, termination, lifecycle, set, mode
struct Quiet <: AbstractBinding end
is_input(::Quiet) = true
claims(::Quiet) = ()
struct Gone <: AbstractDevice end
loop(::Gone, handle) = nothing
struct Broken <: AbstractDevice end
init!(::Broken) = error("no hardware")
loop(::Broken, handle) = nothing
start = set(u = (disturbance = 0.0,))
rec = Simulation(Redstone.workload_loop(); Δt_frame = 1//1000); init!(rec, start); run!(rec; t_end = 50.0)
function outcome(name, dev, open!; kw...)
    sim = Simulation(Redstone.workload_loop(); Δt_frame = 1//1000)
    attach!(sim, dev, Quiet()); open!(sim)
    guard = Timer(_ -> stop!(sim), 10.0)
    Base.CoreLogging.with_logger(() -> run!(sim; kw...), Base.CoreLogging.NullLogger()); close(guard)
    println(name, ": frame ", sim.run.frame, ", ", lifecycle(sim), ", ", mode(sim), ", ", termination(sim) === nothing ? nothing : termination(sim).source)
end
outcome("paused run", Gone(), sim -> (init!(sim, start); pause!(sim)))
outcome("replay, loop returns", Gone(), sim -> replay!(sim, trace(rec)))
outcome("replay, init! fails", Broken(), sim -> replay!(sim, trace(rec)))
