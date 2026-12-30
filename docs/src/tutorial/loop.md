```@meta
CurrentModule = Redstone
```

# A first loop

This chapter puts the aircraft under its first controller, a PID that holds
the pitch angle with the elevator. You build the loop as a tree of three
[components](@ref g-component), design it in continuous time, and check its
margins with the matrices of [chapter 3](linearize.md). You then run the same
law as a flight computer would, once every 20 ms, and measure what the
sampling costs. The chapter ends with the two step responses on one plot,
0.002 rad apart.

## The operating point

The loop holds the aircraft about the level flight of [chapter 2](trim.md), so
the chapter starts by trimming the aircraft alone. The simulation `sim` stays
at that trim, and a later section linearizes it there.

```@example loop
import Redstone: Simulation, trim!, set
import RedstoneExamples: Longitudinal, level_flight, longitudinal_taps

sim = Simulation(Longitudinal(); h_max = 1//100)
solution = trim!(sim, level_flight()).solution
```

## The loop as a group

The controller is a PID with no derivative term. It reads the pitch angle `θ`
and a reference `θ_ref`, and its command `u` moves the elevator.

```math
\begin{aligned}
u &= K_p\, (\theta_{ref} - \theta) + K_i \int (\theta_{ref} - \theta)\, dt \\
\delta_e &= -u
\end{aligned}
```

The gains are ``K_p = 2`` and ``K_i = 1`` per second, those of the
[aircraft's companion](https://github.com/e271828e/Redstone.jl/blob/master/design/companions/longitudinal_aircraft.md#4-the-closed-loop).
Both are positive, so the controller commands nose up. A positive elevator
pitches the nose down, so the command changes sign on its way to the elevator.

You do not write this law. The standard library, `Redstone.Library`, ships it
as [`PID`](@ref Redstone.Library.PID), a
[library component](@ref g-library-component) made of the same declarations as
your aircraft. Its inputs are the reference `r` and the measurement `y`, and
its output is the command `u`. Its integral term is a state named `u_int`. The
library also ships the sign change. [`Fn`](@ref Redstone.Library.Fn) applies a
function to one signal, its input `u`, and its output is `y`.

Until now the aircraft was the whole model. To put several components in one
model you need an [assembly](@ref g-assembly), a component that holds children
and wires them together and has no dynamics of its own. [`Group`](@ref) builds
one from a `NamedTuple` of children. A child's name is its path under the
group, here `"plant"`, `"θ_ctl"` and `"to_elevator"`, and a
[port](@ref g-port) of a child is written `"plant/θ"`.

Two lists of wires connect the children. The [`local_wires`](@ref) join an
output of one child to an input of another. Here they close the loop. One
takes the aircraft's pitch angle to the controller's measurement, and the
other two take the controller's command to the elevator through the sign
change. The
[`input_wires`](@ref) lead from the group's own inputs to its children. This
group is the root, so its inputs are the model's
[root inputs](@ref g-root-input), the reference `θ_ref` and the throttle `δt`.
The elevator is no longer one of them, since the controller feeds it. Every
input of every child must be fed by one wire, and a model that leaves one open
is refused.

```@example loop
import Redstone: Group
import Redstone.Library: PID, Fn

gains = (Kp = 2.0, Ki = 1.0)
model = Group((; plant = Longitudinal(), θ_ctl = PID(; gains...), to_elevator = Fn{Float64}(-));
              input_wires = ("θ_ref" => "θ_ctl/r", "δt" => "plant/δt"),
              local_wires = ("plant/θ" => "θ_ctl/y", "θ_ctl/u" => "to_elevator/u", "to_elevator/y" => "plant/δe"))

loop = Simulation(model; h_max = 1//200)
```

The group is the simulation's root, where the aircraft alone used to be. The
simulation takes steps of 5 ms. Later in the chapter a controller acts every
20 ms, and the log then holds four [boundaries](@ref g-boundary) for each of
its actions.

## A condition on a tree

A [condition](@ref g-condition) now has to reach two components.
[`set`](@ref) still writes one level of the tree in that level's own names.
Two more functions place the pieces and join them. [`at`](@ref) moves a
condition to a path, so `at("plant", set(x = …))` names the aircraft's states.
[`combine`](@ref) merges several conditions into one, and it refuses two that
write the same value.

The condition below has three parts. At the root, `set(u = …)` gives the two
root inputs. Under `"plant"` it sets the trim pitch angle and leaves the other
states at their defaults, which are level flight at 50 m/s. Under `"θ_ctl"` it
sets the controller's integral term. In level flight the error is zero, so the
integral term alone commands the elevator, and it must start at the trim
elevator with its sign changed. Left at zero, it would start the flight with
the elevator centered.

The function takes the reference. With the trim pitch angle it gives the loop
at rest, and later in the chapter it gives the loop a step to follow.

```@example loop
import Redstone: init!, at, combine, state

trim_point(θ_ref) = combine(set(u = (; θ_ref, δt = solution.δt)),
                            at("plant", set(x = (θ = solution.θ,))),
                            at("θ_ctl", set(x = (u_int = -solution.δe,))))

init!(loop, trim_point(solution.θ))
state(loop, "θ_ctl")
```

[`state`](@ref) reads the controller's state at its path. The integral term
holds the trim elevator with its sign changed. The other state, `yf`, filters
the derivative term, which this controller does not use.

## The closed loop's modes

With the loop at rest on the trim you can linearize it, as chapter 3
linearized the aircraft. The [tap set](@ref g-taps) now selects each state at
its component's path. It takes four of the aircraft's states and the
controller's integral term `u_int`. The altitude is left out. It feeds
nothing back, and its zero eigenvalue would make `A` singular, where the gain
computed below needs the inverse of `A`. The one input is the reference, and
the one output is the pitch angle.

```@example loop
import Redstone: linearize, labeled, taps, get_state, get_input, get_output
import ComponentArrays

loop_taps = taps(x = (; get_state("plant", (:V, :γ, :θ, :q))..., u_int = get_state("θ_ctl", :u_int)),
                 u = (θ_ref = get_input("", :θ_ref),),
                 y = (θ = get_output("plant", :θ),))
closed = labeled(linearize(loop, loop_taps))
```

The `ẋ₀` column confirms that the loop is at rest. Its largest entry is 1e-15,
a residual of the trim.

The matrices show the controller. Row `q` of `A` holds 24.5 in the `u_int`
column, the command's effect on the pitching acceleration. Row `u_int` holds −1
in the `θ` column. That is `-Ki`, since the integral term accumulates `Ki` times
the error.

The eigenvalues of `A` are the modes of the closed loop.

```@example loop
using LinearAlgebra: eigvals

λ = eigvals(closed.A)
```

All five lie in the left half plane, so the loop is stable. The complex pair
is the short period.

```@example loop
[(ωn = abs(s), ζ = -real(s) / abs(s)) for s in λ if imag(s) > 0]
```

The controller moved it. Chapter 3 found the short period at 5.43 rad/s with a
damping ratio of 0.57. The loop makes it faster, at 8.32 rad/s, and much less
damped, at 0.25. The three real eigenvalues replace the phugoid and the
integral term.

A constant reference should be followed with no steady error, which is the
integral term's job. The steady response of a linear model to a constant input
is ``D - C A^{-1} B``.

```@example loop
(closed.D - closed.C * (closed.A \ closed.B))[1]
```

The gain from the reference to the pitch angle is 1.

## The margins

The closed loop is the aircraft and two gains, so you can assemble its
matrices without the framework. Take the aircraft's own `A` and `B` from the
tap set of chapter 3. Keep the four states. Let `b` be the elevator's column
with its sign changed, the column of the command `u`, and let the row vector
`c` pick the pitch angle. The controller then adds one state and two equations.

```math
\begin{aligned}
u &= K_p\, (\theta_{ref} - c\, x) + \xi \\
\dot \xi &= K_i\, (\theta_{ref} - c\, x)
\end{aligned}
```

A labeled matrix takes a vector of labels as an index, which selects the four
states by name.

```@example loop
(; Kp, Ki) = gains
open_loop = labeled(linearize(sim, longitudinal_taps()))
states = [:V, :γ, :θ, :q]
A = open_loop.A[states, states]
b = -open_loop.B[states, :δe]
c = [0 0 1 0]

A_hand = [A - Kp * b * c  b
          -Ki * c         0]
B_hand = [Kp * b; Ki]
(maximum(abs, A_hand - closed.A), maximum(abs, B_hand - closed.B))
```

The two pairs of matrices agree entry for entry. The linearization of the tree
is the one you would write by hand from its parts.

The eigenvalues say that the loop is stable, and the margins say by how much.
Cut the loop at the command and follow a sinusoid once around it. It passes
through the aircraft from the command to the pitch angle,
``G(s) = c\, (sI - A)^{-1} b``, and through the controller,
``K(s) = K_p + K_i / s``. The product ``L = K G`` is the loop transfer. The
crossover frequency ``\omega_c`` is where its magnitude falls through 1. The
phase margin is the distance of its phase from −180° there. The delay margin
is the pure delay that would use that phase up, the phase margin over
``\omega_c``. The block evaluates `L` on a fine grid of frequencies.

```@example loop
using LinearAlgebra: I

G(s) = (c * ((s * I - A) \ b))[1]
K(s) = Kp + Ki / s
L(s) = K(s) * G(s)

ω = exp10.(range(-1, 2; length = 30001))
ω_c = ω[findfirst(w -> abs(L(im * w)) < 1, ω)]
phase_margin = 180 + rad2deg(angle(L(im * ω_c)))
(ω_c = ω_c, phase_margin = phase_margin, delay_margin = deg2rad(phase_margin) / ω_c,
 phase_range = extrema(w -> rad2deg(angle(L(im * w))), ω))
```

The loop crosses over at 7.4 rad/s with a phase margin of 38.7°. A delay of
92 ms anywhere in the loop would bring it to the edge of instability. Over the
whole grid the phase never reaches −180°, so raising the gain alone cannot
destabilize this loop.

## The step

Now fly the nonlinear loop. The reference starts 0.05 rad above the trim and
everything else starts at rest, so the step is part of the condition.
`init!` starts the same simulation again from it.

```@example loop
import Redstone: run!, series, reads

init!(loop, trim_point(solution.θ + 0.05))
run!(loop; t_end = 9.0)
continuous = series(loop, reads(θ = get_output("plant", :θ)))
```

```@example loop
using CairoMakie

fig = Figure()
ax = Axis(fig[1, 1]; xlabel = "t (s)", ylabel = "θ (rad)")
lines!(ax, continuous.t, continuous.θ; color = :seagreen)
hlines!(ax, solution.θ + 0.05; color = :seagreen, linestyle = :dash)
fig
```

The pitch angle overshoots its reference, drawn dashed, and rings for about
two seconds. It then closes the last of the gap slowly, at the pace of the
slowest eigenvalue above, −0.05 rad/s.

```@example loop
peak = maximum(continuous.θ)
(peak = peak, at = continuous.t[argmax(continuous.θ)], overshoot = (peak - solution.θ) / 0.05 - 1)
```

It peaks at 0.0799 rad after 0.42 s, an overshoot of 20% of the step.

## The discrete tier

A flight computer does not compute its law continuously. It runs it at fixed
instants, its [ticks](@ref g-tick), and holds each command until the next one.
This is the discrete [tier](@ref g-tier) of the framework, and the library
ships the same law for it as
[`DiscretePID`](@ref Redstone.Library.DiscretePID).

A discrete component takes its rate from the assembly that holds it, through
the declaration [`sample_times`](@ref). An [`Absolute`](@ref) entry gives a
period in seconds. Here it says that this controller runs every 20 ms,
whatever else the model holds.

The function below is the chapter's model in one definition. Its keyword picks
the tier, and the rest is the group you built above.

```@example loop
import Redstone: Absolute
import Redstone.Library: DiscretePID

function pitch_hold(; discrete = false)
    gains = (Kp = 2.0, Ki = 1.0)
    Group((; plant = Longitudinal(), θ_ctl = discrete ? DiscretePID(; gains...) : PID(; gains...),
             to_elevator = Fn{Float64}(-));
          input_wires = ("θ_ref" => "θ_ctl/r", "δt" => "plant/δt"),
          local_wires = ("plant/θ" => "θ_ctl/y", "θ_ctl/u" => "to_elevator/u", "to_elevator/y" => "plant/δe"),
          sample_times = discrete ? (θ_ctl = Absolute(1//50),) : (;))
end
```

Build the discrete loop with the same `h_max`.

```@example loop
discrete_loop = Simulation(pitch_hold(discrete = true); h_max = 1//200)
```

The deployment line has a new entry, [`Δt_base`](@ref g-dt_base). Every
discrete component ticks on one grid of instants, the base ticks, and
`Δt_base` is the grid's spacing. You passed none, so the framework derived it
from the one rate the model states, a fiftieth of a second. The base tick is
independent of `h_max`. No step crosses a tick, so the framework divides the
20 ms between two ticks into the fewest equal steps that `h_max` allows. The
aircraft still takes a step every 5 ms, and the controller ticks at every
fourth.

The condition of the continuous loop no longer fits.

```@repl loop
init!(discrete_loop, trim_point(solution.θ + 0.05))
```

The message names the entry that failed and the reason. A discrete component
has no `x`, since nothing integrates it. Its state is `s`, a
[store](@ref g-store) that the component's own update rewrites at each tick.
The discrete controller keeps its integral term there, so the condition says
`set(s = …)`.

```@example loop
discrete_point(θ_ref) = combine(set(u = (; θ_ref, δt = solution.δt)),
                                at("plant", set(x = (θ = solution.θ,))),
                                at("θ_ctl", set(s = (u_int = -solution.δe,))))

init!(discrete_loop, discrete_point(solution.θ + 0.05))
run!(discrete_loop; t_end = 9.0)
discrete = series(discrete_loop, reads(θ = get_output("plant", :θ), δe = get_output("to_elevator")))
```

The series also reads the elevator, which shows the sampling.

```@example loop
ticks = discrete.t[2:end][diff(discrete.δe) .!= 0]
(first = ticks[1:5], changes = length(ticks))
```

The log holds a boundary every 5 ms, and the command changes only every 20 ms,
450 times in 9 s. Between two ticks it holds.

## Linearizing the discrete loop

The discrete loop is the one that flies, so try to linearize it with the same
tap set.

```@repl loop
linearize(discrete_loop, loop_taps)
```

Both taps that touch the controller are refused, the reference it reads and
the integral term it keeps. A linearization describes how the model responds
to small changes at one instant. A discrete component does not respond within
an instant. It holds its outputs until its next tick, and the linearization
holds it frozen. So you design on the continuous loop and deploy the discrete
one. What remains is to measure how far apart the two are.

## The gap between the tiers

```@example loop
fig = Figure()
ax = Axis(fig[1, 1]; xlabel = "t (s)", ylabel = "θ (rad)")
lines!(ax, continuous.t, continuous.θ; color = :seagreen)
lines!(ax, discrete.t, discrete.θ; color = :black, linestyle = :dash)
fig
```

The discrete loop, drawn dashed in black, overshoots a little more.

```@example loop
(peaks = (continuous = maximum(continuous.θ), discrete = maximum(discrete.θ)),
 gap = maximum(abs, continuous.θ - discrete.θ))
```

The peak rises from 0.0799 to 0.0820 rad, and the two responses never differ
by more than 0.0021 rad.

The margins explain the difference. A controller that samples every ``T`` and
holds its command delivers, on average, a command that is ``T/2`` old. To
signals much slower than the sampling it looks like the continuous law behind
a delay of 10 ms. That is a ninth of the delay margin.

You can check this on the hand-built loop. Put a delay ``\tau = T/2`` between
the controller and the aircraft, in its first-order Padé form
``(1 - s\tau/2) / (1 + s\tau/2)``, which costs one more state `z`. With `v`
the controller's command, the delayed command is ``2z - v``, and
``\dot z = 2\, (v - z) / \tau``. The response of a linear model at rest to a
step is ``C A^{-1} (e^{At} - I) B`` times the step.

```@example loop
τ = 1 / 100
A_delay = [A + Kp * b * c    -b      2b
           -Ki * c           0       0
           -2Kp / τ * c      2 / τ   -2 / τ]
B_delay = [-Kp * b; Ki; 2Kp / τ]
C_delay = [c 0 0]
step_delay(t) = 0.05 * (C_delay * (A_delay \ ((exp(A_delay * t) - I) * B_delay)))[1]

(phase_cost = rad2deg(ω_c * τ), continuous = maximum(continuous.θ),
 delayed = solution.θ + maximum(step_delay, 0:0.001:9), discrete = maximum(discrete.θ))
```

The delay costs 4.2° of the 38.7° of phase margin. The delayed linear loop
peaks at 0.08205 rad and the discrete flight at 0.08200 rad, where the
continuous flight peaked at 0.07991 rad. Half a sample of delay accounts for
what the sampling cost.

## Where this chapter ends

The examples package ships this chapter's function as `pitch_hold`. The
discrete step on the shipped function gives the same pitch angle, bit for bit.

```@example loop
import RedstoneExamples

shipped = Simulation(RedstoneExamples.pitch_hold(discrete = true); h_max = 1//200)
init!(shipped, discrete_point(solution.θ + 0.05))
run!(shipped; t_end = 9.0)
series(shipped, reads(θ = get_output("plant", :θ))).θ == discrete.θ
```

From here on, import the shipped name.

```julia
import RedstoneExamples: pitch_hold
```
