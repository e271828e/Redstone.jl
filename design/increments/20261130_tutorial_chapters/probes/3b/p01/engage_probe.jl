# Probe of chapter 6's page code: the draft, the refusal, the cure, the flight.
import Redstone: Simulation, trim!, set
import RedstoneExamples: Longitudinal, level_flight

solution = trim!(Simulation(Longitudinal(); Δt_frame = 1//100), level_flight(); baseline = set()).solution
@show solution

import Redstone: Group, Relative
import Redstone.Library: DiscretePID, Constant
import RedstoneExamples: sensor_multipliers

function cascade(; standby = false)
    pid(; gains...) = DiscretePID(; gains..., Tt = 0.02, hold = true, tracking = standby)
    θ_readers, q_readers = standby ? (("θ_ctl/y", "h_ctl/v"), ("q_ctl/y", "θ_ctl/v")) : ("θ_ctl/y", "q_ctl/y")
    tracking_wires = standby ? ("δe_track" => "q_ctl/v", "δt_track" => "V_ctl/v") : ()
    Group((; h_ctl = pid(Kp = 0.01, Ki = 0.001, u_min = -0.26, u_max = 0.26),
             θ_ctl = pid(Kp = 2.0, Ki = 0.5, u_min = -0.5, u_max = 0.5),
             q_ctl = pid(Kp = -0.2, Ki = -0.4, u_min = -0.5, u_max = 0.5),
             V_ctl = pid(Kp = 0.2, Ki = 0.05, u_min = 0.0, u_max = 1.0),
             free = Constant(Int8(0)));
          input_wires = ("h_ref" => "h_ctl/r", "h_meas" => "h_ctl/y", "θ_meas" => θ_readers, "q_meas" => q_readers,
                         "V_ref" => "V_ctl/r", "V_meas" => "V_ctl/y",
                         "engaged" => ("h_ctl/engaged", "θ_ctl/engaged", "q_ctl/engaged", "V_ctl/engaged"),
                         tracking_wires...),
          local_wires = ("h_ctl/u" => "θ_ctl/r", "θ_ctl/u" => "q_ctl/r",
                         "θ_ctl/saturated" => "h_ctl/saturation", "q_ctl/saturated" => "θ_ctl/saturation",
                         "free/y" => "q_ctl/saturation", "free/y" => "V_ctl/saturation"),
          output_wires = ("q_ctl/u" => "δe", "V_ctl/u" => "δt"),
          sample_times = (h_ctl = Relative(sensor_multipliers.air_data), θ_ctl = Relative(sensor_multipliers.ins),
                          q_ctl = Relative(sensor_multipliers.imu), V_ctl = Relative(sensor_multipliers.air_data)))
end

println("---- show cascade(standby = true)")
show(stdout, MIME"text/plain"(), cascade(standby = true)); println()

import Redstone.Library: Switch, UnitDelay

selection(solution) =
    Group((; latch = UnitDelay(false), select_δe = Switch{Float64}(), select_δt = Switch{Float64}());
          input_wires = ("δe_auto" => "select_δe/in1", "δe_pilot" => "select_δe/in2",
                         "δt_auto" => "select_δt/in1", "δt_pilot" => "select_δt/in2", "engage" => "latch/u"),
          local_wires = ("latch/y" => "select_δe/select", "latch/y" => "select_δt/select"),
          output_wires = ("select_δe/y" => "δe", "select_δt/y" => "δt",
                          "select_δe/y" => "δe_prev", "select_δt/y" => "δt_prev", "latch/y" => "engaged"),
          sample_times = (latch = Relative(sensor_multipliers.air_data),))

import RedstoneExamples: sensing, actuators, feedback_wires, sensor_noise_psd

piloted(solution; noise_psd = sensor_noise_psd) =
    Group((; plant = Longitudinal(), sensing = sensing(; noise_psd), cascade = cascade(standby = true),
             selection = selection(solution), actuators = actuators(solution));
          input_wires = ("h_ref" => "cascade/h_ref", "V_ref" => "cascade/V_ref",
                         "δe_pilot" => "selection/δe_pilot", "δt_pilot" => "selection/δt_pilot",
                         "engage" => "selection/engage"),
          local_wires = (feedback_wires()...,
                         "cascade/δe" => "selection/δe_auto", "cascade/δt" => "selection/δt_auto",
                         "selection/δe" => "actuators/δe_cmd", "selection/δt" => "actuators/δt_cmd",
                         "selection/δe_prev" => "cascade/δe_track", "selection/δt_prev" => "cascade/δt_track",
                         "selection/engaged" => "cascade/engaged"),
          output_wires = ("plant/h" => "h",))

println("---- refusal")
try
    Simulation(piloted(solution); Δt_frame = 1//400, Δt_base = 1//200)
catch err
    msg = sprint(showerror, err)
    println(msg)
    println("---- length: ", length(msg), " chars, ", count(==('\n'), msg) + 1, " lines")
end
