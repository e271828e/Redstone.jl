# (1) What the page's DC-gain check tests: the design loop with K_fwd zeroed, and with K_int zeroed.
# (2) K12's margins recomputed independently: the elevator loop broken at the actuator's input.
using LinearAlgebra, Printf
using ControlSystemsBase
using StaticArrays: SMatrix
import Redstone: Simulation, trim!, set, linearize, Group, init!, combine, at, taps, get_state, get_input_face, get_output
import Redstone.Library: LQRTracker, Pack, Unpack
import RedstoneExamples: Longitudinal, level_flight, longitudinal_taps, lqr_gains
aircraft = Simulation(Longitudinal(); Δt_frame = 1//100)
solution = trim!(aircraft, level_flight(); baseline = set()).solution
lin = linearize(aircraft, longitudinal_taps())
gains = lqr_gains(lin)
function loop_of(g; with_q = true)
    law = LQRTracker(; g..., x_trim = lin.x₀, u_trim = lin.u₀, z_trim = lin.y₀)
    Group((; plant = Longitudinal(), lqr = law, x_pack = Pack{Float64, 5}(), z_pack = Pack{Float64, 2}(),
             z_ref_pack = Pack{Float64, 2}(), u_unpack = Unpack{Float64, 2}());
          input_wires = ("h_ref" => "z_ref_pack/in1", "V_ref" => "z_ref_pack/in2"),
          local_wires = ("plant/V" => "x_pack/in1", "plant/γ" => "x_pack/in2", "plant/θ" => "x_pack/in3",
                         "plant/q" => "x_pack/in4", "plant/h" => "x_pack/in5", "plant/h" => "z_pack/in1",
                         "plant/V" => "z_pack/in2", "x_pack/y" => "lqr/x", "z_pack/y" => "lqr/z",
                         "z_ref_pack/y" => "lqr/z_ref", "lqr/u" => "u_unpack/u",
                         "u_unpack/out1" => "plant/δe", "u_unpack/out2" => "plant/δt"))
end
xs = (V = get_state("plant", :V), γ = get_state("plant", :γ), θ = get_state("plant", :θ), q = get_state("plant", :q), h = get_state("plant", :h))
function dc(g; with_q = true)
    loop = Simulation(loop_of(g); Δt_frame = 1//100)
    init!(loop, combine(set(u = (h_ref = 1000.0, V_ref = 50.0)), at("plant", set(x = (θ = solution.θ,)))))
    x = with_q ? merge(xs, (q_δe = get_state("lqr", "[1]"), q_δt = get_state("lqr", "[2]"))) : xs
    closed = linearize(loop, taps(x = x, u = (h_ref = get_input_face(:h_ref), V_ref = get_input_face(:V_ref)),
                                  y = (h = get_output("plant", :h), V = get_output("plant", :V))))
    (dc = closed.D - closed.C * (closed.A \ closed.B), λmax = maximum(real, eigvals(closed.A)))
end
Z = zero(gains.K_fwd)
println("page's gains:           ", dc(gains))
println("K_fwd zeroed:           ", dc((; gains..., K_fwd = Z)))
println("K_fwd = 3 × the design: ", dc((; gains..., K_fwd = 3 * gains.K_fwd)))
println("K_int zeroed, q untapped: ", dc((; gains..., K_int = Z); with_q = false))
println("K_int zeroed, K_fwd zeroed, q untapped: ", dc((; gains..., K_int = Z, K_fwd = Z); with_q = false))

# (2) margins. States: x (5), q (2), elevator lag, throttle lag. Input: the elevator actuator's command.
(; A, B, C) = lin
Kf, Ki = Matrix(gains.K_fbk), Matrix(gains.K_int)
function elevator_loop(; τe = 0.05, τt = 0.5, throttle_lag = true)
    n = 5
    # state z = [x; q; a_e; a_t]
    F = zeros(n + 4, n + 4); G = zeros(n + 4, 1); H = zeros(1, n + 4)
    F[1:n, 1:n] = A; F[1:n, n + 3] = B[:, 1]; F[1:n, n + 4] = B[:, 2]
    F[n+1:n+2, 1:n] = -Ki * C                     # q̇ = K_int (z_ref - z), z_ref = trim
    F[n + 3, n + 3] = -1 / τe; G[n + 3, 1] = 1 / τe
    # throttle channel closed: its command -K_fbk[2,:] x + q[2] through its lag
    if throttle_lag
        F[n + 4, 1:n] = -Kf[2, :] / τt; F[n + 4, n + 2] = 1 / τt; F[n + 4, n + 4] = -1 / τt
    else  # no throttle lag: replace a_t by the command directly
        F[1:n, n + 4] .= 0; F[1:n, 1:n] += B[:, 2] * (-Kf[2, :])'; F[1:n, n + 2] += B[:, 2]; F[n + 4, n + 4] = -1
    end
    H[1, 1:n] = -Kf[1, :]; H[1, n + 1] = 1         # the elevator command the tracker computes
    -ss(F, G, H, 0)                                # loop transfer, negative feedback
end
holdf(ω, T) = T == 0 ? 1.0 + 0im : exp(-im * ω * T / 2) * sin(ω * T / 2) / (ω * T / 2)
for throttle_lag in (true, false)
    L = elevator_loop(; throttle_lag)
    ωs = 10 .^ range(-2, 3; length = 40_001)
    resp = vec(freqresp(L, ωs))
    for (name, T) in (("none", 0.0), ("200 Hz", 1 / 200), ("50 Hz", 1 / 50))
        ls = resp .* holdf.(ωs, T)
        i = findfirst(k -> abs(ls[k]) < 1 && abs(ls[k - 1]) >= 1, 2:length(ls)) + 1
        pm = 180 + rad2deg(angle(ls[i]))
        j = findfirst(k -> imag(ls[k - 1]) * imag(ls[k]) < 0 && real(ls[k]) < 0, 2:length(ls))
        gm = j === nothing ? Inf : 20log10(1 / abs(ls[j + 1]))
        @printf("throttle lag %-5s hold %-6s  ωc %.2f rad/s  PM %.1f°  GM %.1f dB\n", throttle_lag, name, ωs[i], pm, gm)
    end
end
