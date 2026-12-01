# The staged foreign enum, followed step by step: the conversion, the cell, the fold, the status.
import Redstone
import Redstone: Simulation, trim!, set, linearize, init!, step!, stage!, run!, latest, termination,
    get_input_face, get_output, reads, series, gather, logged, warnings
import RedstoneExamples
import RedstoneExamples: Longitudinal, level_flight, longitudinal_taps, flight_modes, manual
@enum FlightMode MANUAL CASCADE TRACKER
aircraft = Simulation(Longitudinal(); Δt_frame = 1//100)
solution = trim!(aircraft, level_flight(); baseline = set()).solution
linearization = linearize(aircraft, longitudinal_taps())
sim = Simulation(flight_modes(solution, linearization); Δt_frame = 1//400, Δt_base = 1//200)
init!(sim, manual(solution))
step!(sim; t_plus = 1)

println("--- the conversion the shim attempts")
println("typeof(CASCADE) = ", typeof(CASCADE), "; face type = ", sim.plane.harness.types[findfirst(==(:mode), sim.plane.harness.faces)])
try convert(RedstoneExamples.FlightMode, CASCADE) catch err; println("convert throws: ", sprint(showerror, err)) end

println("--- stage!, and what it returns")
println("stage! returned ", repr(stage!(sim, "mode" => CASCADE)))
println("staging cell pending: ", repr(@atomic sim.plane.harness.cell.pending))
println("harness diagnostic cell ring: ", (@atomic sim.plane.harness_diag.batch).ring)
println("status of latest snapshot before the next frame top: ")
show(stdout, MIME("text/plain"), latest(sim).status); println()

println("--- one frame on")
step!(sim)
println("harness diagnostic cell ring after one frame: ", (@atomic sim.plane.harness_diag.batch).ring)
show(stdout, MIME("text/plain"), latest(sim).status); println()
println("one-line: ", latest(sim).status)

println("--- run to t = 2")
run!(sim; t_end = 2)
println("root input mode now: ", gather(latest(sim), get_input_face(:mode)))
println("latched: ", series(sim, reads(m = get_output("selection/latch"))).m[end])
show(stdout, MIME("text/plain"), sim); println()
println("warnings(sim) = ", warnings(sim))
println("termination(sim) = ", termination(sim))
println("--- the status after run!")
show(stdout, MIME("text/plain"), latest(sim).status); println()
println("--- the status of the last snapshot the step! advance left in the log")
