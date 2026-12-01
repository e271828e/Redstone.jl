# Finding 1, the reason: the elevator loop's linear part and the rate limiter's describing function.
# The loop is cut at the elevator limiter. `L(s)` runs from the limiter's output through the lag,
# the plant's linearization and the continuous tracker law back to the raw elevator command, with
# the throttle channel closed and linear, and the sign turned so that the closed loop is 1 + N L.
include(joinpath(@__DIR__, "common.jl"))
const gains = lqr_gains(linearization)
const A, B, C = linearization.A, linearization.B, linearization.C
const K, Ki = Matrix(gains.K_fbk), Matrix(gains.K_int)
const τe, τt, R = 0.05, 0.5, 1.0

# States: the plant's five, the two lags, the tracker's two integral terms.
function loop_matrices()
    M = zeros(9, 9)
    M[1:5, 1:5] = A; M[1:5, 6:7] = B
    M[6, 6] = -1 / τe
    M[7, 7] = -1 / τt; M[7, 1:5] = -K[2, :] ./ τt; M[7, 9] = 1 / τt      # the throttle lag under its own raw command
    M[8:9, 1:5] = -Ki * C                                                 # q̇ = K_int (z_ref - z)
    b = zeros(9); b[6] = 1 / τe
    c = zeros(9); c[1:5] = -K[1, :]; c[8] = 1.0                           # raw δe
    (M, b, c)
end
const M, b, c = loop_matrices()
L(ω, delay = 0.0) = -(transpose(c) * ((im * ω * I - M) \ b)) * exp(-im * ω * delay)

println("== the linear loop: eigenvalues with the limiter transparent (the lag in the loop)")
closed = M + b * transpose(c)
for λ in sort(eigvals(closed); by = real); @printf("  %9.4f %+9.4fi\n", real(λ), imag(λ)); end

println("\n== L(jω): gain, phase, real part")
for ω in (0.5, 1.0, 2.0, 4.0, 6.0, 8.0, 9.0, 10.0, 12.0, 15.0, 20.0, 25.0, 30.0, 40.0, 60.0)
    l = L(ω)
    @printf("  ω %5.1f rad/s: |L| %8.3f  phase %8.2f°  Re %8.3f\n", ω, abs(l), rad2deg(angle(l)), real(l))
end

# The gain and phase margins of the linear loop.
ωs = 10 .^ range(-1, 2.5; length = 200_001)
ls = L.(ωs)
for i in 2:length(ωs)
    (abs(ls[i - 1]) - 1) * (abs(ls[i]) - 1) < 0 &&
        @printf("gain crossover at %.2f rad/s: phase margin %.1f°, delay margin %.1f ms\n", ωs[i], 180 + rad2deg(angle(ls[i])),
                1000 * deg2rad(180 + rad2deg(angle(ls[i]))) / ωs[i])
    imag(ls[i - 1]) * imag(ls[i]) < 0 && real(ls[i]) < 0 &&
        @printf("phase crossover at %.2f rad/s: gain margin %.2f\n", ωs[i], 1 / abs(ls[i]))
end

# Harmonic balance with the limiter slewing all the time. Under a sine of amplitude a at ω its
# output is a triangle of amplitude π R / 2ω, and N = (4R / πωa) exp(-i acos κ), κ = πR / 2ωa,
# valid for κ ≤ 0.537. So 1 + N L = 0 reads Re L = -π²/8 with the phase of L at acos κ - 180°.
println("\n== harmonic balance against the delay: every ω with Re L = -π²/8 and κ = cos(phase + 180°) ≤ 0.537")
for delay_ms in (0.0, 2.5, 5.0, 6.25, 7.5, 10.0, 15.0)
    found = false
    values = L.(ωs, delay_ms / 1000)
    for i in 2:length(ωs)
        f1, f2 = real(values[i - 1]) + π^2 / 8, real(values[i]) + π^2 / 8
        f1 * f2 < 0 || continue
        ψ = π + angle(values[i]); κ = cos(ψ)
        (imag(values[i]) < 0 && 0 < κ <= 0.537) || continue
        found = true
        @printf("  delay %5.2f ms: ω %.3f rad/s, period %.4f s, κ %.3f, raw amplitude %.3f rad, triangle %.3f rad, slope of Re L %+.3f\n",
                delay_ms, ωs[i], 2π / ωs[i], κ, π * R / (2 * ωs[i] * κ), π * R / (2 * ωs[i]), (f2 - f1) / (ωs[i] - ωs[i - 1]))
    end
    found || @printf("  delay %5.2f ms: none\n", delay_ms)
end
