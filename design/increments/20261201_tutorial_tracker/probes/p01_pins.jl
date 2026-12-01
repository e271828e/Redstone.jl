# Every chapter 9 pin that rests on the gains, probed once on the worktree's model (design B).
# Mirrors the testsets of examples/test/test_longitudinal.jl.
include(joinpath(@__DIR__, "common.jl"))
import Redstone.Library: LQRTracker, Pack, Unpack
function design_loop(linearization)
    (; x₀, u₀, y₀) = linearization
    law = LQRTracker(; lqr_gains(linearization)..., x_trim = x₀, u_trim = u₀, z_trim = y₀)
    Group((; plant = Longitudinal(), lqr = law, x_pack = Pack{Float64, 5}(), z_pack = Pack{Float64, 2}(),
             z_ref_pack = Pack{Float64, 2}(), u_unpack = Unpack{Float64, 2}());
          input_wires = ("h_ref" => "z_ref_pack/in1", "V_ref" => "z_ref_pack/in2"),
          local_wires = ("plant/V" => "x_pack/in1", "plant/γ" => "x_pack/in2", "plant/θ" => "x_pack/in3",
                         "plant/q" => "x_pack/in4", "plant/h" => "x_pack/in5", "plant/h" => "z_pack/in1",
                         "plant/V" => "z_pack/in2", "x_pack/y" => "lqr/x", "z_pack/y" => "lqr/z",
                         "z_ref_pack/y" => "lqr/z_ref", "lqr/u" => "u_unpack/u",
                         "u_unpack/out1" => "plant/δe", "u_unpack/out2" => "plant/δt"))
end
design_taps() = taps(x = (V = get_state("plant", :V), γ = get_state("plant", :γ), θ = get_state("plant", :θ),
                          q = get_state("plant", :q), h = get_state("plant", :h),
                          q_δe = get_state("lqr", "[1]"), q_δt = get_state("lqr", "[2]")),
                     u = (h_ref = get_input_face(:h_ref), V_ref = get_input_face(:V_ref)),
                     y = (h = get_output("plant", :h), V = get_output("plant", :V)))
function fly_modes(solution, linearization, mode; noise_psd = sensor_noise_psd, h_step = 50.0, t_end = 120.0)
    sim = Simulation(flight_modes(solution, linearization; noise_psd); loop_deployment...)
    init!(sim, override(manual(solution), set(u = (mode = mode,))))
    step!(sim; frames = frame_index(5.0))
    stage!(sim, "h_ref" => 1000.0 + h_step)
    run!(sim; t_end)
    sim
end
const tour_modes = ((30.0, CASCADE), (65.0, TRACKER), (120.0, CASCADE), (150.0, TRACKER), (180.0, MANUAL))
function fly_tour(solution, linearization)
    sim = Simulation(flight_modes(solution, linearization); loop_deployment...)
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

println("== gains")
gains = lqr_gains(linearization)
@printf("K_fbk[1,3] %.15g  K_fwd[2,2] %.15g  K_int[1,1] %.15g\n", gains.K_fbk[1, 3], gains.K_fwd[2, 2], gains.K_int[1, 1])
println("K_fbk:"); for i in 1:2; println("  ", join([@sprintf("%.10f", v) for v in gains.K_fbk[i, :]], " ")); end
println("K_fwd: ", Matrix(gains.K_fwd)); println("K_int: ", Matrix(gains.K_int))

println("== design loop")
loop = Simulation(design_loop(linearization); Δt_frame = 1//100)
init!(loop, combine(set(u = (h_ref = 1000.0, V_ref = 50.0)), at("plant", set(x = (θ = solution.θ,)))))
closed = linearize(loop, design_taps())
@printf("rest: largest ẋ₀ %.2e\n", maximum(abs, closed.ẋ₀))
A_aug = [linearization.A zeros(5, 2); linearization.C zeros(2, 2)]; B_aug = [linearization.B; linearization.D]
by_parts = sort(eigvals(A_aug - B_aug * [Matrix(gains.K_fbk) Matrix(gains.K_int)]); by = λ -> (real(λ), imag(λ)))
λs = sort(eigvals(closed.A); by = λ -> (real(λ), imag(λ)))
@printf("eig difference %.2e\n", maximum(abs, λs .- by_parts))
for λ in λs; @printf("  %.4f %+.4fi\n", real(λ), imag(λ)); end
println("DC gain: ", closed.D - closed.C * (closed.A \ closed.B))

println("== rest by mode")
for mode in (MANUAL, CASCADE, TRACKER)
    r = fly_modes(solution, linearization, mode; noise_psd = quiet, h_step = 0.0, t_end = 60.0)
    @printf("%s: h %.2e V %.2e θ %.2e\n", mode, maximum(abs, logged_signal(r, "plant", :h) .- 1000),
            maximum(abs, logged_signal(r, "plant", :V) .- 50), maximum(abs, logged_signal(r, "plant", :θ) .- solution.θ))
end

by_cascade = fly_modes(solution, linearization, CASCADE)
by_tracker = fly_modes(solution, linearization, TRACKER)
println("== step")
times = logged_times(by_tracker)
h, V = logged_signal(by_tracker, "plant", :h), logged_signal(by_tracker, "plant", :V)
late = times .>= 75
@printf("tracker peak %.4f  last off 1 m at %.4f (%.3f after the step)  late h %.4f V %.4f  V exc %.4f\n", maximum(h),
        times[findlast(hs -> abs(hs - 1050) > 1, h)], times[findlast(hs -> abs(hs - 1050) > 1, h)] - 5,
        maximum(abs, h[late] .- 1050), maximum(abs, V[late] .- 50), maximum(abs, V .- 50))
# The airspeed's direction: lowest and highest.
@printf("tracker V min %.4f at %.2f, max %.4f at %.2f\n", minimum(V), times[argmin(V)], maximum(V), times[argmax(V)])
hc, Vc = logged_signal(by_cascade, "plant", :h), logged_signal(by_cascade, "plant", :V)
ct = logged_times(by_cascade)
@printf("cascade peak %.4f  last off 1 m at %.4f  V exc %.4f  V min %.4f at %.2f max %.4f\n", maximum(hc),
        ct[findlast(hs -> abs(hs - 1050) > 1, hc)], maximum(abs, Vc .- 50), minimum(Vc), ct[argmin(Vc)], maximum(Vc))
@printf("cascade late h %.4f V %.4f\n", maximum(abs, hc[ct .>= 75] .- 1050), maximum(abs, Vc[ct .>= 75] .- 50))
# Late hold after 80 s, as the companion claims.
@printf("after 80 s: tracker h %.4f V %.4f, cascade h %.4f V %.4f\n", maximum(abs, h[times .>= 80] .- 1050),
        maximum(abs, V[times .>= 80] .- 50), maximum(abs, hc[ct .>= 80] .- 1050), maximum(abs, Vc[ct .>= 80] .- 50))

println("== standby")
δe_tracker, δe_selected = logged_face(by_cascade, "tracker", :δe), logged_face(by_cascade, "selection", :δe)
gap = abs.(δe_tracker .- δe_selected)
after = findall(t -> t >= 5.0, ct)
k_peak = after[argmax(gap[after])]
k_back = findfirst(k -> ct[k] > ct[k_peak] && gap[k] < 0.1, eachindex(ct))
@printf("standby tracker δe peak %.4f at %.4f, under 0.1 at %s\n", gap[k_peak], ct[k_peak], k_back === nothing ? "never" : string(ct[k_back]))
for (a, b) in ((5, 5.05), (5.06, 60), (5.5, 60), (10, 60), (15, 60))
    @printf("  gap δe over [%g, %g): %.4f  δt %.4f\n", a, b, largest_gap(δe_tracker, δe_selected, by_cascade, a, b),
            largest_gap(logged_face(by_cascade, "tracker", :δt), logged_face(by_cascade, "selection", :δt), by_cascade, a, b))
end
t = by_tracker
for (a, b) in ((5.5, 60), (15, 60))
    @printf("standby cascade over [%g, %g): q_ctl δe %.4f V_ctl δt %.4f h_ctl vs θ_meas %.4f θ_ctl vs q_meas %.4f\n", a, b,
            largest_gap(logged_face(t, "cascade", :δe), logged_face(t, "selection", :δe), t, a, b),
            largest_gap(logged_face(t, "cascade", :δt), logged_face(t, "selection", :δt), t, a, b),
            largest_gap(logged_signal(t, "cascade/h_ctl", :u), logged_face(t, "sensing", :θ_meas), t, a, b),
            largest_gap(logged_signal(t, "cascade/θ_ctl", :u), logged_face(t, "sensing", :q_meas), t, a, b))
end

println("== tour")
tour = fly_tour(solution, linearization)
tt = logged_times(tour)
latched = logged_signal(tour, "selection/latch", "")
println("latch: ", [(tt[k], latched[k]) for k in 2:length(tt) if latched[k] != latched[k - 1]])
jump(column, t) = (k = findfirst(==(t), tt); abs(column[k] - column[k - 1]))
sel_e, sel_t = logged_face(tour, "selection", :δe), logged_face(tour, "selection", :δt)
act_e = logged_face(tour, "actuators", :δe)
for t in (30.2, 65.2, 120.2, 150.2, 180.2)
    @printf("jump at %.1f: δe %.4e δt %.4e  actuator over 0.1 s %.3e\n", t, jump(sel_e, t), jump(sel_t, t),
            largest_jump(act_e, tour, t - 0.001, t + 0.1))
end
@printf("jitter: selected [115,120) %.4e [145,150) %.4e  actuator %.4e %.4e\n", largest_jump(sel_e, tour, 115, 120),
        largest_jump(sel_e, tour, 145, 150), largest_jump(act_e, tour, 115, 120), largest_jump(act_e, tour, 145, 150))
@printf("tracker jitter [170,180) %.4e\n", largest_jump(sel_e, tour, 170, 180))
th = logged_signal(tour, "plant", :h)
@printf("tour h: [100,120) within %.4f, [170,180) within %.4f, peak after 60 %.4f, min after 60 %.4f\n",
        maximum(abs, th[window(tour, 100, 120)] .- 1050), maximum(abs, th[window(tour, 170, 180)] .- 1050),
        maximum(th[window(tour, 60, 190)]), minimum(th[window(tour, 60, 190)]))
