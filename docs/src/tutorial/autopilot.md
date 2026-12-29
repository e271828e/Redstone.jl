```@meta
CurrentModule = Redstone
```

# The autopilot

This chapter builds an autopilot that holds altitude and airspeed. It is a
cascade of four discrete controllers. Sensors measure what the controllers
read, and actuators move the elevator and the throttle. The model becomes a
tree of groups, one for each box of the loop's block diagram, and it runs at
three rates that it states as multiples of one tick. The chapter ends with a
climb of 50 m, held within 0.08 m once it settles.

## The operating point

The autopilot flies about the same level flight as the loop of
[chapter 4](loop.md). Its actuators and its controllers start from the three
numbers of the trim.

```@example autopilot
import Redstone: Simulation, trim!, set
import RedstoneExamples: Longitudinal, level_flight

solution = trim!(Simulation(Longitudinal(); h_max = 1//100), level_flight()).solution
```

## The cascade

A cascade is a chain of loops in which each controller commands the reference
of the next. The innermost loop holds the pitch rate `q` with the elevator.
The attitude loop around it holds the pitch angle `θ` by commanding a pitch
rate. The altitude loop around that holds the altitude `h` by commanding a
pitch angle. A fourth loop stands apart and holds the airspeed `V` with the
throttle. Each loop is several times slower than the one inside it, so each
can be designed as if the inner one answered at once.

Every controller is a PID with no derivative term and with limits on its
command.

| Loop | Reads | Commands | `Kp`, `Ki` | Limits |
|:---|:---|:---|:---|:---|
| pitch rate | `q` | elevator, negated | 0.2, 0.4 | ±0.5 rad |
| pitch attitude | `θ` | pitch rate | 2.0, 0.5 | ±0.5 rad/s |
| altitude | `h` | pitch angle | 0.01, 0.001 | ±0.26 rad |
| airspeed | `V` | throttle | 0.2, 0.05 | 0 to 1 |

The
[aircraft's companion](https://github.com/e271828e/Redstone.jl/blob/master/design/companions/longitudinal_aircraft.md#4-the-closed-loop)
gives the reasoning behind these numbers.

Every gain is positive, so in each loop a larger command raises what the loop
measures. The pitch-rate loop therefore commands nose up. A positive elevator
pitches the nose down, so the command changes sign on its way to the elevator.

A controller gains nothing by running faster than its measurement arrives, so
each one runs at the rate of the sensor that feeds it. Three sensors serve the cascade. An inertial
measurement unit, the IMU, measures the pitch rate and is the fastest. An
inertial navigation system, the INS, measures the pitch angle four times
slower. An air data system measures the altitude and the airspeed twenty times
slower. The INS also measures the flight path angle, since it carries the
velocity vector. The cascade does not read it.

The model states these rates as multipliers of one tick, and it states no
seconds. One constant holds the multipliers. The sensors and the controllers
both read it, so a controller and its sensor cannot drift apart.

```@example autopilot
const sensor_multipliers = (imu = 1, ins = 4, air_data = 20)
```

## A sensor

A measurement is the true value plus the sensor's error, delivered at the
sensor's ticks and held in between. That is a small
[component](@ref g-component) of your own, and the first discrete one you
write.

`Measurement` has two inputs and remembers nothing. Two of its declarations
are new. [`s_init`](@ref) declares the [store](@ref g-store) of a discrete
component, as `x_init` declared the aircraft's state. Returning `nothing`
declares an empty store, and this declaration is what puts the component on
the discrete [tier](@ref g-tier). [`y_feedthrough`](@ref) computes outputs from
the inputs `u`, where the `y_state` of [chapter 1](aircraft.md) saw the state
alone. An output computed by `y_feedthrough` therefore responds to its inputs
within the same instant, which for a discrete component is a
[tick](@ref g-tick). The output's type is a plain `Float64` with no name, and
such an output takes the default name `y`.

```@example autopilot
import Redstone: AbstractComponent, s_init, u_types, y_types, y_feedthrough

struct Measurement <: AbstractComponent end

s_init(::Measurement) = nothing
u_types(::Measurement) = (truth = Float64, noise = Float64)
y_types(::Measurement) = Float64
y_feedthrough(::Measurement, (; u)) = u.truth + u.noise

y_feedthrough(Measurement(), (u = (truth = 1000.0, noise = 0.1),))
```

The last line calls the declaration as the plain function it is.

## The sensing

Each sensor's error is white noise, from the library's
[`GaussianWhiteNoise`](@ref Redstone.Library.GaussianWhiteNoise). You give it
a density and not a deviation, because the deviation of a sampled white noise
depends on the sampling period ``\Delta t``. It is
``\sqrt{\mathrm{psd} / \Delta t}``. The five densities below are the
companion's. Each noise has its own seed, so every run draws the same errors.

Each sensor is a group of its noises and its measurements, and the sensing is
a group of the three sensors. A group inside a group needs a boundary. Its
`input_wires` name its inputs, as they named the root inputs in chapter 4. Its
[`output_wires`](@ref) name its outputs, each an output of a child published
under a name of the group's own. These names are the group's
[faces](@ref g-face). The parent wires to `"sensing/h_meas"` and never sees
how the air data system is built, and what a group does not publish stays
inside it.

The outer group also gives each sensor its rate. A [`Relative`](@ref) entry of
`sample_times` is a multiplier. `Relative(4)` runs a child at every fourth
tick of the grid its parent ticks on. The three sensors are named as in the
constant, so `map(Relative, sensor_multipliers)` writes their entries. The
children of a sensor have no entry, so they tick with the sensor.

```@example autopilot
import Redstone: Group, Relative
import Redstone.Library: GaussianWhiteNoise

const sensor_noise_psd = (q = 2.0e-8, θ = 5.0e-9, γ = 5.0e-9, h = 1.8e-3, V = 4.0e-5)

function sensing(; noise_psd = sensor_noise_psd)
    imu = Group((; q_noise = GaussianWhiteNoise(seed = 3, psd = noise_psd.q), q_meas = Measurement());
                input_wires = ("q" => "q_meas/truth",),
                local_wires = ("q_noise/y" => "q_meas/noise",),
                output_wires = ("q_meas/y" => "q_meas",))
    ins = Group((; θ_noise = GaussianWhiteNoise(seed = 5, psd = noise_psd.θ), θ_meas = Measurement(),
                   γ_noise = GaussianWhiteNoise(seed = 13, psd = noise_psd.γ), γ_meas = Measurement());
                input_wires = ("θ" => "θ_meas/truth", "γ" => "γ_meas/truth"),
                local_wires = ("θ_noise/y" => "θ_meas/noise", "γ_noise/y" => "γ_meas/noise"),
                output_wires = ("θ_meas/y" => "θ_meas", "γ_meas/y" => "γ_meas"))
    air_data = Group((; h_noise = GaussianWhiteNoise(seed = 7, psd = noise_psd.h), h_meas = Measurement(),
                        V_noise = GaussianWhiteNoise(seed = 11, psd = noise_psd.V), V_meas = Measurement());
                     input_wires = ("h" => "h_meas/truth", "V" => "V_meas/truth"),
                     local_wires = ("h_noise/y" => "h_meas/noise", "V_noise/y" => "V_meas/noise"),
                     output_wires = ("h_meas/y" => "h_meas", "V_meas/y" => "V_meas"))
    Group((; imu, ins, air_data);
          input_wires = ("q" => "imu/q", "θ" => "ins/θ", "γ" => "ins/γ", "h" => "air_data/h", "V" => "air_data/V"),
          output_wires = ("imu/q_meas" => "q_meas", "ins/θ_meas" => "θ_meas", "ins/γ_meas" => "γ_meas",
                          "air_data/h_meas" => "h_meas", "air_data/V_meas" => "V_meas"),
          sample_times = map(Relative, sensor_multipliers))
end
```

## The controllers

The cascade is a group of four
[`DiscretePID`](@ref Redstone.Library.DiscretePID)s, wired as the table says.
The two references and the four measurements come in as faces. The command of
each outer loop is the reference of the loop inside it. The two commands that
leave the group are the elevator's and the throttle's. The library's
[`Fn`](@ref Redstone.Library.Fn) applies a function to one signal. Here it negates the
pitch-rate loop's command into the elevator's.

The limits bring a hazard. While an inner loop sits on its limit, the loop
outside it sees an error it cannot remove, and its integral term keeps
growing. Against that, a controller takes a code from the loop inside it, which
says that the inner command is on a limit and on which side. The controller then
ignores an error that would push further against that limit. The sides agree because
every gain is positive. A higher reference always raises the inner command. Its keyword
`saturation` is that code, zero by default for a path with no limit. Given as
[`AsPort()`](@ref Redstone.Library.AsPort), the keyword becomes an input instead,
as any of the controller's parameters may. Each controller publishes its own code
as `saturated`. The pitch-rate and airspeed loops have no loop inside them and
keep the default. A controller on its own limit pulls its integral term back with
the time constant `Tt`.

Each controller takes its sensor's multiplier from the constant. Every entry
is written out, the pitch-rate loop's too, although its multiplier is 1.

```@example autopilot
import Redstone.Library: DiscretePID, AsPort, Fn

function cascade()
    pid(; gains...) = DiscretePID(; gains..., Tt = 0.02)
    Group((; h_ctl = pid(Kp = 0.01, Ki = 0.001, u_min = -0.26, u_max = 0.26, saturation = AsPort()),
             θ_ctl = pid(Kp = 2.0, Ki = 0.5, u_min = -0.5, u_max = 0.5, saturation = AsPort()),
             q_ctl = pid(Kp = 0.2, Ki = 0.4, u_min = -0.5, u_max = 0.5),
             V_ctl = pid(Kp = 0.2, Ki = 0.05, u_min = 0.0, u_max = 1.0),
             to_elevator = Fn{Float64}(-));
          input_wires = ("h_ref" => "h_ctl/r", "h_meas" => "h_ctl/y", "θ_meas" => "θ_ctl/y", "q_meas" => "q_ctl/y",
                         "V_ref" => "V_ctl/r", "V_meas" => "V_ctl/y"),
          local_wires = ("h_ctl/u" => "θ_ctl/r", "θ_ctl/u" => "q_ctl/r", "q_ctl/u" => "to_elevator/u",
                         "θ_ctl/saturated" => "h_ctl/saturation", "q_ctl/saturated" => "θ_ctl/saturation"),
          output_wires = ("to_elevator/y" => "δe", "V_ctl/u" => "δt"),
          sample_times = (h_ctl = Relative(sensor_multipliers.air_data), θ_ctl = Relative(sensor_multipliers.ins),
                          q_ctl = Relative(sensor_multipliers.imu), V_ctl = Relative(sensor_multipliers.air_data)))
end
```

## The actuators

A command does not move a control surface at once. Each actuator limits how
fast its command may change and then lags behind it. The library has both
parts, a discrete [`RateLimiter`](@ref Redstone.Library.RateLimiter) and a
continuous [`FirstOrderLag`](@ref Redstone.Library.FirstOrderLag). The
elevator moves at up to 1 rad/s with a lag of 50 ms. The throttle moves at up
to 0.5 per second with a lag of 0.5 s. Both start at the trim, which is why
the function takes the trim's solution. The limiters have no entry in any
`sample_times`, so they tick at every base tick.

```@example autopilot
import Redstone.Library: RateLimiter, FirstOrderLag

actuators(solution) =
    Group((; δe_limiter = RateLimiter(rising = 1.0, s0 = solution.δe), δe_lag = FirstOrderLag(τ = 0.05, x0 = solution.δe),
             δt_limiter = RateLimiter(rising = 0.5, s0 = solution.δt), δt_lag = FirstOrderLag(τ = 0.5, x0 = solution.δt));
          input_wires = ("δe_cmd" => "δe_limiter/u", "δt_cmd" => "δt_limiter/u"),
          local_wires = ("δe_limiter/y" => "δe_lag/u", "δt_limiter/y" => "δt_lag/u"),
          output_wires = ("δe_lag/y" => "δe", "δt_lag/y" => "δt"))
```

## The loop

The root holds the aircraft beside the three groups, and its wires follow a
signal once around the loop. The aircraft's outputs go to the sensing, the
measurements to the cascade, the commands to the actuators, and the actuators'
outputs back to the aircraft. The [root inputs](@ref g-root-input) are now the
two references.

The root declares no `sample_times`. The sensing and the cascade therefore
tick on the root's own grid, and a sensor and its controller tick together.
The keyword `noise_psd` goes down to the sensing, and a later block uses it to
switch the noise off.

```@example autopilot
autopilot(solution; noise_psd = sensor_noise_psd) =
    Group((; plant = Longitudinal(), sensing = sensing(; noise_psd), cascade = cascade(),
             actuators = actuators(solution));
          input_wires = ("h_ref" => "cascade/h_ref", "V_ref" => "cascade/V_ref"),
          local_wires = ("plant/q" => "sensing/q", "plant/θ" => "sensing/θ", "plant/γ" => "sensing/γ",
                         "plant/h" => "sensing/h", "plant/V" => "sensing/V",
                         "sensing/q_meas" => "cascade/q_meas", "sensing/θ_meas" => "cascade/θ_meas",
                         "sensing/h_meas" => "cascade/h_meas", "sensing/V_meas" => "cascade/V_meas",
                         "cascade/δe" => "actuators/δe_cmd", "cascade/δt" => "actuators/δt_cmd",
                         "actuators/δe" => "plant/δe", "actuators/δt" => "plant/δt"))
```

## The base tick

The model says how its rates relate and never how long a tick is. That is for
the deployment to say, and a deployment that does not say it is refused.

```@repl autopilot
Simulation(autopilot(solution); h_max = 1//400)
```

The message lists the model's sixteen discrete components, which are the
noises, the measurements, the controllers and the limiters. None of them has a
period in seconds until you pass [`Δt_base`](@ref g-dt_base). The loop of
chapter 4 needed none, because its one `Absolute` entry fixed the base tick.

Two time quantities now describe the deployment. The base tick is 5 ms, so the
IMU and the pitch-rate loop run at 200 Hz, the INS and the attitude loop at
50 Hz, and the air data system with its two loops at 10 Hz. The longest step,
`h_max`, is 2.5 ms, half a base tick. The aircraft then takes two steps per
tick, and the log holds a [boundary](@ref g-boundary) between two ticks of the
fastest loop.

`Simulation` has made a deployment out of its keywords since chapter 1. You
can make it yourself. [`build`](@ref) checks the tree and resolves its wires,
and [`Deployment`](@ref) adds the time quantities and prints the
[schedule](@ref g-schedule) that follows from them.

```@example autopilot
import Redstone: Deployment, build

deployment = Deployment(build(autopilot(solution)); h_max = 1//400, Δt_base = 1//200)
```

The `components` table has a row per discrete component. `D₀` is its period in
base ticks, 1, 4 or 20, and `Δt` is the same period in seconds. Every
component hangs from the anchor `A₀`, which is the base grid itself, so `Dₐ`
repeats `D₀`. The `Φ` columns and `τ` are phases, all zero in this model. The
[rate scopes](@ref g-rate-scope) are the groups that an entry of
`sample_times` names, here the three sensors. An entry that names a component,
as the cascade's four do, shows in that component's row. The chart covers one
period of the slowest rate, 20 base ticks, with a dot where a component ticks.
Each controller's row matches its sensor's.

## The initial condition

A path in a [condition](@ref g-condition) reaches into nested groups, as
`"cascade/h_ctl"` does. As in chapter 4, a controller sits still at the trim
only if its integral term already holds what it must command. For the altitude
loop that is the trim pitch angle, for the pitch-rate loop the trim elevator with
its sign changed,
and for the airspeed loop the trim throttle. The attitude loop commands a
pitch rate, which is zero in level flight, and keeps its default. The entry
`yf` is the state of a controller's derivative filter. Set to the value the
controller measures, it spares the filter a jump at the start. These
controllers have no derivative term, so the filter never reaches a command.
The references are the altitude and the airspeed of the trim.

```@example autopilot
import Redstone: at, combine

cruise(solution) = combine(set(u = (h_ref = 1000.0, V_ref = 50.0)),
                           at("plant", set(x = (θ = solution.θ,))),
                           at("cascade/h_ctl", set(s = (u_int = solution.θ, yf = 1000.0))),
                           at("cascade/q_ctl", set(s = (u_int = -solution.δe, yf = 0.0))),
                           at("cascade/V_ctl", set(s = (u_int = solution.δt, yf = 50.0))))
```

If the condition is right, nothing moves. To see that, switch every noise off
and fly a minute. `reads` takes the selectors of several names at once, as the
tap set of chapter 3 did.

```@example autopilot
import Redstone: init!, run!, series, reads, get_output

quiet = (q = 0.0, θ = 0.0, γ = 0.0, h = 0.0, V = 0.0)
resting = Simulation(autopilot(solution; noise_psd = quiet); h_max = 1//400, Δt_base = 1//200)
init!(resting, cruise(solution))
run!(resting; t_end = 60.0)
rest = series(resting, reads(get_output("plant", (:h, :V, :θ))))
(h = maximum(abs, rest.h .- 1000), V = maximum(abs, rest.V .- 50), θ = maximum(abs, rest.θ .- solution.θ))
```

The altitude, the airspeed and the pitch angle drift by rounding error at most.

## The altitude step

The chapter's flight is a climb. The altitude reference starts 50 m above the
aircraft, so the step is part of the condition, as it was in chapter 4.
`combine` would refuse a second value for `h_ref`. [`override`](@ref) lays
one condition over another, and where both write a value the later one wins.
The simulation is made from the deployment printed above, with every noise on.

```@example autopilot
import Redstone: override

sim = Simulation(deployment)
init!(sim, override(cruise(solution), set(u = (h_ref = 1050.0,))))
run!(sim; t_end = 120.0)
climb = series(sim, reads(get_output("plant", (:h, :V))))
```

```@example autopilot
using CairoMakie

fig = Figure()
ax_h = Axis(fig[1, 1]; ylabel = "h (m)")
ax_V = Axis(fig[2, 1]; ylabel = "V (m/s)", xlabel = "t (s)")
lines!(ax_h, climb.t, climb.h; color = :darkorange)
hlines!(ax_h, 1050.0; color = :darkorange, linestyle = :dash)
lines!(ax_V, climb.t, climb.V; color = :royalblue)
hlines!(ax_V, 50.0; color = :royalblue, linestyle = :dash)
linkxaxes!(ax_h, ax_V)
hidexdecorations!(ax_h; grid = false)
fig
```

The autopilot climbs the 50 m and settles on the new reference. The climb
costs airspeed at first, and the airspeed loop restores it with the throttle.

```@example autopilot
late = climb.t .>= 75
(peak = maximum(climb.h), within_1m = climb.t[findlast(h -> abs(h - 1050) > 1, climb.h)],
 V_excursion = maximum(abs, climb.V .- 50),
 late_h = maximum(abs, climb.h[late] .- 1050), late_V = maximum(abs, climb.V[late] .- 50))
```

The altitude peaks at 1050.06 m and stays within 1 m of the reference from
24.3 s on. The airspeed strays from 50 m/s by up to 3.9 m/s. After 75 s the
altitude stays within 0.08 m of the reference and the airspeed within
0.024 m/s. What is left is the sensors' noise.

## The sensors at work

The altitude loop never reads the altitude. It reads the air data system's
measurement, which carries the sensor's noise and changes ten times a second.
Two seconds of the steady flight show both. The measurement is the face
`h_meas` the air data system exports, read at the assembly's path.

```@example autopilot
air_data = series(sim, reads(h = get_output("plant", :h), h_meas = get_output("sensing/air_data", :h_meas)))
window = findall(t -> 60 <= t <= 62, air_data.t)

fig = Figure()
ax = Axis(fig[1, 1]; xlabel = "t (s)", ylabel = "h (m)")
lines!(ax, air_data.t[window], air_data.h[window]; color = :darkorange)
stairs!(ax, air_data.t[window], air_data.h_meas[window]; color = :black, step = :post)
fig
```

The measurement, in black, jumps at each tick of the air data system and holds
until the next.

The noise at the ticks should have the deviation that its density declares.

```@example autopilot
ticks = findall(t -> isinteger(round(10t; digits = 9)), air_data.t)[2:end]
noise = air_data.h_meas[ticks] - air_data.h[ticks]
(measured = sqrt(sum(abs2, noise) / length(noise)), declared = sqrt(sensor_noise_psd.h / 0.1))
```

Over the run's 1200 ticks the noise has a deviation of 0.132 m. Its density
gives 0.134 m at 10 Hz.

## The diagram

The model is now a tree four levels deep, and its wiring reads better as a
picture. [RedstoneInspector](https://github.com/e271828e/RedstoneInspector.jl),
a separate package, draws a model as the block diagram that its groups
declare. This is the cascade of this chapter, colored by rate.

[![The cascade level of the autopilot, colored by rate](https://e271828e.github.io/RedstoneInspector.jl/img/cascade.png)](https://e271828e.github.io/RedstoneInspector.jl/?example=autopilot_deployment#level=cascade)

The picture links to the same diagram in your browser, with nothing to
install. There you can move up to the root and down into each group. With the
package installed, two lines draw your own deployment.

```julia
import RedstoneInspector: inspect
inspect(deployment)
```

## Where this chapter ends

The examples package ships this chapter's functions as `autopilot` and
`cruise`, with the groups, the component and the two constants they are made
of. The same climb on the shipped functions gives the same altitude, bit for
bit.

```@example autopilot
import RedstoneExamples

shipped = Simulation(RedstoneExamples.autopilot(solution); h_max = 1//400, Δt_base = 1//200)
init!(shipped, override(RedstoneExamples.cruise(solution), set(u = (h_ref = 1050.0,))))
run!(shipped; t_end = 120.0)
series(shipped, reads(h = get_output("plant", :h))).h == climb.h
```

From here on, import the shipped names.

```julia
import RedstoneExamples: autopilot, cruise
```
