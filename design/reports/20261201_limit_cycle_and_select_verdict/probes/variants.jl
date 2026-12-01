# Variants of chapter 9's model for the probes, built from the worktree's functions.
import RedstoneExamples: Measurement
import Redstone.Library: DiscreteLQRTracker, Pack, Unpack, Constant, Fn, GaussianWhiteNoise
import RedstoneExamples: SVector, SMatrix

# The worktree's `tracker`, with the knobs the seams vary: the multiplier, `Tt`, and the gains.
function probe_tracker(linearization; rate = sensor_multipliers.imu, Tt = 0.02, gains = lqr_gains(linearization))
    (; x₀, u₀, y₀) = linearization
    law = DiscreteLQRTracker(; gains..., x_trim = SVector{5}(x₀), u_trim = SVector{2}(u₀),
                             z_trim = SVector{2}(y₀), Tt, u_min = SVector(-0.5, 0.0), u_max = SVector(0.5, 1.0),
                             hold = true, tracking = true)
    base = tracker(linearization)
    Group(base; children = merge(base.children, (lqr = law,)), sample_times = (lqr = Relative(rate),))
end

# The gains with the γ column of `K_fbk` zeroed: the tracker blind to γ.
function blind_gains(linearization)
    gains = lqr_gains(linearization)
    K = Matrix(gains.K_fbk); K[:, 2] .= 0
    merge(gains, (K_fbk = SMatrix{2, 5}(K),))
end

# A γ sensor at the INS's multiplier, a group of its own.
γ_sensor(psd; rate = sensor_multipliers.ins) =
    Group((; γ_noise = GaussianWhiteNoise(seed = 13, psd = psd), γ_meas = Measurement());
          input_wires = ("γ" => "γ_meas/truth",), local_wires = ("γ_noise/y" => "γ_meas/noise",),
          output_wires = ("γ_meas/y" => "γ_meas",),
          sample_times = (γ_noise = Relative(rate), γ_meas = Relative(rate)))

# Chapter 9's model with: the tracker's multiplier `rate`; `γ` from the INS (`:measured`, the
# worktree's), from the plant (`:plant`), or unread (`:none`); the tracker's state from the sensing
# (`:measured`) or the plant (`:true`); the tracker's `Tt`, the cascade's `Tt`, and the latch's
# multiplier.
function variant(; rate = 1, γ = :measured, x = :measured, Tt = 0.02, latch = 20, noise_psd = sensor_noise_psd,
                 cascade_Tt = nothing, limiter = nothing)
    base = flight_modes(solution, linearization; noise_psd)
    gains = γ === :none ? blind_gains(linearization) : lqr_gains(linearization)
    children = merge(base.children, (tracker = probe_tracker(linearization; rate, Tt, gains),))
    selection = base.children.selection
    children = merge(children, (selection = Group(selection; sample_times = (latch = Relative(latch),)),))
    if limiter !== nothing
        act = base.children.actuators
        children = merge(children, (actuators = Group(act; sample_times = (δe_limiter = Relative(limiter),
                                                                          δt_limiter = Relative(limiter))),))
    end
    if cascade_Tt !== nothing
        c = base.children.cascade
        retuned = map(collect(pairs(c.children))) do (name, child)
            child isa Redstone.Library.DiscretePID || return child
            p = child.fixed
            Redstone.Library.DiscretePID(; Kp = p.Kp, Ki = p.Ki, u_min = p.u_min, u_max = p.u_max, Tt = cascade_Tt,
                                         hold = true, tracking = true)
        end
        children = merge(children, (cascade = Group(c; children = NamedTuple{keys(c.children)}(Tuple(retuned))),))
    end
    swap = Dict{String, String}()
    x === :true && merge!(swap, Dict("sensing/q_meas" => "plant/q", "sensing/θ_meas" => "plant/θ",
                                     "sensing/h_meas" => "plant/h", "sensing/V_meas" => "plant/V"))
    (x === :true || γ !== :measured) && (swap["sensing/γ_meas"] = "plant/γ")
    wires = [startswith(w.second, "tracker/") && haskey(swap, w.first) ? (swap[w.first] => w.second) : w
             for w in base.local_wires]
    Group(base; children, local_wires = Tuple(wires))
end
