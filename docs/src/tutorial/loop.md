```@meta
CurrentModule = Redstone
```

# A first loop

This chapter puts the aircraft under its first controllers. A fast loop damps
the pitching motion with the elevator, and a slower loop around it holds the
pitch angle. You build the two as a tree of [components](@ref g-component),
design them in continuous time, and check them against the matrices of
[chapter 3](linearize.md). You then run the same laws as a flight computer
would, once every 20 ms, and measure what the sampling costs. The chapter ends
with the two step responses on one plot, 0.0005 rad apart.

## The operating point

The loops hold the aircraft about the level flight of [chapter 2](trim.md), so
the chapter starts by trimming the aircraft alone. The simulation `sim` stays
at that trim, and a later section linearizes it there.

```@example loop
import Redstone: Simulation, trim!, set
import RedstoneExamples: Longitudinal, level_flight, longitudinal_taps

sim = Simulation(Longitudinal(); h_max = 1//100)
solution = trim!(sim, level_flight()).solution
```

## The two loops

Chapter 3 found the short period, the aircraft's fast pitching motion, with a
damping ratio of 0.57. A controller that moved the elevator from the pitch angle
alone would make that motion faster and less damped. So the first loop is a pitch
damper. It reads the pitch rate `q` and moves the elevator to hold the rate at a
reference. The second loop goes around it. It reads the pitch angle `θ` and
commands the first loop's reference.

Each controller is a PID with no derivative term. The outer one turns the error
of the pitch angle into a pitch rate, and the inner one turns the error of the
pitch rate into a command `u` for the elevator.

```math
\begin{aligned}
q_{ref} &= K_{p\theta}\, (\theta_{ref} - \theta) + K_{i\theta} \int (\theta_{ref} - \theta)\, dt \\
u &= K_{pq}\, (q_{ref} - q) + K_{iq} \int (q_{ref} - q)\, dt \\
\delta_e &= -u
\end{aligned}
```

The gains are 2.0 and 0.5 for the pitch angle, and 0.4 and 1.2 for the pitch
rate. Such gains usually come from a linear model like chapter 3's, by a design
technique, and [ControlSystems](https://github.com/JuliaControl/ControlSystems.jl)
is a Julia package for that work. Here they are given, by the
[aircraft's companion](https://github.com/e271828e/Redstone.jl/blob/master/design/companions/longitudinal_aircraft.md#4-the-closed-loop),
and the chapter checks what they do. All four are positive, so the inner
controller commands nose up. A positive elevator pitches the nose down, so the
command changes sign on its way to the elevator.

You do not write these laws. The standard library, `Redstone.Library`, ships
them as [`PID`](@ref Redstone.Library.PID), a
[library component](@ref g-library-component) made of the same declarations as
your aircraft. Its inputs are the reference `r` and the measurement `y`, and
its output is the command `u`. Its integral term is a state named `u_int`. The
library also ships the sign change. [`Fn`](@ref Redstone.Library.Fn) applies a
function to one signal, its input `u`, and its output is `y`. `Fn{Float64}(-)`
negates a signal of type `Float64`.

## The loops as a group

Until now the aircraft was the whole model. To put several components in one
model you need an [assembly](@ref g-assembly), a component that holds children
and wires them together and has no dynamics of its own. [`Group`](@ref) builds
one from a `NamedTuple` of children. A child's name is its path under the
group, as `"plant"` and `"q_ctl"` are here, and a [port](@ref g-port) of a child
is written `"plant/θ"`.

Two lists of wires connect the children. The [`local_wires`](@ref) join an
output of one child to an input of another. Two of them take the aircraft's
pitch angle and pitch rate to the controllers that measure them. One takes the
outer controller's command to the inner one's reference, and the last two take
the inner command to the elevator through the sign change. The
[`input_wires`](@ref) lead from the group's own inputs to its children. This
group is the root, so its inputs are the model's
[root inputs](@ref g-root-input), the reference `θ_ref` and the throttle `δt`.
The elevator is no longer one of them, since a controller feeds it. Every
input of every child must be fed by one wire, and a model that leaves one open
is refused.

```@example loop
import Redstone: Group, Deployment
import Redstone.Library: PID, Fn

θ_gains = (Kp = 2.0, Ki = 0.5)
q_gains = (Kp = 0.4, Ki = 1.2)
model = Group((; plant = Longitudinal(), θ_ctl = PID(; θ_gains...), q_ctl = PID(; q_gains...),
                 to_elevator = Fn{Float64}(-));
              input_wires = ("θ_ref" => "θ_ctl/r", "δt" => "plant/δt"),
              local_wires = ("plant/θ" => "θ_ctl/y", "plant/q" => "q_ctl/y", "θ_ctl/u" => "q_ctl/r",
                             "q_ctl/u" => "to_elevator/u", "to_elevator/y" => "plant/δe"))

deployment = Deployment(model; h_max = 1//200)
```

The group takes the place of the aircraft as the root of the deployment. The
longest step is 5 ms. Later in the chapter the controllers act every 20 ms, and
the log then holds four [boundaries](@ref g-boundary) for each of their actions.

Draw the model, as in [chapter 1](aircraft.md).

```julia
import RedstoneInspector: inspect
inspect(deployment)
```

The picture has a box for each child and a line for each wire, so it is the block
diagram of the two loops. The inner one runs from `q_ctl` through the sign change
and the aircraft and back by the pitch rate. The outer one goes around it, from
`θ_ctl` and back by the pitch angle. The two tags at the left are the root inputs.

```@example loop
loop = Simulation(deployment)
```

## A condition on a tree

A [condition](@ref g-condition) now has to reach two components.
[`set`](@ref) still writes one level of the tree in that level's own names.
Two more functions place the pieces and join them. [`at`](@ref) moves a
condition to a path, so `at("plant", set(x = …))` names the aircraft's states.
[`combine`](@ref) merges several conditions into one, and it refuses two that
write the same value.

The condition below has three parts. At the root, `set(u = …)` gives the two
root inputs. Under `"plant"` it sets the trim pitch angle and leaves the other
states at their defaults, which are level flight at 50 m/s. Under `"q_ctl"` it
sets the inner controller's integral term. In level flight both errors are zero, so
that integral term alone commands the elevator, and it must start at the trim
elevator with its sign changed. Left at zero, it would start the flight with
the elevator centered. The outer controller commands a pitch rate, which is zero
in level flight, so its integral term keeps its default.

The function takes the reference. With the trim pitch angle it gives the loops
at rest, and later in the chapter it gives them a step to follow.

```@example loop
import Redstone: init!, at, combine, state

trim_point(θ_ref) = combine(set(u = (; θ_ref, δt = solution.δt)),
                            at("plant", set(x = (θ = solution.θ,))),
                            at("q_ctl", set(x = (u_int = -solution.δe,))))

init!(loop, trim_point(solution.θ))
state(loop, "q_ctl")
```

[`state`](@ref) reads the controller's state at its path. The integral term
holds the trim elevator with its sign changed. The other state, `yf`, filters
the derivative term, which this controller does not use.

## The closed loop's modes

With the loops at rest on the trim you can linearize the model, as chapter 3
linearized the aircraft. The [tap set](@ref g-taps) now selects each state at
its component's path. It takes the integral terms of the two controllers, the
outer one first, and four of the aircraft's states. The altitude is left out. It
feeds nothing back, and its zero eigenvalue would make `A` singular, where the
gain computed below needs the inverse of `A`. The one input is the reference, and
the one output is the pitch angle.

```@example loop
import Redstone: linearize, labeled, taps, get_state, get_input, get_output
import ComponentArrays

loop_taps = taps(x = (; θ_int = get_state("θ_ctl", :u_int), q_int = get_state("q_ctl", :u_int),
                        get_state("plant", (:V, :γ, :θ, :q))...),
                 u = (θ_ref = get_input("", :θ_ref),),
                 y = (θ = get_output("plant", :θ),))
closed = labeled(linearize(loop, loop_taps))
```

The `ẋ₀` column confirms that the loops are at rest. Its largest entry is 1e-15,
a residual of the trim.

You can assemble the same matrices without the framework, from the aircraft's
own `A` and `B` and the four gains. Each controller is a small linear system too.
Its state is the integral term ``\xi``, its input the error ``e``, and

```math
\dot \xi = K_i\, e, \qquad u = \xi + K_p\, e .
```

Two textbook formulas do the rest. They are in section 3.9 of *Aircraft Control
and Simulation*, by Stevens, Lewis and Johnson. The first chains two systems, the
output of system 1 driving the input of system 2, whose ``D`` is zero here. The
second closes unity feedback around a chain, so that its input becomes a
reference less its output.

```math
\begin{aligned}
A &= \begin{bmatrix} A_1 & 0 \\ B_2 C_1 & A_2 \end{bmatrix} &
B &= \begin{bmatrix} B_1 \\ B_2 D_1 \end{bmatrix} &
C &= \begin{bmatrix} 0 & C_2 \end{bmatrix} \\
A_{cl} &= A - B\, C & B_{cl} &= B
\end{aligned}
```

Chain the inner controller to the aircraft and close the loop, and the result is
one system again, from the rate reference to the aircraft's states. Chain the outer
controller to that and close once more. The elevator's column of `B` changes its
sign, as the command does. A labeled matrix takes a vector of labels as an index,
which selects the four states by name.

```@example loop
controller(; Kp, Ki) = (A = [0.0;;], B = [Ki;;], C = [1.0;;], D = [Kp;;])

chain(one, two) = (A = [one.A             zero(one.B * two.C)
                        two.B * one.C     two.A],
                   B = [one.B; two.B * one.D],
                   C = [zero(one.C) two.C])
close_loop(chained) = (A = chained.A - chained.B * chained.C, B = chained.B)

open_loop = labeled(linearize(sim, longitudinal_taps()))
states = [:V, :γ, :θ, :q]
aircraft = (A = open_loop.A[states, states], B = -open_loop.B[states, :δe])

q_chain = chain(controller(; q_gains...), (; aircraft..., C = [0 0 0 1]))
q_loop = close_loop(q_chain)
θ_chain = chain(controller(; θ_gains...), (; q_loop..., C = [0 0 0 1 0]))
θ_loop = close_loop(θ_chain)

(maximum(abs, θ_loop.A - closed.A), maximum(abs, θ_loop.B - closed.B))
```

The two pairs of matrices agree to round-off. The linearization of the tree is
the one you would assemble by hand from its parts.

The eigenvalues of `A` are the modes of the closed loop.

```@example loop
using LinearAlgebra: eigvals

λ = eigvals(closed.A)
```

All six lie in the left half plane, so the model is stable. The fastest pair is
the short period. The steps of the assembly show what each loop does to it.

```@example loop
function short_period(A)
    λ = eigvals(A)
    s = λ[argmax(imag.(λ))]
    (ωn = abs(s), ζ = -real(s) / abs(s))
end

(aircraft = short_period(aircraft.A), q_loop = short_period(q_loop.A), θ_loop = short_period(θ_loop.A))
```

The pitch damper earns its name. It raises the damping ratio from 0.57 to 0.91 and
the frequency from 5.4 to 8.2 rad/s. The attitude loop around it gives back a little
of the damping, to 0.82.

A constant reference should be followed with no steady error, which is the
integral terms' job. The steady response of a linear model to a constant input
is ``D - C A^{-1} B``.

```@example loop
(closed.D - closed.C * (closed.A \ closed.B))[1]
```

The gain from the reference to the pitch angle is 1.

## The margins

The eigenvalues say that the loops are stable, and the margins say by how much.
Cut a loop at its error and follow a sinusoid once around it. What comes back is
the loop transfer, and the chains above already hold it. A chain runs from the error
to the measurement, so its transfer is ``L(s) = C\, (sI - A)^{-1} B``. `q_chain` is the
inner loop cut open, and `θ_chain` is the outer one cut open with the inner one
closed.

The crossover frequency ``\omega_c`` is where the magnitude of ``L`` falls through
1. The phase margin is the distance of its phase from −180° there. The function
evaluates ``L`` on a fine grid of frequencies.

```@example loop
using LinearAlgebra: I

ω = exp10.(range(-2, 2; length = 40001))
function margins(chained)
    (; A, B, C) = chained
    L = [(C * ((im * w * I - A) \ B))[1] for w in ω]
    k = findfirst(l -> abs(l) < 1, L)
    (ω_c = ω[k], phase_margin = 180 + rad2deg(angle(L[k])), phase_range = extrema(l -> rad2deg(angle(l)), L))
end

(q_loop = margins(q_chain), θ_loop = margins(θ_chain))
```

The inner loop crosses over at 11.1 rad/s with a phase margin of 98°, and the outer
one at 1.5 rad/s with 65°. Over the whole grid neither phase reaches −180°, so raising
either gain alone cannot destabilize its loop. The outer loop is seven times slower
than the inner one. To the attitude loop the pitch rate therefore follows its
reference almost at once.

## The step

Now fly the nonlinear model. The reference starts 0.05 rad above the trim and
everything else starts at rest, so the step is part of the condition.
`init!` starts the same simulation again from it.

```@example loop
import Redstone: run!, series, reads

init!(loop, trim_point(solution.θ + 0.05))
run!(loop; t_end = 9.0)
continuous = series(loop, reads(get_output("plant", (:θ, :V))))
```

```@example loop
using CairoMakie

fig = Figure()
ax = Axis(fig[1, 1]; xlabel = "t (s)", ylabel = "θ (rad)")
lines!(ax, continuous.t, continuous.θ; color = :seagreen)
hlines!(ax, solution.θ + 0.05; color = :seagreen, linestyle = :dash)
fig
```

```@example loop
peak = maximum(continuous.θ)
from_reference(θ) = (θ - solution.θ) / 0.05 - 1
(peak = peak, at = continuous.t[argmax(continuous.θ)], overshoot = from_reference(peak),
 at_the_end = from_reference(continuous.θ[end]), slowest = -1 / maximum(real, λ))
```

The pitch angle overshoots its reference, drawn dashed, by 16% of the step, and
peaks at 0.0778 rad after 2.2 s. It does not ring. At 9 s it is still 1.2% of the
step above the reference. The last of that gap closes slowly, since the slowest
eigenvalue above is a time constant of 19 s.

## The discrete tier

A flight computer does not compute its laws continuously. It runs them at fixed
instants, its [ticks](@ref g-tick), and holds each command until the next one.
This is the discrete [tier](@ref g-tier) of the framework, and the library
ships the same law for it as
[`DiscretePID`](@ref Redstone.Library.DiscretePID).

The function below is the chapter's model in one definition. Its keyword picks
the tier of both controllers, and the rest is the group you built above.

```@example loop
import Redstone.Library: DiscretePID

function pitch_hold(; discrete = false)
    pid(; gains...) = discrete ? DiscretePID(; gains...) : PID(; gains...)
    Group((; plant = Longitudinal(), θ_ctl = pid(Kp = 2.0, Ki = 0.5), q_ctl = pid(Kp = 0.4, Ki = 1.2),
             to_elevator = Fn{Float64}(-));
          input_wires = ("θ_ref" => "θ_ctl/r", "δt" => "plant/δt"),
          local_wires = ("plant/θ" => "θ_ctl/y", "plant/q" => "q_ctl/y", "θ_ctl/u" => "q_ctl/r",
                         "q_ctl/u" => "to_elevator/u", "to_elevator/y" => "plant/δe"))
end
```

The model says that its controllers are discrete and not how often they run.
Deployed as before, it is refused.

```@repl loop
Simulation(pitch_hold(discrete = true); h_max = 1//200)
```

All discrete components tick on one grid of instants, the base ticks. The spacing of
that grid is the [base tick](@ref g-dt_base), `Δt_base`, and the framework does not
guess it. The message names the two controllers that wait for it. The period of a
control law is a choice of the computer that runs it, so it belongs to the deployment,
beside `h_max`, and not to the model.

```@example loop
discrete_loop = Simulation(pitch_hold(discrete = true); h_max = 1//200, Δt_base = 1//50)
```

Both controllers now tick every 20 ms. The two quantities are independent. No step
crosses a tick, so the framework divides the 20 ms between two ticks into the fewest
equal steps that `h_max` allows. The aircraft still takes a step every 5 ms, and the
controllers tick at every fourth.

The condition of the continuous model no longer fits.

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
                                at("q_ctl", set(s = (u_int = -solution.δe,))))

init!(discrete_loop, discrete_point(solution.θ + 0.05))
run!(discrete_loop; t_end = 9.0)
discrete = series(discrete_loop, reads(θ = get_output("plant", :θ), δe = get_output("to_elevator", :y)))
```

The series also reads the elevator, which shows the sampling.

```@example loop
ticks = discrete.t[2:end][diff(discrete.δe) .!= 0]
(first = ticks[1:5], changes = length(ticks))
```

The log holds a boundary every 5 ms, and the command changes only every 20 ms,
450 times in 9 s. Between two ticks it holds.

## Linearizing the discrete loop

The discrete model is the one that flies, so try to linearize it with the same
tap set.

```@repl loop
linearize(discrete_loop, loop_taps)
```

The three taps that touch a controller are refused, the reference that the outer one
reads and the two integral terms. A linearization describes how the model's
derivatives respond to small changes at one instant. Between two ticks a discrete
controller responds to nothing. It holds its command, and the linearization holds it
frozen. So you design on the continuous model and deploy the discrete one. What
remains is to measure how far apart the two are.

## The gap between the tiers

```@example loop
fig = Figure()
ax = Axis(fig[1, 1]; xlabel = "t (s)", ylabel = "θ (rad)")
lines!(ax, continuous.t, continuous.θ; color = :seagreen)
lines!(ax, discrete.t, discrete.θ; color = :black, linestyle = :dash)
fig
```

At this scale the discrete response, drawn dashed in black, lies on the continuous
one. Measure the largest gap between the two, and then fly the same model on slower
computers. Only the deployment changes.

```@example loop
function gap(Δt_base)
    slower = Simulation(pitch_hold(discrete = true); h_max = 1//200, Δt_base)
    init!(slower, discrete_point(solution.θ + 0.05))
    run!(slower; t_end = 9.0)
    maximum(abs, series(slower, reads(θ = get_output("plant", :θ))).θ - continuous.θ)
end

[(; Δt_base, gap = gap(Δt_base)) for Δt_base in (1//50, 1//20, 1//10)]
```

At 20 ms the two never differ by more than 0.0005 rad, a hundredth of the step. The gap
grows with the period, a little faster than in proportion, to 0.0027 rad at 100 ms. A
sampled controller acts on a measurement that is up to one period old, and its
integral term advances in steps of one period. Both errors grow with the period.

## The airspeed

One thing is left without a controller. The throttle stayed at its trim value through
the step.

```@example loop
(start = continuous.V[1], at_the_end = continuous.V[end])
```

With its nose held up the aircraft climbs, and the climb costs airspeed. After 9 s it has
lost 3.5 m/s and is still slowing down. To climb at a constant airspeed the throttle
needs a loop of its own, which [chapter 5](autopilot.md) adds.

## Where this chapter ends

The examples package ships this chapter's function as `pitch_hold`. The
discrete step on the shipped function gives the same pitch angle, bit for bit.

```@example loop
import RedstoneExamples

shipped = Simulation(RedstoneExamples.pitch_hold(discrete = true); h_max = 1//200, Δt_base = 1//50)
init!(shipped, discrete_point(solution.θ + 0.05))
run!(shipped; t_end = 9.0)
series(shipped, reads(θ = get_output("plant", :θ))).θ == discrete.θ
```

From here on, import the shipped name.

```julia
import RedstoneExamples: pitch_hold
```
