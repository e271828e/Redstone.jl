# Finding 1, first look: the tracker at 50 Hz on the true state, noise off. What oscillates, at
# what frequency and amplitude, what saturates, and how the step's size moves it.
include(joinpath(@__DIR__, "common.jl")); include(joinpath(@__DIR__, "variants.jl")); include(joinpath(@__DIR__, "scenarios.jl"))

# The signals of one flight, by name.
function signals(sim)
    lqr_u = logged_signal(sim, "tracker/lqr", :u); lqr_raw = logged_signal(sim, "tracker/lqr", :u_raw)
    (t = logged_times(sim), h = logged_signal(sim, "plant", :h), q = logged_signal(sim, "plant", :q),
     θ = logged_signal(sim, "plant", :θ), V = logged_signal(sim, "plant", :V),
     raw = [v[1] for v in lqr_raw], cmd = [v[1] for v in lqr_u], raw_t = [v[2] for v in lqr_raw],
     sel = logged_face(sim, "selection", :δe), lim = logged_signal(sim, "actuators/δe_limiter", ""),
     lim_t = logged_signal(sim, "actuators/δt_limiter", ""), sel_t = logged_face(sim, "selection", :δt),
     act = logged_face(sim, "actuators", :δe))
end

# The dominant period of `x` over the mask, from its mean crossings, and its half peak-to-peak.
function cycle_figures(t, x, mask)
    ts, xs = t[mask], x[mask]
    mid = (maximum(xs) + minimum(xs)) / 2
    ups = [ts[i] for i in 2:length(xs) if xs[i - 1] < mid <= xs[i]]
    period = length(ups) > 1 ? (ups[end] - ups[1]) / (length(ups) - 1) : NaN
    (period = period, amplitude = (maximum(xs) - minimum(xs)) / 2, mid = mid)
end

function report(label, sim; from = 90.0, to = 120.0)
    s = signals(sim)
    mask = (s.t .>= from) .& (s.t .< to)
    println("== ", label)
    @printf("  peak h %.3f, late |h - ref| %.4f\n", maximum(s.h), maximum(abs, s.h[mask] .- s.h[end]))
    for name in (:raw, :cmd, :sel, :lim, :act, :q, :θ, :h, :raw_t, :lim_t)
        f = cycle_figures(s.t, getfield(s, name), mask)
        @printf("  %-6s period %.4f s (%.2f Hz)  half p-p %.4e  mid %.5f\n", name, f.period, 1 / f.period, f.amplitude, f.mid)
    end
    slew = diff(s.lim[mask]) ./ diff(s.t[mask])
    @printf("  clamp share of samples: raw beyond ±0.5 %.3f; limiter slewing at 1 rad/s %.3f (of the frames where it moves)\n",
            mean(abs.(s.raw[mask]) .>= 0.5), mean(abs.(slew[slew .!= 0]) .>= 2.0 - 1e-6))
    s
end

fly_tracker(model; h_step = 50.0, t_end = 120.0) = fly(model, step_writes(; h_step); start = TRACKER, t_end)

s_cycle = report("rate 4, limiters at base, 50 m", fly_tracker(variant(; rate = 4, x = :true, noise_psd = quiet)))
report("rate 4, limiters at 4, 50 m", fly_tracker(variant(; rate = 4, x = :true, noise_psd = quiet, limiter = 4)))
report("rate 1, limiters at base, 50 m", fly_tracker(variant(; rate = 1, x = :true, noise_psd = quiet)))

println("\n== the step's size, rate 4, limiters at base and at 4: late half p-p of the limiter's output over [90, 120)")
for h_step in (0.0, 0.1, 1.0, 2.0, 5.0, 10.0, 20.0, 50.0), limiter in (nothing, 4)
    sim = fly_tracker(variant(; rate = 4, x = :true, noise_psd = quiet, limiter); h_step)
    s = signals(sim); mask = (s.t .>= 90) .& (s.t .< 120)
    @printf("  step %5.1f m limiter %-7s: peak raw %.4f  late lim half p-p %.3e  late h err %.4f\n", h_step, repr(limiter),
            maximum(abs, s.raw), cycle_figures(s.t, s.lim, mask).amplitude, maximum(abs, s.h[mask] .- (1000 + h_step)))
end

# The cycle's trace over 0.6 s late in the flight, every frame.
open(joinpath(@__DIR__, "f01_cycle_trace.csv"), "w") do io
    println(io, "t,raw,cmd,sel,lim,act,q,theta,h")
    for i in findall((s_cycle.t .>= 100.0) .& (s_cycle.t .< 100.6))
        @printf(io, "%.4f,%.5f,%.5f,%.5f,%.5f,%.5f,%.5f,%.5f,%.4f\n", s_cycle.t[i], s_cycle.raw[i], s_cycle.cmd[i], s_cycle.sel[i],
                s_cycle.lim[i], s_cycle.act[i], s_cycle.q[i], s_cycle.θ[i], s_cycle.h[i])
    end
end
