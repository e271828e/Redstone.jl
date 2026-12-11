```@meta
CurrentModule = Redstone
```

# Linearize

This chapter linearizes the aircraft at its trim and reads the aircraft's two
oscillations off the eigenvalues. You name the states, the inputs and the
outputs of the linear model in a tap set, check the framework's Jacobian
against finite differences of `x_deriv`, and compare the slow oscillation's
period with the one [chapter 1](aircraft.md) measured. The fast oscillation
then tells you how long an integration step may be. The chapter ends with one
flight integrated at fixed and at adaptive steps.

## The operating point

The linear model describes small departures from one state, the operating
point. Here that is the level flight of [chapter 2](trim.md), so the chapter
starts by trimming.

```@example linearize
import Redstone: Simulation, trim!, set
import RedstoneExamples: Longitudinal, level_flight

sim = Simulation(Longitudinal(); Δt_frame = 1//100)
solution = trim!(sim, level_flight(); baseline = set()).solution
```

## The tap set

About the operating point, the state `x`, the inputs `u` and the outputs `y`
of a model obey

```math
\begin{aligned}
\dot x &\approx \dot x_0 + A\, (x - x_0) + B\, (u - u_0) \\
y &\approx y_0 + C\, (x - x_0) + D\, (u - u_0)
\end{aligned}
```

A model built as a tree has no single state vector, so you say which
quantities make up `x`, `u` and `y`, and in what order. That is the
[tap set](@ref g-taps). [`taps`](@ref) builds it from three labeled lists of
[selectors](@ref g-selector).

- `x` lists states, each selected with [`get_state`](@ref).
- `u` lists [root inputs](@ref g-root-input), each selected with
  [`get_input`](@ref).
- `y` lists outputs, each selected with [`get_output`](@ref).

Each selector takes a path and a name, and the path here is the root's `""`.
The labels name the rows and the columns of the four matrices. A state or an
input that you leave out stays fixed at the operating point.

```@example linearize
import Redstone: taps, get_state, get_input, get_output

longitudinal_taps() = taps(
    x = (V = get_state("", :V), γ = get_state("", :γ), θ = get_state("", :θ),
         q = get_state("", :q), h = get_state("", :h)),
    u = (δe = get_input("", :δe), δt = get_input("", :δt)),
    y = (h = get_output("", :h), V = get_output("", :V)))
```

[`linearize`](@ref) takes the simulation and the tap set. With nothing else it
takes the simulation's present state as the operating point, which is the trim
that `trim!` just committed.

The matrices come back as plain arrays, in the tap set's order. With the
[ComponentArrays](https://github.com/SciML/ComponentArrays.jl) package loaded,
[`labeled`](@ref) puts the labels on them, so you read an entry, a row or a
column by name. The arithmetic on labeled arrays still goes by position, and
it never checks that two operands carry the same labels.

```@example linearize
import Redstone: linearize, labeled
import ComponentArrays

linearization = labeled(linearize(sim, longitudinal_taps()))
```

The result is a [`Linearization`](@ref). It prints the operating point and
then the matrices under their labels. The `ẋ₀` column holds the three
residuals that the trim left.

This chapter reads `A` alone. [Chapter 4](loop.md) designs a loop from `A` and
`B`. [Chapter 9](tracker.md) designs a controller that tracks the altitude and
the airspeed, which is why they are the outputs here.

Part of `A` can be read off the equations. Since
``\dot h = V \sin\gamma``, the entry in row `h` and column `γ` is
``V \cos\gamma``, which is 50 at the trim. The `h` column is zero, because the
air density is constant and nothing in the model reads the altitude.

```@example linearize
(linearization.A[:h, :γ], linearization.A[:, :h])
```

## An exact Jacobian

`linearize` differentiates the model's own code. It runs the code on numbers
of [ForwardDiff](https://github.com/JuliaDiff/ForwardDiff.jl)'s `Dual` type,
which carry their derivatives with them, so no step size enters and the result
is exact to round-off. The trim of chapter 2 got its Jacobian the same way.

You can check the result against central differences of the aircraft's
`x_deriv`, called as the plain function it is. The labeled `x₀` and `u₀` go in
as they are, since a component reads its states and its inputs by name.

```@example linearize
import Redstone: x_deriv
using LinearAlgebra: I

(; A, x₀, u₀) = linearization
plant = Longitudinal()
f(x) = collect(x_deriv(plant, (; x, u = u₀)))

ε = 1e-6
A_fd = similar(A)
for (column, e) in zip(eachcol(A_fd), eachcol(I(5)))
    column .= (f(x₀ + ε * e) - f(x₀ - ε * e)) / 2ε
end

maximum(abs, A_fd - A)
```

The two agree to 2e-10, which is the error of the differences. The entry read
off the equations shows whose error it is.

```@example linearize
(A[:h, :γ], A_fd[:h, :γ])
```

One entry of `A` looks like noise and is not. In row `q` and column `V` the
matrix holds 1.0e-14. With no pitch rate the pitching acceleration is
proportional to ``V^2``, so that entry is ``2 \dot q_0 / V``, twice the
trim's residual of 2.6e-13 over 50.

## Two oscillations

The eigenvalues of `A` are the model's modes.

```@example linearize
using LinearAlgebra: eigvals

λ = eigvals(A)
```

There are two complex pairs and a zero. The zero belongs to the altitude,
which integrates the climb rate and feeds nothing back. Each pair is an
oscillation, with a natural frequency, a damping ratio and a period.

```@example linearize
[(ωn = abs(s), ζ = -real(s) / abs(s), period = 2π / imag(s))
 for s in λ if imag(s) > 0]
```

The first is the short period, the aircraft pitching about its flight path. It
has a period of 1.40 s and is well damped. The second is the phugoid, the slow
exchange of airspeed and altitude that chapter 1 flew. The linear model gives
it a period of 27.31 s. Chapter 1 measured 27.33 s on the nonlinear model,
between samples 10 ms apart. The two agree to one part in a thousand.

## The step the fast mode allows

So far the [frame](@ref g-frame) has been 10 ms, with one integration step per
frame. Nothing in this flight needs a hundred
[snapshots](@ref g-snapshot) a second. The phugoid
would be well drawn with one per second, so try a frame of 1 s.

The flight is the one of chapter 1, started 5 m/s fast at the trim's controls.
A function passes its keywords to `Simulation`, flies the flight and returns
the airspeed.

```@example linearize
import Redstone: init!, run!, series, reads

function fly(; keywords...)
    sim = Simulation(Longitudinal(); keywords...)
    init!(sim, set(x = (V = 55.0, θ = solution.θ),
                   u = (δe = solution.δe, δt = solution.δt)))
    run!(sim; t_end = 120.0)
    series(sim, reads(V = get_output("", :V)))
end

reference = fly(Δt_frame = 1//100)
```

The flight at 10 ms is the reference. At a frame of 1 s the run fails.

```@repl linearize
fly(Δt_frame = 1)
```

One step per frame is now a step of 1 s, most of a short period. A step that
long cannot follow an oscillation of 1.40 s, and the state diverges within
four frames. The framework stops the run at the first
value that is not finite, and names the state, the instant and the component,
here the root component.

The step does not have to follow the frame. The default method is
[`RK4`](@ref), the fourth-order Runge–Kutta method that chapter 1's deployment
showed, and it takes steps of a fixed length. `h_max` bounds that length, and
the framework then divides each frame into the fewest equal steps that respect
the bound. With `h_max = 1//10` a frame of 1 s takes ten steps, fourteen to a
short period.

```@example linearize
bounded = fly(Δt_frame = 1, h_max = 1//10)
```

The series holds more than one snapshot per frame. The end of every step is a
[boundary](@ref g-boundary), an instant at which the simulation publishes, so
the count of snapshots after the first is the count of steps. To compare a
flight with the reference, take the largest difference in airspeed over the
whole seconds, which every flight here publishes.

```@example linearize
at_second(flight, t) = flight.V[findfirst(==(t), flight.t)]
gap(flight) = maximum(abs(at_second(flight, t) - at_second(reference, t))
                      for t in 0.0:1.0:120.0)
steps_and_gap(flight) = (steps = length(flight.t) - 1, gap = gap(flight))

steps_and_gap(bounded)
```

A tenth of the reference's steps gives the same airspeed to 1e-6 m/s.

## Adaptive steps

The other way to choose the step is to let the method do it. [`BS3`](@ref) is
an adaptive method. It estimates the error of each step and picks the next
step's length from it. You select it with the `algorithm` keyword, and alone
it is refused.

```@repl linearize
import Redstone: BS3
fly(Δt_frame = 1, algorithm = BS3())
```

An adaptive method needs a [floor](@ref g-floor), `h_min`, the shortest step
it may take. Like the frame it is a number of seconds that only you can
choose.

```@example linearize
adaptive = fly(Δt_frame = 1, algorithm = BS3(), h_min = 1//1000)

steps_and_gap(adaptive)
```

At its default tolerances `BS3` takes 418 steps, and its airspeed is 4e-4 m/s
from the reference. That is a looser flight than the bounded one, so compare
it with a fixed step of the same accuracy, a third of a second.

```@example linearize
steps_and_gap(fly(Δt_frame = 1, h_max = 1//3))
```

The two cost about the same. The difference is in what each asked of you. The
fixed step takes knowing the short period, which the eigenvalues gave. The
adaptive method had its tolerances alone, and the lengths of its steps show
what it found.

```@example linearize
using CairoMakie

early = findall(<(10.0), adaptive.t)
fig = Figure()
ax = Axis(fig[1, 1]; xlabel = "t (s)", ylabel = "step (s)", yscale = log10,
          yticks = [0.003, 0.01, 0.03, 0.1, 0.3])
scatter!(ax, adaptive.t[early], diff(adaptive.t)[early]; color = :black)
fig
```

The flight starts off the trim, which excites the short period. The method
starts with a step of 2 ms and lengthens it as that oscillation dies out, to
hundredths of a second in the first second and to about a tenth in the second.
After three seconds the steps are between a fifth and a third of a second,
which is all the phugoid asks for. They come in levels because no step crosses
the start of a frame. Before each step the framework divides what is left of
the frame into equal steps, none longer than the method asks for. After three
seconds each frame takes three, four or five steps, three where the plot shows
a third. That is the step of the fixed flight above, found without the
eigenvalues.

Both ways integrate this flight well. With a fixed step you choose the cost
and check the accuracy, as above. With an adaptive method you choose the
accuracy and the method finds the cost.

## Where this chapter ends

The examples package ships this chapter's tap set as `longitudinal_taps`. It
gives the same matrix.

```@example linearize
import RedstoneExamples

linearize(sim, RedstoneExamples.longitudinal_taps()).A == A
```

From here on, import the shipped name.

```julia
import RedstoneExamples: longitudinal_taps
```
