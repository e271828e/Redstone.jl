```@meta
CurrentModule = Redstone
```

# Trim

[Chapter 1](aircraft.md) started its flight from three typed numbers, the
pitch angle, the elevator and the throttle of level flight at 50 m/s. This
chapter computes them. You state level flight as a trim problem, let the
framework solve it, and read the report. The solver's answer comes within 1%
of an estimate made by hand, and the aircraft rests on it for two minutes. The
chapter ends with a trim that fails, at an airspeed too low for the problem's
bounds.

## Level flight

In level flight at a given airspeed and altitude the flight path angle and the
pitch rate are zero, and nothing changes. Three derivatives must vanish,
``\dot V``, ``\dot \gamma`` and ``\dot q``. The other two follow, since
``\dot \theta = q`` and ``\dot h = V \sin\gamma``. Three unknowns are left to
make them vanish, the pitch angle `θ`, the elevator `δe` and the throttle
`δt`.

## An estimate by hand

The thrust is small beside the lift and almost aligned with the velocity. If
you ignore its tilt, each equation gives one unknown. Lift equal to weight
gives the lift coefficient, and with it the angle of attack, which in level
flight is the pitch angle. A zero pitching moment gives the elevator. Thrust
equal to drag gives the throttle.

```@example trim
import RedstoneExamples: Longitudinal, g

plant = Longitudinal()
q̄ = 0.5 * plant.ρ * 50.0^2
CL = plant.m * g / (q̄ * plant.S)
α = (CL - plant.CL0) / plant.CLα

estimate = (θ = α,
            δe = (plant.Cm0 + plant.Cmα * α) / -plant.Cmδe,
            δt = q̄ * plant.S * (plant.CD0 + plant.k * CL^2) / plant.T_max)
```

## The problem

A [`TrimProblem`](@ref) states a [condition](@ref g-condition) with unknowns
in it. It holds four things.

- The decisions are the unknowns, each with a guess and two bounds.
- The `condition` is a function of the decisions. It returns the condition
  that places the model at one candidate point.
- The `reads` are a [read set](@ref g-read-set), evaluated at each candidate.
  [`get_deriv`](@ref) selects the derivative of one state.
- The `residuals` are a function of what was read and of the decisions. It
  returns the named equations that must reach zero, each with a tolerance.
  Level flight wants the three derivatives themselves at zero, so its
  function returns them as read.

The problem has as many residuals as decisions, and the solver looks for
their common root.

```@example trim
import Redstone: TrimProblem, set, reads, get_deriv

level_flight(; V = 50.0, h = 1000.0) = TrimProblem(
    guess = (θ = 0.0, δe = 0.0, δt = 0.5),
    lower = (θ = -0.3, δe = -0.5, δt = 0.0),
    upper = (θ = 0.3, δe = 0.5, δt = 1.0),
    condition = d -> set(x = (V = V, γ = 0.0, θ = d.θ, q = 0.0, h = h),
                         u = (δe = d.δe, δt = d.δt)),
    reads = reads(V̇ = get_deriv("", :V),
                  γ̇ = get_deriv("", :γ),
                  q̇ = get_deriv("", :q)),
    residuals = (derivatives, d) -> (V̇ = derivatives.V̇,
                                     γ̇ = derivatives.γ̇,
                                     q̇ = derivatives.q̇),
    tolerances = (V̇ = 1e-9, γ̇ = 1e-9, q̇ = 1e-9))
```

The condition is the one chapter 1 wrote, with the decisions `d` where the
typed numbers were. It holds the airspeed and the altitude at the values the
function takes, and it writes all five states and both
[root inputs](@ref g-root-input). The model's air density is constant, so the
altitude changes no force, and the trim is the same at any altitude.

## The solve

[`trim!`](@ref) solves the problem on a simulation. It asks for a
[baseline](@ref g-baseline), a condition that the problem's own is laid over
and that sets whatever the problem leaves alone. This problem leaves nothing
alone, so its baseline is the empty condition, [`set`](@ref) with no
arguments.

```@example trim
import Redstone: Simulation, trim!

sim = Simulation(Longitudinal(); Δt_frame = 1//100)
report = trim!(sim, level_flight(); baseline = set())
```

`trim!` returns a [`TrimReport`](@ref). Its first line is the verdict. Each
residual sits within its tolerance, and four iterations were enough, since the
solver works with the exact Jacobian of the residuals and no finite
difference. The report's `solution` holds the decisions at full precision.

```@example trim
report.solution
```

To five figures these are the numbers chapter 1 typed. They also sit within
1% of the estimate.

```@example trim
map((solved, estimated) -> solved / estimated - 1, report.solution, estimate)
```

The gap is the tilt of the thrust, which the estimate ignores and the solver
does not.

## The commit

The verdict also says "committed". A trim that converges initializes the
simulation at its solution, as [`init!`](@ref) would with the solved
condition. It then reads the residuals again on the simulation, and the
report's `committed` column holds them. Here they repeat the solver's. The
simulation is therefore ready to run, and from an equilibrium a run should go
nowhere.

```@example trim
import Redstone: run!, series, get_output

run!(sim; t_end = 120.0)
flight = series(sim, reads(V = get_output("", :V), h = get_output("", :h)))

(V = extrema(flight.V), h = extrema(flight.h))
```

Over two minutes the airspeed moves by 1e-9 m/s and the altitude by 2e-8 m.
The flight of chapter 1, started 5 m/s away from this point, swung by 9 m/s.

## A trim with no solution

The same function states level flight at any airspeed. At 20 m/s the lift
that carries the weight needs a large angle of attack.

```@example trim
CL_slow = plant.m * g / (0.5 * plant.ρ * 20.0^2 * plant.S)

(CL = CL_slow, α = (CL_slow - plant.CL0) / plant.CLα)
```

It needs 0.44 rad, and the problem bounds the pitch angle at 0.3 rad.

```@example trim
slow_sim = Simulation(Longitudinal(); Δt_frame = 1//100)
slow = trim!(slow_sim, level_flight(V = 20.0); baseline = set())
```

`trim!` throws nothing here. A trim that fails is a report like any other, and
this one says where it failed. The pitch angle sits at its upper bound, the
residuals are far from their tolerances, and nothing was committed, so
`slow_sim` is as it was before the call.

The bound does real work in this problem. The model's lift is linear in the
angle of attack and has no stall, so without the bound the solver would find
level flight beyond 0.4 rad, where a real wing has stalled.

## Where this chapter ends

The examples package ships this chapter's function as `level_flight`. It
trims to the same point.

```@example trim
import RedstoneExamples

shipped_sim = Simulation(Longitudinal(); Δt_frame = 1//100)
shipped = trim!(shipped_sim, RedstoneExamples.level_flight(); baseline = set())
shipped.solution == report.solution
```

From here on, import the shipped name.

```julia
import RedstoneExamples: level_flight
```
