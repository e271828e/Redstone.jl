# Shared by the design study's scripts: gains from Bryson excursions, the design's poles, the
# elevator loop's linear margins with the lag in it, and the plain loop's settle test.
include(joinpath(@__DIR__, "common.jl")); include(joinpath(@__DIR__, "plain_loop.jl"))
const plant = Longitudinal()
const trim = (x = SVector{5}(linearization.x₀), u = SVector{2}(linearization.u₀), z = SVector{2}(linearization.y₀))
const present = (V = 5.0, γ = 0.05, θ = 0.05, q = 0.2, h = 20.0, ξh = 100.0, ξV = 25.0, δe = 0.2, δt = 0.3)
weights(e) = (qx = map(v -> 1 / v^2, (V = e.V, γ = e.γ, θ = e.θ, q = e.q, h = e.h)), qξ = map(v -> 1 / v^2, (h = e.ξh, V = e.ξV)),
              r = map(v -> 1 / v^2, (δe = e.δe, δt = e.δt)))
gains_of(e) = lqr_gains(linearization; weights(e)...)

# The design's closed-loop eigenvalues, A_aug - B_aug K, sorted by real part.
function design_poles(g)
    A_aug = [linearization.A zeros(5, 2); linearization.C zeros(2, 2)]; B_aug = [linearization.B; linearization.D]
    sort(eigvals(A_aug - B_aug * [Matrix(g.K_fbk) Matrix(g.K_int)]); by = real)
end

# The elevator loop cut at the actuator's input, the 50 ms lag and the closed throttle channel in it.
function elevator_loop(g; τe = 0.05, τt = 0.5)
    A, B, C = linearization.A, linearization.B, linearization.C
    K, Ki = Matrix(g.K_fbk), Matrix(g.K_int)
    M = zeros(9, 9); M[1:5, 1:5] = A; M[1:5, 6:7] = B; M[6, 6] = -1 / τe
    M[7, 7] = -1 / τt; M[7, 1:5] = -K[2, :] ./ τt; M[7, 9] = 1 / τt; M[8:9, 1:5] = -Ki * C
    b = zeros(9); b[6] = 1 / τe; c = zeros(9); c[1:5] = -K[1, :]; c[8] = 1.0
    ω -> -(transpose(c) * ((im * ω * I - M) \ b))
end

# Gain crossover, phase margin, delay margin, gain margin, and the rate-limit figures: the lowest
# Re L above 2 rad/s, and the delay at which Re(L e^{-iωd}) first reaches -π²/8 there.
function linear_margins(g)
    L = elevator_loop(g); ωs = 10 .^ range(log10(2.0), 2.5; length = 4001); ls = L.(ωs)
    ωc, pm, gm = NaN, NaN, Inf
    for i in 2:length(ωs)
        (abs(ls[i - 1]) - 1) * (abs(ls[i]) - 1) < 0 && (ωc = ωs[i]; pm = 180 + rad2deg(angle(ls[i])))
        imag(ls[i - 1]) * imag(ls[i]) < 0 && real(ls[i]) < 0 && (gm = min(gm, 1 / abs(ls[i])))
    end
    df_delay = NaN
    for d in 0:0.5:150
        if any(real(l * exp(-im * ω * d / 1000)) < -π^2 / 8 && imag(l * exp(-im * ω * d / 1000)) < 0 for (ω, l) in zip(ωs, ls))
            df_delay = d; break
        end
    end
    (ωc = ωc, pm = pm, delay = 1000 * deg2rad(pm) / ωc, gm = gm, re_min = minimum(real, ls), df_delay = df_delay)
end

# One plain flight's verdict: it settles when the limiter's late swing is under 0.02 rad and the
# late altitude error under 1 m.
function settles(g; h_step = 50.0, kw...)
    t_end = h_step <= 50 ? 120.0 : h_step <= 100 ? 180.0 : 300.0
    f = plain_figures(plain_flight(PlainLoop(; h_step, t_end, kw...), plant, g, trim), 1000 + h_step)
    isfinite(f.late_h) && f.swing < 0.02 && f.late_h < 1.0
end

# The largest added command delay, on a grid of `grid_ms`, up to which every step of `steps` settles.
function delay_margin(g; steps = (50.0,), h = 1 / 400, grid_ms = 5.0, max_ms = 80.0, kw...)
    margin = -grid_ms
    for d in 0:grid_ms:max_ms
        all(h_step -> settles(g; h, h_step, command_delay = round(Int, d / (1000h)), kw...), steps) || break
        margin = d
    end
    margin
end

# The 50 m step's figures in the plain loop: peak, time to stay within 1 m, airspeed excursion.
function step_response(g; kw...)
    log = plain_flight(PlainLoop(; kw...), plant, g, trim)
    last_off = findlast(v -> abs(v - 1050) > 1, log.h)
    (peak = maximum(log.h), settle = last_off === nothing ? 0.0 : log.t[last_off] - 5.0, V_exc = maximum(abs, log.V .- 50))
end
