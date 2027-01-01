```@meta
CurrentModule = Redstone
```

# Approach and touchdown

This chapter flies the aircraft to the ground. You add two components around
the model of [chapter 6](engage.md), a ground that detects the touchdown and a
stop request that ends the run there. The flight is chapter 6's for its first
minute. The run then lowers the altitude reference at 1.5 m/s, and the
autopilot follows it down. There is no flare, so the aircraft meets the ground
on its glide. The chapter ends with the run stopped by the model itself at
726.64 s, with the altitude at zero.

## Where the chapter starts

The chapter starts from the trim and from the shipped model of chapter 6.

```@example approach
import Redstone: Simulation, trim!
import RedstoneExamples: Longitudinal, level_flight, piloted, hand_flown, sensor_noise_psd

solution = trim!(Simulation(Longitudinal(); h_max = 1//100), level_flight()).solution
```

## The ground

`GroundContact` is this chapter's one new [component](@ref g-component). It
has no state to integrate, so its `x_init` returns `nothing`. It has a mode
instead, a value that holds between events and changes only at one.
[`m_init`](@ref) declares the modes. Here there is one, `contact`, false until
the aircraft reaches the ground, and `y_state` publishes it as an output.

The mode changes at a [state event](@ref g-state-event), an event whose
instant is not known in advance and must be detected. [`state_events`](@ref)
declares a component's events by name, each a [`StateEvent`](@ref) of two
functions and the keyword `localized`. The [guard](@ref g-guard) watches the
model, and the handler returns the new modes when the guard fires.

`localized` says how precisely the event is timed. With `localized = false`
the guard returns a `Bool`, checked at the end of each step, so the event
lands at the first [boundary](@ref g-boundary) after the crossing. With
`localized = true` the event is [localized](@ref g-localized). The guard
returns a number, and the event fires when the number rises through zero. The
framework finds the instant of the crossing inside the step and divides the
step there. The build refuses a guard that returns the other type. This guard
returns `h_ground - h`, which is negative in flight and positive below the
ground.

```@example approach
import Redstone: AbstractComponent, StateEvent, x_init, m_init, u_types, y_types, y_state, state_events

struct GroundContact <: AbstractComponent
    h_ground::Float64
end
GroundContact(; h_ground = 0.0) = GroundContact(h_ground)

x_init(::GroundContact) = nothing
m_init(::GroundContact) = (contact = false,)
u_types(::GroundContact) = (h = Float64,)
y_types(::GroundContact) = (contact = Bool,)
y_state(::GroundContact, (; m)) = (contact = m.contact,)
contact_guard(gear::GroundContact, (; u)) = gear.h_ground - u.h
contact_handler(::GroundContact, _) = (m = (contact = true,),)
state_events(::GroundContact) = (touchdown = StateEvent(contact_guard, contact_handler; localized = true),)

(above = contact_guard(GroundContact(), (; u = (h = 2.0,))),
 below = contact_guard(GroundContact(), (; u = (h = -1.0,))))
```

The last lines call the guard as the plain function it is, 2 m above the
ground and 1 m below it.

## The approach

The model needs one more part, which ends the run. The library's
[`StopRequest`](@ref Redstone.Library.StopRequest) publishes a
[stop request](@ref g-stop-request) while its `Bool` input is true, with the
reason you give it. Fed by `contact`, it ends the run at the touchdown.

`approach` holds three children. The first is the whole model of chapter 6, as
the child `vehicle`. The ground reads the altitude that chapter 6's model
publishes as its [face](@ref g-face) `h`, and the stop request reads the
ground's `contact`.

The vehicle's five [root inputs](@ref g-root-input) must still reach the root.
Written out, that is five wires that each repeat a name.
[`input_passthrough`](@ref) computes them from a child's inputs. `Group`
accepts a function of the group in place of a list of wires, so a list can be
computed from the children. The keyword `prefix = ""` keeps each input's own
name at the root. The scenario and the condition of chapter 6 then work
unchanged.

```@example approach
import Redstone: Group, input_passthrough
import Redstone.Library: StopRequest

approach(solution; noise_psd = sensor_noise_psd) =
    Group((; vehicle = piloted(solution; noise_psd), gear = GroundContact(), stop = StopRequest(reason = "touchdown"));
          input_wires = g -> input_passthrough(g, "vehicle"; prefix = ""),
          local_wires = ("vehicle/h" => "gear/h", "gear/contact" => "stop/u"))
```

[`input_wires`](@ref) returns the input wires of a group, computed ones
included.

```@example approach
import Redstone: input_wires

input_wires(approach(solution))
```

## The flight

The flight starts as chapter 6's did. A scenario is code of the run and not a
name of the package, so the page types it again. It ends with the press of
`engage` at 30 s.

```@example approach
import Redstone: init!, step!, stage!

function fly_by_hand!(sim, solution)
    step!(sim; t_until = 5)
    stage!(sim, "δe_pilot" => solution.δe - 0.02)
    step!(sim; t_until = 7)
    stage!(sim, "δe_pilot" => solution.δe)
    step!(sim; t_until = 30)
    stage!(sim, "engage" => true)
end
```

The descent belongs to the run too. The altitude reference is a root input, so
the run lowers it and the model carries no ramp. Every 0.1 s, one tick of the
altitude loop, the reference drops by 0.15 m. That is a sink rate of 1.5 m/s,
and at 50 m/s a glide of 0.03 rad, the one of the
[aircraft's companion](https://github.com/e271828e/Redstone.jl/blob/master/design/companions/longitudinal_aircraft.md#5-the-approach-and-the-touchdown).
The loop goes on until the simulation stops, and [`lifecycle`](@ref) says
whether it has. It reads `:initialized` while the run is open between two
calls to `step!`, and `:stopped` once something has ended the run.

```@example approach
import Redstone: lifecycle

function descend!(sim)
    h_ref = 1000.0
    while lifecycle(sim) !== :stopped
        h_ref -= 0.15
        stage!(sim, "h_ref" => h_ref)
        step!(sim; t_plus = 1//10)
    end
end
```

The [condition](@ref g-condition) is chapter 6's, moved under the vehicle's
path with `at`. The flight goes by hand to 30 s, flies level under the
autopilot for 30 s more, and then descends.

```@example approach
import Redstone: at

flight = Simulation(approach(solution); h_max = 1//400, Δt_base = 1//200)
init!(flight, at("vehicle", hand_flown(solution)))
fly_by_hand!(flight, solution)
step!(flight; t_until = 60)
descend!(flight)
flight
```

The run ended by itself. The summary names what stopped it, a request from the
output `y` of `stop` with the reason `"touchdown"`.

The summary's [log](@ref g-log) line needs a word. The run took a step every
2.5 ms, some 290 000 in all, and the log holds 65 537
[boundaries](@ref g-boundary), with the bytes it has written and the bytes it
reserved. A log keeps a bounded number of boundaries. Each time it fills, it
thins itself to every other boundary and goes on at twice the stride. The
first and the last boundary always stay. This flight's log ends with a
boundary every 10 or 20 ms, which is enough for every figure below. To keep
them all, pass `log_max = Inf` to `init!`.

## The stop

Every run ends with a [termination record](@ref g-termination-record), which
[`termination`](@ref) returns. It holds the instant of the stop and its
source.

```@example approach
import Redstone: termination

record = termination(flight)
(t = record.t, source = record.source)
```

The source is a request of the model. It names the requester's path, its port
and the reason.

```@example approach
import Redstone: state, modes

(plant = state(flight, "vehicle/plant"), gear = modes(flight, "gear"))
```

[`modes`](@ref) reads a component's modes as `state` reads its state. The
ground is in contact. The aircraft's altitude at the stop is −6e-14 m, zero to
within the tolerance of the search for the crossing. Its flight path angle is
−0.030 rad, the glide's, and its airspeed is 50.0 m/s. It reaches the ground
as it flew the approach.

```@example approach
t_stop = termination(flight).t

(step_start = floor(400 * t_stop) / 400, stop = t_stop, planned_end = ceil(400 * t_stop) / 400)
```

The stop falls inside a step of 2.5 ms, 2.1 ms after its start. The localized
event divided the step at the crossing, and the stop request ended the run
there. The crossing is the run's last boundary. A non-localized event would have
fired at the step's planned end, with the aircraft below the ground.

## The descent

```@example approach
import Redstone: series, reads, get_output, get_input
using CairoMakie

descent = series(flight, reads(h = get_output("vehicle/plant", :h), γ = get_output("vehicle/plant", :γ),
                               h_ref = get_input("", "h_ref")))
fig = Figure()
ax_h = Axis(fig[1, 1]; ylabel = "h (m)")
ax_γ = Axis(fig[2, 1]; ylabel = "γ (rad)", xlabel = "t (s)")
lines!(ax_h, descent.t, descent.h_ref; color = :darkorange, linestyle = :dash)
lines!(ax_h, descent.t, descent.h; color = :darkorange)
lines!(ax_γ, descent.t, descent.γ; color = :mediumpurple)
linkxaxes!(ax_h, ax_γ)
hidexdecorations!(ax_h; grid = false)
fig
```

At this scale the altitude and its dashed reference are one line. The flight
path angle swings during the flight by hand and settles at zero under the
autopilot. From the start of the descent it holds −0.03 rad to the ground. It
does not rise at the end, since nothing flares.

```@example approach
tracking = 160 .<= descent.t .< t_stop - 1

(boundaries = length(descent.t), last_h_ref = descent.h_ref[end],
 tracking = maximum(abs, (descent.h - descent.h_ref)[tracking]))
```

From 160 s, well into the descent, to the last second of the flight the
altitude stays within 0.22 m of its reference. The last reference the run staged is 0.05 m below the
ground.

## Where this chapter ends

The examples package ships this chapter's model as `approach`, with its
`GroundContact`. The same flight on the shipped model ends at the same
instant, to the bit.

```@example approach
import RedstoneExamples

shipped = Simulation(RedstoneExamples.approach(solution); h_max = 1//400, Δt_base = 1//200)
init!(shipped, at("vehicle", hand_flown(solution)))
fly_by_hand!(shipped, solution)
step!(shipped; t_until = 60)
descend!(shipped)
termination(shipped).t == t_stop
```

From here on, import the shipped name.

```julia
import RedstoneExamples: approach
```
