include(joinpath(@__DIR__, "engage_probe.jl"))

selection(solution) =
    Group((; latch = UnitDelay(false), select_δe = Switch{Float64}(), select_δt = Switch{Float64}(),
             command_δe = UnitDelay(solution.δe), command_δt = UnitDelay(solution.δt));
          input_wires = ("δe_auto" => "select_δe/in1", "δe_pilot" => "select_δe/in2",
                         "δt_auto" => "select_δt/in1", "δt_pilot" => "select_δt/in2", "engage" => "latch/u"),
          local_wires = ("latch/y" => "select_δe/select", "latch/y" => "select_δt/select",
                         "select_δe/y" => "command_δe/u", "select_δt/y" => "command_δt/u"),
          output_wires = ("select_δe/y" => "δe", "select_δt/y" => "δt",
                          "command_δe/y" => "δe_prev", "command_δt/y" => "δt_prev", "latch/y" => "engaged"),
          sample_times = (latch = Relative(sensor_multipliers.air_data),))

import Redstone: combine, at
import RedstoneExamples: cruise
hand_flown(solution) = combine(cruise(solution),
                               set(u = (δe_pilot = solution.δe, δt_pilot = solution.δt, engage = false)))

import Redstone: init!, step!, stage!, run!
t0 = time()
sim = Simulation(piloted(solution); Δt_frame = 1//400, Δt_base = 1//200)
init!(sim, hand_flown(solution))
step!(sim; t_plus = 5)
stage!(sim, "δe_pilot" => solution.δe - 0.02)
step!(sim; t_plus = 2)
stage!(sim, "δe_pilot" => solution.δe)
step!(sim; t_plus = 23)
stage!(sim, "engage" => true)
run!(sim; t_end = 90)
println("wall incl compile: ", time() - t0)
show(stdout, MIME"text/plain"(), sim); println()

import Redstone: series, reads, get_output, get_input_face
flight = series(sim, reads(δe_pilot = get_input_face("δe_pilot"), engage = get_input_face("engage"),
                           δe = get_output("selection/select_δe"), δt = get_output("selection/select_δt"),
                           δe_auto = get_output("cascade/q_ctl", :u), δt_auto = get_output("cascade/V_ctl", :u),
                           engaged = get_output("selection/latch"), h = get_output("plant", :h)))
@show findfirst(!=(solution.δe), flight.δe_pilot) findfirst(identity, flight.engage)
k = findfirst(flight.engaged); @show k flight.t[k]
@show flight.δe[k] - flight.δe[k-1] flight.δt[k] - flight.δt[k-1]
by_hand(lo, hi) = (lo .<= flight.t .< hi)
@show maximum(abs, (flight.δe_auto .- flight.δe)[by_hand(8, 30)])
@show maximum(abs, (flight.δt_auto .- flight.δt)[by_hand(5, 30)])
@show maximum(abs, flight.h[by_hand(80, 90)] .- 1000)
@show extrema(flight.h[by_hand(0, 30)])
@show length(flight.t)

import RedstoneExamples
t0 = time()
shipped = Simulation(RedstoneExamples.piloted(solution); Δt_frame = 1//400, Δt_base = 1//200)
init!(shipped, RedstoneExamples.hand_flown(solution))
step!(shipped; t_plus = 5)
stage!(shipped, "δe_pilot" => solution.δe - 0.02)
step!(shipped; t_plus = 2)
stage!(shipped, "δe_pilot" => solution.δe)
step!(shipped; t_plus = 23)
stage!(shipped, "engage" => true)
run!(shipped; t_end = 90)
println("shipped wall: ", time() - t0)
same = series(shipped, reads(h = get_output("plant", :h))).h == flight.h
@show same
