```@meta
CurrentModule = Redstone
```

# Hands on and off

This chapter puts a pilot in the loop. An engage switch selects, for each
control, the pilot's command or the command of the autopilot of
[chapter 5](autopilot.md). You fly the aircraft by hand through inputs that
the run changes as it goes, and at 30 s you engage the autopilot. An autopilot
that sat idle until then would take over with a jolt, so it must follow the
pilot while it waits. The wires that let it follow close no
[algebraic loop](@ref g-algebraic-loop), and the chapter shows how to tell.
The chapter ends with an engage that moves the elevator command by 0.0006 rad.

## The cascade on standby

The chapter starts from the trim, as chapter 5 did.

```@example engage
import Redstone: Simulation, trim!, set
import RedstoneExamples: Longitudinal, level_flight, cruise, sensing, actuators, feedback_wires,
                         sensor_multipliers, sensor_noise_psd

solution = trim!(Simulation(Longitudinal(); h_max = 1//100), level_flight()).solution
```

While the pilot flies, the cascade keeps running and its commands go nowhere.
Its integral terms then drift wherever their errors take them, and at the
engage its commands would have nothing to do with the pilot's. The cure is to
keep the idle cascade on standby, with each controller following the command
in force.

[`DiscretePID`](@ref Redstone.Library.DiscretePID) has this built in. Its
keyword `engaged` says whether the controller is in command, and `v` is the
value to follow. Given as `AsPort()`, each becomes an input. While `engaged` is
false the controller's integral term stops integrating the error and
pulls the command toward `v` with the time constant `Tt`. At the engage its
command is then already the one in force. The
[anti-windup companion](https://github.com/e271828e/Redstone.jl/blob/master/design/companions/pid_anti_windup.md#11-standby-and-the-discrete-saturation-output)
states the law.

Each controller needs a value to follow. The pitch-rate and airspeed loops
command the controls, so they follow the commands in force, which reach the
cascade through two new [faces](@ref g-face), `δe_track` and `δt_track`. A third
face, `engaged`, takes the flag to all four. An outer loop
commands the reference of the loop inside it, so it follows that loop's
measured variable, which is the command that would reproduce the present
flight. The altitude loop follows the measured pitch angle, and the attitude
loop the measured pitch rate.

The pitch-rate loop commands nose up, and `δe_track` is an elevator command. So a
second `Fn`, `from_elevator`, negates `δe_track` on its way in, as `to_elevator`
negates the command on its way out.

The function is chapter 5's with one keyword. With `standby = false` it builds
chapter 5's cascade, wire for wire.

```@example engage
import Redstone: Group, Relative
import Redstone.Library: DiscretePID, AsPort, Fn

function cascade(; standby = false)
    follow = standby ? (engaged = AsPort(), v = AsPort()) : (;)
    pid(; gains...) = DiscretePID(; gains..., Tt = 0.02, follow...)
    # with standby, the outer controllers also read the inner measurements, and three faces join
    θ_readers, q_readers = standby ? (("θ_ctl/y", "h_ctl/v"), ("q_ctl/y", "θ_ctl/v")) : ("θ_ctl/y", "q_ctl/y")
    standby_wires = standby ? ("δe_track" => "from_elevator/u", "δt_track" => "V_ctl/v",
                               "engaged" => ("h_ctl/engaged", "θ_ctl/engaged", "q_ctl/engaged", "V_ctl/engaged")) : ()
    tracking_wires = standby ? ("from_elevator/y" => "q_ctl/v",) : ()
    # a positive elevator pitches down, so the pitch-rate loop's nose-up command is negated on its way out
    negations = standby ? (to_elevator = Fn{Float64}(-), from_elevator = Fn{Float64}(-)) : (; to_elevator = Fn{Float64}(-))
    Group((; h_ctl = pid(Kp = 0.01, Ki = 0.001, u_min = -0.26, u_max = 0.26, saturation = AsPort()),
             θ_ctl = pid(Kp = 2.0, Ki = 0.5, u_min = -0.5, u_max = 0.5, saturation = AsPort()),
             q_ctl = pid(Kp = 0.2, Ki = 0.4, u_min = -0.5, u_max = 0.5),
             V_ctl = pid(Kp = 0.2, Ki = 0.05, u_min = 0.0, u_max = 1.0), negations...);
          input_wires = ("h_ref" => "h_ctl/r", "h_meas" => "h_ctl/y", "θ_meas" => θ_readers, "q_meas" => q_readers,
                         "V_ref" => "V_ctl/r", "V_meas" => "V_ctl/y", standby_wires...),
          # outermost first, each controller's gate on the one inside it
          local_wires = ("h_ctl/u" => "θ_ctl/r", "θ_ctl/u" => "q_ctl/r", "q_ctl/u" => "to_elevator/u",
                         "θ_ctl/saturated" => "h_ctl/saturation", "q_ctl/saturated" => "θ_ctl/saturation",
                         tracking_wires...),
          output_wires = ("to_elevator/y" => "δe", "V_ctl/u" => "δt"),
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

The button needs care. A root input changes at the start of a [step](@ref g-step), and a
discrete component reads the change at its next [tick](@ref g-tick). The
cascade ticks at three rates, so one press of `engage` would reach the
switches and the four controllers at different instants. The group therefore
latches it. A [`UnitDelay`](@ref Redstone.Library.UnitDelay) publishes at each
of its ticks what it read at the previous one. The latch is a `UnitDelay` at
the air data system's multiplier, the slowest rate of the cascade. Every
multiplier divides 20, so a tick of the latch is a tick of every controller,
and they all read the press at once. The latched flag drives the switches and
leaves the group as the face `engaged`, for the cascade.

The group publishes each selected command as `δe` or `δt`, for the actuators
and for the cascade to follow.

One signal may feed several inputs. A face lists its readers in a tuple, as the
cascade's `engaged` does, and an output takes one wire per reader, as `latch/y`
does.

```@example engage
import Redstone.Library: Switch, UnitDelay

selection() =
    Group((; latch = UnitDelay(false), select_δe = Switch{Float64}(), select_δt = Switch{Float64}());
          input_wires = ("δe_auto" => "select_δe/in1", "δe_pilot" => "select_δe/in2",
                         "δt_auto" => "select_δt/in1", "δt_pilot" => "select_δt/in2", "engage" => "latch/u"),
          local_wires = ("latch/y" => "select_δe/select", "latch/y" => "select_δt/select"),
          output_wires = ("select_δe/y" => "δe", "select_δt/y" => "δt", "latch/y" => "engaged"),
          sample_times = (latch = Relative(sensor_multipliers.air_data),))
```

The chapter's model is chapter 5's with this group between the cascade and the
actuators. Chapter 5's root wrote eleven wires that every later model shares,
from the aircraft to the sensing, from the sensing to the cascade and from the
actuators to the aircraft. The examples package keeps them in one function,
`feedback_wires`. Four new wires take the cascade's commands to the switches
and the selected commands to the actuators. Two more are the tracking wires,
from `δe` and `δt` to the cascade's `δe_track` and `δt_track`. The
last one takes the latched flag to the cascade, which in chapter 5 was always in
command.

The model also publishes the aircraft's altitude as its own output face `h`.
The flight below reads the altitude there.

```@example engage
piloted(solution; noise_psd = sensor_noise_psd) =
    Group((; plant = Longitudinal(), sensing = sensing(; noise_psd), cascade = cascade(standby = true),
             selection = selection(), actuators = actuators(solution));
          input_wires = ("h_ref" => "cascade/h_ref", "V_ref" => "cascade/V_ref",
                         "δe_pilot" => "selection/δe_pilot", "δt_pilot" => "selection/δt_pilot",
                         "engage" => "selection/engage"),
          local_wires = (feedback_wires()...,
                         "cascade/δe" => "selection/δe_auto", "cascade/δt" => "selection/δt_auto",
                         "selection/δe" => "actuators/δe_cmd", "selection/δt" => "actuators/δt_cmd",
                         "selection/δe" => "cascade/δe_track", "selection/δt" => "cascade/δt_track",
                         "selection/engaged" => "cascade/engaged"),
          output_wires = ("plant/h" => "h",))
```

## The tracking wires

The tracking wires run backwards, from the switches to the cascade. Follow
the elevator's wire round its ring before you build.

1. The cascade's `δe` is the command `u` of its innermost controller, the
   pitch-rate PID, negated by `to_elevator`.
2. `select_δe` passes that command from `in1` to its output while the
   autopilot is engaged.
3. The group publishes the output as `δe`, and the tracking wire takes it
   back to the same PID, through `from_elevator`, as its tracking input `v`.

Such a ring is what Simulink calls an algebraic loop when every output on
it follows its input within the instant. The build refuses one, as the
[quick start](../index.md) shows. You can predict it from the declarations.
An output from [`y_state`](@ref) follows no input. An output from
[`y_feedthrough`](@ref) follows every input, except those its component
marks [`NoFeedthrough`](@ref).

Go round the ring with that rule. The switch and the two `Fn`s compute their
outputs in `y_feedthrough` and mark nothing, so what reaches `v` follows the PID's
command within the instant. The PID computes `u` in `y_feedthrough` too, and its
[`u_types`](@ref) marks the tracking input.

```@example engage
import Redstone: u_types
import Redstone.Library: DiscretePID

u_types(DiscretePID(Kp = 1.0, Tt = 0.02, engaged = AsPort(), v = AsPort()))
```

The PID marks two inputs, and the last, `v`, is the tracking input. The
mark says that no output of the PID reads `v`. Only the update of the
integral term reads it, once every output of the instant is computed. So
`u` does not follow `v`, and the ring is open at the PID. Each tick the PID
computes its command, the switch selects, and the PID's update then reads
the selected command. The throttle's ring is open at the airspeed PID in
the same way.

The framework enforces the mark and does not trust it. A component that
marks an input commits to reading it in no output. `y_feedthrough` then
does not receive that input at all, so a controller that read `v` for its
command would fail at the read and could never return a stale value.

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
steps, here to an instant, and leaves the run open. [`stage!`](@ref) writes a
root input between two such calls, and the write takes effect at the start of
the next step. `run!` then flies to the end time and closes the run. The
deployment is chapter 5's.

```@example engage
import Redstone: init!, step!, stage!, run!

function fly_by_hand!(sim, solution)
    step!(sim; t_until = 5)
    stage!(sim, "δe_pilot" => solution.δe - 0.02)
    step!(sim; t_until = 7)
    stage!(sim, "δe_pilot" => solution.δe)
    step!(sim; t_until = 30)
    stage!(sim, "engage" => true)
end

sim = Simulation(piloted(solution); h_max = 1//400, Δt_base = 1//200)
init!(sim, hand_flown(solution))
fly_by_hand!(sim, solution)
run!(sim; t_end = 90)
sim
```

The run stopped at its end time. Read the inputs and the latch back from the
log to see when each write landed. With the empty path, [`get_input`](@ref)
selects a root input, as it did in the tap sets, and [`get_output`](@ref) the
model's output `h`.

```@example engage
import Redstone: series, reads, get_output, get_input

flight = series(sim, reads(δe_pilot = get_input("", "δe_pilot"), engage = get_input("", "engage"),
                           engaged = get_output("selection/latch"),
                           δe = get_output("selection/select_δe"), δt = get_output("selection/select_δt"),
                           δe_auto = get_output("cascade", :δe), δt_auto = get_output("cascade", :δt),
                           h = get_output("", "h")))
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

shipped = Simulation(RedstoneExamples.piloted(solution); h_max = 1//400, Δt_base = 1//200)
init!(shipped, RedstoneExamples.hand_flown(solution))
fly_by_hand!(shipped, solution)
run!(shipped; t_end = 90)
series(shipped, reads(h = get_output("", "h"))).h == flight.h
```

From here on, import the shipped names.

```julia
import RedstoneExamples: piloted, hand_flown
```
