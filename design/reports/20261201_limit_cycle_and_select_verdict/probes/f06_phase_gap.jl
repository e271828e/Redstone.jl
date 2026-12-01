# Finding 1: the one disagreement of f05, the limiter one base tick after the tracker, frame by frame.
include(joinpath(@__DIR__, "common.jl")); include(joinpath(@__DIR__, "variants.jl")); include(joinpath(@__DIR__, "scenarios.jl"))
include(joinpath(@__DIR__, "plain_loop.jl"))
const plant = Longitudinal()
const gains = lqr_gains(linearization)
const trim = (x = SVector{5}(linearization.x₀), u = SVector{2}(linearization.u₀), z = SVector{2}(linearization.y₀))
for Φ in (1, 2, 3)
    base = variant(; rate = 4, x = :true, noise_psd = quiet)
    act = base.children.actuators
    model = Group(base; children = merge(base.children, (actuators = Group(act; sample_times = (δe_limiter = Relative(4, Φ),
                                                                                              δt_limiter = Relative(4, Φ))),)))
    sim = fly(model, step_writes(); start = TRACKER)
    raw = logged_signal(sim, "tracker/lqr", :u_raw)
    fw = (t = logged_times(sim), h = logged_signal(sim, "plant", :h), raw = [v[1] for v in raw],
          lim = logged_signal(sim, "actuators/δe_limiter", ""), lim_t = logged_signal(sim, "actuators/δt_limiter", ""))
    pl = plain_flight(PlainLoop(tracker_every = 8, limiter_every = 8, limiter_phase = 2Φ), plant, gains, trim)
    println("== Φ = $Φ")
    for t_to in (5.0, 5.5, 6.0, 8.0, 10.0, 15.0, 20.0, 30.0, 60.0, 120.0)
        m = fw.t .< t_to
        @printf("  to %5.1f s: h %.2e m, raw δe %.2e, limiter δe %.2e, limiter δt %.2e\n", t_to, maximum(abs, fw.h[m] .- pl.h[m]),
                maximum(abs, fw.raw[m] .- pl.raw[m]), maximum(abs, fw.lim[m] .- pl.lim[m]), maximum(abs, fw.lim_t[m] .- pl.lim_t[m]))
    end
    i = findfirst(k -> abs(fw.lim[k] - pl.lim[k]) > 1e-6 || abs(fw.raw[k] - pl.raw[k]) > 1e-6, eachindex(fw.t))
    i === nothing && continue
    println("  first gap above 1e-6 at t = ", fw.t[i])
    for k in max(i - 10, 1):i + 4
        @printf("    t %.4f  raw fw %.9f pl %.9f  lim fw %.9f pl %.9f  h gap %.2e\n", fw.t[k], fw.raw[k], pl.raw[k], fw.lim[k], pl.lim[k], fw.h[k] - pl.h[k])
    end
end
