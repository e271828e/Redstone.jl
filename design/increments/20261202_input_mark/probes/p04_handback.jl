# Successor probe: why the throttle's jump at the hand-back to the cascade at 120.2 s
# grew from 7.07e-3 to 8.155e-3 when the command delays went. Flies chapter 9's tour on
# the patched model and on a twin that restores the old one-base-tick delays on the
# tracking wires alone, and decomposes the jump around the air data ticks 120.1 and 120.2.
using Test, LinearAlgebra
using Redstone, RedstoneExamples
import Redstone: Build, ProbeDual, Simulation, build, init!, run!, step!, stage!, trim!, linearize, state, modes,
    series, reads, get_output, get_output_face, get_input_face, get_state, taps, termination, lifecycle, phase_bodies, set, at, combine,
    override, checkpoint, restore!, replay!, trace, local_wires, input_wires, output_wires, diagnostics,
    DiagnosticError, TapResolution, AlgebraicCycle, EndTimeReached, ModelRequestedStop, Group
import Redstone.Library: UnitDelay
root = pwd()
include(joinpath(root, "examples/test/utils.jl"))
lines = readlines(joinpath(root, "examples/test/test_longitudinal.jl"))
stop = findfirst(startswith("@testset \"Longitudinal\""), lines) - 1
include_string(Main, join(lines[1:stop], "\n"))

sim0, report = trimmed_aircraft()
solution = report.solution
linearization = linearize(sim0, longitudinal_taps())

# The old wiring: each tracking wire through a `UnitDelay` at the base tick from the trim.
function delayed(model)
    children = merge(model.children, (command_δe = UnitDelay(solution.δe), command_δt = UnitDelay(solution.δt)))
    wires = map(local_wires(model)) do wire
        wire.first == "selection/δe" && endswith(wire.second, "_track") ? ("command_δe/y" => wire.second) :
        wire.first == "selection/δt" && endswith(wire.second, "_track") ? ("command_δt/y" => wire.second) : wire
    end
    Group(model; children, local_wires = (wires..., "selection/δe" => "command_δe/u", "selection/δt" => "command_δt/u"))
end

function tour_on(model)
    sim = Simulation(model; loop_deployment...)
    init!(sim, manual(solution))
    writes = sort([(5.0, "δe_pilot" => solution.δe - 0.02), (7.0, "δe_pilot" => solution.δe),
                   (60.0, "h_ref" => 1050.0), ((t => ("mode" => mode) for (t, mode) in tour_modes)...)]; by = first)
    frame = 0
    for (t, write) in writes
        step!(sim; frames = frame_index(t) - frame)
        frame = frame_index(t)
        stage!(sim, write)
    end
    run!(sim; t_end = 190.0)
    sim
end

for (label, model) in (("patched", flight_modes(solution, linearization)), ("delayed", delayed(flight_modes(solution, linearization))))
    sim = tour_on(model)
    times = logged_times(sim)
    sel = logged_face(sim, "selection", :δt)
    trk = logged_face(sim, "tracker", :δt)
    casc = logged_face(sim, "cascade", :δt)
    raw = logged_signal(sim, "cascade/V_ctl", :u_raw)
    Vm = logged_face(sim, "sensing", :V_meas)
    at_t(col, t) = col[findfirst(==(t), times)]
    println("== $label")
    for t in (119.995, 120.0, 120.095, 120.0975, 120.1, 120.1025, 120.195, 120.1975, 120.2)
        println(rpad(t, 9), " sel=", at_t(sel, t), " trk=", at_t(trk, t), " casc=", at_t(casc, t),
                " u_raw=", at_t(raw, t), " V_meas=", at_t(Vm, t))
    end
    jump = at_t(sel, 120.2) - at_t(sel, 120.1975)
    println("jump(120.2) = ", jump)
    println("  tracker's step at the 120.1 air data tick, sel(120.1) - sel(120.0975) = ", at_t(sel, 120.1) - at_t(sel, 120.0975))
    println("  tracker's drift over (120.1, 120.1975], sel(120.1975) - sel(120.1) = ", at_t(sel, 120.1975) - at_t(sel, 120.1))
    println("  cascade's own move over its tick, casc(120.2) - casc(120.1975) = ", at_t(casc, 120.2) - at_t(casc, 120.1975))
    println("  -Kp ΔV_meas over the tick = ", -0.2 * (at_t(Vm, 120.2) - at_t(Vm, 120.1)))
end
