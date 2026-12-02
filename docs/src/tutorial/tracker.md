```@meta
CurrentModule = Redstone
```

# A second controller

This chapter is optional. The flight of the tutorial ended in
[chapter 8](replay.md). Here you give the aircraft a second autopilot, an LQR
tracker, beside the cascade of [chapter 5](autopilot.md), and a selection among
the pilot, the cascade and the tracker. The tracker's
parameters come from the trim of [chapter 2](trim.md) and the linearization of
[chapter 3](linearize.md), and you copy no number by hand. You fly one climb
under each controller, and then one flight that hands command among all
three. In the climb the tracker holds the airspeed within 1.3 m/s where the
cascade strays by 3.9 m/s.

## The design point

The tracker is designed on a linear model of the aircraft about its trim. The
chapter therefore starts from both, with the tap set the examples package
ships. The linearization below is the design's whole input.

```@example tracker
import Redstone: Simulation, trim!, set, linearize
import RedstoneExamples: Longitudinal, level_flight, longitudinal_taps, sensing, cascade, actuators, feedback_wires,
                         sensor_multipliers, sensor_noise_psd, cruise

aircraft = Simulation(Longitudinal(); Δt_frame = 1//100)
solution = trim!(aircraft, level_flight(); baseline = set()).solution
linearization = linearize(aircraft, longitudinal_taps())
```

The operating point `x₀`, `u₀` and `y₀` is the trim. The two outputs, `h` and
`V`, are the quantities the tracker will command.

## The gains

The tracker commands both controls from one law. It adds three terms to the
trim's controls. A feedback acts on the state's departure from the trim, a
feedforward on the commanded departure, and an integral term ``u_\text{int}``
removes the error the first two leave.

```math
\begin{aligned}
u &= u_\text{trim} + K_\text{fwd}\, (z_\text{ref} - z_\text{trim}) - K_\text{fbk}\, (x - x_\text{trim}) + u_\text{int} \\
\dot u_\text{int} &= K_\text{int}\, (z_\text{ref} - z)
\end{aligned}
```

Here ``x`` is the state, ``z`` the two commanded outputs and
``z_\text{ref}`` their references. The feedback and integral gains solve one
Riccati equation, on the state augmented with the integrals of the two errors.
The feedforward makes each output meet its reference in steady state. The
[tracker's companion](https://github.com/e271828e/Redstone.jl/blob/master/design/companions/lqr_tracker.md#2-the-equilibrium-reference-and-the-feedforward)
derives all three.

The design is in the weights of that equation. The function below takes them
by Bryson's rule. Each weight is one over the square of an excursion you
accept, such as 5 m/s of airspeed or 0.2 rad of elevator. The values are the
[aircraft's companion](https://github.com/e271828e/Redstone.jl/blob/master/design/companions/longitudinal_aircraft.md#4-the-closed-loop)'s.
Each weight carries the name of the label it weighs, and the function orders
the weights by the linearization's labels, so a tap set in another order
weighs the same states. `lqr` comes from ControlSystemsBase and `SMatrix` from
StaticArrays.

```@example tracker
using ControlSystemsBase: lqr, Continuous
using StaticArrays: SMatrix
using LinearAlgebra: Diagonal

function lqr_gains(linearization; qx = map(e -> 1 / e^2, (V = 5.0, γ = 0.1, θ = 0.1, q = 0.5, h = 20.0)),
                   qξ = map(e -> 1 / e^2, (h = 100.0, V = 25.0)), r = map(e -> 1 / e^2, (δe = 0.2, δt = 0.3)))
    (; A, B, C, D, x_labels, u_labels, y_labels) = linearization
    n_x, n_z = size(A, 1), size(C, 1)
    A_aug = [A zeros(n_x, n_z); C zeros(n_z, n_z)]
    B_aug = [B; D]
    Q = Diagonal(vcat(weights_by_label(qx, x_labels, :qx), weights_by_label(qξ, y_labels, :qξ)))
    K = lqr(Continuous, A_aug, B_aug, Matrix(Q), Matrix(Diagonal(weights_by_label(r, u_labels, :r))))
    K_x, K_ξ = K[:, 1:n_x], K[:, n_x+1:end]
    M = inv([A B; C D])
    M_12, M_22 = M[1:n_x, n_x+1:end], M[n_x+1:end, n_x+1:end]
    (K_fbk = SMatrix{size(K_x)...}(K_x), K_fwd = SMatrix{size(M_22)...}(M_22 + K_x * M_12),
     K_int = SMatrix{size(K_ξ)...}(K_ξ))
end

# The weights of a keyword of `lqr_gains`, a `NamedTuple` by label, as a vector in
# the order of `labels`; a set of names other than the labels' is refused.
function weights_by_label(weights, labels, keyword)
    Set(keys(weights)) == Set(labels) || throw(ArgumentError(
        "`$keyword` names $(keys(weights)), where the linearization's labels are $labels"))
    [weights[label] for label in labels]
end
```

The feedforward takes its two blocks from the inverse of the whole
`[A B; C D]`. The usual formula for the feedforward inverts `A`, and this `A`
has no inverse.
Nothing in the aircraft's dynamics depends on the altitude, so one of its
eigenvalues is zero.

```@example tracker
gains = lqr_gains(linearization)
gains.K_fbk
```

The columns follow the states, `V`, `γ`, `θ`, `q` and `h`. The first row is
the elevator's. Its entries on the two angles and the pitch rate are −1.43,
−1.92 and −0.43, and its entry on the altitude is −0.018 rad per metre. The
second row is the throttle's, with 0.100 per m/s of airspeed and 0.131 per
radian of flight path angle.

## The design, checked

Before the tracker enters the model, check the design. Close the loop as the
design assumed it, with a continuous tracker on the aircraft that reads the
true state. The linearization of that loop must have the eigenvalues the
design computed. The library's
[`LQRTracker`](@ref Redstone.Library.LQRTracker) is the continuous tracker, and
its three trims are the linearization's operating point.

The tracker's [ports](@ref g-port) are vectors. `x` holds the five states,
`z` and `z_ref` the two outputs, and `u` the two controls. A
[`Pack`](@ref Redstone.Library.Pack) gathers scalar signals into one vector, in
the order of its inputs `in1` to `in5`. An
[`Unpack`](@ref Redstone.Library.Unpack) splits a vector into `out1` and
`out2`. The wires below follow the order of the tap set's labels.

```@example tracker
import Redstone: Group, init!, combine, at, taps, get_state, get_input_face, get_output
import Redstone.Library: LQRTracker, Pack, Unpack

function design_loop(linearization)
    (; x₀, u₀, y₀) = linearization
    law = LQRTracker(; lqr_gains(linearization)..., x_trim = x₀, u_trim = u₀, z_trim = y₀)
    Group((; plant = Longitudinal(), lqr = law, x_pack = Pack{Float64, 5}(), z_pack = Pack{Float64, 2}(),
             z_ref_pack = Pack{Float64, 2}(), u_unpack = Unpack{Float64, 2}());
          input_wires = ("h_ref" => "z_ref_pack/in1", "V_ref" => "z_ref_pack/in2"),
          local_wires = ("plant/V" => "x_pack/in1", "plant/γ" => "x_pack/in2", "plant/θ" => "x_pack/in3",
                         "plant/q" => "x_pack/in4", "plant/h" => "x_pack/in5", "plant/h" => "z_pack/in1",
                         "plant/V" => "z_pack/in2", "x_pack/y" => "lqr/x", "z_pack/y" => "lqr/z",
                         "z_ref_pack/y" => "lqr/z_ref", "lqr/u" => "u_unpack/u",
                         "u_unpack/out1" => "plant/δe", "u_unpack/out2" => "plant/δt"))
end
```

The loop rests at the trim, with the references at the trim's altitude and
airspeed. Its [tap set](@ref g-taps) takes the aircraft's five states and adds
the tracker's two integral terms. The tracker's state is a vector, and `"[1]"`
and `"[2]"` select its entries. The inputs are the two references.

```@example tracker
loop = Simulation(design_loop(linearization); Δt_frame = 1//100)
init!(loop, combine(set(u = (h_ref = 1000.0, V_ref = 50.0)), at("plant", set(x = (θ = solution.θ,)))))
closed = linearize(loop, taps(x = (V = get_state("plant", :V), γ = get_state("plant", :γ), θ = get_state("plant", :θ),
                                   q = get_state("plant", :q), h = get_state("plant", :h),
                                   q_δe = get_state("lqr", "[1]"), q_δt = get_state("lqr", "[2]")),
                              u = (h_ref = get_input_face(:h_ref), V_ref = get_input_face(:V_ref)),
                              y = (h = get_output("plant", :h), V = get_output("plant", :V))))
```

The `ẋ₀` column is zero to 5e-12, so the loop rests where the design put it.
The design's closed loop is `A_aug - B_aug * K`, with `K` the feedback and
integral gains side by side. Set its eigenvalues beside the linearized
loop's.

```@example tracker
using LinearAlgebra: eigvals

(; A, B, C, D) = linearization
A_aug = [A zeros(5, 2); C zeros(2, 2)]
B_aug = [B; D]
in_order(λs) = sort(λs; by = λ -> (real(λ), imag(λ)))
design = in_order(eigvals(A_aug - B_aug * [gains.K_fbk gains.K_int]))
achieved = in_order(eigvals(closed.A))
[design achieved]
```

```@example tracker
maximum(abs, achieved - design)
```

The two columns agree to 2e-14. The loop has a fast pair at −6.71 ± 3.48i, a
real mode at −2.97, and two slow pairs at −0.20 ± 0.09i and
−0.12 ± 0.09i.

The integral terms have their own check. In steady state each output must
sit on its reference, so the DC gain from the references to `h` and `V`,
``D - C A^{-1} B``, must be the identity.

```@example tracker
closed.D - closed.C * (closed.A \ closed.B)
```

The feedforward has one too. On the linear model it alone holds each output on
its reference, so the integral terms have nothing to add and settle at zero.
They are the last two states of `closed`, and their steady-state gain from the
references is the last two rows of ``-A^{-1} B``.

```@example tracker
-(closed.A \ closed.B)[6:7, :]
```

The block is zero to 3e-18.

## The tracker

The tracker that flies is the discrete one,
[`DiscreteLQRTracker`](@ref Redstone.Library.DiscreteLQRTracker), inside a
group with the cascade's [faces](@ref g-face). These are the two references,
the four measurements, the tracking inputs `δe_track` and `δt_track`, and
`engaged`. It takes one more, `γ_meas`, the INS's measurement of the flight path angle, which
no controller has read until now. The group packs and unpacks inside, so no
vector crosses its boundary.

The tracker runs at the IMU's multiplier, 200 Hz at the base
[tick](@ref g-tick) the tutorial passes. As the cascade does since [chapter 6](engage.md), it follows
the command in force while it is not engaged, with `Tt = 0.02` s. Its limits
are those of the cascade's two loops that command the controls. `hold` and
`tracking` work per control, so their ports are vectors too. The constant holds two
saturation codes, both zero, and an [`Fn`](@ref Redstone.Library.Fn) turns the
one `engaged` flag into a pair.

The pack wires are written by hand, in the order of the labels, and nothing
ties a wire to a label. The function therefore opens by refusing a
linearization whose labels are not these, in this order.

```@example tracker
import Redstone: Relative
import Redstone.Library: DiscreteLQRTracker, Constant, Fn
using StaticArrays: SVector

function tracker(linearization)
    (; x₀, u₀, y₀, x_labels, u_labels, y_labels) = linearization
    (x_labels, u_labels, y_labels) == ((:V, :γ, :θ, :q, :h), (:δe, :δt), (:h, :V)) || throw(ArgumentError(
        "the tracker packs the labels (V, γ, θ, q, h), (δe, δt) and (h, V); the linearization has " *
        "$x_labels, $u_labels and $y_labels"))
    law = DiscreteLQRTracker(; lqr_gains(linearization)..., x_trim = x₀, u_trim = u₀, z_trim = y₀, Tt = 0.02,
                             u_min = SVector(-0.5, 0.0), u_max = SVector(0.5, 1.0), hold = true, tracking = true)
    Group((; lqr = law, x_pack = Pack{Float64, 5}(), z_pack = Pack{Float64, 2}(), z_ref_pack = Pack{Float64, 2}(),
             track_pack = Pack{Float64, 2}(), u_unpack = Unpack{Float64, 2}(), free = Constant(SVector{2, Int8}(0, 0)),
             engaged_pair = Fn{Bool, SVector{2, Bool}}(engaged -> SVector(engaged, engaged)));
          input_wires = ("V_meas" => ("x_pack/in1", "z_pack/in2"), "γ_meas" => "x_pack/in2", "θ_meas" => "x_pack/in3",
                         "q_meas" => "x_pack/in4", "h_meas" => ("x_pack/in5", "z_pack/in1"),
                         "h_ref" => "z_ref_pack/in1", "V_ref" => "z_ref_pack/in2",
                         "δe_track" => "track_pack/in1", "δt_track" => "track_pack/in2", "engaged" => "engaged_pair/u"),
          local_wires = ("x_pack/y" => "lqr/x", "z_pack/y" => "lqr/z", "z_ref_pack/y" => "lqr/z_ref",
                         "track_pack/y" => "lqr/v", "free/y" => "lqr/saturation", "engaged_pair/y" => "lqr/engaged",
                         "lqr/u" => "u_unpack/u"),
          output_wires = ("u_unpack/out1" => "δe", "u_unpack/out2" => "δt"),
          sample_times = (lqr = Relative(sensor_multipliers.imu),))
end
```

## Three modes

Three can now fly, and a `Bool` no longer says who. A Julia enum names them,
and the [root input](@ref g-root-input) `mode` takes one of its instances.

[`Select`](@ref Redstone.Library.Select) is chapter 6's switch over an enum.
It has one input per instance, named after it, as in `"select_δe/TRACKER"`, and
the input `select`. The group is chapter 6's `selection` with a `Select` per
control. It keeps the latch at the air data system's multiplier, which now
holds a mode and starts at `MANUAL`, and it keeps the two delays. Each
controller's `engaged` flag now comes from the latched mode through an `Fn`,
true while the mode names that controller.

```@example tracker
import Redstone.Library: Select, UnitDelay

@enum FlightMode MANUAL CASCADE TRACKER

mode_selection(solution) =
    Group((; latch = UnitDelay(MANUAL),
             select_δe = Select{Float64, FlightMode}(), select_δt = Select{Float64, FlightMode}(),
             command_δe = UnitDelay(solution.δe), command_δt = UnitDelay(solution.δt),
             cascade_engaged = Fn{FlightMode, Bool}(==(CASCADE)), tracker_engaged = Fn{FlightMode, Bool}(==(TRACKER)));
          input_wires = ("δe_pilot" => "select_δe/MANUAL", "δe_cascade" => "select_δe/CASCADE",
                         "δe_tracker" => "select_δe/TRACKER",
                         "δt_pilot" => "select_δt/MANUAL", "δt_cascade" => "select_δt/CASCADE",
                         "δt_tracker" => "select_δt/TRACKER", "mode" => "latch/u"),
          local_wires = ("latch/y" => "select_δe/select", "latch/y" => "select_δt/select",
                         "latch/y" => "cascade_engaged/u", "latch/y" => "tracker_engaged/u",
                         "select_δe/y" => "command_δe/u", "select_δt/y" => "command_δt/u"),
          output_wires = ("select_δe/y" => "δe", "select_δt/y" => "δt",
                          "command_δe/y" => "δe_prev", "command_δt/y" => "δt_prev",
                          "cascade_engaged/y" => "cascade_engaged", "tracker_engaged/y" => "tracker_engaged"),
          sample_times = (latch = Relative(sensor_multipliers.air_data),))
```

## The model

The root is chapter 6's `piloted` with the tracker beside the cascade. The new
group keeps the child name `selection`, so chapter 6's paths still hold. The
sensing, the cascade and the actuators are the shipped ones, unchanged. The
tracker reads the four measurements the cascade reads, and `γ_meas`. Both
controllers run all the time and both read the selected command one tick old,
so the one not in command follows the one that is.

```@example tracker
flight_modes(solution, linearization; noise_psd = sensor_noise_psd) =
    Group((; plant = Longitudinal(), sensing = sensing(; noise_psd), cascade = cascade(standby = true),
             tracker = tracker(linearization), selection = mode_selection(solution), actuators = actuators(solution));
          input_wires = ("h_ref" => ("cascade/h_ref", "tracker/h_ref"), "V_ref" => ("cascade/V_ref", "tracker/V_ref"),
                         "δe_pilot" => "selection/δe_pilot", "δt_pilot" => "selection/δt_pilot",
                         "mode" => "selection/mode"),
          local_wires = (feedback_wires()...,
                         "sensing/q_meas" => "tracker/q_meas", "sensing/θ_meas" => "tracker/θ_meas",
                         "sensing/h_meas" => "tracker/h_meas", "sensing/V_meas" => "tracker/V_meas",
                         "sensing/γ_meas" => "tracker/γ_meas",
                         "cascade/δe" => "selection/δe_cascade", "cascade/δt" => "selection/δt_cascade",
                         "tracker/δe" => "selection/δe_tracker", "tracker/δt" => "selection/δt_tracker",
                         "selection/δe" => "actuators/δe_cmd", "selection/δt" => "actuators/δt_cmd",
                         "selection/δe_prev" => "cascade/δe_track", "selection/δt_prev" => "cascade/δt_track",
                         "selection/δe_prev" => "tracker/δe_track", "selection/δt_prev" => "tracker/δt_track",
                         "selection/cascade_engaged" => "cascade/engaged",
                         "selection/tracker_engaged" => "tracker/engaged"))
```

The [condition](@ref g-condition) is chapter 6's `hand_flown` with `mode` in
place of `engage`. It writes nothing into the tracker. The tracker carries the
trim as parameters, so its integral terms start at zero.

```@example tracker
manual(solution) = combine(cruise(solution),
                           set(u = (δe_pilot = solution.δe, δt_pilot = solution.δt, mode = MANUAL)))
```

## The climb under each controller

Now the comparison. Fly chapter 5's climb of 50 m on this model twice, once
under each controller. The mode goes in the condition, so the controller is in
command well before the reference steps at 5 s. The function takes the model
and the condition, and the last section calls it again.

```@example tracker
import Redstone: step!, stage!, run!, override, series, reads

function climb(model, condition)
    sim = Simulation(model; Δt_frame = 1//400, Δt_base = 1//200)
    init!(sim, condition)
    step!(sim; t_plus = 5)
    stage!(sim, "h_ref" => 1050.0)
    run!(sim; t_end = 120)
    series(sim, reads(h = get_output("plant", :h), V = get_output("plant", :V)))
end

under(mode) = override(manual(solution), set(u = (mode = mode,)))

by_cascade = climb(flight_modes(solution, linearization), under(CASCADE))
by_tracker = climb(flight_modes(solution, linearization), under(TRACKER))
```

The tracker's flight is in color, and the cascade's is the black dashed
line.

```@example tracker
using CairoMakie

fig = Figure()
ax_h = Axis(fig[1, 1]; ylabel = "h (m)")
ax_V = Axis(fig[2, 1]; ylabel = "V (m/s)", xlabel = "t (s)")
lines!(ax_h, [0, 5, 5, 120], [1000, 1000, 1050, 1050]; color = :darkorange, linestyle = :dash)
lines!(ax_h, by_cascade.t, by_cascade.h; color = :black, linestyle = :dash)
lines!(ax_h, by_tracker.t, by_tracker.h; color = :darkorange)
hlines!(ax_V, 50.0; color = :royalblue, linestyle = :dash)
lines!(ax_V, by_cascade.t, by_cascade.V; color = :black, linestyle = :dash)
lines!(ax_V, by_tracker.t, by_tracker.V; color = :royalblue)
linkxaxes!(ax_h, ax_V)
hidexdecorations!(ax_h; grid = false)
fig
```

Under the cascade the airspeed falls by almost 4 m/s as the climb begins. Its
altitude loop pitches the aircraft up at once, and its airspeed loop adds
throttle only as the airspeed error grows. The tracker moves both controls
from one law. Its airspeed dips by a third as much and then rises a little
above the reference. Its climb is smooth, it overshoots, and it takes longer
to settle.

```@example tracker
figures(flight) = (peak = maximum(flight.h), V_excursion = maximum(abs, flight.V .- 50),
                   within_1m_after = flight.t[findlast(h -> abs(h - 1050) > 1, flight.h)] - 5)
(cascade = figures(by_cascade), tracker = figures(by_tracker))
```

The tracker holds the airspeed within 1.32 m/s where the cascade strays by
3.90 m/s. It pays in altitude. It peaks at 1052.64 m against 1050.06 m, and it
stays within 1 m of the reference from 31.1 s after the step against 24.4 s.
The trade is in the weights of `lqr_gains`.

## Handing over

The last flight hands command around. It starts as chapter 6's flight does.
The pilot pulls back at 5 s and releases at 7 s, and the cascade takes over at
30 s.
The reference steps to 1050 m at 60 s, and the tracker takes command at 65 s,
in the middle of the climb. The cascade returns at 120 s and the tracker at
150 s, both in steady flight, and the pilot takes the aircraft back at 180 s.
Every write is staged, as in chapter 6, and the list of writes is the flight's
plan.

```@example tracker
function fly_tour!(sim, solution)
    writes = (5 => "δe_pilot" => solution.δe - 0.02, 7 => "δe_pilot" => solution.δe, 30 => "mode" => CASCADE,
              60 => "h_ref" => 1050.0, 65 => "mode" => TRACKER, 120 => "mode" => CASCADE,
              150 => "mode" => TRACKER, 180 => "mode" => MANUAL)
    t_now = 0
    for (t, write) in writes
        step!(sim; t_plus = t - t_now)
        stage!(sim, write)
        t_now = t
    end
    run!(sim; t_end = 190)
end

sim = Simulation(flight_modes(solution, linearization); Δt_frame = 1//400, Δt_base = 1//200)
init!(sim, manual(solution))
fly_tour!(sim, solution)
sim
```

Read the latched mode, the selected commands, the elevator behind its
actuator and the altitude from the [log](@ref g-log). The table lists each instant where the
latched mode changes, the mode from then on, and how far each selected command
moves at that instant.

```@example tracker
flight = series(sim, reads(mode = get_output("selection/latch"), δe = get_output("selection/select_δe"),
                           δt = get_output("selection/select_δt"), δe_surface = get_output("actuators/δe_lag"),
                           h = get_output("plant", :h)))
handovers = [k for k in 2:length(flight.t) if flight.mode[k] != flight.mode[k - 1]]
[(t = flight.t[k], mode = Symbol(flight.mode[k]), δe = flight.δe[k] - flight.δe[k - 1],
  δt = flight.δt[k] - flight.δt[k - 1]) for k in handovers]
```

Each mode takes effect at a tick of the latch, 0.2 s after its write, as the
engage did in chapter 6. The engage at 30.2 s is chapter 6's, 0.0006 rad on
the elevator and 0.011 on the throttle. Between the two controllers the
elevator command moves by 0.0025, 0.0028 and 0.0058 rad. The throttle moves
most at 65.2 s, in the middle of the climb, by 0.020. At 180.2 s the commands
return to the pilot's, which sit at the trim.

These are the jumps at the tick. The controller not in command matches the
value of the command in force and not its slope. In the middle of a climb the
two laws disagree on where the command goes next, and from 65.2 s it goes
where the tracker's law takes it.

The figure shows the whole flight, with the altitude against its reference
and the selected elevator command.

```@example tracker
fig = Figure()
ax_h = Axis(fig[1, 1]; ylabel = "h (m)")
ax_δe = Axis(fig[2, 1]; ylabel = "δe (rad)", xlabel = "t (s)")
lines!(ax_h, [0, 60, 60, 190], [1000, 1000, 1050, 1050]; color = :darkorange, linestyle = :dash)
lines!(ax_h, flight.t, flight.h; color = :darkorange)
lines!(ax_δe, flight.t, flight.δe; color = :crimson)
linkxaxes!(ax_h, ax_δe)
hidexdecorations!(ax_h; grid = false)
fig
```

The altitude shows no jolt at any handover. The kink near 66 s is the
cascade's own. Its climb in the first figure has the same one, about 5 s after
its step. The tracker is in command from 65.2 s and flies the rest of the
climb. The elevator command tells who flies. It is quiet under the cascade and
noisy under the tracker, from 65 to 120 s and from 150 to 180 s.

The noise is the sensors'. The state feedback multiplies each measurement by
its entry of `K_fbk` and sends it straight to the elevator, 200 times a
second. Per unit of a measurement, each entry of its first row moves the
elevator more than the cascade's chain of loops does. Compare the largest
change between two [snapshots](@ref g-snapshot) in steady flight under each
controller, at the command and behind the actuator.

```@example tracker
window(t_from, t_to) = t_from .<= flight.t .< t_to
largest_change(column, t_from, t_to) = maximum(abs, diff(column[window(t_from, t_to)]))
(tracker = largest_change(flight.δe, 115, 120), cascade = largest_change(flight.δe, 145, 150),
 tracker_surface = largest_change(flight.δe_surface, 115, 120), cascade_surface = largest_change(flight.δe_surface, 145, 150))
```

Under the tracker the command moves by up to 0.010 rad from one snapshot to
the next, against 0.0024 rad under the cascade. The actuator smooths both, to
0.0004 and 0.00013 rad. The largest jump between the controllers, 0.0058 rad
at 150.2 s, is about half of what the tracker's command does on its own
between two snapshots. A design meant to fly would put a filter or an estimator between
the sensors and the gains. This one does not.

## Where this chapter ends

The examples package ships this chapter's model as `flight_modes` and its
condition as `manual`, with the enum, `lqr_gains`, `tracker` and
`mode_selection` under the names this page gave them. An enum belongs to the
module that declares it, so the shipped model takes the package's `TRACKER`
and not this page's. The same climb under the tracker on the shipped model
gives the same altitude, bit for bit.

```@example tracker
import RedstoneExamples

shipped = climb(RedstoneExamples.flight_modes(solution, linearization),
                override(RedstoneExamples.manual(solution), set(u = (mode = RedstoneExamples.TRACKER,))))
shipped.h == by_tracker.h
```

From here on, import the shipped names, the three modes among them.

```julia
import RedstoneExamples: flight_modes, manual, MANUAL, CASCADE, TRACKER
```
