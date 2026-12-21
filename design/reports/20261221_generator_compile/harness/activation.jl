# The first `linearize` after a first frame, a second activation of the model at a `Dual`:
#   ./run.sh <tree> activation.jl <small|states|structs>
include(joinpath(@__DIR__, "models.jl"))
import Redstone: linearize, taps, get_state, get_input, get_output
scenario = Symbol(ARGS[1])
sim = Simulation(build(model(scenario)); Δt_frame = 1//1000); init!(sim, condition(scenario)); step!(sim)
the_taps = scenario === :small ?
    taps(x = (q = get_state("l1/plant", :q),), u = (;), y = (y = get_output("l1/plant", :y),)) :
    taps(x = (q = get_state("c1", :q1),), u = (r = get_input("", :ref),), y = (y = get_output("c1", :out),))
println(stderr, "MARK"); flush(stderr)
t = @elapsed linearize(sim.model, the_taps)
println("RESULT ", scenario, " linearize ", round(1e3t; digits = 1))
