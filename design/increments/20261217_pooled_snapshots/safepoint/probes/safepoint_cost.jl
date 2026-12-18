# The cost of one GC.safepoint() a take: ns a call of latest(handle), skipped copy
# and copying, with and without a safepoint in a wrapper the probe defines.
#   julia -t auto --startup-file=no --project=<tree>/test safepoint_cost.jl <tree>
tree = ARGS[1]
include(joinpath(tree, "test", "repl.jl"))
using Statistics
sim = Simulation(Group((; p = Plant()); input_wires = ("u" => "p/u",)); Δt_frame = 1//1000)
handle = attach!(sim, Pad("p"), NoClaim())
init!(sim, set(u = (u = 0.0,)))
plain(h) = latest(h)
safe(h) = (s = latest(h); GC.safepoint(); s)
function per_call(f, h, n)
    t0 = time_ns()
    for _ in 1:n
        Base.donotdelete(f(h))
    end
    (time_ns() - t0) / n
end
roster = sim.data_plane.roster
function copying(f, h, n)    # a publication before each take, outside the timing
    total = 0.0
    for _ in 1:n
        Redstone.publish!(sim, roster)
        t0 = time_ns(); Base.donotdelete(f(h)); total += time_ns() - t0
    end
    total / n
end
for f in (plain, safe); per_call(f, handle, 1000); copying(f, handle, 100); end
for rep in 1:3
    println("skip: plain ", round(per_call(plain, handle, 10^7), digits = 2), " ns, safe ",
            round(per_call(safe, handle, 10^7), digits = 2), " ns | copy: plain ",
            round(copying(plain, handle, 10^5), digits = 1), " ns, safe ",
            round(copying(safe, handle, 10^5), digits = 1), " ns")
end
