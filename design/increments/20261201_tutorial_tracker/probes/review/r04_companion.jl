# Spot checks of longitudinal_aircraft.md section 4's unpinned figures on chapter 9's model.
include(joinpath(@__DIR__, "common.jl"))
base = flight_modes(solution, linearization)
step = Any[(5.0, "h_ref" => 1050.0)]
for (label, start) in (("cascade", CASCADE), ("tracker", TRACKER))
    sim = fly(base, step; start)
    t, h, V = logged_times(sim), logged_signal(sim, "plant", :h), logged_signal(sim, "plant", :V)
    late = t .>= 75
    @printf("%s climb: late h %.4f, late V %.4f\n", label, maximum(abs, h[late] .- 1050), maximum(abs, V[late] .- 50))
end
function jumps(sim, t_after)
    t = logged_times(sim); m = logged_signal(sim, "selection/latch", "")
    k = findfirst(i -> t[i] > t_after && m[i] != m[i - 1], 2:length(t)) + 1
    sel = logged_face(sim, "selection", :δe); selt = logged_face(sim, "selection", :δt); act = logged_face(sim, "actuators", :δe)
    (t = t[k], δe = abs(sel[k] - sel[k - 1]), δt = abs(selt[k] - selt[k - 1]), act = largest_jump(act, sim, t[k] - 0.001, t[k] + 0.1))
end
# C→T at 60 s in steady flight, and back to the cascade at 60 s with the tracker in command
println("C→T at 60 s steady: ", jumps(fly(base, Any[(60.0, "mode" => TRACKER)]; start = CASCADE, t_end = 61.0), 59.0))
println("T→C at 60 s steady: ", jumps(fly(base, Any[(60.0, "mode" => CASCADE)]; start = TRACKER, t_end = 61.0), 59.0))
println("C→T at 10 s mid-climb: ", jumps(fly(base, Any[step..., (10.0, "mode" => TRACKER)]; start = CASCADE, t_end = 11.0), 9.0))
println("T→C at 10 s mid-climb: ", jumps(fly(base, Any[step..., (10.0, "mode" => CASCADE)]; start = TRACKER, t_end = 11.0), 9.0))
