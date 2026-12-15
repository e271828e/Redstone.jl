# Implicit methods for stiff models, 2026-12-16

Redstone ships three explicit methods (§10.2). This report asks what an
implicit one would take. It covers the stepper seam, the reuse of the `Dual`
sweep for the Jacobian, the partials that sweep loses, and when such a method
pays. A prototype backend answers most of it by measurement.

Nothing here is ruled, and nothing in `src/` or the spec changes. The
prototype and its probes are in `probes/`, and they run against the package
unedited at `3ade9c64`.

## 1. Summary

- **The step protocol suffices.** `attempt!`, `propose`, rejection, the floor,
  the discontinuity notice and the checkpoint pair all carry an implicit
  one-step method unchanged.
- **The binding does not.** `bind_stepper(algorithm, T, n_x)` cannot reach what
  a second executor needs. Widening it requires the stepper off the executor
  first (section 4).
- **The `Dual` sweep gives the Jacobian.** On a hybrid model it equals
  `linearize`'s `A` to the bit.
- **It is wrong through a stop-gradient.** `Freeze` is right for `linearize` and
  hides real stiffness from a solver. A static rule finds the declared cases.
- **Ticks decide whether it pays.** Each tick excites the stiff mode again. At
  100 Hz an adaptive implicit method loses to RK4 until the fast rate is
  around 2e4 to 3e5 per second, by the number of states. With few ticks it
  wins far earlier.
- **The fixed-step form is the better fit to a ticking model.** It takes one
  step a tick whatever the stiffness, at a constant cost.

The recommendation is to wait for a model that needs it, and then to build the
method of section 2 in-house, the fixed-step form first.

## 2. The method

The prototype is `ROS23`, the method of MATLAB's `ode23s` (Shampine and
Reichelt, 1997). With `J = ∂ẋ/∂x` and `d = 1/(2 + √2)`, each attempt factors
`W = I - h·d·J` once and solves with it three times. It is of order 2 and
L-stable, with an error estimate. It has no Newton iteration.

Three properties fit it to the seam.

- **It always produces a step.** "A method that proposes nothing must always
  accept" (§10.2), so a fixed-step Newton method has no legal answer when the
  iteration fails to converge. This method has no iteration.
- **It keeps its order under any `J`.** It is a W-method. A wrong Jacobian
  costs stability and never consistency. Measured in `order.jl`, it is of
  order 2 with `∂ẋ/∂t` left at zero, and of order 2 with a loop frozen out of
  `J`. A classical Rosenbrock method loses its order there.
- **It is one-step.** The seam excludes multistep methods (D-017).

A diagonally implicit Runge–Kutta method would reach a higher order. It
brings Newton's iteration, its convergence test and the question above. It
was not prototyped.

## 3. The seam

`hybrid.jl` runs a stiff plant with a mode, a root input and a tick-held
command.

- The results agree with a tight BS3 to 3.6e-8.
- A run restored from a checkpoint is bit-identical. `J` is computed afresh at
  each step and reused only by the retries of that step, so the checkpoint
  carries the proposal and the controller's memory, as BS3's does.
- BS3's controller constants served unchanged. The starting bound is needed
  too. Without it the first step of two runs spent its attempt budget and
  filed `StepFloor`.
- An attempt allocates nothing once the second executor's type is known.

**The interpolant needs its own method.** `dense!` defaults to the cubic
Hermite, which reads `ẋ` at both ends. A small error in `x` becomes `λ` times
larger in `ẋ`. On a lag tracking `cos(t)` at `h = 0.1`, the error of the event time
in seconds is:

| λ | method's quadratic | cubic Hermite |
|---|---|---|
| 1e1 | 8.5e-4 | 8.9e-4 |
| 1e3 | 7.4e-4 | 1.9e-3 |
| 1e5 | 7.5e-4 | 4.5e-3 |
| 1e7 | 7.5e-4 | 4.6e-3 |

`dense!` dispatches on the stepper, so the override needs no change to the
seam. The comment on `dense!` asks for one above order 4 alone, and stiffness
is a second reason.

**A throw in the Jacobian pass is located nowhere.** It stands on the second
executor's cursor. `StepError` reads the nominal one and names no component.
The two executors should share a cursor, probably with a phase of its own
(§13.4).

## 4. The binding

The second executor is the model at `Dual{JacobianTag,T,W}`. The prototype
builds it from these:

| From | What | Used for |
|---|---|---|
| the deployment | the build | the `Dual` activation, and which components are frozen |
| the deployment | the schedule | `compile` |
| the nominal executor | `chunk_size` | compiling it the same way |
| the nominal executor | cell addresses | copying root inputs and held outputs |
| the nominal executor | mode stores | copying modes |

So the signature an implicit method needs is this one, where `exec.xbuf` gives
the old `T` and `n_x`:

```julia
bind_stepper(algorithm, deployment, exec)
```

**It requires the stepper's move to the `Model`.** `compile` binds the stepper
today while it builds the executor, so there is no finished executor to pass.
`compile` would also bind the same algorithm for the second executor, which
would compile another, without end. Both go once the `Model` holds the
stepper. The design notes are
`../../increments/20261216_model_stepper/notes_model_stepper.md`.

**Binding once is safe.** The stepper may keep the addresses and the mode
stores' `Ref`s. `establish_defaults!` and the restore write into those `Ref`s
and never replace one. That rule is a comment in `src/build.jl` today, and an
implicit stepper would rest on it.

**A model that is not generic is refused at construction.** The second
executor's activation probes the model at a `Dual`. The prototype meets that
refusal inside the first frame, as a `StepError`. With the binding above it
arrives from the `Model` constructor.

Alternatives:

- *Building the second executor at the first attempt:* the prototype does it,
  since nothing else is possible today. The untyped field costs 368 B a frame.
- *Passing the `Model`:* it does not exist yet, since its type holds the
  stepper's.
- *A second binding function for implicit methods:* two mechanisms for one
  job. The six methods that exist, three in `src/` and three in the test
  backends, take the new signature instead.

## 5. The Jacobian

`linearize` is not reusable inside a step. It builds scratch models, resolves
taps and allocates. Its parts are:

```julia
copy_held!(dual, nominal)       # root inputs, tick-held outputs, modes
dual.clock.t = t
for group in chunks(1:n, 8)
    seed!(dual.xbuf, x, group)
    evaluate!(dual)             # the sweep and the flow, as they are
    read_partials!(J, dual.ẋbuf, group)
end
```

Only the copy is new. It is compiled, since `_establish_frozen!` looks its
addresses up in a dictionary and allocates. The discrete stores need no copy,
because no discrete stage runs at a `Dual` (§9.4).

**§9.4 would need an edit.** It says that activations "don't run marathons",
which excuses generic fallbacks in a component's workspace math. An implicit
method runs the `Dual` activation at every step.

**`∂ẋ/∂t` is taken by a forward difference**, one more `Float64` evaluation a
step. Seeding the clock would cost less and misses any time dependence behind a
pin (section 6). The difference evaluates the model slightly past `t`.

## 6. Partials the sweep loses

A stop-gradient is a modelling decision for `linearize` (D-266, D-286). A
solver needs the true derivative. `partials.jl` closes a loop of rate 1e4
through a block:

| Block in the loop | adaptive, attempts in 2 s | fixed, `h` = 10 ms |
|---|---|---|
| a plain `Fn` | 27 | correct |
| `Freeze` | 10019 | `NonfiniteState` |
| an `Fn` that strips inside | 10019 | `NonfiniteState` |

The damage needs the stiffness to run through the block. On a stiff plant with
a mild loop through `Freeze`, the method kept its order and took 203 attempts
against 200.

**`Source` is a separate matter.** It reads `t` and never `x`, so its pin
leaves `J` right and hides only `∂ẋ/∂t`. With that term at zero, a stiff lag
driven by `Source(cos)` took 2588 attempts. By difference it took 32.

Its pin is cited to D-312, whose argument covers an output that depends on
instance data and a mode. `Source` depends on `t`, so the argument holds only
while nothing seeds `t`. A `Source` that walks works, and then a seeded clock
gives the exact `∂ẋ/∂t`. It costs two things users have now. A walking output
cannot feed a `Pinned` input, and `f` must accept a `Dual`. The recommendation
is to leave it pinned, since the difference covers every component.

**Finding the declared cases.** "Any `Pinned`" is too broad a rule. Several
library blocks pin an output whose derivative is zero in truth. A `Pinned`
input loses nothing either, since the build refuses a walking producer there.
This rule separates them:

> a pinned output of a continuous component, whose stage can read continuous
> state or a walking input.

It flags `Freeze`. It passes `Source`, `Constant`, `Step`, `Sequence`, `Relay`
and `Comparator`. It does not ask whether the port reaches an `x_deriv`, so it
can name a harmless one.

**A strip inside a stage with an unpinned output is invisible to it.** §9.5
makes that legal. Comparing `J·v` with a difference of `ẋ` along `v` caught it
in the probe, for one evaluation. A single `v` can miss by cancellation.

**Warn, not refuse.** A refusal would lock out a model that freezes a harmless
lookup. The warning belongs to the `Deployment`, where the model and the
algorithm first meet. It names the port and D-266's remedy, a local derivative
rule inside the component.

## 7. A `Model` at a `Dual`

Such a model is public and steps frame by frame (D-317). `dual_model_uses.md`
documents its uses, and §14.10 counts on it for sensitivities.

An implicit method keeps this. `dual.jl` runs a stiff pendulum at a `Dual` with
the second executor at a nested `Dual`. The values are bit-identical to the
`Float64` run's, fixed and adaptive. The partials match central differences to
4e-10.

`Source` is refused at the nested scalar, since it strips one layer alone. Its
docstring and `Freeze`'s say so. Stripping every layer would lift that.

## 8. Cost

One fixed step on a ring of one-state lags, from `cost.out`:

| states | RK4 | ROS23 | ratio | of which Jacobian | of which LU |
|---|---|---|---|---|---|
| 4 | 0.060 µs | 0.22 µs | 4 | 0.08 | 0.02 |
| 12 | 0.088 µs | 1.06 µs | 12 | 0.51 | 0.24 |
| 24 | 0.146 µs | 3.79 µs | 26 | 1.60 | 1.47 |
| 48 | 0.304 µs | 15.97 µs | 53 | 6.22 | 8.00 |

The LU is dense and hand-written, with no allocation. From about 24 states it
costs as much as the Jacobian, so a larger model would want its sparsity used.

In a fresh process the model and its first frame took 2.0 s, and about 3 s in
an earlier run, against 0.6 to 0.9 s for RK4. The gap is the second activation's compilation.

Without ticks the gain over BS3 at equal tolerances is large, from
`stiff.out`:

| Case | BS3 | ROS23 |
|---|---|---|
| Robertson to 1e4 s, frames of 1 s | 6.9 s | 4.8 ms |
| the same, frames of 1000 s | 7.4 s | 0.07 ms |
| Van der Pol, μ = 1000, 2000 s | 340 ms | 1.2 ms |

The errors are within a factor of ten of each other, except the first row,
where ROS23's is far smaller.

## 9. When it pays

`breakeven.jl` is the case of the home domain. A PI law ticks and commands an
actuator of rate λ, which drives a body and slow lags. RK4 runs at `2.5/λ`,
just inside its stability limit. The figures are µs per simulated second.

At 100 Hz:

| states | λ (1/s) | RK4 | adaptive | attempts a tick | fixed, one step a tick |
|---|---|---|---|---|---|
| 4 | 1e3 | 31 | 168 | 5 | 28 |
| 4 | 1e4 | 244 | 394 | 13 | 29 |
| 4 | 1e5 | 2388 | 671 | 22 | 28 |
| 12 | 1e3 | 46 | 636 | 5 | 113 |
| 12 | 1e4 | 372 | 1404 | 13 | 113 |
| 12 | 1e5 | 3766 | 2541 | 22 | 112 |
| 48 | 1e3 | 135 | 10974 | 5 | 1651 |
| 48 | 1e4 | 1224 | 22960 | 12 | 1625 |
| 48 | 1e5 | 14658 | 35112 | 22 | 1631 |

With one tick a second and λ = 1e4:

| states | RK4 | adaptive | attempts a tick | fixed, `h` = 10 ms |
|---|---|---|---|---|
| 4 | 238 | 14 | 44 | 21 |
| 12 | 382 | 56 | 47 | 106 |
| 48 | 1210 | 727 | 45 | 1645 |

- **A tick restarts the transient.** Its new command is a step into the stiff
  mode. The error control resolves the transient each time, in 5 to 57
  attempts, where the per-step ratio of section 8 suggests one.
- **The break-even at 100 Hz.** Between the measured rows RK4's cost grows as
  λ. The adaptive form then wins from about 2e4 at 4 states, 7e4 at 12 and 3e5
  at 48. The fixed form wins from about 1e3, 3e3 and 1.3e4.
- **The fixed form's price is accuracy on the transient.** Its state error was
  7e-4 to 7e-6 at 100 Hz, against 4e-8 to 8e-8 for RK4 above λ = 1e3. It damps
  the fast mode and does not resolve it.
- **The fixed form suits a paced run.** Its work a frame is constant, where
  BS3's docstring warns against pacing an adaptive method.

§10.2's ladder stands. Lowering `h_max` is the first remedy, and this table
says how far it carries. A remedy ahead of both is to replace the fast mode
by its steady state, where the model allows it.

## 10. What §10.2 says today

Two passages would change with the item.

- "Eltype genericity supplies exact ForwardDiff Jacobians through the sweep
  for free." They are exact where no stop-gradient lies in the path, and they
  need the second executor of section 4.
- The route named is an `OrdinaryDiffEq` extension. It would need the same
  second executor, the same copy and the same binding. What it saves is the
  method and the LU, about a hundred lines. An in-house method is the
  recommendation, as BS3 was (D-461).

## 11. Open questions

1. Which model needs it? Its size, its tick rate, its fast rate and its
   stop-gradients decide whether section 9 favours it.
2. The fixed form alone at first, or both? They share everything but the
   error estimate and the controller.
3. One token with a fixed mode, or two? `proposes` answers per token.
4. Whether the `J·v` check ships, and where it would run.
5. Whether the warning follows the wires to an `x_deriv`.
6. Whether `Source` and `Freeze` strip every `Dual` layer.
7. Whether a larger model justifies a sparse or a reused factorization. A
   reused one would enter the checkpoint or be dropped at a frame top.

## 12. Limits and reproduction

- The models are small and synthetic. No flight model was run.
- The stiff mode of section 9 is a linear lag. A stiff contact or a nonlinear
  one was not measured.
- The timings are minima over repetitions on an Apple M4 with Julia 1.13.5
  and ForwardDiff 1.5.0. Other sessions shared the machine, at a load average
  of 2 to 11. Two runs of the break-even table agreed on every conclusion.
- The second executor's copy covers root inputs, frozen outputs and modes. It
  was checked against `linearize` on one hybrid model.

Run each probe from `probes/` with
`julia --startup-file=no --project=<Redstone.jl> <probe>.jl`. Its output is
beside it.

| File | What it shows |
|---|---|
| `ros23.jl` | the prototype, which the others include |
| `stiff.jl` | Robertson and Van der Pol against BS3 |
| `hybrid.jl`, `models.jl` | the Jacobian, allocation, restore, the location of a throw |
| `order.jl` | the order under a wrong Jacobian, and the two interpolants |
| `partials.jl` | stop-gradients, a walking `Source`, the static rule, the `J·v` check |
| `dual.jl` | the method under a `Model` at a `Dual` |
| `cost.jl` | cost a step by size, and first use. `cost.out` joins five runs |
| `breakeven.jl` | the ticking plant against RK4 |
