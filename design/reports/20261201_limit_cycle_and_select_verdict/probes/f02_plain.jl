# Finding 1, the decisive test: the loop as plain difference equations against the framework's run.
include(joinpath(@__DIR__, "common.jl")); include(joinpath(@__DIR__, "variants.jl")); include(joinpath(@__DIR__, "scenarios.jl"))
include(joinpath(@__DIR__, "plain_loop.jl"))

const plant = Longitudinal()
const gains = lqr_gains(linearization)
const trim = (x = SVector{5}(linearization.x₀), u = SVector{2}(linearization.u₀), z = SVector{2}(linearization.y₀))
@printf("trim: solution (θ %.12f, δe %.12f, δt %.12f), linearization u₀ (%.12f, %.12f)\n", solution.θ, solution.δe, solution.δt, trim.u...)

# The framework's flight of the variant with the tracker at `rate` and the limiters at `limiter`.
function framework_log(; rate, limiter, h_step = 50.0, t_end = 120.0)
    sim = fly(variant(; rate, x = :true, noise_psd = quiet, limiter), step_writes(; h_step); start = TRACKER, t_end)
    raw = logged_signal(sim, "tracker/lqr", :u_raw)
    (t = logged_times(sim), h = logged_signal(sim, "plant", :h), q = logged_signal(sim, "plant", :q),
     raw = [v[1] for v in raw], lim = logged_signal(sim, "actuators/δe_limiter", ""), act = logged_face(sim, "actuators", :δe))
end

println("\n== the framework's run against the plain loop, frame by frame: the largest gap over [0, t)")
for (rate, limiter) in ((4, nothing), (4, 4), (1, nothing))
    fw = framework_log(; rate, limiter)
    pl = plain_flight(PlainLoop(tracker_every = 2rate, limiter_every = limiter === nothing ? 2 : 2limiter), plant, gains, trim)
    @assert length(fw.t) == length(pl.t) && maximum(abs, fw.t .- pl.t) < 1e-9
    f = plain_figures(pl, 1050.0)
    @printf("tracker every %d ticks, limiters every %d: plain peak %.3f late h %.4f swing %.3e period %.4f\n", rate,
            limiter === nothing ? 1 : limiter, f.peak, f.late_h, f.swing, f.period)
    @printf("    framework peak %.3f\n", maximum(fw.h))
    for t_to in (5.0, 6.0, 10.0, 30.0, 120.0)
        m = fw.t .< t_to
        @printf("    to %5.1f s: h %.2e m, q %.2e rad/s, raw δe %.2e, limiter %.2e, actuator %.2e\n", t_to,
                maximum(abs, fw.h[m] .- pl.h[m]), maximum(abs, fw.q[m] .- pl.q[m]), maximum(abs, fw.raw[m] .- pl.raw[m]),
                maximum(abs, fw.lim[m] .- pl.lim[m]), maximum(abs, fw.act[m] .- pl.act[m]))
    end
end

println("\n== the plain loop over the two rates, in Hz: peak, late altitude error, the limiter's late swing and period")
for tracker_hz in (400, 200, 100, 50, 25), limiter_hz in (400, 200, 100, 50, 25)
    f = plain_figures(plain_flight(PlainLoop(tracker_every = 400 ÷ tracker_hz, limiter_every = 400 ÷ limiter_hz), plant, gains, trim), 1050.0)
    @printf("tracker %3d Hz limiter %3d Hz: peak %8.3f late h %8.4f swing %.3e period %.4f  %s\n", tracker_hz, limiter_hz, f.peak,
            f.late_h, f.swing, f.period, f.swing > 1e-3 ? "CYCLES" : "settles")
end
