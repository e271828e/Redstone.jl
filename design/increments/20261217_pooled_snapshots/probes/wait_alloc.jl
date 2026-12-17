# Does the fixed wait allocate when the counter is past the boxed-Int cache? Read-only against the tree.
module AllocProbe
using Test
include(joinpath(ARGS[1], "test", "repl.jl"))
include(joinpath(ARGS[1], "test", "utils.jl"))
two_root_inputs() = Group((; s = Sum(sa = 1.0, sb = 1.0));
                    input_wires = ("a" => "s/a", "b" => "s/b"))
sim = Simulation(two_root_inputs(); Δt_frame = 1//1000)
handle = attach!(sim, Pad("a"), Enumerated("a"))
init!(sim, set(u = (a = 0.0, b = 0.0)))
run!(sim; t_end = 2.0)
println("counter ", sim.control.counter)
for k in 1:3
    handle.last_seen = sim.control.counter - 1
    println("wait bytes ", allocated_bytes(wait_next_snapshot, handle))
end
function orig(handle)
    Redstone._beat!(handle.diag_cell)
    control = handle.control
    lock(control.wake)
    try
        while control.counter <= handle.last_seen && !(@atomic control.stopped)
            wait(control.wake)
        end
        handle.last_seen = control.counter
    finally
        unlock(control.wake)
    end
    latest(handle)
end
for k in 1:3
    handle.last_seen = sim.control.counter - 1
    println("orig bytes ", allocated_bytes(orig, handle))
end
snap = latest(handle)
for k in 1:2
    println("record bytes ", allocated_bytes(Redstone._record_received!, handle, snap))
end
println("latest bytes ", allocated_bytes(latest, handle))
end
