# first_run.jl <scenario>: seconds from `build` to the end of a first `run!`, in a fresh process.
using Redstone
include("models.jl")
ARGS[1] == "aircraft" && include("aircraft.jl")
const scenario = Symbol(ARGS[1])
const root, condition, deployment = model(scenario), start(scenario), rates(scenario)

# One statement a line at top level. Inside a function Julia would compile the callees before the clock starts.
t0 = time_ns()
sim = Simulation(build(root); deployment...)
init!(sim, condition)
run!(sim; t_end = 0.1)
t1 = time_ns()
println("DATA ", scenario, " seconds ", (t1 - t0) / 1e9)
