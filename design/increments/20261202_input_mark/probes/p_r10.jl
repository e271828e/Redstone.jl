# R10 section checks: the block's output, and the ring's facts on the built `piloted`.
module R10Probe
using Redstone, RedstoneExamples
import Redstone: u_types, build, Simulation, trim!, set
import Redstone.Library: DiscretePID
import RedstoneExamples: Longitudinal, level_flight, piloted
println("== block")
show(stdout, MIME"text/plain"(), u_types(DiscretePID(Kp = 1.0, Tt = 0.02, hold = true, tracking = true))); println()
aircraft = Simulation(Longitudinal(); Δt_frame = 1//100)
solution = trim!(aircraft, level_flight(); baseline = set(u = (δe = 0.0, δt = 0.5))).solution
b = build(piloted(solution))
println("== show(build)")
show(stdout, MIME"text/plain"(), b); println()
s = b.structure
order = [s.components[ci].path for ci in b.outputs.order]
println("== execution order: ", order)
for p in ("cascade/q_ctl", "cascade/V_ctl", "selection/select_δe", "selection/select_δt")
    ci = Redstone.index_of(s, p); e = s.components[ci]
    println(p, ": tier ", e.tier, ", stage1 ", b.outputs.components[ci].stage1, ", stage2 ", b.outputs.components[ci].stage2,
            ", withheld ", Redstone.withheld_faces(e.instance), ", feedthrough faces ", Redstone.feedthrough_faces(e.instance, e.tier))
end
for (path, face) in (("cascade/q_ctl", :v), ("cascade/V_ctl", :v), ("selection/select_δe", :in1), ("selection/select_δt", :in1))
    println("terminal producer of ", path, "/", face, ": ", Redstone.terminal_producer(s, (path, face)))
end
end
