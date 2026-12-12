# Prototype B: does a selected log compile per label set? Run on wt_flat_log.
using Redstone
const R = Redstone
import Redstone: Simulation, init!, step!, reads, get_output, set, series

const sim = Simulation(R.workload_loop(); Δt_frame = 1//1000)
door(log) = (init!(sim, set(u = (disturbance = 0.0,)); log = log); step!(sim); nothing)
door(true); door(true)
timed(label, log) = println(rpad(label, 44), round(1e3 * @elapsed(door(log)), digits = 2), " ms")
timed("whole table, warm", true)
timed("reads(a = plant), first selection", reads(a = get_output("plant")))
timed("reads(a = plant), again", reads(a = get_output("plant")))
timed("reads(b = plant), same cell, new label", reads(b = get_output("plant")))
timed("reads(b = plant), again", reads(b = get_output("plant")))
timed("reads(a = plant, c = actuator), two cells", reads(a = get_output("plant"), c = get_output("actuator")))
timed("reads(c = plant, a = actuator), relabeled", reads(c = get_output("plant"), a = get_output("actuator")))
timed("reads(c = plant, a = actuator), again", reads(c = get_output("plant"), a = get_output("actuator")))
println("log type: ", typeof(sim.run.log).parameters[1].name.name, " with reader labels ",
        typeof(sim.run.log.rows.reader).parameters[2])
