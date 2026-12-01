# The page's mistake under the prototype: the foreign enum staged on the chapter 9 model, a misspelled face, and a
# write that is good. Run it on the patched worktree.
import Redstone: Simulation, trim!, set, linearize, init!, step!, stage!, run!, latest, series, reads, get_output
import RedstoneExamples: Longitudinal, level_flight, longitudinal_taps, flight_modes, manual
import RedstoneExamples
@enum FlightMode MANUAL CASCADE TRACKER
aircraft = Simulation(Longitudinal(); Δt_frame = 1//100)
solution = trim!(aircraft, level_flight(); baseline = set()).solution
linearization = linearize(aircraft, longitudinal_taps())
sim = Simulation(flight_modes(solution, linearization); Δt_frame = 1//400, Δt_base = 1//200)
init!(sim, manual(solution))
step!(sim; t_plus = 1)
println("--- the foreign instance and a misspelled face, in one call")
try
    stage!(sim, "mode" => CASCADE, "h_reff" => 1050.0)
catch err
    showerror(stdout, err); println()
end
println("--- the model's own instance")
stage!(sim, "mode" => RedstoneExamples.CASCADE)
run!(sim; t_end = 2)
println("latched: ", series(sim, reads(m = get_output("selection/latch"))).m[end])
println(latest(sim).status)
