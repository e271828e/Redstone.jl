# An adaptive run's first step, estimated: the increment's notes

The rulings here come from a design discussion with the user on 2026-12-22
and 2026-12-23. The user was not convinced by the floor as the first step
(`design/increments/20261222_floor_start/notes_floor_start.md`) and asked
whether a usual estimate could work in the framework, and at what cost. This
item replaces that one. `DP5` builds on it
(`design/increments/20261222_dp5/notes_dp5.md`).

## State, 2026-12-23

- The user ruled the item's place and its parts, one item in two steps, the
  seam's step first. The user then ruled the estimate, which is D-549 and its
  passages in the spec.
- The spec's `propose!` takes the `Model`, as its `attempt!` does. The seam's
  step changes both signatures in its own docs commit, once prototyped.
- The estimate is prototyped, on the seam as it stands, with the `Model` as
  its argument. The patch is `prototype_starting_estimate.patch`, against
  `2fb080ef`. The seam's step is not prototyped.
- Nothing in `src/` or `test/` has changed.

## Step 1: the seam hands a backend the executor

`attempt!(model.stepper, model, h)` passes an object beside its own field.
D-534 put the stepper on the `Model` and left the signatures. A backend uses
the `Model` only for `evaluate!`, the two buffers and the clock, and all but
one thing it needs is the executor's. The exception is `fresh`, the flag that
lets a step's first stage skip the sweep.

- `attempt!(stepper, exec, h)` takes the executor.
- `fresh` moves from the `Model` to the `Executor`, beside the table it
  describes. `integrate_step!` still sets it for each attempt.
- `evaluate!(model)` and `evaluate!(exec)` become one method, since only the
  flag tells them apart. Trim and linearize never set it, so they sweep at
  every evaluation, as now.
- No result changes. The criterion is bit-for-bit equality with the tip
  before it.
- D-447 stands: freshness stays on the framework's side of the seam, and the
  executor is on that side. D-534 stands. §10.2's protocol changes, and D-452
  takes an annotation.

It comes first so that `propose!` is written once, with its final signature.

**Where the flag goes is open.** `Executor` is an immutable struct
(`src/build.jl`), so it cannot take a field that `integrate_step!` writes. This
was found after the step was agreed. The readings:

- *A mutable `Executor` with every present field `const`*, the shape `Model`
  has. The flag sits where the step says, and the `Model` then reaches the
  executor through one more reference. This is the recommendation, if the
  prototype shows no allocation and no slower frame.
- *A field of the execution cursor*, which is mutable and the executor's. The
  cursor says where execution stands (§13.4), and the flag is no part of that.
- *A `Ref{Bool}` field.* It works, for one more object that holds one bit.

The prototype measures the first and the user rules.

The sites, at `67464f3a`:

- `src/model.jl`: the field and its constructor call in `_materialize`, both
  `evaluate!` methods, the two writes in `integrate_step!`, and the reset in
  `_hosted`, which clears the flag after a throw.
- `src/stepper.jl`: the three `attempt!` methods and the seam's comments.
- `src/frame.jl`: the arrival's `evaluate!(model)`. `src/sim.jl`: the forward
  `evaluate!(sim)`.
- `test/`: the stubs in `test_stepper.jl`, `test_lattices.jl`,
  `test_lifecycle.jl` and `test_adaptive.jl`. The recorder in
  `test_lattices.jl` reads `model.fresh` in its `attempt!`.
- `design/companions/frame_walkthrough.md`, which quotes `attempt!`'s
  signature twice.

Rejected:

- *Dropping the stepper argument, `attempt!(model, h)`.* A method would
  dispatch on the `Model`'s third type parameter. A backend that wraps
  another calls the inner one with the same model, whose `stepper` is the
  wrapper, so the inner one could not find its own state.
- *Changing `propose!` alone.* It leaves two conventions in one protocol.

## Step 2: the estimate

`propose` becomes `propose!(stepper, exec, h_limit)`, with `h_limit` the
lesser of `h_max` and the distance to the next mandatory instant. It may
evaluate the model. `BS3` returns its stored proposal, except when that is
`Inf`, which marks a run's start today and still does.

The rule is Hairer's, as OrdinaryDiffEqCore holds it (`initdt.jl`, read in the
depot at `EFb0b`), with one change, the length of the probe:

```julia
r  = max_i |k₁ᵢ| / max(|xᵢ|, abstol/reltol)
h₀ = min(0.01 / r, h_limit)                     # h_limit when r = 0
# evaluate k₂ at x₀ + h₀·k₁ and t + h₀, then put the state and the clock back
d₁ = max_i |k₁ᵢ| / scaleᵢ                        # scaleᵢ = abstol + reltol·|xᵢ|
d₂ = max_i |k₂ᵢ − k₁ᵢ| / scaleᵢ / h₀
h  = min(100h₀, (0.01 / max(d₁, d₂))^(1/3))     # 1/5 for `DP5`
```

- The probe moves no component by more than 1% of `max(|xᵢ|, abstol/reltol)`,
  so it stays by the initial state.
- It needs no default in seconds. Hairer falls back to `1e-6` s where the
  state or its rate is near zero, which was one of D-461's two reasons to
  reject the estimate. The other was that `propose` cannot evaluate.
- It never reads `h_min`, so the floor stays a guard alone.
- The result is finite, at most `100h_limit`, so `Inf` still marks a start.
  The checkpoint pair keeps its type and its starting value.
- A derivative that is not finite gives zero, which the `Model` lifts to the
  floor. The attempt there throws `NonfiniteState`, as today.
- The estimate reads the values alone, so a `Dual` run takes the `Float64`
  run's first step.

The `Model`'s side is one helper, `_proposal!`, at the two sites that ask for a
proposal. It hands `fresh` over and takes it back, since the probe spends the
boundary's table. It enters a new cursor phase, `:start`, so that a throw in
the probe reads "starting estimate, evaluation 2" and not an integration
stage. The user ruled that the `Model` enters it, before every proposal, so
that no backend writes the cursor.

What retires: `_starting_bound`, `BS3_START_FRACTION`, the `starting` flag in
`attempt!`, §10.2's sentences on the unbounded first proposal, the paragraph of
`BS3`'s docstring on the first attempt, and D-461's bullets on both.

**`cbrt` becomes a power**, as its own commit, for the reasons the floor
start's notes give under that heading. They hold unchanged.

## What was measured

`probes/starts.jl` compares the starts through a wrapper backend, and
`probes/cases.jl` holds the cases. They count steps and evaluations and time
nothing. "One evaluation" is the starting bound applied before the first
attempt, `ode23`'s rule.

| Case | Today | Floor start | One evaluation | The estimate |
|---|---|---|---|---|
| Tutorial flight, 1 s frame | 1 rejection, 418 steps | 420 steps | 418 | 418, first 2.2 ms |
| Kepler, 2 s frame, `1e-6` | 1 rejection, 644 steps | 649 | 644 | 636 |
| Autopilot, 2.5 ms frame, 0.5 s | 200 steps | 204 | 200 | 200 |
| Autopilot, 1 s frame, 1 s | 200 steps | 211 | 200 | 207 |
| Aircraft at trim, 1000 s frame | 3 rejections | none | 3 rejections | none, first 4.7 s |
| Mode at 50/s, `1e-6` off rest, 1000 s frame | 5 rejections | none | 5 rejections | none |
| Same, `1e-10` off rest | 4 rejections | none | 4 rejections | 1 rejection |
| Draining tank with a `sqrt`, 100 s frame | throws | runs | runs | runs |
| Tank at rest, sine inflow, 100 s frame | throws | runs | throws | runs |
| Tank at rest, inflow steps at 30 s | throws | throws | throws | throws |

- **The second evaluation earns its cost.** The first alone sees nothing at a
  start from rest.
- **The floor start is not safe either.** In the last case it takes quiet
  steps, each ten times longer, then one across the change. The same happens
  in mid-run after any quiet stretch, so only `h_max` guards against it.
- **A start from trim is less exposed than the floor start's notes say.** At a
  zero derivative the second stage point is the initial state itself. Only a
  forcing in time or a fast mode carries the later stages away.

On the prototype (`probes/checks.jl`):

- The estimate allocates nothing at `Float64` and at `LinearizeDual`, gives
  one length at both, and puts the state and the clock back exactly.
- A checkpoint taken before the first step restores to an identical run.
- Twelve of the suite's 37 files ran: 3983 assertions passed and 10 failed,
  all in `test/test_adaptive.jl`. They pin the start as it is today, in five
  testsets, and take new values or retire.

**The cost** is two evaluations per `init!`, half a `BS3` attempt, and no
boundary in the log.

## What lost

- **The floor as the first step.** It needs no evaluation and no change to the
  seam. It pays a ramp of boundaries at `t₀` and makes the floor serve two
  purposes.
- **One evaluation**, the starting bound applied before the stages. It throws
  on the tank at rest and lets the fast mode's stages go far.
- **Hairer's thresholds with `h_min` for `1e-6` s.** At rest it starts at
  `100·h_min`, which couples the start to the floor again.
- **The estimate without the cap at `100h₀`.** The cap keeps the first Euler
  move within a component's own scale. On Kepler the start without it was
  twice as long, with nothing gained.
- **The probe clamped at `h_min`.** The floor bounds steps, not a difference.
  On the tutorial's flight the clamp moved the state 3.7 times the 1%.
- **The estimate in the `Model`.** It would need the method's order and
  tolerances, and a flag for the start.
- **The estimate inside `init!`.** The first drain can change the inputs after
  it, and it would leave the probe's values in the table at boundary zero.

## Open

- Where the freshness flag goes, under step 1.
- The phase's name. The prototype's `:start` was named before the ruling that
  the `Model` enters it at every proposal, so `:propose` says more truly what
  it covers. The spec names no symbol. Recommended: `:propose`, with the
  message as it is, since only an estimate evaluates there.
- The names of the constants `0.01` and `100`, which `DP5` shares.

## Not yet done

- The rest of the suite, and the estimate at order 5.
- The tests that pin today's start, in `test/test_adaptive.jl`: a handler's
  reset, the floor and the budget, the nonfinite estimate, the starting bound,
  and the floor at half the bound. New tests pin the estimate's value by hand,
  its zero allocation, the state and the clock put back, a checkpoint taken
  before the first step, the first stage's sweep after a probe, and the frame of
  a throw in the probe. `probes/checks.jl` holds most of them as prints.
- The pages. The tutorial quotes 418 steps, 4e-4 m/s and steps "growing from
  2 ms". The first and the third held in the probe. The airspeed was not
  compared.
- Section 5 of `design/companions/frame_walkthrough.md`, which quotes the
  call and explains the starting bound, and `BS3`'s docstring. Both follow the
  code, in its commit.

## The order of the work

1. Prototype step 1 in a worktree. The check is bit-for-bit equality with the
   tip, the suite green, and no allocation or slower frame.
2. The user rules on the flag's place. The docs commit follows: both
   signatures in §10.2 and an annotation on D-452 or an entry, by
   `design/rules/log_rules.md`.
3. Step 1's code.
4. Step 2's code, the prototype's patch adapted to the executor.
5. `cbrt` to a power, its own commit.
6. The cold review, then the gate on the tip before a push.

## Out of scope

- A first-step keyword.
- The hazard of a long step in mid-run, which `h_max` guards.
