# Roadmap: variable-step integration

The live roadmap for the integration-step update, settled in discussion on
2026-11-05 and 2026-11-06, amended on 2026-11-11, 2026-11-12 and
2026-11-15, and closed on 2026-11-16. It
stages the work in seven increments, names the rulings the discussion
settled, and lists the decisions each increment still needs. Its `pending.md` bullet carries the
state of the work; this file carries the plan. Every number here is a
reading of the tree at the time of writing, and each brief re-counts what it
pins. The step bound entered on 2026-11-11 between the second increment and
the third. It is numbered 2b, so the numbers the records cite still hold.
Exact periods and the step-length rule entered on 2026-11-12 between the
third increment and the fourth, numbered 3b for the same reason. The
user's rulings of 2026-11-15 on increment 4's prototype amend the plan
below in place.

## What the update is

Today the integration step `h` and the frame are one object: `tₖ = t₀ + k·h`,
and the drain, the pacer, the trace, the checkpoints and the tick lattice
all key to it. The update separates them. The frame stays the fixed,
schedule-determined unit of exposure to the outside. The integration step
becomes the Model's to decide. Two kinds of instant are mandatory, the frame
tops and the instants at which a discrete component is due, and no step
crosses one. Between two of them no step is longer than `h_max`, an optional
bound on the `Deployment`. A fixed-step method proposes nothing, so it takes
each span in the fewest equal steps the bound allows. An adaptive backend's
error controller proposes a step, and the Model clamps it to the bound and
to the next mandatory instant.

## Settled in discussion

Each of these lands in the spec and the log with the increment that first
needs it.

- **Three quantities.** `Δt_frame`, the frame period; `Δt_base`, the base
  lattice of the discrete tier; `h`, the step the Model takes. `h` and its
  derivatives (`h_init`, `h_min`, `h_max`) name the step and its limits,
  `Δt` and its subscripts name what the schedule fixes. `N_base` retires.
  Since 2026-11-11 no method carries a step; see the step bound below.
- **Ownership.** `Δt_frame` is the `Deployment`'s, beside `Δt_base`, by the
  trajectory test: it fixes where root inputs land and, under an adaptive
  method, clamps the step. The simulation owns the activities keyed to the
  frame, never the frame.
- **Independent lattices.** `Δt_frame` and `Δt_base` stand in no required
  ratio. Each instant is computed from its own index, coincidence is
  decided on the deployment's rationals, and the clock is written once.
- **The step lands on due instants, not on base ticks.** A base tick at
  which nothing is due is no boundary. The next due instant is one modular
  computation per component, cached as a next-due index.
- **Every accepted sub-step ends in a boundary.** Projection, the event
  phase to quiescence, publication, the stop-request scan. No drain, no
  ticks unless the instant is due, no deadline. The frame sets the coarsest
  spacing of snapshots and of non-localized detection, never the actual one.
- **The frame top keeps the drain, the control read, the pacer's deadline
  and the trace's ordinal.** Control latency stays one frame budget,
  `Δt_frame/p`.
- **The step bound.** The user's ruling of 2026-11-11, made after increment
  91 landed. `h_max` is an optional keyword of the `Deployment`, an exact
  positive time that bounds every step under every method and need divide
  nothing. `RK4()` and `Heun()` carry no step. The frame tops and the due
  instants are the mandatory instants, and a span runs from one to the next.
  A fixed-step method takes a span of length `g` in `n = ⌈g / h_max⌉` steps
  of `g / n` each, so the steps of a span are equal. Without `h_max`, `n` is
  1: one step per frame, split at the due instants inside it. Deployments
  from before the update map to `Δt_frame = h`, `Δt_base = N_base·h` and no
  `h_max`.
  - *What it reverses.* The step inside the algorithm instance (D-442), the
    step that divides `Δt_frame`, and the step points counted from the frame
    top, the same day's earlier ruling (D-444). Step points go, and with
    them the third lattice of D-445.
  - *Why.* `RK4(h)` reads as a promise of steps of `h`, which the split had
    already broken. A bound promises only what holds, and it means the same
    under an adaptive method. Equal division takes the same number of steps
    as full steps and a remainder, at a lower truncation error: to leading
    order up to `(n/(n−1))^p` lower in a span, for a method of order `p`.
    It also never makes a short step of its own.
  - *Weighed and rejected*, for the log entry. `RK4(h)` as built. A lattice
    of step points on the deployment, `Δt_step`: its one distinct property
    is boundaries at instants no tick moves, which a harmonic `h_max` gives
    anyway, and it forces boundaries on an adaptive controller. The bound
    with full steps and a remainder: it keeps a sliver, and it puts `h_max`
    into the lattice's unit. A warning at construction when a due instant
    splits a step: the split is the designed use.
- **The clock's resolution.** A run is refused where two distinct
  boundaries could take clocks that are equal or out of order, ruled on
  2026-11-11 on increment 91's open point. With `g` the smallest gap between
  two boundaries, the run needs `|t₀|/g + 2·(t − t₀)/g < 2^50` at every
  instant `t`. Under the step bound `g` is the lesser of the lattice's unit
  and `h_max / 2`. The bound is sufficient, not tight. The step bound's
  prototype derived it again from its own clock formulas: `2^51` is the
  first-order threshold, with no room for the terms it drops, so the bound
  is half of it (D-450). It gives a last frame beside the lattice's
  `max_frame`, a function of the deployment and `t₀` that each door
  computes, and each door that refuses a run past `max_frame` refuses past
  the lesser of the two. It does not cover `t*` boundaries, which sit
  on no lattice. §10.5's and D-445's sentences on equal clocks then state
  the refusal.
- **The steps per frame.** `show(deployment)` states the steps of a frame
  no due instant falls inside, and names the components whose due instants
  split frames, at one check per component (D-449). It replaced a count
  over one hyperperiod, which took seconds on a fast component under a slow
  frame. No warning is raised when a due instant splits a step.
- **The seam protocol.** `propose(stepper)`, `attempt!(stepper, model, h)`
  returning acceptance, `discontinuity!(stepper)`, the retained
  `startpoint`, the generic `dense!` a backend may override, and the
  checkpoint pair, no longer empty. The Model owns the clamp, the bounds,
  the attempt count and the discontinuity notice. Landed as D-452 with
  three changes the user ruled on 2026-11-11. `attempt!` returns its verdict
  alone, and the Model reads `propose` before each step and after each
  rejection. Neither `propose` nor the checkpoint pair has a default. The
  attempt writes the trial buffer `xnext`, and the Model commits it. Its
  review added `reset_stepper!`, a seventh call with no default, which
  `init!` makes so that a run is a function of its condition.
- **The discontinuity notice.** Raised at every boundary where a handler
  fired, a tick ran or the drain wrote a value, and at `init!` and
  `overlay!`. What the backend does with it is its own: a fixed-step
  backend ignores it, an integral controller keeps its proposal, a
  proportional-integral controller clears its history. `restore!` never
  reseeds; it restores the stepper's checkpoint field.
- **Freshness.** Read the other way, the same notice says the boundary's
  quiescent table is the next step's first-stage table, so the first stage
  runs the `x_deriv` block alone. The drain may report whether it wrote
  anything, extending the saving to every step of a deviceless run.
  Increment 93 found that the notice and freshness cannot share one report
  (D-452). Freshness may be denied whenever the caller cannot vouch for the
  table, and the notice must depend on the trajectory alone. The frame-top
  hook returns whether it wrote a value, and the caller of a frame says
  whether it continues the last one.
- **Strict first-same-as-last reuse is not built.** The arrival derivative
  of a FSAL backend serves the interpolant, so the lazy sweep for `ẋₙ₊₁`
  disappears for that backend. Since 2026-11-15 neither is built: strict
  reuse is refused with a reason, and the arrival hand-over was dropped;
  see the rulings of that day below.
- **Interpolants.** The cubic Hermite stays the generic `dense!`, above
  the first backend's order, so D-018 stands untouched until a backend of
  order 4 or more arrives; that backend overrides `dense!` with its own
  extension and annotates D-018, and one above order 4 would reopen it.
- **The vocabulary of the policies.** "Localized" and "non-localized"
  replace "boundary-detected", since both policies detect at boundaries and
  differ only in whether the crossing instant is located.
- **The checkpoint.** `ModelState` gains the stepper's carried state: the
  proposal and the controller's memory, both `Float64`. The derivative
  buffer stays out. A restore counts as a discontinuity for that buffer
  alone: its first frame runs the sweep, and it raises no notice (D-452).
- **The `Run`'s counters and the trace's format are unchanged.** The frame
  index counts fixed frames; the boundary ordinal counts more boundaries.
  Replay compares the deployment by value, now with `Δt_frame` and the
  algorithm instance. The what-if replay keeps batches at the same instants.
- **Rewrite, not patch.** `frame.jl`, `stepper.jl`, the grid arithmetic in
  `model.jl`, the three boundary routines, `bind_schedule` and the test
  suites of those four are written again from the new spec text. The
  executor, the event phase, the data plane, the trace, replay, the control
  plane and the pacer are built upon. §2.1, §2.2, §10.2 and §10.4 are
  rewritten as sections; a log position that changes is superseded, not
  annotated.
- **The reconstructed Rejected lists.** On 2026-11-11, ruling on increment
  91's open points, the user left the reconstructed Rejected lists of D-445
  to D-447 as written.

## Ruled on 2026-11-12

The user closed the decisions that named increment 4, before any prototype
of it. Each lands in the spec and the log with the increment that builds
it, 3b or 4 as marked.

- **The cut.** Increment 4 splits in two. Exact time needs no backend and
  goes first, as 3b: the periods, the origin, the clock and the step-length
  rule. It is where the bit-identity invariant ends, since the float
  distance moves a model without localized events and the nearest clock
  moves every model, by ulps. The four move trajectories once, together.
  Increment 4 then moves no existing trajectory, and all its tests are new.
  Since 2026-11-15 that holds for RK4 and Heun only; see the rulings of
  that day below.
- **Exact periods on the `Deployment`.** It stores `Δt_frame`, `Δt_base`
  and `h_max` as `Rational{Int}` and compares and hashes those, where it
  compared their `Float64` values. The bound made the hole easy to reach: at
  a 1 s frame, `h_max = 1//3` and `h_max = Rational(1/3)` compared and
  hashed equal and took 3 and 4 steps per frame, and `replay!` accepted
  one's recording into the other while the state drifted by 0.014 in five
  frames. Increment 3b.
- **One step-length rule: the float distance everywhere.** A step's length
  and its two clocks agree. Where the end's clock is known beforehand, the
  step integrates by the end's clock minus the start's. Where the length is
  chosen first, as at an adaptive step end, the end's clock is the start
  plus the length. Before it, a model without localized events integrated
  by the exact length of the piece and one with them by the float distance
  to the step's end, so declaring a localized event that never fires moved
  a trajectory by ulps. The first ruling of the day was the rule by piece,
  the exact length between two instants the Model knows exactly. The
  prototype built it, and the user reversed it the same day on what the
  prototype showed.
  - *Why.* It is one sentence, and it is the general case, since an
    adaptive step end has no other length. It makes the arrival sweep's
    clock the step end's, but for a rare rounding case, and it makes the
    proposing step from a mandatory instant the rule, where the rule by
    piece left it as a deviation.
  - *What was weighed.* A state that should land on a typed threshold at a
    designed instant does so by luck under either rule. A count in plain
    float addition, for a timer of rate 1 set to zero mid-run: the exact
    length misses 0% to 42% of the time across step sizes, the float
    distance 32% to 48%. Only a state that copies the clock favours the
    float distance. The rule by piece keeps the steps of a span equal bit
    for bit, and for a model that does not read time it keeps the states
    the same at a coarser frame and from another origin. Only a test can
    tell those from round-off.
  - *What it costs.* A model without localized events moves by ulps. D-449's
    equal steps, and its bound that steps by `h_max` itself, hold to the
    clock's round-off, and D-449 takes an annotation. Measured on the
    prototype with the one line changed: 9 of 9841 assertions fail, seven
    that pin D-449's wording in `test_lattices.jl` and two that revert the
    prototype's own repin.

  Increment 3b.
- **The clock is the float nearest the exact instant.** A boundary's clock
  was `t₀ + k·Float64(Δt_frame)`, which can sit an ulp from the float a user
  types: at `Δt_frame = 3//10`, frame 3 reads `0.8999999999999999`. Probed
  at 2804435, `Step(t_step = 0.9)` then fires at a `t*` 9.8 ps past that
  boundary when localized, two snapshots for one event, and a frame late
  when not. At a 0.1 s frame the clock differs from the nearest float at
  352 of the first 1000 frame tops. With the periods exact, every instant
  the Model knows exactly takes the float nearest it: a frame top, a due
  instant and a step end inside a span. A typed time on a lattice then
  equals its boundary's clock, snapshots carry the typed decimals, and
  under the float distance a state that copies the clock lands on them.
  Increment 3b.
- **The origin is exact.** `t₀` is held exact, so the nearest clock holds
  from any origin. `t0` takes the exact forms a period takes, and a float
  at its exact value: an integer or a binary fraction is then what the user
  meant, and `-0.3` or `time()` is its own value, with `-3//10` the
  spelling of the decimal. Refusing a float, as the periods do, was
  rejected, since a wall-clock origin is a float by nature. `init!` puts
  the origin and the lattice's unit over one denominator, so a clock is one
  integer multiply-add and one division, and an origin that does not fit is
  refused at the door. The clock is exactly the nearest float while both
  integers are below `2^53`, at millisecond periods past `10^12` s, and
  within about an ulp beyond, which a float origin with a large binary
  denominator reaches at once. No correctly rounded big division is built:
  Julia 1.13's `Float64(::Rational)` divides the two converted integers,
  and it differed from the nearest float in a third of random cases above
  `2^53`. The checkpoint and the trace header hold and compare the origin
  exact. Increment 3b.
- **The bounds are the Model's and sit on the `Deployment`.** `h_min` is an
  optional keyword beside `h_max`, an exact time through the same door. A
  proposing method requires it, under the rule that a domain rate is not a
  framework default. A fixed-step method leaves it unused, as
  `localization_budget` is in a model with no localized event. The
  constructor refuses an `h_min` above the resolved `h_max`, and one the
  clock cannot resolve over the run, as D-450 does for the lattices. The
  token gains a trait that says whether its method proposes, which the
  constructor reads. The Model clamps every proposal into
  `[h_min, h_max]`, so a backend never reads `h_min`. The recommendation
  had been the instance, as the controller's floor. Its premise fell with
  the next ruling: the Model must enforce the floor, so the instance would
  be a place the Model reaches into for a bound it owns. Increment 4.
- **The floor degrades, and the Model enforces it.** The Model accepts an
  attempt at or below `h_min` whatever the backend's verdict, since no
  shorter step is allowed. Since 2026-11-15 the floor is read by count, not
  by length; see the rulings of that day below. A step that has spent its attempt budget takes
  its next attempt at `h_min`. Either files one new warning kind, at most
  one report per frame, by the doctrine of the two existing budgets.
  `attempt!` returns a `Bool` alone (D-452), so a backend that forced its
  own acceptance could not say so. The attempt budget is a keyword of the
  `Deployment`, counted per step, with a default, beside `firing_budget`
  and `localization_budget`. Together the two bound what increment 93 left
  open: a span takes at most `g / h_min` steps and one more, and a step at
  most its budget of attempts and one more. Rejected: a `StepError` at the
  floor. Increment 4.
- **Equal division is the one shaping rule.** Over the distance `r` to the
  next mandatory instant the Model takes `r / n`, with
  `n = ⌈r / min(proposal, h_max)⌉`. A fixed-step method is the same rule
  under an infinite proposal (D-449). The count is capped at `⌊r / h_min⌋`
  and is at least 1, so division never cuts a step below the floor and a
  span shorter than `h_min` is one step. Division takes the steps a clamp
  takes under a constant proposal and leaves no sliver before a scheduled
  instant, so the last step of about an ulp that increment 93 left cannot
  occur. It never cuts a proposal to less than half, so the controller
  recovers in one step, where a sliver would hold its proposal down for
  several. It can cost one step when the proposal grows inside a span. The
  prototype checks the case where the cap lengthens a step past its
  proposal. Increment 4.
- **A `t*` ends the step under a proposing backend.** The handler's notice
  is raised, the Model asks `propose`, and the shaping rule runs over the
  distance to the span's end. A fixed-step method keeps its remainder,
  offered whole up to the step's end (D-452), so its trajectories do not
  move. What a backend does with the notice stays its own, stated per
  backend. Increment 4.
- **The nonfinite trial needs no new rule of the Model.** A backend treats
  a nonfinite error estimate as a rejection at its strongest shrink, so its
  proposal never becomes `NaN`, which the Model would refuse as an internal
  invariant (D-452). The Model checks accepted trials only, as it does, so
  `NonfiniteState` is thrown where the Model forces an acceptance at the
  floor. An overshoot into a singular region recovers, and a model's bug
  throws a few attempts later. Increment 4.
- **Projection raises no notice.** `x_projection` writes the state at every
  boundary, so its notice would precede every step and always clear a
  controller's memory. Its correction is of the order of the step's error.
  The spec gains the sentence and D-452 an annotation. Increment 4.
- **The recorded set's comparison.** The algorithm instance is compared as
  a whole value for equality and walked field by field for the
  `CheckpointMismatch` message. Increment 4.
- **The first adaptive backend.** Bogacki–Shampine 3(2), three evaluations
  per accepted step under first-same-as-last, its low order what a
  piecewise-smooth right-hand side under a tick-capped step rewards. Since
  2026-11-15 it pays four evaluations per attempt, and its case rests on
  error control at low order; see the rulings of that day below. It
  runs under proportional-integral step control from the start, so the
  stepper's checkpoint field takes its final shape once. The controller's
  constants are fixed per backend at the standard values, part of the
  algorithm's identity and never keywords. The elementary controller is the
  integral gain alone, the setting the convergence test runs at. The error
  test is `|err| ≤ abstol + reltol·max(|xₙ|, |xₙ₊₁|)` on values only, and
  the norm is the maximum over the state, so a quiet component never
  loosens the tolerance of the rest. The instance is
  `BS3(; reltol = 1e-3, abstol = 1e-6)`, the defaults MATLAB, SciPy and
  OrdinaryDiffEq share. `reltol` is dimensionless, so the rule on domain
  quantities does not touch it. `abstol` is in the state's units and has no
  universal value: a state whose meaningful scale is far below `1e-6`
  integrates with no control under the default, which the docstring says.
  A scale declared with the state is the later cure. The token and the
  stepper stay two types, and the new log entry annotates D-442's
  rationale, which puts an adaptive backend's bounds on the instance.
  Increment 4.

## Ruled on 2026-11-15

The user ruled on increment 4's prototype. Each ruling below amends the
plan above where it is cited, and the increment's notes file carries the
detail.

- **The descriptor's format bump and the inspector's pin are void.** The
  descriptor's deployment body is the build's alone, and a diagnostic's
  `kind` is a free string, so `BS3`, `h_min`, `attempt_budget` and
  `StepFloor` change nothing it carries. §13.9 is untouched.
- **Increment 4 moves no RK4 or Heun trajectory, and three rulings move the
  proposing stub's pins.** "Moves no existing trajectory" missed
  `Scheduled`, the stub of `test_stepper.jl`, which proposes. Equal division
  moves its boundaries, a `t*` that ends the step changes one attempt count,
  and the clamp into `[h_min, h_max]` lifts proposals of `0.0`, `-0.1` and
  `1e-20` to the floor where D-452 refused them. The refusal existed because
  nothing else ended the span, and the floor now does. A negative proposal
  takes the literal clamp, and `NaN` stays refused. Each pin is repinned
  with its cause named.
- **The floor is read by count, not by length.** An attempt is the floor's
  when no proposal could shape a shorter one, that is, when its count is
  `⌊r / h_min⌋`. Over a distance of 0.25 with `h_min = 0.1` the cap gives
  two steps of 0.125. Read by length, a rejected 0.125 would be retried at
  the same length until the budget ran out, then a literal 0.1 would leave
  0.15, and the pattern would repeat. A forced step can be up to just under
  `2·h_min`. The spec states the rule by the remedy: when the backend
  rejects the shortest step the shaping rule allows over the distance, the
  Model commits it and files `StepFloor`.
- **Strict first-same-as-last reuse is refused, and BS3 pays four
  evaluations per attempt.** The sweep exists so that expensive
  intermediate computations are not repeated, and the fresh first stage
  (D-447) already takes that saving. What strict reuse adds is one `x_deriv`
  block per quiet step, at the cost of a silent failure mode. Type stability
  and zero allocation matter more than savings of that size. The
  prototype's optional eighth seam call, which handed the fourth stage to
  the localization loop, is dropped for the same reason: it saved 6 sweeps
  of 667 in a 3 s run with events. The seam stays at D-452's seven calls,
  and BS3 costs what RK4 costs per attempt, at one order less.
- **The increment's spec and log lists, as they turned out.** Spec: §2.4,
  §9.2, §10.2, §10.4, §10.5, §10.7, §11.5, §12.6, §12.7, §14.10, Appendices
  B, C and D, and not §13.9. Log: new entries D-460 for the floor and the
  shaping rule, D-461 for the backend and D-462 for the recorded set, and
  D-017, D-133, D-442, D-450 and D-452 annotated.

After the probe of a three-stage pair and the revision, the user ruled on
the same day:

- **BS3 stays.** The three-stage 3(2) pair on BS3's first three stages
  spent fewer evaluations for the same achieved error on every model
  probed: 0.77 to 0.84 of BS3's on a Kepler orbit of eccentricity 0.8 and
  0.9, 0.65 to 0.82 on van der Pol, 0.72 to 0.76 of the `rhs` blocks on the
  example closed loop once steps go below the frame, and 0.75 where the
  frame caps the step. The user kept BS3, preferring the standard tableau
  to uncharted territory for now. The pair joins the later list below.
- **The first rejection is bounded from the first stage's derivative.**
  This amends the infinite first proposal. On Kepler at a 2 s frame and a
  tolerance of `1e-6` the first step spent its seven attempts and dropped to
  `h_min` under a `StepFloor`. A rejection of the first attempt now proposes
  at most the step over which the first stage changes the state by
  `0.8·reltol^(1/3)` of its scale, the rule of MATLAB's `ode23`. A vanishing
  derivative gives no bound. The first attempt still runs whole, one wasted
  attempt per run at most, and the early rejection that would skip its far
  stages is refused for its hazard at the floor.
- **Three small corrections.** §10.4's "one order below the discrete
  solution" is corrected, the half of `_shaped`'s refusal that checks a step
  advances the clock is removed, a mutant having confirmed it dead, and
  D-461 gains the reason for its departure from OrdinaryDiffEq after a
  rejection.

## Open decisions

Each names the increment that needs it ruled and the reading recommended
in discussion.

- **The checkpoint's rest condition.** Frame tops only, or any published
  boundary. Recommended: frame tops for now, relaxed when a sub-step stop
  bites. Deferred.
- **`localization_tol`'s reference.** `Δt_frame`. The budget stays per
  frame. Increment 2.

## The sequence

Each increment runs the pipeline of `rules/increment_rules.md`: a prototype
in a worktree, the docs commit first, one or more code stages, one cold
review. The invariant through increments 1 to 3 is that every existing test
trajectory is bit-identical to today's, the old trajectories being the
oracle for the rewritten loop. Increment 2b should move only trajectories
that increment 91's own tests introduced, those with a bound finer than the
frame and a due instant inside it. That is an argument, not yet a run.
Increment 3b ends the invariant for every model, by ulps, and increment 4
moves no RK4 or Heun trajectory (amended 2026-11-15).

1. **The deployment surface.** `Deployment(build; Δt_frame, Δt_base,
   algorithm = RK4())`, the step inside the algorithm instance and
   `Δt_frame` when the instance names none, `N_base` retired, `Δt_base`
   defaulting to `Δt_frame`, the fixed-step divisibility check, `==` and
   `hash` over the algorithm value, `show`, `_walk_deployment!`, the sugar
   constructors collapsed to a `kw...` passthrough, and the 28 test files
   that spell `h =`. The descriptor's deployment body is the build's alone,
   so it does not change. No change to `frame!`: until increment 2 the
   constructor refuses a step other than the frame and a base tick off the
   frame tops. Spec: §2.2, §9.2, §10.2's backend paragraphs, §10.4, §10.5,
   §11.5, §12.7, Appendices B, C and D. Log: D-442, landing D-227's
   deferred instance form, and D-443, the frame period apart from the step.

2. **The three lattices.** The Model's frame loop advances to the nearer of
   the next frame top and the next due instant, each from its index, with a
   lattice type carrying the index-to-time map for both. A fixed-step
   backend subcycles inside the frame. Sub-step ends and off-grid due
   instants become boundaries; one boundary routine taking the due set
   replaces the three. The localization loop runs per sub-step with its
   tolerance re-referenced. The freshness flag and the drain's report.
   The vocabulary sweep to "non-localized". The sites in `sim.jl` that
   rebuild the `(t, t₀, h)` triple ask the model instead. Spec: §2.1,
   §2.2, §2.3, §3.2, §10.1, §10.4, §10.5, §10.6's boundary kinds, §12.1,
   §12.6, §12.7's `to_time`. Log: D-019, D-082, D-147, D-179, D-290
   superseded or annotated as their positions move. Tests: a 20 ms frame
   over a 100 µs base lattice with periods of 0.1 s and 0.1001 s, counting
   steps; `h < Δt_frame` subcycling; a tick inside a frame sampling the
   frame's inputs; boundary ordinals and frame indices under sub-step
   publication; the first stage over a fresh table bit-identical to the
   sweep's.

2b. **The step bound.** `h_max` on the `Deployment`, `RK4()` and `Heun()`
    without a step, and the frame loop as two nested loops: the outer one
    over mandatory instants, the inner one over the `n` equal steps of a
    span. Mandatory instants keep integer positions, on the unit of
    `Δt_frame` and `Δt_base`. An interior step end has no position and needs
    none, since no mandatory instant lies inside a span. Its clock comes
    from its index in the span, never accumulated. `lattice.step`,
    `lattice.h` and `_step_time` go, and `_localized_step!` stands, since it
    takes the step's end. The clock's resolution refusal and the steps per
    frame in `show` land here. Spec: §2.1, §2.2, §9.2, §10.2, §10.5,
    Appendices B, C and D, with "step point" leaving the glossary. Log:
    D-442, D-443, D-444 and D-445 superseded in part, new entries for the
    bound and for the clock refusal, and the two rejections the log owes
    from increment 91's rulings, which `pending.md` names. The brief settles
    three details: whether `h_max` joins the unit's gcd or the constructor
    stores its ratio to the unit, the second recommended; the constant of
    the clock bound; and what a bound at or above `Δt_frame` does. Tests:
    the trajectories from before increment 90 bit-identical; a harmonic
    `h_max` giving equal steps of `h_max`; equal steps in a span that a due
    instant cuts; the clock refusal at each door; and increment 91's pin on
    step points counted from the frame top retired.

3. **The seam protocol.** `propose`, `attempt!`, `discontinuity!` and the
   non-empty checkpoint pair, with RK4 and Heun rewritten under it, always
   accepting. The cursor gains the attempt ordinal, the nonfinite check
   moves into the attempt, the notice sites are wired, `ModelState` gains
   the stepper field. Spec: §10.2's seam clauses, §12.6, §13.4. Log: D-017
   and D-274 annotated. Tests: a stub backend rejecting on a schedule,
   proving the clock and the buffers untouched by a rejection; checkpoint
   round trips carrying the stepper field; cursor frames naming the
   attempt; a restore followed by a step bit-identical to the unrestored
   run.

3b. **Exact time.** The `Deployment` stores `Δt_frame`, `Δt_base` and
    `h_max` as `Rational{Int}`, with `==` and `hash` over those. The clock
    holds the origin exact, `t0` takes exact forms and a float at its exact
    value, and every instant the Model knows exactly takes the float
    nearest it. Every step integrates by the float distance between its two
    clocks. Spec: §2.1, §2.4, §9.2, §10.4, §10.5, §12.6, §12.7, §14.5,
    Appendices B and C. Log: an entry for each ruling, D-449 and D-260
    annotated. Tests: `h_max = 1//3` and `h_max = Rational(1/3)` at a 1 s
    frame comparing unequal, and `replay!` refusing one's recording in the
    other; a localized event that never fires leaving a trajectory
    bit-identical to the same model without it; a step's length equal to
    the difference of its two clocks; a typed time on the lattice equal to
    its boundary's clock, from a zero origin and from an exact one;
    `Step(t_step = 0.9)` at a 0.3 s frame firing at its boundary in one
    snapshot; a bound finer than the frame bit-identical to the frame at
    `h_max`; each pin that moves named with its cause.

4. **The first adaptive backend.** Bogacki–Shampine with its parameters
   as recorded deployment data, proportional-integral control, `h_min` and
   the attempt budget on the `Deployment`, the shaping rule under a
   proposal, the floor's degradation kind, the value-only norm, the
   descriptor format bump and the inspector's pin. Spec: §2.4's trajectory-fixing list, §10.2's domain
   argument reframed, §10.7's cost bound `Δt_frame/h_min`, §11.5, §12.7,
   §13.9, §14.10's value-norm rule, Appendix C. Log: D-133, D-442 and D-452
   annotated, new entries for the floor and the recorded set. Since
   2026-11-15 the bump and the pin are void, and the lists are the ones the
   rulings of that day give. Tests, the
   first one first: a recording replayed from a checkpoint taken mid-run,
   through frames with rejected attempts and sub-step boundaries,
   bit-identical to the original's snapshots; order of convergence on a
   known solution; zero allocation in the attempt loop through the
   measurement seam; a handler reset followed by the notice; a localized
   event inside a sub-step; the floor's warning; a `Dual` run whose step
   sequence matches the `Float64` run's; the one step after a discontinuity
   taken under integral control alone.

5. **The teaching.** Landed on 2026-11-16, with no code. Section 5 of
   `companions/frame_walkthrough.md` follows one frame under `BS3`, and
   sections 1 to 4 were refreshed to the tree. The docstrings of the new
   types landed with increment 4 and took four glossary links. The note on
   the OrdinaryDiffEq adapter was dropped: §10.2 and D-017's annotation of
   2026-11-15 already say it, and no inventory lists integration methods.
   The tutorial's teaching of the deployment moved to the tutorial's item in
   `pending.md`, since no tutorial exists to hold a chapter.

Later, when wanted: Dormand–Prince 5(4) for the tight-tolerance offline
study, carrying the `dense!` override with its fourth-order extension, the
D-018 annotation and the matched-interpolant question; the checkpoint rest
relaxation; the controller's constants as keywords; the adapter; the
three-stage 3(2) pair on BS3's first three stages, as a second token and
stepper behind the same seam (added 2026-11-15).

Since 2026-12-22 Dormand–Prince 5(4) is wanted. It is an item of the work
order in `design/pending.md`, before the first release, and its rulings are
`design/increments/20261222_dp5/notes_dp5.md`. It landed on 2026-12-28 (D-589).

## Risks

- Publication allocates once per boundary, so a transient of many
  sub-steps allocates many snapshots per frame. The pending garbage
  analysis counts it.
- The due-instant arithmetic runs on `Int` indices; a tiny `Δt_base` under
  a long run needs the overflow guard `_frames_fit` gives frames today.
- A sliver remainder before a scheduled instant. Under a fixed-step method
  equal division makes none, though the schedule can still put two due
  instants a unit apart. Under an adaptive method equal division makes none
  either, as ruled on 2026-11-12.
- The keyword list exists in three copies until increment 1 collapses it.
