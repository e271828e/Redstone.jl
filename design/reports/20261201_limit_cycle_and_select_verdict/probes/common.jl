# Shared setup of the probes: the test environment's names, the helpers of examples/test/utils.jl,
# the trim and the linearization.
using Test, LinearAlgebra, Printf
using Statistics: std, cor, mean
using Redstone, RedstoneExamples
import Redstone: Build, ProbeDual, LinearizeDual, Simulation, build, init!, run!, step!, stage!, trim!, linearize, state,
    series, reads, get_output, get_output_face, get_input_face, get_state, taps, termination, phase_bodies, set, at,
    combine, override, local_wires, input_wires, output_wires, diagnostics, DiagnosticError, Group, Relative
import RedstoneExamples: Longitudinal, level_flight, longitudinal_taps, lqr_gains, sensor_noise_psd, cruise,
    flight_modes, manual, tracker, mode_selection, FlightMode, MANUAL, CASCADE, TRACKER, sensing, cascade, actuators,
    feedback_wires, sensor_multipliers
const WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_4_inv"
include(joinpath(WT, "examples/test/utils.jl"))

function trim_and_linearize()
    sim = Simulation(Longitudinal(); Δt_frame = 1//100)
    report = trim!(sim, level_flight(); baseline = set(u = (δe = 0.0, δt = 0.5)))
    (report.solution, linearize(sim, longitudinal_taps()))
end
const solution, linearization = trim_and_linearize()
const loop_deployment = (Δt_frame = 1//400, Δt_base = 1//200)
const quiet = (q = 0.0, θ = 0.0, γ = 0.0, h = 0.0, V = 0.0)
frame_index(t) = round(Int, t * 400)
on_grid(t, rate) = isapprox(rate * t, round(rate * t); atol = 1e-6)
