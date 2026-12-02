# The figures of longitudinal_aircraft.md section 4 that no test pins, flown on the tree given
# as the first argument. Run from that tree's root:
#   julia --startup-file=no --project=examples/test <this file> <tree root>
# Methods follow the tutorial tracker increment's review probe r04_companion.jl and the
# examples' testsets; the pull-up and the 65.2 s slope are reconstructions, validated on the base.
module CompanionProbe
using Test, LinearAlgebra, Printf
using Statistics: std, cor, mean
using Redstone, RedstoneExamples
import Redstone: Simulation, init!, run!, step!, stage!, trim!, linearize, series, reads, get_output,
    get_output_face, get_input_face, set, at, combine, override
import RedstoneExamples: Longitudinal, level_flight, longitudinal_taps, piloted, hand_flown, flight_modes, manual,
    MANUAL, CASCADE, TRACKER
const ROOT = ARGS[1]
include(joinpath(ROOT, "examples/test/utils.jl"))
frame_index(t) = round(Int, t * 400)
const loop_deployment = (Δt_frame = 1//400, Δt_base = 1//200)

aircraft = Simulation(Longitudinal(); Δt_frame = 1//100)
const solution = trim!(aircraft, level_flight(); baseline = set(u = (δe = 0.0, δt = 0.5))).solution
const linearization = linearize(aircraft, longitudinal_taps())

# The writes staged while stopped at their nominal times, then run to `t_end`.
function fly!(sim, writes, t_end)
    frame = 0
    for (t, write) in sort(collect(writes); by = first)
        step!(sim; frames = frame_index(t) - frame)
        frame = frame_index(t)
        stage!(sim, write)
    end
    run!(sim; t_end)
    sim
end
function fly(writes; start = MANUAL, t_end)
    sim = Simulation(flight_modes(solution, linearization); loop_deployment...)
    init!(sim, override(manual(solution), set(u = (mode = start,))))
    fly!(sim, writes, t_end)
end
latch(sim) = series(sim, reads(y = get_output("selection/latch"))).y
# The first latch change after `t_after`: the selected commands' jumps there and the actuator's
# largest change between two snapshots over the 0.1 s after it.
function jumps(sim, t_after)
    t, m = logged_times(sim), latch(sim)
    k = findfirst(i -> i > 1 && t[i] > t_after && m[i] != m[i - 1], eachindex(t))
    sel_e, sel_t = logged_face(sim, "selection", :δe), logged_face(sim, "selection", :δt)
    act = logged_face(sim, "actuators", :δe)
    (t = t[k], δe = abs(sel_e[k] - sel_e[k - 1]), δt = abs(sel_t[k] - sel_t[k - 1]),
     act = largest_jump(act, sim, t[k] - 0.001, t[k] + 0.1))
end
show_jumps(label, j) = @printf("%-28s t %.4f  δe %.4e  δt %.4e  actuator %.4e\n", label, j.t, j.δe, j.δt, j.act)

println("tree: ", ROOT)

println("== chapter 6: the engage on `piloted`")
p = Simulation(piloted(solution); loop_deployment...)
init!(p, hand_flown(solution))
fly!(p, Any[(5.0, "δe_pilot" => solution.δe - 0.02), (7.0, "δe_pilot" => solution.δe), (30.0, "engage" => true)], 31.0)
pt = logged_times(p)
engaged = series(p, reads(y = get_output("selection/latch"))).y
k = findfirst(engaged)
act = logged_face(p, "actuators", :δe)
sel_e = series(p, reads(y = get_output("selection/select_δe"))).y
@printf("switch at %.4f: selected δe jump %.4e; actuator δe change act[k]-act[k-1] %.4e, act[k+1]-act[k] %.4e\n",
        pt[k], sel_e[k] - sel_e[k - 1], act[k] - act[k - 1], act[k + 1] - act[k])

println("== the 50 m step, standby gaps")
step = Any[(5.0, "h_ref" => 1050.0)]
by_cascade = fly(step; start = CASCADE, t_end = 60.5)
ct = logged_times(by_cascade)
δe_tracker, δe_selected = logged_face(by_cascade, "tracker", :δe), logged_face(by_cascade, "selection", :δe)
gap = abs.(δe_tracker .- δe_selected)
after = findall(>=(5.0), ct)
k_peak = after[argmax(gap[after])]
k_back = findfirst(k -> ct[k] > ct[k_peak] && gap[k] < 0.1, eachindex(ct))
@printf("standby tracker: peak %.4f at %.4f, back under 0.1 at %.4f (%.0f ms after the step)\n",
        gap[k_peak], ct[k_peak], ct[k_back], 1000 * (ct[k_back] - 5.0))
δt_tracker, δt_selected = logged_face(by_cascade, "tracker", :δt), logged_face(by_cascade, "selection", :δt)
for (a, b) in ((5.5, 60), (15, 60))
    @printf("  over [%g, %g): δe %.4f  δt %.4f\n", a, b, largest_gap(δe_tracker, δe_selected, by_cascade, a, b),
            largest_gap(δt_tracker, δt_selected, by_cascade, a, b))
end
by_tracker = fly(step; start = TRACKER, t_end = 60.5)
@printf("standby cascade over [15, 60): δe %.4f  δt %.4f\n",
        largest_gap(logged_face(by_tracker, "cascade", :δe), logged_face(by_tracker, "selection", :δe), by_tracker, 15, 60),
        largest_gap(logged_face(by_tracker, "cascade", :δt), logged_face(by_tracker, "selection", :δt), by_tracker, 15, 60))

println("== handovers")
show_jumps("C→T at 60 s steady", jumps(fly(Any[(60.0, "mode" => TRACKER)]; start = CASCADE, t_end = 61.0), 59.0))
show_jumps("T→C at 60 s steady", jumps(fly(Any[(60.0, "mode" => CASCADE)]; start = TRACKER, t_end = 61.0), 59.0))
show_jumps("C→T at 10 s mid-climb", jumps(fly(Any[step..., (10.0, "mode" => TRACKER)]; start = CASCADE, t_end = 11.0), 9.0))
show_jumps("T→C at 10 s mid-climb", jumps(fly(Any[step..., (10.0, "mode" => CASCADE)]; start = TRACKER, t_end = 11.0), 9.0))
show_jumps("C→T at 7 s pull-up", jumps(fly(Any[step..., (7.0, "mode" => TRACKER)]; start = CASCADE, t_end = 8.0), 6.0))
show_jumps("T→C at 7 s pull-up", jumps(fly(Any[step..., (7.0, "mode" => CASCADE)]; start = TRACKER, t_end = 8.0), 6.0))

println("== the tour")
tour = Simulation(flight_modes(solution, linearization); loop_deployment...)
init!(tour, manual(solution))
tour_modes = ((30.0, CASCADE), (65.0, TRACKER), (120.0, CASCADE), (150.0, TRACKER), (180.0, MANUAL))
fly!(tour, Any[(5.0, "δe_pilot" => solution.δe - 0.02), (7.0, "δe_pilot" => solution.δe), (60.0, "h_ref" => 1050.0),
               ((t => ("mode" => mode) for (t, mode) in tour_modes)...)], 160.0)
tt = logged_times(tour)
sel_e, act = logged_face(tour, "selection", :δe), logged_face(tour, "actuators", :δe)
at_t(t) = findfirst(==(t), tt)
k = at_t(65.2)
@printf("65.2: tick's jump %.4e; sel(65.3) - sel(65.2) %.4e; sel(65.3) - sel(65.1975) %.4e; largest |sel - sel(65.2)| over (65.2, 65.3] %.4e\n",
        sel_e[k] - sel_e[k - 1], sel_e[at_t(65.3)] - sel_e[k], sel_e[at_t(65.3)] - sel_e[k - 1],
        maximum(abs, sel_e[k + 1:at_t(65.3)] .- sel_e[k]))
for t in (65.2, 120.2, 150.2)
    @printf("actuator after %.1f: largest change over 0.1 s %.4e\n", t, largest_jump(act, tour, t - 0.001, t + 0.1))
end
end
