# Seam 7, first evidence: the continuous `LQRTracker` closes the loop on the aircraft, and
# `linearize` gives back the design's closed-loop eigenvalues, eig(A_aug - B_aug K).
include(joinpath(@__DIR__, "common.jl"))
import RedstoneExamples: SVector
import Redstone.Library: LQRTracker, Pack, Unpack

gains = lqr_gains(linearization; qx = map(e -> 1 / e^2, (V = 5.0, γ = 0.1, θ = 0.1, q = 0.5, h = 20.0)))
(; A, B, C, D, x₀, u₀, y₀) = linearization
A_aug = [A zeros(5, 2); C zeros(2, 2)]
B_aug = [B; D]
K = [Matrix(gains.K_fbk) Matrix(gains.K_int)]
design = sort(eigvals(A_aug - B_aug * K); by = λ -> (real(λ), imag(λ)))

law = LQRTracker(; gains..., x_trim = SVector{5}(x₀), u_trim = SVector{2}(u₀), z_trim = SVector{2}(y₀))
loop = Group((; plant = Longitudinal(), lqr = law, x_pack = Pack{Float64, 5}(), z_pack = Pack{Float64, 2}(),
                z_ref_pack = Pack{Float64, 2}(), u_unpack = Unpack{Float64, 2}());
             input_wires = ("h_ref" => "z_ref_pack/in1", "V_ref" => "z_ref_pack/in2"),
             local_wires = ("plant/V" => "x_pack/in1", "plant/γ" => "x_pack/in2", "plant/θ" => "x_pack/in3",
                            "plant/q" => "x_pack/in4", "plant/h" => "x_pack/in5",
                            "plant/h" => "z_pack/in1", "plant/V" => "z_pack/in2",
                            "x_pack/y" => "lqr/x", "z_pack/y" => "lqr/z", "z_ref_pack/y" => "lqr/z_ref",
                            "lqr/u" => "u_unpack/u", "u_unpack/out1" => "plant/δe", "u_unpack/out2" => "plant/δt"))
sim = Simulation(loop; Δt_frame = 1//100)
init!(sim, combine(set(u = (h_ref = 1000.0, V_ref = 50.0)), at("plant", set(x = (θ = solution.θ,)))))
loop_taps = taps(x = (V = get_state("plant", :V), γ = get_state("plant", :γ), θ = get_state("plant", :θ),
                      q = get_state("plant", :q), h = get_state("plant", :h),
                      q_δe = get_state("lqr", "[1]"), q_δt = get_state("lqr", "[2]")),
                 u = (h_ref = get_input_face(:h_ref), V_ref = get_input_face(:V_ref)),
                 y = (h = get_output("plant", :h), V = get_output("plant", :V)))
closed = linearize(sim, loop_taps)
λs = sort(eigvals(closed.A); by = λ -> (real(λ), imag(λ)))
println("design eigenvalues  : ", round.(design; digits = 4))
println("linearized loop     : ", round.(λs; digits = 4))
println("largest |Δλ|        : ", maximum(abs, λs .- design))
println("max |ẋ₀|           : ", maximum(abs, closed.ẋ₀))
dc = closed.D - closed.C * (closed.A \ closed.B)
println("DC gain refs → (h, V): ", round.(dc; digits = 9))
# The airspeed excursion of the continuous loop on the 50 m step, for scale.
init!(sim, combine(set(u = (h_ref = 1050.0, V_ref = 50.0)), at("plant", set(x = (θ = solution.θ,)))))
run!(sim; t_end = 120.0)
h = logged_signal(sim, "plant", :h); V = logged_signal(sim, "plant", :V)
@printf("continuous tracker on the step: peak %.3f, V excursion %.4f\n", maximum(h), maximum(abs, V .- 50))
