# Probe: the stored `saturated` code against a fresh one, on the tutorial's cascade.
# Chapter 5's climb, descents that put the attitude loop on its limit, chapter 6's
# engagement, and the first ticks of a descent in detail.
# The fresh code is spelled outside the library, as an `Fn` off the inner controller's `u_raw`.
# Run from the repository root at `b9d8bcb9`, before D-515, where the library's code is the
# stored one: julia --project=examples/test <this file>

using Redstone, RedstoneExamples, Printf
import Redstone: Simulation, init!, run!, step!, stage!, trim!, series, reads, get_output, set, at, combine,
    override, Group, Relative
import Redstone.Library: DiscretePID, Constant, Fn, saturation_code
import RedstoneExamples: Longitudinal, level_flight, autopilot, cruise, piloted, hand_flown, sensor_multipliers,
    sensor_noise_psd

const FRESH = Ref(false)

# `RedstoneExamples.cascade`, with the two hold wires taken from an `Fn` off `u_raw` when `FRESH[]`.
@eval RedstoneExamples function cascade(; standby = false)
    fresh = $FRESH[]
    pid(; gains...) = DiscretePID(; gains..., Tt = 0.02, hold = true, tracking = standby)
    θ_readers, q_readers = standby ? (("θ_ctl/y", "h_ctl/v"), ("q_ctl/y", "θ_ctl/v")) : ("θ_ctl/y", "q_ctl/y")
    tracking_wires = standby ? ("δe_track" => "q_ctl/v", "δt_track" => "V_ctl/v") : ()
    code(lower, upper) = $Fn{Float64, Int8}(u_raw -> $saturation_code(u_raw, lower, upper))
    extra = fresh ? (; θ_code = code(-0.5, 0.5), q_code = code(-0.5, 0.5)) : (;)
    hold_wires = fresh ? ("θ_ctl/u_raw" => "θ_code/u", "θ_code/y" => "h_ctl/saturation",
                          "q_ctl/u_raw" => "q_code/u", "q_code/y" => "θ_ctl/saturation") :
                         ("θ_ctl/saturated" => "h_ctl/saturation", "q_ctl/saturated" => "θ_ctl/saturation")
    Group((; h_ctl = pid(Kp = 0.01, Ki = 0.001, u_min = -0.26, u_max = 0.26),
             θ_ctl = pid(Kp = 2.0, Ki = 0.5, u_min = -0.5, u_max = 0.5),
             q_ctl = pid(Kp = -0.2, Ki = -0.4, u_min = -0.5, u_max = 0.5),
             V_ctl = pid(Kp = 0.2, Ki = 0.05, u_min = 0.0, u_max = 1.0),
             free = Constant(Int8(0)), extra...);
          input_wires = ("h_ref" => "h_ctl/r", "h_meas" => "h_ctl/y", "θ_meas" => θ_readers, "q_meas" => q_readers,
                         "V_ref" => "V_ctl/r", "V_meas" => "V_ctl/y",
                         "engaged" => ("h_ctl/engaged", "θ_ctl/engaged", "q_ctl/engaged", "V_ctl/engaged"),
                         tracking_wires...),
          local_wires = ("h_ctl/u" => "θ_ctl/r", "θ_ctl/u" => "q_ctl/r", hold_wires...,
                         "free/y" => "q_ctl/saturation", "free/y" => "V_ctl/saturation"),
          output_wires = ("q_ctl/u" => "δe", "V_ctl/u" => "δt"),
          sample_times = (h_ctl = Relative(sensor_multipliers.air_data), θ_ctl = Relative(sensor_multipliers.ins),
                          q_ctl = Relative(sensor_multipliers.imu), V_ctl = Relative(sensor_multipliers.air_data)))
end

const deployment = (Δt_frame = 1//400, Δt_base = 1//200)
const quiet = (q = 0.0, θ = 0.0, γ = 0.0, h = 0.0, V = 0.0)

function trim_solution()
    sim = Simulation(Longitudinal(); Δt_frame = 1//100)
    trim!(sim, level_flight(); baseline = set(u = (δe = 0.0, δt = 0.5))).solution
end

signals(prefix) = reads(h = get_output(prefix * "plant", :h), θ = get_output(prefix * "plant", :θ),
                        V = get_output(prefix * "plant", :V), δe = get_output(prefix * "cascade/q_ctl", :u),
                        h_u = get_output(prefix * "cascade/h_ctl", :u), h_raw = get_output(prefix * "cascade/h_ctl", :u_raw),
                        θ_u = get_output(prefix * "cascade/θ_ctl", :u), θ_raw = get_output(prefix * "cascade/θ_ctl", :u_raw),
                        q_raw = get_output(prefix * "cascade/q_ctl", :u_raw),
                        θ_sat = get_output(prefix * "cascade/θ_ctl", :saturated),
                        q_sat = get_output(prefix * "cascade/q_ctl", :saturated),
                        h_in = get_output(prefix * "cascade/h_ctl", :saturated))

function climb(solution; fresh, h_step, noise_psd, t_end = 120.0)
    FRESH[] = fresh
    sim = Simulation(autopilot(solution; noise_psd); deployment...)
    init!(sim, override(cruise(solution), set(u = (h_ref = 1000.0 + h_step,))))
    run!(sim; t_end)
    series(sim, signals(""))
end

frame_index(t) = round(Int, t * 400)
function engage(solution; fresh, noise_psd, h_step = 0.0)
    FRESH[] = fresh
    sim = Simulation(piloted(solution; noise_psd); deployment...)
    init!(sim, override(hand_flown(solution), set(u = (h_ref = 1000.0 + h_step,))))
    step!(sim; frames = frame_index(5.0))
    stage!(sim, "δe_pilot" => solution.δe - 0.02)
    step!(sim; frames = frame_index(7.0) - frame_index(5.0))
    stage!(sim, "δe_pilot" => solution.δe)
    step!(sim; frames = frame_index(30.0) - frame_index(7.0))
    stage!(sim, "engage" => true)
    step!(sim; frames = frame_index(90.0) - frame_index(30.0))
    series(sim, signals(""))
end

function compare(label, stored, fresh)
    gap(name) = maximum(abs, getproperty(stored, name) .- getproperty(fresh, name))
    limited(flight, raw, limit) = count(x -> abs(x) >= limit, getproperty(flight, raw))
    @printf("%-34s  snapshots with θ_ctl on its limit: %6d   q_ctl: %6d   of %d\n", label,
            limited(stored, :θ_raw, 0.5), limited(stored, :q_raw, 0.5), length(stored.t))
    @printf("%-34s  largest gap  h: %.3e m   θ: %.3e rad   V: %.3e m/s   δe: %.3e rad   h_ctl u_raw: %.3e\n", "",
            gap(:h), gap(:θ), gap(:V), gap(:δe), gap(:h_raw))
end

solution = trim_solution()
println("trim: ", solution)

for (label, h_step, noise_psd) in (("climb +50 m, quiet", 50.0, quiet), ("climb +50 m, noise", 50.0, sensor_noise_psd),
                                   ("descent -50 m, quiet", -50.0, quiet), ("descent -50 m, noise", -50.0, sensor_noise_psd),
                                   ("descent -200 m, quiet", -200.0, quiet))
    compare(label, climb(solution; fresh = false, h_step, noise_psd), climb(solution; fresh = true, h_step, noise_psd))
end
for (label, noise_psd, h_step) in (("engage at 30 s, quiet", quiet, 0.0), ("engage at 30 s, noise", sensor_noise_psd, 0.0),
                                   ("engage at 30 s, -50 m, quiet", quiet, -50.0))
    compare(label, engage(solution; fresh = false, noise_psd, h_step), engage(solution; fresh = true, noise_psd, h_step))
end

# The onset in detail: the quiet descent, around the first tick at which θ_ctl sits on its limit.
stored = climb(solution; fresh = false, h_step = -50.0, noise_psd = quiet, t_end = 2.0)
fresh = climb(solution; fresh = true, h_step = -50.0, noise_psd = quiet, t_end = 2.0)
println("\nthe quiet descent's first 0.35 s, at the altitude loop's ticks and one base tick after each")
println("     t      θ_raw(stored)  θ_ctl/saturated   h_raw(stored)   h_raw(fresh)")
for (i, t) in enumerate(stored.t)
    k = round(Int, t * 200)
    (isapprox(t * 200, k; atol = 1e-9) && t <= 0.35 && k % 20 in (0, 1)) || continue
    @printf("%8.4f   %12.6f   %8d   %14.8f  %14.8f\n", t, stored.θ_raw[i], stored.θ_sat[i], stored.h_raw[i], fresh.h_raw[i])
end
