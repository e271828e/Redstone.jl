import Redstone: Simulation, init!, step!, lifecycle, termination, set
import Redstone.Library: Integrator
sim = Simulation(Integrator(x0 = 0.0); Δt_frame = 1//10)
init!(sim, set(u = 1.0))
n = step!(sim; t_end = 1)
@show n lifecycle(sim) sim
n = step!(sim; frames = 100, t_end = 1)
@show n lifecycle(sim) termination(sim)
