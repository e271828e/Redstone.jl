using Test, LinearAlgebra, Printf
using Statistics: std, cor, mean
using Redstone, RedstoneExamples
import Redstone: Simulation, build, init!, run!, step!, stage!, trim!, linearize, series, reads, get_output,
    get_output_face, get_input_face, get_state, taps, termination, set, at, combine, override, local_wires, Group, Relative
import RedstoneExamples: Longitudinal, level_flight, longitudinal_taps, lqr_gains, sensor_noise_psd, cruise,
    flight_modes, manual, tracker, mode_selection, FlightMode, MANUAL, CASCADE, TRACKER, sensor_multipliers
const WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_4_review"
include(joinpath(WT, "examples/test/utils.jl"))
aircraft = Simulation(Longitudinal(); Δt_frame = 1//100)
const solution = trim!(aircraft, level_flight(); baseline = set()).solution
const linearization = linearize(aircraft, longitudinal_taps())
const loop_deployment = (Δt_frame = 1//400, Δt_base = 1//200)
frame_index(t) = round(Int, t * 400)
function fly(model, writes; start = MANUAL, t_end = 120.0)
    sim = Simulation(model; loop_deployment...)
    init!(sim, override(manual(solution), set(u = (mode = start,))))
    frame = 0
    for (t, write) in sort(collect(writes); by = first)
        step!(sim; frames = frame_index(t) - frame)
        frame = frame_index(t)
        stage!(sim, write)
    end
    run!(sim; t_end)
    sim
end
pull_writes() = Any[(5.0, "δe_pilot" => solution.δe - 0.02), (7.0, "δe_pilot" => solution.δe)]
