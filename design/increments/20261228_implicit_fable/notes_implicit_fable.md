# Notes: an implicit method for stiff models

The record of the unit that takes up the `pending.md` item "An implicit method
for stiff models". The branch is `implicit-fable`. The unit does not follow the
pipeline of `design/rules/increment_rules.md`. The user gave the session the
open design decisions and the use of agents. This file holds each decision with
its reason and the alternatives it rejected.

The report `design/reports/20261216_implicit_methods/report.md` was not read.
The user asked for a study that starts from nothing. The `pending.md` bullet
states three of that report's conclusions, and this unit treats them as claims
to test.

## 1. The opening

The user settled these on 2026-12-28.

- O1. The unit ends with code, tests, spec and log on the branch, ready to merge.
  Nothing is merged or pushed before the user clears the final report.
- O2. The method is built in-house. The `OrdinaryDiffEq` extension of §10.2 is
  not a candidate. `OrdinaryDiffEq` may serve as a laboratory and as a reference
  in probes, outside the package.
- O3. The goal is the user with a stiff model, in offline simulation first. A
  paced run is served only where it costs the design nothing.
- O4. No driving model exists. The unit builds a set of stiff models from the
  home domain, with classic references beside them.
- O5. A caveat or a limitation for a model with pinned signals is acceptable.
- O6. Settled text may be reopened: that the stepper need not be generic
  (§10.2), the one-step clause (D-017), and the route of claim 3 of "The case
  for low order" (§10.2). Each one overturned gets a log entry.
- O7. The code rules, the gate, the docs battery, the allocation invariant, the
  commit conventions and a cold review stay. "Propose before editing" is waived
  on the branch and returns at the merge.
- O8. A second session, `implicit-sandbox-opus`, works on the same item alone.
  The two exchange nothing on the problem until the user asks them to confer.
  They share a lock for timed runs and full gates,
  `../Redstone.jl-worktrees/machine.lock`.

## 2. The rules that judge the measurements

Each rule was written before its numbers arrived.

- J1, the family. A family of methods wins where its cost at equal achieved
  error is the lowest in most scenarios of the stiff set, at the default
  tolerance and at a tight one. The cost is counted in evaluations of the
  model, with a Jacobian and a factorization priced from the framework's own
  measurements. A margin under 1.5 times is a tie, and the mechanism with
  fewer rules of its own takes a tie. A family that fails on a scenario from
  the home domain is out, unless a documented setting cures it. A failure is a
  crash, a divergence, or an error past 100 times the tolerance.
- J2, the source of the Jacobian. The seeded `Dual` pass is preferred, since
  linearization already rests on it. It loses to finite differences where
  keeping the seeded scratch in step with the model allocates, or costs more
  per Jacobian than the differences do.
- J3, a Jacobian with holes. With entries of the Jacobian zeroed, as a
  stop-gradient leaves them, the method must still keep its error within 10
  times the error it reaches with the exact Jacobian. A method that returns a
  wrong trajectory without a sign fails.
- J4, reuse of the Jacobian between steps. Each step computes its own, unless
  reuse cuts the whole cost by more than half on the scenarios that ticks
  dominate, at 30 states or more. Reuse adds carried state and a refresh rule.
- J5, the order. One method ships first. Its order is the cheapest at the
  default tolerance, with the tight tolerance as the tie-break. A second
  method joins only where it wins by more than 2 times at the tight tolerance
  on most scenarios.
- J6, the crossover. The report states where the method starts to beat the
  best explicit one, as the product of the fastest rate and the tick period.
  It is a figure for the user guide, and no rule judges it.

## 3. What the three studies found

Three agents ran in parallel, none told what the coordinator expected. Their
reports, scripts and outputs are in `studies/` beside this file: `survey/`,
`roslab/` and `jacobian/`. Each figure below names its report.

### The families (survey)

The survey ran 34 methods of `OrdinaryDiffEq` on a set of stiff models, with
ticks emulated so that every tick ends a step and restarts the method. The
home-domain set is H1 to H5: an electro-hydraulic actuator on a short-period
airframe under a digital controller, a DC motor on a flexible shaft, a
landing-gear drop, a rigid body with actuators and structural modes at 20, 50
and 100 states, and an engine with a kinked table. The classics are Van der
Pol, Robertson and HIRES.

- Rosenbrock methods of order 4 and 5 are the cheapest one-step family at the
  default tolerance. Against the best method of each group, with a Jacobian
  priced at 5 evaluations, `Rodas5P` costs 1.53 and `Rodas4P` 1.66 at an
  achieved error of `1e-3`, and 1.72 and 2.00 at `1e-6`. Radau IIA of order 5
  ties at 1.64 and 1.37.
- The order matters at the default tolerance. The best method of order 2
  costs 4.96, of order 3 2.49, of order 4 1.66 and of order 5 1.53.
- An L-stable method of low order damps a lightly damped mode while it passes
  its error test. On H4 at 20 states the 350 rad/s mode keeps 0.95 of its
  amplitude under `Rosenbrock23` at 41 times the tolerance, and 1.000 under
  `Rodas5P` at 0.06 times.
- Newton methods that reuse their Jacobian win only where a Jacobian is dear
  or the ticks are dense, and by less than 2 times. With the right-hand side
  made 20 times dearer, `Rodas5P` against `KenCarp4` is 31 against 35 ms at 20
  states, 137 against 106 at 50, and 568 against 366 at 100.
- A stiff method starts to beat the best explicit one where the fast rate
  times the tick period is about 20 to 30, with a Jacobian at 5 evaluations.
- At 50 to 100 states a dense factorization dominates. With a cheap
  right-hand side `BS3` beats every stiff method there at a fast pole of
  `1e4` rad/s: 7.6 ms against 90 for `Rodas5P` on H4 at 100 states.
- `OrdinaryDiffEqSDIRK` 2.11.4 scales its smoothed error estimate wrongly, so
  its step counts depend on the unit of time. The survey patched a private
  copy. A comparison that used those methods unpatched is suspect.

### Linearly implicit methods under the framework's control (roslab)

The laboratory wrote one generic Rosenbrock integrator with the framework's
error test and step control, checked 17 tableaus by their observed order, and
ran them on 20 models.

- A method without the W property goes wrong without a sign when its Jacobian
  has a hole. With one torque coupling zeroed on H2 at `1e-6`, the error goes
  from 0.008 tolerances to 138 for `Rodas5P`, and from 0.18 to 1338 for
  `Rodas4P`. The W-methods hold: `ROS34PW2` goes from 7.4 to 17.5.
- A hole on a stiff path ruins every method. The steps fall to explicit size,
  and Robertson and HIRES go wrong without a sign even under a W-method.
- A finite-difference Jacobian showed no measurable loss. The median ratio of
  attempts and of error to the exact Jacobian is 1.00 for every method at
  both tolerances, with the increment's floor at `1e-6` or `1e-3`. A floor of
  1 costs up to 3.3 times the attempts at `1e-6`.
- With the time derivative taken as zero, `Rodas5P` and `Rodas4P2` keep their
  error at 1.06 to 1.84 times the cost. `Rodas4` and `Rodas4P` go wrong
  without a sign.
- A Jacobian reused between steps pays only under a W-method. `ROS34PW2` with
  one Jacobian per tick keeps its attempts and its error and computes 6% of
  the Jacobians. That cuts the evaluations to 0.13 to 0.25 at 40 to 100
  states. The factorization is not reused, since the step length repeats to
  the bit in 3 to 5% of attempts. `Rodas5P` gains nothing from reuse.
- The cubic Hermite overshoots after a tick by about `(4/27)·λh` times the
  kick, up to 16,000 tolerances, and it faked a guard crossing once. Each
  method's own dense output stays within 0.3 times the kick.
- `Rodas5P` and the `Rodas4` family step over the transient of a kick below
  about 100 tolerances in one step. The step's end is right and its interior
  is not resolved.
- The framework's proportional-integral rule serves these methods. It rejects
  13% of `ROS34PW2`'s attempts on ticked models, against 25% for the
  elementary rule and 21% for Gustafsson's.
- At exact Jacobians and equal achieved error, the cost against the best
  method is 1.22 for `Rodas5P`, 1.35 for `Rodas4P2`, 2.09 for `Rodas4PW` and
  2.34 for `ROS34PW2` at 1 tolerance, and 1.08, 1.24, 1.79 and 2.71 at 0.01.

### The Jacobian inside the loop (jacobian)

- An evaluation at `ServiceDual` costs 2.5 to 5.7 evaluations at `Float64`, on
  nine models of 5 to 100 states.
- A compiled copy plan keeps a `ServiceDual` scratch in step with the model
  for 3 to 12 ns and allocates nothing. Its Jacobian equals `linearize`'s `A`
  to the bit on all nine models in mid-run.
- One Jacobian costs 3.6 to 94 evaluations by the seeded pass and 7.3 to 104
  by forward differences. The seeded pass is 1.1 to 2.4 times cheaper.
- The seeded pass returns 0 through `Freeze` and through a `Pinned` output
  that follows the state, where the entry was −1000. It returns `NaN` for
  `x' = −norm(v)·v − v` at `v = 0`. `Source` carries no partial of the clock.
  Three fixtures of the suite refuse a `Dual` outright.
- Forward differences agree with the seeded pass to 1.5e-9 to 8.6e-7,
  relative. The floor of the increment matters: a floor of 1 gives 2.2e-4 on
  Robertson, and a floor of `1e-3` gives 2.2e-7.
- `bind_stepper` receives no deployment, so a backend cannot build a scratch
  through the seam as it stands. A throw inside the scratch loses its
  component in the report.
- A plain LU in Julia beats `LAPACK.getrf!` up to 50 states and loses from
  100: 2.0 against 4.4 µs at 32, and 46 against 35 µs at 100. A plain solve
  wins at every size and takes a right-hand side of `Dual`s. Only `lu!`
  allocates.
- A second executor adds 0.3 to 2.2 s to a first run, by the count of
  distinct component types.

The raw tables over 300 kB (`results.csv` of the survey and of the laboratory,
`control.csv`, `followup.csv`) were left out of `studies/`. The scripts beside
the reports make them again.

### The review of the draft, and the follow-up

The coordinator's first draft was `Rodas5P` over a finite-difference Jacobian.
A fourth agent attacked it (`studies/redteam/report.txt`), and the laboratory
then ran a follow-up (`studies/roslab/followup_report.txt`). What they added:

- The draft's reason for leaving J2 was overstated. With a hole on a coupling
  that is not stiff, `Rodas5P` had no silent run in 19 models at the default
  tolerance, and 5 at `1e-6`. No method passes J3 to the letter: the worst
  error ratios at `1e-3` and `1e-6` are 39 and 240 for `Rodas4PW`, 17 and 48
  for `ROS34PW2`, and 26 and 2e4 for `Rodas5P`.
- Finite differences go wrong without a sign in natural cases, where the
  seeded pass is right. A body at rest under `sign(v)` friction loses a whole
  step of motion, 1.8e4 tolerances off. A `floor` or `round` table with the
  state on a knot is 990 to 1100 tolerances off. A state far below the
  increment is 15 to 1000 off. A `Float32` map on a stiff path costs 17 to 25
  times the attempts.
- A guard that takes a doubtful column again over a longer increment cures the
  jumps, at 1% more evaluations at `1e-3` and 20% at `1e-6`. No increment rule
  is best everywhere. Hairer's breaks on small states, a floor of `1e-3` on a
  large offset, and one tied to the tolerances at `reltol = abstol`.
- At `1e-10` a finite-difference Jacobian costs `Rodas5P` up to 1.96 times
  the attempts. The W-methods lose nothing.
- The time derivative by one difference of length
  `min(h, sqrt(h·eps(max(|t|, h))))` holds the cost of the exact one within
  1.06 at a clock of 0, of 1e3 and of 1.7e9 s. Taken as zero it costs
  `Rodas5P` up to 178 times the attempts.
- The attempt budget of 7 is spent in ordinary runs, on 8 of 20 models. After
  a tick the error hardly falls with `h` until `λh` is near 1, so the rule
  shrinks by only 0.57 a time. A shrink of at least fivefold from a step's
  second rejection on leaves no budget spent by any method, and saves about
  10% of `Rodas5P`'s attempts on those models. A floor of `h_max/1e9` and a
  stronger first shrink change nothing.
- Keeping the Jacobian across a rejection saves a median of 6.0% of all
  evaluations at `1e-3` and 3.7% at `1e-6`.
- A model carried at a `Dual` under `Rodas5P`, its Jacobian over the values,
  ends with partials 0.3 units off at `1e-3` and 74 at `1e-6`, the unit being
  `reltol·|partial|`. The values stay near the tolerance.
- `Rodas4PW`'s tableau cites a paper in preparation.
- Two findings that predate this unit and touch every method. At a clock near
  1.7e9 s and `reltol = 1e-6` every method fails, since the clock rounds each
  step by up to 1.2e-7 s. A forcing written `t < 1 ? 0 : 1` with a tick at 1 s
  is read at its new value by the last stage of the step before the tick.

## 4. The rulings

Each ruling states the behaviour, the reason, the alternative rejected and
what a reversal would touch.

- **R1. One method ships: `Rodas5P`.** It is Steinebach's Rosenbrock method of
  order 5(4), with 8 stages, stiffly accurate and L-stable. Reason: J1 and J5.
  The Rosenbrock family is the cheapest at equal error, it ties with Radau
  IIA, and it has no Newton iteration to rule on. Order 4 and 5 tie at the
  default tolerance, and order 5 wins the tie-break at the tight one. It is
  also the method that keeps a lightly damped mode. Rejected: `Rodas4P2`, the
  nearest rival, with 6 stages and a tie at equal error; `ROS34PW2`, at about
  twice the cost and short of tight tolerances; `Rodas4PW`, at 1.4 to 1.7
  times the cost and with no published tableau; diagonally implicit methods
  with Newton; Radau IIA; a low order, which the survey contradicts. A
  reversal touches the tableau, the control constants and the dense output.
- **R2. The Jacobian comes from the seeded `Dual` pass, fresh at every
  attempt.** The stepper owns a scratch model at `ServiceDual`. Before each
  Jacobian a compiled plan copies the state, the clock, the root inputs, the
  frozen discrete cells and the modes into it, and the states are seeded 8 to
  an evaluation. Reason: J2 holds, since the copy allocates nothing and the
  pass is the cheaper source. The pass is exact, it is the mechanism
  linearization already rests on (D-266), and where it fails it fails by a
  declaration or with a throw. Rejected: finite differences, the first draft.
  They need no second executor and see through every stop-gradient. They also
  go wrong without a sign on a jump at the state, on a small state and on a
  quantized map, and each cure is a heuristic of its own, which is the ground
  on which D-266 refused a perturbation backend. A reversal touches the
  scratch, the plan, the binding and R7 to R9.
- **R3. No Jacobian is kept, across steps or across a rejection.** Reason: J4.
  Reuse between steps pays only under a W-method, at 30 states or more with a
  dear right-hand side, and it puts the Jacobian into every checkpoint.
  Keeping it across a rejection saves 6% and needs a flag that every door
  must clear. An attempt is then a function of the model's state and `h`
  alone. Rejected: one Jacobian per tick under `ROS34PW2`, recorded as a
  possible later method.
- **R4. The time derivative is one difference on the nominal model, taken only
  where a continuous stage takes `t`.** The increment is
  `min(h, sqrt(h·eps(max(|t|, h))))`, divided by the difference realized, and
  the derivative is zero where the clock does not move. It never looks past
  the attempt's end. Reason: `Source`, the library's reader of the clock,
  pins its output, so a seeded clock carries nothing through it. Most models
  have no such stage and pay nothing. Rejected: zero, at up to 178 times the
  attempts; a seeded clock, which is exact only for a reader that is not
  `Source`.
- **R5. The linear algebra is a plain dense LU with partial pivoting, in
  Julia, and a solve generic in the right-hand side's element type.** Reason:
  it allocates nothing, it wins up to 50 states, it solves a vector of
  `Dual`s, and its bits do not depend on a BLAS. A zero pivot gives a
  nonfinite stage, which the error test rejects, so a new `h` gives a new
  matrix. Rejected: `LAPACK.getrf!`, which wins from 100 states, where the
  dense factorization is the problem in any case.
- **R6. The method's own dense output of order 4 serves localization.**
  Reason: the cubic Hermite swings up to 16,000 tolerances after a tick.
- **R7. A partial that is not finite is refused with a diagnostic that names
  the state.** Reason: it marks a derivative that does not exist there, as
  `norm` at zero, and a zero in its place would be a hole nobody declared.
  The prototype measures how often a natural model meets it. Rejected: reading
  it as zero.
- **R8. A declared zero on a path that follows the state is reported when the
  deployment is made.** A `Pinned` real leaf of a continuous output, written
  by a stage that takes `x` or `u`, is such a zero. Under `Rodas5P` the
  deployment warns and names it. Reason: J3 asks for a sign. The ruling
  stands only if the warning adds nothing to a step, and falls to a line of
  the docstring otherwise.
- **R9. A model that cannot be made at `ServiceDual` is refused when its
  `Model` is constructed under `Rodas5P`.**
- **R10. The step control is the framework's, with the gains `0.7/5` and
  `0.4/5`, and one rule of the method's own: from a step's second rejection
  on, the proposal shrinks fivefold.** Reason: the follow-up. The floor and
  the attempt budget keep their defaults. The rule reads the attempt's
  ordinal, which the `Model` counts. BS3 and DP5 keep their bits.
- **R11. A model stepped at a `Dual` is supported.** The Jacobian is over the
  values, the factorization is `Float64`, and the solves take a right-hand
  side of `Dual`s. The docstring states that the partials are of second order
  in the step, with the laboratory's figure, and that the error test does not
  read them. Reason: the cost is small and a refusal would block a model that
  is only evaluated. Rejected: adding the Jacobian's own derivative to each
  stage, which needs nested `Dual`s.
- **R12. The binding takes the deployment and the executor.**
  `bind_stepper(algorithm, deployment, executor)` replaces
  `bind_stepper(algorithm, T, n_x)`, since the scratch is made from the first
  and the plan from the second.
- **R13. A throw inside a Jacobian evaluation is reported at the component
  that threw, in a phase of its own.**

### What the method does not do, for the report and the user guide

- It serves a small and very stiff model. With a cheap right-hand side and 20
  to 100 states, `BS3` still wins at a fast pole of `1e4` rad/s, since the
  dense factorization costs 31 evaluations at 32 states and 169 at 100. The
  break-even is a fast rate times the tick period of 20 to 60.
- It steps over the transient of a kick below about 100 tolerances. A sample
  at the next tick is right. A guard on a fast underdamped state that
  overshoots and returns inside the step does not fire.
- A stop-gradient that the schema does not show, as a `ForwardDiff.value` in
  mid-expression, leaves a hole that R8 cannot name.

### Open, to record in `pending.md` when the unit closes

- Sparse or block linear algebra and a coloured seeding, from the structure
  the build already has. It is what widens the method to 50 states and more.
- A W-method with one Jacobian per tick, for a dear right-hand side.
- The user guide's section on stiff models: when to pick the method, the
  guard hazard, the form of a jump in a forcing, the clock at a Unix time.
