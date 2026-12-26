# An adaptive run at rest with nothing to bound its step, one coarse frame standing for no
# frame: how long its step gets, and when a paced run's `stop!` lands.
# From the repo's root: julia -t 2 --project=test <this file>
include("models.jl")
import Redstone: Simulation, init!, run!, stop!, latest
struct Still <: AbstractComponent end
x_init(::Still) = (q = 0.0,)
y_types(::Still) = (q = Float64,)
y_state(::Still, (; x)) = (q = x.q,)
x_deriv(::Still, (; x)) = (q = -x.q,)
still(frame) = (; Δt_frame = frame, h_min = 1//10^6, algorithm = BS3())
_, log = fly(() -> Group((; c = Still())), _ -> nothing; stop = 1e8, still(10^8//1)...)
println("one frame of 1e8 s: boundaries at ", first.(log))
sim = Simulation(Group((; c = Still())); still(5//1)...)
init!(sim); run!(sim; t_end = 5.0); init!(sim)
w = time(); task = Threads.@spawn run!(sim; pace = 1.0, t_end = 100.0)
sleep(1.0); stop!(sim); print("steps of 5 s, paced: stop! at ", round(time() - w; digits = 2), " s")
wait(task); println(", run ended at ", round(time() - w; digits = 2), " s")
