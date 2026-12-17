# Does wait_next_snapshot hand one boundary to a device twice? Read-only against the tree.
module DupProbe
using Test
include(joinpath(ARGS[1], "test", "repl.jl"))
include(joinpath(ARGS[1], "test", "utils.jl"))
import Redstone: loop
two_root_inputs() = Group((; s = Sum(sa = 1.0, sb = 1.0));
                    input_wires = ("a" => "s/a", "b" => "s/b"))
mutable struct Counter <: AbstractDevice
    work_ns::Int
    returns::Int
    repeats::Int
    last::Int
end
Counter(work_ns) = Counter(work_ns, 0, 0, -1)
function loop(dev::Counter, handle)
    while true
        snapshot = wait_next_snapshot(handle)
        running(handle) || break
        dev.returns += 1
        snapshot.boundary == dev.last && (dev.repeats += 1)
        dev.last = snapshot.boundary
        t = time_ns()
        while time_ns() - t < dev.work_ns; GC.safepoint(); end
    end
    nothing
end
function case(name, work_ns, pace, seconds)
    sim = Simulation(two_root_inputs(); Δt_frame = 1//1000)
    dev = Counter(work_ns)
    attach!(sim, dev, Enumerated())
    init!(sim, set(u = (a = 0.0, b = 0.0)))
    t0 = time()
    pace === nothing ? run!(sim; t_end = seconds) : run!(sim; t_end = seconds, pace = pace)
    name = name * " (" * string(round(time() - t0; digits = 1)) * " s)"
    println(rpad(name, 44), " boundaries ", lpad(latest(sim).boundary, 7), "  returns ", lpad(dev.returns, 7),
            "  the same boundary again ", lpad(dev.repeats, 5))
end
case("warm", 0, nothing, 0.2)
for rep in 1:2
    case("unpaced, device does nothing", 0, nothing, 300.0)
    case("unpaced, device works 20 us", 20_000, nothing, 300.0)
    case("1 kHz, device does nothing", 0, 1.0, 20.0)
    case("1 kHz, device works 0.3 ms", 300_000, 1.0, 20.0)
    case("1 kHz, device works 0.95 ms", 950_000, 1.0, 20.0)
    case("1 kHz, device works 1.5 ms", 1_500_000, 1.0, 20.0)
end
end
