```@meta
CurrentModule = Redstone
```

# The aircraft

This chapter builds the model the rest of the tutorial flies, an aircraft
moving in its vertical plane. You write its five equations of motion as one
[component](@ref g-component), make that component the whole model, look at it
as a diagram, and fly it for two minutes from a state that is not an
equilibrium. The chapter ends at a plot of the oscillation that follows, in
which the aircraft trades airspeed for altitude every 27 seconds.

## The equations

The aircraft is a rigid body confined to its plane of symmetry. It has five
states.

| State | Meaning | Unit |
|:---|:---|:---|
| `V` | airspeed | m/s |
| `γ` | flight path angle, the velocity's angle above the horizon | rad |
| `θ` | pitch angle, the body axis's angle above the horizon | rad |
| `q` | pitch rate | rad/s |
| `h` | altitude | m |

The angle of attack is the angle between the body axis and the velocity,
``\alpha = \theta - \gamma``. There are two controls. The elevator deflection `δe` is in
radians, and a positive deflection pitches the nose down. The throttle `δt`
runs from 0 to 1.

With the dynamic pressure ``\bar q = \tfrac{1}{2} \rho V^2``, the lift, the drag,
the pitching moment and the thrust are

```math
\begin{aligned}
L &= \bar q\, S\, C_L & C_L &= C_{L0} + C_{L\alpha}\, \alpha \\
D &= \bar q\, S\, C_D & C_D &= C_{D0} + k\, C_L^2 \\
M &= \bar q\, S\, \bar c\, C_m & C_m &= C_{m0} + C_{m\alpha}\, \alpha + C_{mq}\, \frac{q\, \bar c}{2V} + C_{m\delta_e}\, \delta_e \\
T &= \delta_t\, T_{max}
\end{aligned}
```

and the equations of motion are

```math
\begin{aligned}
\dot V &= (T \cos\alpha - D) / m - g \sin\gamma \\
\dot \gamma &= (L + T \sin\alpha) / (m V) - g \cos\gamma / V \\
\dot \theta &= q \\
\dot q &= M / I_{yy} \\
\dot h &= V \sin\gamma
\end{aligned}
```

The air density and the gravity are constant, and the air is still. The
[aircraft's companion](https://github.com/e271828e/Redstone.jl/blob/master/design/companions/longitudinal_aircraft.md)
explains each term and the parameters, which are those of a light
single-engine aircraft.

## The component

A component is a plain struct that subtypes [`AbstractComponent`](@ref). Its
fields are its parameters. The aircraft is a
[continuous component](@ref g-continuous-component), one whose state follows a
differential equation. You say so by adding methods to five functions of the
framework, the component's declarations.

- [`x_init`](@ref) returns the state, by name, at its default values.
- [`u_types`](@ref) and [`y_types`](@ref) name the inputs and the outputs and
  give their types.
- [`y_state`](@ref) computes the outputs.
- [`x_deriv`](@ref) computes the state's derivative.

The last two receive a [bundle](@ref g-bundle), a `NamedTuple` that holds what
the function may read. `y_state` gets the state `x` and no inputs. The
framework therefore knows that no output of this component responds to an
input within the same instant. `x_deriv` gets the inputs `u` as well.

Julia adds a method to another module's function only when that function is
imported by name, so the block imports each declaration it extends.

```@example aircraft
import Redstone: AbstractComponent, x_init, u_types, y_types, y_state, x_deriv

const g = 9.81

@kwdef struct Longitudinal <: AbstractComponent
    m::Float64 = 1000.0
    S::Float64 = 16.0
    c̄::Float64 = 1.5
    Iyy::Float64 = 1800.0
    T_max::Float64 = 2500.0
    ρ::Float64 = 1.225
    CL0::Float64 = 0.3
    CLα::Float64 = 5.0
    CD0::Float64 = 0.03
    k::Float64 = 0.05
    Cm0::Float64 = 0.05
    Cmα::Float64 = -1.0
    Cmq::Float64 = -12.0
    Cmδe::Float64 = -1.2
end

x_init(::Longitudinal) = (V = 50.0, γ = 0.0, θ = 0.0, q = 0.0, h = 1000.0)
u_types(::Longitudinal) = (δe = Float64, δt = Float64)
y_types(::Longitudinal) = (V = Float64, γ = Float64, θ = Float64, q = Float64, h = Float64,
                           α = Float64)

y_state(::Longitudinal, (; x)) = (V = x.V, γ = x.γ, θ = x.θ, q = x.q, h = x.h,
                                  α = x.θ - x.γ)

function x_deriv(plant::Longitudinal, (; x, u))
    (; m, S, c̄, Iyy, T_max, ρ, CL0, CLα, CD0, k, Cm0, Cmα, Cmq, Cmδe) = plant
    (; V, γ, θ, q) = x
    (; δe, δt) = u
    α = θ - γ
    q̄ = 0.5 * ρ * V^2
    CL = CL0 + CLα * α
    Cm = Cm0 + Cmα * α + Cmq * q * c̄ / (2V) + Cmδe * δe
    lift = q̄ * S * CL
    drag = q̄ * S * (CD0 + k * CL^2)
    moment = q̄ * S * c̄ * Cm
    thrust = δt * T_max
    (V = (thrust * cos(α) - drag) / m - g * sin(γ),
     γ = (lift + thrust * sin(α)) / (m * V) - g * cos(γ) / V,
     θ = q,
     q = moment / Iyy,
     h = V * sin(γ))
end

x_deriv(Longitudinal(), (x = x_init(Longitudinal()), u = (δe = 0.0, δt = 0.5)))
```

The declarations are ordinary functions, and the last line calls one. It
returns the derivative at the default state with the elevator centered and
half throttle. The airspeed, the flight path and the pitch rate all have a
rate there, so the default state is not an equilibrium.

## The root and the frame

A model is a tree of components. A component with no children, such as
`Longitudinal`, is a [primitive](@ref g-primitive), and a primitive may be the
whole tree, its root. The root's inputs are the
[root inputs](@ref g-root-input), the inputs the model takes from outside.
Every part of a tree is addressed by its path, and the root's path is the
empty string `""`.

A simulation advances in [frames](@ref g-frame) of a fixed period,
[`Δt_frame`](@ref g-dt_frame). At the start of each frame the values written
to the root inputs take effect, and at its end the simulation publishes a
[snapshot](@ref g-snapshot) of every output. The period has no default, since
only you know how often the model must be seen and commanded. It is a rational
number of seconds or an integer, never a float, so that the simulation's
instants are exact.

The frame period belongs to a [deployment](@ref g-deployment), the built model
placed on its time grid. [`Deployment`](@ref) takes the root component and the
frame period.

```@example aircraft
import Redstone: Deployment

deployment = Deployment(Longitudinal(); Δt_frame = 1//100)
```

The first line shows the frame of 10 ms beside two defaults. [`RK4`](@ref) is
a fourth-order Runge–Kutta method, and `h_max`, the longest step it may take,
equals the frame, so each frame is one integration step.
[Chapter 3](linearize.md) changes both. The four entries after the semicolon
concern events and step-size control, and the tutorial leaves them at their
defaults.

## The diagram

[RedstoneInspector](https://github.com/e271828e/RedstoneInspector.jl) draws a
deployment as a block diagram.

```julia
import RedstoneInspector: inspect
inspect(deployment)
```

The call starts a local server and opens the page pictured below in your
browser. The picture links to the same page on the web, drawn from the
examples package's copy of the component.

[![The aircraft as the inspector draws it](https://e271828e.github.io/RedstoneInspector.jl/img/longitudinal.png)](https://e271828e.github.io/RedstoneInspector.jl/?example=longitudinal_deployment)

The picture is your declarations read back. The box is the component, with the
inputs of `u_types` at its left and the outputs of `y_types` at its right. The
two tags at the far left are the root inputs, and the circles at the far right
are the model's outputs. The pane at the right lists the struct's fields as
the component's parameters, and each input and output with its type.

## The simulation

[`Simulation`](@ref) takes the deployment.

```@example aircraft
import Redstone: Simulation

sim = Simulation(deployment)
```

The simulation is built and holds no state yet. Its deployment line is the
print above, shortened. `Simulation(Longitudinal(); Δt_frame = 1//100)` makes
the deployment itself, and the next chapters write it that way.

## A condition to start from

[`init!`](@ref) gives the simulation its initial state. Called with nothing
else, it is refused.

```@repl aircraft
import Redstone: init!
init!(sim)
```

Every state has the default that `x_init` declares. A root input has none, so
you must give each one a value.

You give values through a [condition](@ref g-condition), which says what to
set and where. A condition is sparse. It names only what differs from the
declared defaults. [`set`](@ref) builds one. It sets values at one level of
the tree, in that level's own names. At this model's root, `set(x = …)` names
the aircraft's states and `set(u = …)` the root inputs.

The flight starts 5 m/s fast. The pitch angle, the elevator and the throttle
are those that hold level flight at 50 m/s. They are typed in here, and
[chapter 2](trim.md) computes them.

```@example aircraft
import Redstone: set, state

start = set(x = (V = 55.0, θ = 0.019930), u = (δe = 0.025058, δt = 0.37234))
init!(sim, start)
state(sim, "")
```

[`state`](@ref) reads the aircraft's state back at the root's path. The
condition set two of its fields, and the other three kept their defaults.

## The flight

[`run!`](@ref) advances the simulation frame by frame until something ends the
run. Here that is the end time.

```@example aircraft
import Redstone: run!

run!(sim; t_end = 120.0)
sim
```

The run took 12 000 frames. The [log](@ref g-log) holds 12 001
[boundaries](@ref g-boundary), the initial one and one per frame.

[`series`](@ref) gathers the log into columns. It takes a
[read set](@ref g-read-set), which [`reads`](@ref) builds from labeled
[selectors](@ref g-selector). A selector names one value in the tree, and
[`get_output`](@ref) names an output of a component by its path, here the
root's.

```@example aircraft
import Redstone: series, reads, get_output

flight = series(sim, reads(V = get_output("", :V), h = get_output("", :h)))
```

Each label is a column, read as a property beside the time `t`.

```@example aircraft
using CairoMakie

fig = Figure()
ax_V = Axis(fig[1, 1]; ylabel = "V (m/s)")
ax_h = Axis(fig[2, 1]; ylabel = "h (m)", xlabel = "t (s)")
lines!(ax_V, flight.t, flight.V; color = :royalblue)
lines!(ax_h, flight.t, flight.h; color = :darkorange)
linkxaxes!(ax_V, ax_h)
hidexdecorations!(ax_V; grid = false)
fig
```

The aircraft starts with more speed than level flight needs, so it climbs. The
climb costs it speed, it sinks again, and the cycle repeats while it slowly
dies out. This exchange between kinetic and potential energy is the phugoid.
The altitude swings about a level above its start, since the extra airspeed
has become height. Three numbers describe it.

```@example aircraft
upward = [flight.t[i] for i in 2:length(flight.t)
          if flight.V[i - 1] < 50.0 <= flight.V[i]]

(V = extrema(flight.V), climb = maximum(flight.h) - 1000.0, periods = diff(upward))
```

The airspeed swings between 45.9 and 55 m/s. The aircraft climbs 46 m above
its start. The airspeed rises through 50 m/s every 27.3 s, which is the
period of the oscillation.

## Where this chapter ends

The examples package ships this chapter's component as `Longitudinal`. The
same flight on the shipped component gives the same airspeed, bit for bit.

```@example aircraft
import RedstoneExamples

shipped = Simulation(RedstoneExamples.Longitudinal(); Δt_frame = 1//100)
init!(shipped, start)
run!(shipped; t_end = 120.0)
series(shipped, reads(V = get_output("", :V))).V == flight.V
```

From here on, import the shipped name.

```julia
import RedstoneExamples: Longitudinal
```
