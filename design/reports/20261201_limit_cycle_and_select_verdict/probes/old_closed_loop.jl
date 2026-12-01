function closed_loop(solution, gains; noise_σ = 0.3)
    (; θ, δe, δt) = solution
    rate = Absolute(1//50)
    pid(; kwargs...) = DiscretePID(; kwargs..., Tt = 0.02, hold = true, tracking = true)
    sensing = Group((; noise = GaussianWhiteNoise(seed = 7, σ = noise_σ), altimeter = SumJunction{Float64, 2}());
                    input_wires = ("h" => "altimeter/in1",),
                    local_wires = ("noise/y" => "altimeter/in2",),
                    output_wires = ("altimeter/y" => "h_meas",),
                    sample_times = (noise = rate,))
    pid_controller = Group((; h_ctl = pid(Kp = 0.01, Ki = 0.001, u_min = -0.26, u_max = 0.26),
                              θ_ctl = pid(Kp = 2.0, Ki = 0.5, u_min = -0.5, u_max = 0.5),
                              q_ctl = pid(Kp = -0.2, Ki = -0.4, u_min = -0.5, u_max = 0.5),
                              V_ctl = pid(Kp = 0.2, Ki = 0.05, u_min = 0.0, u_max = 1.0),
                              free = Constant(Int8(0)));
                           # outermost first, each controller's hold on the one inside it
                           input_wires = ("h_ref" => "h_ctl/r", "h_meas" => "h_ctl/y",
                                          "θ" => ("h_ctl/v", "θ_ctl/y"), "q" => ("θ_ctl/v", "q_ctl/y"),
                                          "δe_prev" => "q_ctl/v",
                                          "V_ref" => "V_ctl/r", "V" => "V_ctl/y", "δt_prev" => "V_ctl/v",
                                          "mode" => ("h_ctl/engaged", "θ_ctl/engaged", "q_ctl/engaged", "V_ctl/engaged")),
                           local_wires = ("h_ctl/u" => "θ_ctl/r", "θ_ctl/u" => "q_ctl/r",
                                          "θ_ctl/saturated" => "h_ctl/saturation",
                                          "q_ctl/saturated" => "θ_ctl/saturation",
                                          "free/y" => "q_ctl/saturation", "free/y" => "V_ctl/saturation"),
                           output_wires = ("q_ctl/u" => "δe", "V_ctl/u" => "δt"),
                           sample_times = (h_ctl = rate, θ_ctl = rate, q_ctl = rate, V_ctl = rate))
    lqr_controller = Group((; tracker = DiscreteLQRTracker(; gains..., x_trim = SVector(50.0, 0.0, θ, 0.0, 1000.0),
                                                           u_trim = SVector(δe, δt), z_trim = SVector(1000.0, 50.0),
                                                           Tt = 0.02, u_min = SVector(-0.5, 0.0),
                                                           u_max = SVector(0.5, 1.0), hold = true, tracking = true),
                              state_pack = Pack{Float64, 5}(), z_pack = Pack{Float64, 2}(),
                              z_ref_pack = Pack{Float64, 2}(), command_pack = Pack{Float64, 2}(),
                              u_unpack = Unpack{Float64, 2}(), free_pair = Constant(SVector{2, Int8}(0, 0)),
                              engaged = Junction{Bool, SVector{2, Bool}, 1}(mode -> SVector(!mode, !mode)));
                           input_wires = ("V" => ("state_pack/in1", "z_pack/in2"), "γ" => "state_pack/in2",
                                          "θ" => "state_pack/in3", "q" => "state_pack/in4", "h" => "state_pack/in5",
                                          "h_meas" => "z_pack/in1",
                                          "h_ref" => "z_ref_pack/in1", "V_ref" => "z_ref_pack/in2",
                                          "δe_prev" => "command_pack/in1", "δt_prev" => "command_pack/in2",
                                          "mode" => "engaged/in1"),
                           local_wires = ("state_pack/y" => "tracker/x", "z_pack/y" => "tracker/z",
                                          "z_ref_pack/y" => "tracker/z_ref", "command_pack/y" => "tracker/v",
                                          "free_pair/y" => "tracker/saturation", "engaged/y" => "tracker/engaged",
                                          "tracker/u" => "u_unpack/u"),
                           output_wires = ("u_unpack/out1" => "δe", "u_unpack/out2" => "δt"),
                           sample_times = (tracker = rate,))
    selection = Group((; select_δe = Switch{Float64}(), select_δt = Switch{Float64}(),
                         command_δe = UnitDelay(δe), command_δt = UnitDelay(δt));
                      input_wires = ("δe_pid" => "select_δe/in1", "δe_lqr" => "select_δe/in2",
                                     "δt_pid" => "select_δt/in1", "δt_lqr" => "select_δt/in2",
                                     "mode" => ("select_δe/select", "select_δt/select")),
                      local_wires = ("select_δe/y" => "command_δe/u", "select_δt/y" => "command_δt/u"),
                      output_wires = ("select_δe/y" => "δe", "select_δt/y" => "δt",
                                      "command_δe/y" => "δe_prev", "command_δt/y" => "δt_prev"),
                      sample_times = (command_δe = rate, command_δt = rate))
    actuators = Group((; δe_limiter = RateLimiter(rising = 1.0, s0 = δe), δe_lag = FirstOrderLag(τ = 0.05, x0 = δe),
                         δt_limiter = RateLimiter(rising = 0.5, s0 = δt), δt_lag = FirstOrderLag(τ = 0.5, x0 = δt));
                      input_wires = ("δe_cmd" => "δe_limiter/u", "δt_cmd" => "δt_limiter/u"),
                      local_wires = ("δe_limiter/y" => "δe_lag/u", "δt_limiter/y" => "δt_lag/u"),
                      output_wires = ("δe_lag/y" => "δe", "δt_lag/y" => "δt"),
                      sample_times = (δe_limiter = rate, δt_limiter = rate))
    Group((; plant = Longitudinal(), sensing, pid_controller, lqr_controller, selection, actuators);
          input_wires = ("h_ref" => ("pid_controller/h_ref", "lqr_controller/h_ref"),
                         "V_ref" => ("pid_controller/V_ref", "lqr_controller/V_ref"),
                         "mode" => ("pid_controller/mode", "lqr_controller/mode", "selection/mode")),
          local_wires = ("plant/h" => "sensing/h",
                         "sensing/h_meas" => "pid_controller/h_meas", "sensing/h_meas" => "lqr_controller/h_meas",
                         "plant/θ" => "pid_controller/θ", "plant/q" => "pid_controller/q", "plant/V" => "pid_controller/V",
                         "plant/V" => "lqr_controller/V", "plant/γ" => "lqr_controller/γ", "plant/θ" => "lqr_controller/θ",
                         "plant/q" => "lqr_controller/q", "plant/h" => "lqr_controller/h",
                         "pid_controller/δe" => "selection/δe_pid", "pid_controller/δt" => "selection/δt_pid",
                         "lqr_controller/δe" => "selection/δe_lqr", "lqr_controller/δt" => "selection/δt_lqr",
                         "selection/δe_prev" => "pid_controller/δe_prev", "selection/δt_prev" => "pid_controller/δt_prev",
                         "selection/δe_prev" => "lqr_controller/δe_prev", "selection/δt_prev" => "lqr_controller/δt_prev",
                         "selection/δe" => "actuators/δe_cmd", "selection/δt" => "actuators/δt_cmd",
                         "actuators/δe" => "plant/δe", "actuators/δt" => "plant/δt"))
end

"""
    trimmed(solution)

The initial condition of `closed_loop` at the trim triple `solution`: the
plant's pitch angle beside its default level state, the root inputs at the trim
references with the cascade in command, and the stores of the three
`DiscretePID` controllers whose integral terms are not zero at trim. Every loop
has zero error at trim and `Kd = 0`, so a controller's output is its integral
term alone, and the term must hold the trim value of what the controller
commands: the altitude loop's the trim pitch angle, the pitch-rate loop's the
trim elevator and the airspeed loop's the trim throttle. The attitude loop
commands a pitch rate, zero at trim, and the tracker carries the trim as
parameters, so neither needs a seed. `yf`, the derivative filter's state, is set
to its fixed point, the measurement, which with `Kd = 0` changes nothing. A
store overlay merges onto `s_init`, so `set(s = (q = solution.θ,))` alone would
do; the full stores are written for clarity. `longitudinal_aircraft.md`,
section 4.
"""
trimmed(solution) = combine(set(u = (h_ref = 1000.0, V_ref = 50.0, mode = true)),
                            at("plant", set(x = (θ = solution.θ,))),
                            at("pid_controller/h_ctl", set(s = (q = solution.θ, yf = 1000.0, saturated = Int8(0)))),
                            at("pid_controller/q_ctl", set(s = (q = solution.δe, yf = 0.0, saturated = Int8(0)))),
                            at("pid_controller/V_ctl", set(s = (q = solution.δt, yf = 50.0, saturated = Int8(0)))))
