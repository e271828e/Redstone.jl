# Finding 1: the smallest loop that still cycles, and what lower gains do. Plain loop only.
include(joinpath(@__DIR__, "common.jl")); include(joinpath(@__DIR__, "plain_loop.jl"))
const plant = Longitudinal()
const gains = lqr_gains(linearization)
const trim = (x = SVector{5}(linearization.x₀), u = SVector{2}(linearization.u₀), z = SVector{2}(linearization.y₀))
const linear_plant = (A = SMatrix{5, 5}(linearization.A), B = SMatrix{5, 2}(linearization.B), x = trim.x, u = trim.u)
const no_integral = merge(gains, (K_int = zero(gains.K_int),))
verdict(f) = f.swing > 1e-3 ? "CYCLES" : "settles"
line(label, f) = @printf("%-74s peak %8.3f late h %8.4f swing %.3e period %.4f  %s\n", label, f.peak, f.late_h, f.swing, f.period, verdict(f))
run_plain(; h_ref = 1050.0, g = gains, model = plant, kw...) = plain_figures(plain_flight(PlainLoop(; kw...), model, g, trim), h_ref)

println("== J. stripping the 50 Hz tracker behind the 200 Hz limiter, and the same stripped loop at 50 Hz / 50 Hz")
for (label, kw) in (("as flown", (;)), ("linearized plant", (; model = linear_plant)),
                    ("linearized plant, throttle held", (; model = linear_plant, elevator_only = true)),
                    ("linearized plant, throttle held, no integral term", (; model = linear_plant, elevator_only = true, g = no_integral)),
                    ("the same with the clamp at ±5 rad", (; model = linear_plant, elevator_only = true, g = no_integral,
                                                          u_min = SVector(-5.0, 0.0), u_max = SVector(5.0, 1.0))))
    line(label * ", limiter 200 Hz", run_plain(; kw...))
    line(label * ", limiter 50 Hz", run_plain(; limiter_every = 8, kw...))
end

println("\n== K. the 50 Hz tracker behind the 200 Hz limiter under gains from other elevator weights; the fastest pole of the design")
for δe_excursion in (0.2, 0.1, 0.05, 0.03, 0.02)
    g = lqr_gains(linearization; r = map(e -> 1 / e^2, (δe = δe_excursion, δt = 0.3)))
    A_aug = [linearization.A zeros(5, 2); linearization.C zeros(2, 2)]; B_aug = [linearization.B; linearization.D]
    fastest = minimum(real, eigvals(A_aug - B_aug * [Matrix(g.K_fbk) Matrix(g.K_int)]))
    line(@sprintf("r from δe = %.2f rad: K_q %.3f K_θ %.3f K_h %.4f, pole %.1f", δe_excursion, g.K_fbk[1, 4], g.K_fbk[1, 3], g.K_fbk[1, 5], fastest), run_plain(; g))
end
