import Redstone: Simulation, trim!, set, at, combine, init!, run!, series, reads, get_output, get_state,
    get_input_face, taps, linearize, Group, Absolute, state, build, Deployment, labeled
import Redstone.Library: PID, DiscretePID
import RedstoneExamples: Longitudinal, level_flight, longitudinal_taps, pitch_hold
import ComponentArrays
using LinearAlgebra
sim = Simulation(Longitudinal(); Δt_frame = 1//100)
solution = trim!(sim, level_flight(); baseline = set()).solution
println("== build(pitch_hold())"); display(build(pitch_hold())); println()
println("== Deployment discrete"); display(Deployment(build(pitch_hold(discrete = true)); Δt_frame = 1//200)); println()
dsim = Simulation(pitch_hold(discrete = true); Δt_frame = 1//200)
println("== dsim"); display(dsim); println()
init!(dsim, combine(set(u = (θ_ref = solution.θ, δt = solution.δt)), at("plant", set(x = (θ = solution.θ,))),
                    at("θ_ctl", set(s = (q = solution.δe,)))))
loop_taps = taps(x = (V = get_state("plant", :V), γ = get_state("plant", :γ), θ = get_state("plant", :θ),
                      q = get_state("plant", :q), ξ = get_state("θ_ctl", :q)),
                 u = (θ_ref = get_input_face(:θ_ref),), y = (θ = get_output("plant", :θ),))
println("== refusal")
try
    linearize(dsim, loop_taps)
catch err
    showerror(stdout, err)
end
println()
println("== wrong condition key x on discrete")
try
    init!(dsim, combine(set(u = (θ_ref = solution.θ, δt = solution.δt)), at("θ_ctl", set(x = (q = solution.δe,)))))
catch err
    showerror(stdout, err)
end
println()
# continuous sim, labeled closed, reinit
csim = Simulation(pitch_hold(); Δt_frame = 1//200)
init!(csim, combine(set(u = (θ_ref = solution.θ, δt = solution.δt)), at("plant", set(x = (θ = solution.θ,))),
                    at("θ_ctl", set(x = (q = solution.δe,)))))
closed = labeled(linearize(csim, loop_taps))
println("== labeled closed"); display(closed); println()
plant = labeled(linearize(sim, longitudinal_taps()))
@show typeof(plant.A[1:4, 1:4]) typeof(plant.B[1:4, 1])
try
    @show plant.A[[:V, :γ, :θ, :q], [:V, :γ, :θ, :q]]
catch err
    println("symbol vector index: ", sprint(showerror, err)[1:min(end, 300)])
end
init!(csim, combine(set(u = (θ_ref = solution.θ + 0.05, δt = solution.δt)), at("plant", set(x = (θ = solution.θ,))),
                    at("θ_ctl", set(x = (q = solution.δe,)))))
run!(csim; t_end = 9.0)
display(csim)
