```@meta
CurrentModule = Redstone
```

# Hands on and off

This chapter puts a pilot in the loop. An engage switch selects, for each
control, the pilot's command or the command of the autopilot of
[chapter 5](autopilot.md). You fly the aircraft by hand through inputs that
the run changes as it goes, and at 30 s you engage the autopilot. An autopilot
that sat idle until then would take over with a jolt, so it must follow the
pilot while it waits. The wires that let it follow close an algebraic loop,
which the framework refuses and a delay breaks. The chapter ends with an
engage that moves the elevator command by 0.0006 rad.

## The cascade on standby

The chapter starts from the trim, as chapter 5 did.

```@example engage
import Redstone: Simulation, trim!, set
import RedstoneExamples: Longitudinal, level_flight, cruise, sensing, actuators, feedback_wires,
                         sensor_multipliers, sensor_noise_psd

solution = trim!(Simulation(Longitudinal(); Δt_frame = 1//100), level_flight(); baseline = set()).solution
```

While the pilot flies, the cascade keeps running and its commands go nowhere.
Its integral terms then drift wherever their errors take them, and at the
engage its commands would have nothing to do with the pilot's. The cure is to
keep the idle cascade on standby, with each controller following the command
in force.

[`DiscretePID`](@ref Redstone.Library.DiscretePID) has this built in. With
`tracking = true` it gains an input `v`, the value to follow. While its
`engaged` input is false its integral term stops integrating the error and
pulls the command toward `v` with the time constant `Tt`. At the engage its
command is then already the one in force. The
[anti-windup companion](https://github.com/e271828e/Redstone.jl/blob/master/design/companions/pid_anti_windup.md#11-standby-and-the-discrete-saturation-output)
states the law.

Each controller needs a value to follow. The pitch-rate and airspeed loops
command the controls, so they follow the commands in force, which reach the
cascade through two new [faces](@ref g-face), `δe_track` and `δt_track`. An outer loop
commands the reference of the loop inside it, so it follows that loop's
measured variable, which is the command that would reproduce the present
flight. The altitude loop follows the measured pitch angle, and the attitude
loop the measured pitch rate.

The function is chapter 5's with one keyword. With `standby = false` it builds
chapter 5's cascade, wire for wire.

```@example engage
import Redstone: Group, Relative
import Redstone.Library: DiscretePID, Constant

function cascade(; standby = false)
    pid(; gains...) = DiscretePID(; gains..., Tt = 0.02, hold = true, tracking = standby)
    # with standby, the outer controllers also read the inner measurements, and two faces join
    θ_readers, q_readers = standby ? (("θ_ctl/y", "h_ctl/v"), ("q_ctl/y", "θ_ctl/v")) : ("θ_ctl/y", "q_ctl/y")
    tracking_wires = standby ? ("δe_track" => "q_ctl/v", "δt_track" => "V_ctl/v") : ()
    Group((; h_ctl = pid(Kp = 0.01, Ki = 0.001, u_min = -0.26, u_max = 0.26),
             θ_ctl = pid(Kp = 2.0, Ki = 0.5, u_min = -0.5, u_max = 0.5),
             q_ctl = pid(Kp = -0.2, Ki = -0.4, u_min = -0.5, u_max = 0.5),
             V_ctl = pid(Kp = 0.2, Ki = 0.05, u_min = 0.0, u_max = 1.0),
             free = Constant(Int8(0)));
          input_wires = ("h_ref" => "h_ctl/r", "h_meas" => "h_ctl/y", "θ_meas" => θ_readers, "q_meas" => q_readers,
                         "V_ref" => "V_ctl/r", "V_meas" => "V_ctl/y",
                         "engaged" => ("h_ctl/engaged", "θ_ctl/engaged", "q_ctl/engaged", "V_ctl/engaged"),
                         tracking_wires...),
          # outermost first, each controller's hold on the one inside it
          local_wires = ("h_ctl/u" => "θ_ctl/r", "θ_ctl/u" => "q_ctl/r",
                         "θ_ctl/saturated" => "h_ctl/saturation", "q_ctl/saturated" => "θ_ctl/saturation",
                         "free/y" => "q_ctl/saturation", "free/y" => "V_ctl/saturation"),
          output_wires = ("q_ctl/u" => "δe", "V_ctl/u" => "δt"),
          sample_times = (h_ctl = Relative(sensor_multipliers.air_data), θ_ctl = Relative(sensor_multipliers.ins),
                          q_ctl = Relative(sensor_multipliers.imu), V_ctl = Relative(sensor_multipliers.air_data)))
end
```

## The engage switch

The pilot's commands are two more [root inputs](@ref g-root-input), `δe_pilot`
and `δt_pilot`. A third, the `Bool` `engage`, is the button. The library's
[`Switch`](@ref Redstone.Library.Switch) selects for one control. It publishes
its input `in1` while its input `select` is true, and `in2` otherwise. Its
output follows all three inputs within the same instant.

The button needs care. A root input changes at the top of a
[frame](@ref g-frame), and a discrete component reads the change at its next
[tick](@ref g-tick). The cascade ticks at three rates, so one press of
`engage` would reach the switches and the four controllers at different
instants. The group therefore latches it. A
[`UnitDelay`](@ref Redstone.Library.UnitDelay) publishes at each of its ticks
what it read at the previous one. The latch is a `UnitDelay` at the air data
system's multiplier, the slowest rate of the cascade. Every multiplier divides
20, so a tick of the latch is a tick of every controller, and they all read
the press at once. The latched flag drives the switches and leaves the group
as the face `engaged`, for the cascade.

The group publishes each selected command twice, as `δe` for the actuators and
as `δe_prev` for the cascade to follow, and the same for the throttle. In this
first version the two are one signal, straight from the switch. The function
takes the trim's solution, which only the next version needs.

```@example engage
import Redstone.Library: Switch, UnitDelay

selection(solution) =
    Group((; latch = UnitDelay(false), select_δe = Switch{Float64}(), select_δt = Switch{Float64}());
          input_wires = ("δe_auto" => "select_δe/in1", "δe_pilot" => "select_δe/in2",
                         "δt_auto" => "select_δt/in1", "δt_pilot" => "select_δt/in2", "engage" => "latch/u"),
          local_wires = ("latch/y" => "select_δe/select", "latch/y" => "select_δt/select"),
          output_wires = ("select_δe/y" => "δe", "select_δt/y" => "δt",
                          "select_δe/y" => "δe_prev", "select_δt/y" => "δt_prev", "latch/y" => "engaged"),
          sample_times = (latch = Relative(sensor_multipliers.air_data),))
```

The chapter's model is chapter 5's with this group between the cascade and the
actuators. Chapter 5's root wrote eleven wires that every later model shares,
from the aircraft to the sensing, from the sensing to the cascade and from the
actuators to the aircraft. The examples package keeps them in one function,
`feedback_wires`. Four new wires take the cascade's commands to the switches
and the selected commands to the actuators. Two more are the tracking wires,
from `δe_prev` and `δt_prev` to the cascade's `δe_track` and `δt_track`. The
last one takes the latched flag to the cascade, where chapter 5 had a constant
`true`.

The model also publishes the aircraft's altitude as its own output face `h`.
The flight below reads the altitude there.

```@example engage
piloted(solution; noise_psd = sensor_noise_psd) =
    Group((; plant = Longitudinal(), sensing = sensing(; noise_psd), cascade = cascade(standby = true),
             selection = selection(solution), actuators = actuators(solution));
          input_wires = ("h_ref" => "cascade/h_ref", "V_ref" => "cascade/V_ref",
                         "δe_pilot" => "selection/δe_pilot", "δt_pilot" => "selection/δt_pilot",
                         "engage" => "selection/engage"),
          local_wires = (feedback_wires()...,
                         "cascade/δe" => "selection/δe_auto", "cascade/δt" => "selection/δt_auto",
                         "selection/δe" => "actuators/δe_cmd", "selection/δt" => "actuators/δt_cmd",
                         "selection/δe_prev" => "cascade/δe_track", "selection/δt_prev" => "cascade/δt_track",
                         "selection/engaged" => "cascade/engaged"),
          output_wires = ("plant/h" => "h",))
```

## The loop the tracking wires close

Before you build the model, follow the elevator's tracking wire. The switch's
output follows its input `in1` within the instant. That input is the command
of the pitch-rate controller, an output its `y_direct` computes. The
framework takes such an output to follow every input of its component within
the instant, the value to follow among them, whatever the code reads.
The value to follow is the switch's output. Each of the three depends on the
next at one and the same instant, with no state anywhere on the way round.
This is an
[algebraic loop](@ref g-algebraic-loop), the name Simulink also gives it. The
throttle's wire closes a second one through the airspeed controller. The outer
loops close none, since they follow measurements, which come from the
aircraft's state.

You can predict a loop from the declarations. An output computed by `y_state`
cannot follow an input within the instant, and one computed by `y_direct` can.
A cycle of wires is an algebraic loop when every output on it is of the second
kind.

The build finds both loops.

```@repl engage
Simulation(piloted(solution); Δt_frame = 1//400, Δt_base = 1//200)
```

Each diagnostic names a loop's members and its wires, then the ways to break
it. The first three put a state on the loop. The last two, a narrower
[contract](@ref g-contract) or a split, serve a member whose `y_direct` does
not route its input on the loop to its output on the loop. Each controller
here is such a member, since it reads `v` only when it updates its integral
term. But both remedies change the controller's code, and `DiscretePID` is the
library's.

## A delay that breaks it

The cure here is a `UnitDelay` on each selected command. A delay publishes
what it stored at its previous tick, so its output does not follow its input
within the instant, and the loop is open. The cascade then follows a command
that is one tick old. The delays have no entry in `sample_times` and tick at
every base tick, so the command is 5 ms old, which is short beside the 20 ms
of `Tt`. They start at the trim's commands.

Only `selection` changes. `piloted` is the function above, and calling it
again builds the new group.

```@example engage
selection(solution) =
    Group((; latch = UnitDelay(false), select_δe = Switch{Float64}(), select_δt = Switch{Float64}(),
             command_δe = UnitDelay(solution.δe), command_δt = UnitDelay(solution.δt));
          input_wires = ("δe_auto" => "select_δe/in1", "δe_pilot" => "select_δe/in2",
                         "δt_auto" => "select_δt/in1", "δt_pilot" => "select_δt/in2", "engage" => "latch/u"),
          local_wires = ("latch/y" => "select_δe/select", "latch/y" => "select_δt/select",
                         "select_δe/y" => "command_δe/u", "select_δt/y" => "command_δt/u"),
          output_wires = ("select_δe/y" => "δe", "select_δt/y" => "δt",
                          "command_δe/y" => "δe_prev", "command_δt/y" => "δt_prev", "latch/y" => "engaged"),
          sample_times = (latch = Relative(sensor_multipliers.air_data),))
```

The [condition](@ref g-condition) is chapter 5's `cruise` with values for the
three new root inputs. The pilot's commands start at the trim, and the
autopilot starts disengaged.

```@example engage
import Redstone: combine

hand_flown(solution) = combine(cruise(solution),
                               set(u = (δe_pilot = solution.δe, δt_pilot = solution.δt, engage = false)))
```

## The flight

The flight belongs to the run and not to the model. The pilot holds the trim,
pulls back from 5 s to 7 s, moving the elevator by −0.02 rad, which pitches
the nose up, and presses `engage` at 30 s. The run goes on to 90 s.

Two functions drive it. [`step!`](@ref) advances the simulation by whole
frames, here for a duration, and leaves it at the top of a frame with the run
still open. [`stage!`](@ref) writes a root input between two such calls, and
the write takes effect at the top of the next frame. `run!`
then flies to the end time and closes the run. The deployment is chapter 5's.

```@example engage
import Redstone: init!, step!, stage!, run!

function fly_by_hand!(sim, solution)
    step!(sim; t_plus = 5)
    stage!(sim, "δe_pilot" => solution.δe - 0.02)
    step!(sim; t_plus = 2)
    stage!(sim, "δe_pilot" => solution.δe)
    step!(sim; t_plus = 23)
    stage!(sim, "engage" => true)
end

sim = Simulation(piloted(solution); Δt_frame = 1//400, Δt_base = 1//200)
init!(sim, hand_flown(solution))
fly_by_hand!(sim, solution)
run!(sim; t_end = 90)
sim
```

The run stopped at its end time. Read the inputs and the latch back from the
log to see when each write landed. [`get_input_face`](@ref) selects a root
input, as it did in the tap sets, and [`get_output_face`](@ref) selects the
model's output `h`.

```@example engage
import Redstone: series, reads, get_output, get_input_face, get_output_face

flight = series(sim, reads(δe_pilot = get_input_face("δe_pilot"), engage = get_input_face("engage"),
                           engaged = get_output("selection/latch"),
                           δe = get_output("selection/select_δe"), δt = get_output("selection/select_δt"),
                           δe_auto = get_output("cascade/q_ctl", :u), δt_auto = get_output("cascade/V_ctl", :u),
                           h = get_output_face("h")))
first_time(flags) = flight.t[findfirst(flags)]

(pull = first_time(flight.δe_pilot .!= solution.δe), engage = first_time(flight.engage),
 engaged = first_time(flight.engaged))
```

The pull staged at 5 s shows in the first [snapshot](@ref g-snapshot) after
it, at 5.0025 s, and the press staged at 30 s shows at 30.0025 s. The latch
publishes the press at 30.2 s. It ticks every 0.1 s. Its tick at 30 s came
before the write, it read the write at 30.1 s, and it published it one tick
later. From 30.2 s on the switches and all four controllers are engaged.

## The standby

Until the engage the pilot's commands are the commands in force. The first
figure sets the idle cascade's commands, in black, against them.

```@example engage
using CairoMakie

window(t_from, t_to) = t_from .<= flight.t .< t_to
by_hand = window(0, 30)
fig = Figure()
ax_δe = Axis(fig[1, 1]; ylabel = "δe (rad)")
ax_δt = Axis(fig[2, 1]; ylabel = "δt", xlabel = "t (s)")
lines!(ax_δe, flight.t[by_hand], flight.δe_auto[by_hand]; color = :black)
lines!(ax_δe, flight.t[by_hand], flight.δe[by_hand]; color = :crimson)
lines!(ax_δt, flight.t[by_hand], flight.δt_auto[by_hand]; color = :black)
lines!(ax_δt, flight.t[by_hand], flight.δt[by_hand]; color = :slategray)
linkxaxes!(ax_δe, ax_δt)
hidexdecorations!(ax_δe; grid = false)
fig
```

The cascade's elevator command follows the pull and its release within a
fraction of a second. The rest of the time it sits on the pilot's command with
the noise of the pitch-rate loop, which reads the IMU 200 times a second. The
throttle command wanders more. The airspeed loop ticks ten times a second, and
its proportional term passes on both the sensor's noise and the swing in
airspeed that the pull starts.

```@example engage
(δe = maximum(abs, (flight.δe_auto - flight.δe)[window(8, 30)]),
 δt = maximum(abs, (flight.δt_auto - flight.δt)[window(5, 30)]))
```

From 8 s on, the cascade's elevator command stays within 0.005 rad of the
pilot's. Its throttle command stays within 0.026 of the pilot's, where 1 is
full throttle. These gaps bound what the engage can do.

## The engage

The second figure shows the commands in force around the latch's tick.

```@example engage
around = window(29.8, 31)
fig = Figure()
ax_δe = Axis(fig[1, 1]; ylabel = "δe (rad)")
ax_δt = Axis(fig[2, 1]; ylabel = "δt", xlabel = "t (s)")
lines!(ax_δe, flight.t[around], flight.δe[around]; color = :crimson)
lines!(ax_δt, flight.t[around], flight.δt[around]; color = :slategray)
linkxaxes!(ax_δe, ax_δt)
hidexdecorations!(ax_δe; grid = false)
fig
```

The elevator command is the pilot's until 30.2 s and the cascade's from then
on, noise and all, with no step between the two. The throttle command steps by
its standby gap and then moves at each tick of the airspeed loop.

```@example engage
k = findfirst(flight.engaged)
(t = flight.t[k], δe = flight.δe[k] - flight.δe[k - 1], δt = flight.δt[k] - flight.δt[k - 1],
 δe_steady = maximum(abs, diff(flight.δe[window(80, 90)])))
```

At the latch's tick the elevator command moves by 0.0006 rad and the throttle
command by 0.011. In steady flight under the autopilot, the elevator command
changes by up to 0.0024 rad from one snapshot to the next. The engage is
smaller than the autopilot's own noise.

## The recapture

The last figure is the altitude over the whole flight, with its reference
dashed.

```@example engage
fig = Figure()
ax = Axis(fig[1, 1]; ylabel = "h (m)", xlabel = "t (s)")
hlines!(ax, 1000.0; color = :darkorange, linestyle = :dash)
lines!(ax, flight.t, flight.h; color = :darkorange)
fig
```

The pull sets off the phugoid of [chapter 1](aircraft.md), and the altitude
swings with it while the pilot holds the trim. From the engage on, the
autopilot brings the aircraft back to its reference.

```@example engage
(by_hand = extrema(flight.h[by_hand]), held = maximum(abs, flight.h[window(80, 90)] .- 1000))
```

By hand the altitude ranges from 988 to 1017 m. Over the last ten seconds the
autopilot holds it within 0.06 m of the reference.

## Where this chapter ends

The examples package ships this chapter's model as `piloted` and its condition
as `hand_flown`. The same flight on the shipped model gives the same altitude,
bit for bit.

```@example engage
import RedstoneExamples

shipped = Simulation(RedstoneExamples.piloted(solution); Δt_frame = 1//400, Δt_base = 1//200)
init!(shipped, RedstoneExamples.hand_flown(solution))
fly_by_hand!(shipped, solution)
run!(shipped; t_end = 90)
series(shipped, reads(h = get_output_face("h"))).h == flight.h
```

From here on, import the shipped names.

```julia
import RedstoneExamples: piloted, hand_flown
```
