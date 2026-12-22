# Dormand–Prince 5(4): the increment's notes

The rulings here come from a design discussion with the user on
2026-12-22. The item builds on the estimated first step, whose notes are
`design/increments/20261223_starting_estimate/notes_starting_estimate.md`.
The sketches below assume that item has landed. It replaced the floor start
on 2026-12-23, and the passages here that built on a ramp from the floor
were changed that day.

## State, 2026-12-22

- Ruled in discussion as far as the list below goes. Not prototyped.
  Nothing in the spec, the log, `src/` or `test/` has changed.
- The code was read at `55170d09`, and OrdinaryDiffEq in the depot at
  `OrdinaryDiffEqLowOrderRK/Q09W3` and `OrdinaryDiffEqCore/EFb0b`.

## Why

D-461 rejected "Dormand–Prince 5(4) first" and left it to wait "for the
offline study that wants it". `design/increments/roadmap_variable_step.md`
lists it under "Later, when wanted". The user now wants it, before the
first release.

The audience is a user with a smooth continuous model, few or no ticks
and a tight tolerance, who runs offline. The user's ruling: the framework
serves such a user too, beside its focus on hybrid systems and real-time
determinism. Its convenience on complex models of many components
outweighs what it gives up against a bare differential equations package.
§10.2's "case for low order" argues from the home domain alone, so the
new log entry records this second audience in its rationale.

## What it costs here

- **The last stage is not reused.** D-461 refuses the reuse of the last
  stage as the next step's first, and this item does not reopen it. Per
  accepted quiet step the first stage is the derivative block alone
  (D-447), stages 2 to 7 pay a sweep and a block each, and the boundary
  that ends the step sweeps once more at the point of stage 7. That is
  seven sweeps and seven blocks, against six full evaluations in a bare
  package: about one evaluation in six. The count follows section 2 of
  `design/reports/20261116_embedded_pairs/report.md` and a reading of
  `src/frame.jl`. Nothing measured it. The user accepts it.
- **Every accepted step ends in a boundary**, with its sweep, its event
  checks and its publication. That fixed cost favours fewer, longer
  steps, so it argues for the method.
- **Smoothness still decides.** Claim 2 of "the case for low order" holds
  for a continuous model too. A model of linearly interpolated tables
  gains little from order 5.

## The rulings

**R1. A second proposing backend behind the same seam.** The token is
`DP5(; reltol = 1e-3, abstol = 1e-6)`, with `proposes(::DP5) = true`. Its
stepper holds `x₀`, `k₁` to `k₇` and `xnext`. The `Model`'s side does not
change: shaping, the floor, the attempt budget, rejection and the
checkpoint pair work as for `BS3`.

**R2. The dense output is Dormand–Prince's own fourth-order extension**,
as in Hairer's `dopri5`. It is the cubic Hermite plus one quartic term
that vanishes, with its slope, at both ends.

```julia
# x̂(θ) = Hermite(θ) + θ²(1−θ)²·h′·Σ dᵢkᵢ
function dense!(stepper::DP5Stepper, x̂, ẋ₁, θ::Float64, h′)
    _hermite!(x̂, stepper, ẋ₁, θ, h′)          # today's generic body, factored out
    w = θ^2 * (1 - θ)^2 * h′
    (; k₁, k₃, k₄, k₅, k₆, k₇) = stepper
    @inbounds for i in eachindex(x̂)
        x̂[i] += w * (DP5_D1 * k₁[i] + DP5_D3 * k₃[i] + DP5_D4 * k₄[i] +
                     DP5_D5 * k₅[i] + DP5_D6 * k₆[i] + DP5_D7 * k₇[i])
    end
end
```

- It reuses the seven stages, so it never evaluates the `Model` (D-534).
- It computes the correction at each call, so it adds no cache to
  invalidate.
- The stages are the right ones because a `t*` ends its step under a
  proposing method (D-460). The interpolant always spans one whole
  attempt.
- The weights, as OrdinaryDiffEq's tableau holds them
  (`low_order_rk_tableaus.jl`, lines 1202 to 1207):

  | | |
  |---|---|
  | `d₁` | `-12715105075 // 11282082432` |
  | `d₃` | `87487479700 // 32700410799` |
  | `d₄` | `-10690763975 // 1880347072` |
  | `d₅` | `701980252875 // 199316789632` |
  | `d₆` | `-1453857185 // 822651844` |
  | `d₇` | `69997945 // 29380423` |

Rejected:

- *The generic cubic Hermite.* Its local error is O(h⁴), one order short
  of a fifth-order solution. The comment on `dense!` and D-018 already
  say a backend above order 4 needs its own.
- *A fifth-order extension.* It needs stages of its own, and `dense!`
  never evaluates the `Model`.
- *A cached correction vector.* It would be state to invalidate, for a
  saving of six multiplications a component at each trial.

**R3. The step controller gets its own type, shared with `BS3`.** The
controller is the rule that turns a step's error into two things: accept
or reject, and the next proposal. It carries the proposal and the memory
of the last accepted error, which is what the checkpoint pair holds. The
type owns the carried state, the tolerances and the decision. Each method
keeps its tableau, its stages and its estimate, since those differences
are real.

```julia
mutable struct StepController
    const reltol::Float64
    const abstol::Float64
    const exponent::Float64      # 1/k, the elementary controller's
    const pi_error::Float64
    const pi_memory::Float64
    proposal::Float64
    memory::Float64
end

# Fold one component into the worst scaled error, over the values alone.
@inline function _worst(c::StepController, worst, estimate, x₀ᵢ, x₁ᵢ)
    x₁ = _seconds(x₁ᵢ)
    scale = c.abstol + c.reltol * max(abs(_seconds(x₀ᵢ)), abs(x₁))
    isfinite(x₁) ? max(worst, abs(estimate) / scale) : Inf
end

# Accept or reject, and set the next proposal.
function _decide!(c::StepController, h_value, scaled_error)
    if !isfinite(scaled_error) || scaled_error > 1
        shrink = isfinite(scaled_error) ?
                 max(STEP_STRONGEST, STEP_SAFETY * scaled_error^-c.exponent) : STEP_STRONGEST
        c.proposal = h_value * shrink
        return false
    end
    factor = c.memory == 0.0 ? STEP_SAFETY * scaled_error^-c.exponent :
             STEP_SAFETY * scaled_error^-c.pi_error * c.memory^c.pi_memory
    c.proposal = h_value * clamp(factor, STEP_SHRINK, STEP_GROWTH)
    c.memory = max(scaled_error, STEP_MEMORY_FLOOR)
    true
end
```

A method's `attempt!` then ends so:

```julia
    h_value = _seconds(h)
    scaled_error = 0.0
    @inbounds for i in eachindex(xtrial)
        estimate = h_value * (DP5_E1 * _seconds(k₁[i]) + … + DP5_E7 * _seconds(k₇[i]))
        scaled_error = _worst(control, scaled_error, estimate, x₀[i], xtrial[i])
    end
    _decide!(control, h_value, scaled_error)
```

- `BS3Stepper` and `DP5Stepper` become immutable, with a `control` field
  and their vectors.
- Each backend states its own seam one-liners, such as
  `reset_stepper!`. One method over a union or an abstract type would be a
  default, which D-452 refuses.
- `propose!` calls the first step's estimate at a run's start. The estimate
  takes the controller, which holds the tolerances and the exponent it needs,
  and each backend lends it two vectors as scratch.
- The checkpoint's value stays the `(proposal, memory)` tuple, and
  `ModelState.stepper` is untyped, so no checkpoint code changes.
- The body of `_decide!` is the tail of `BS3`'s `attempt!`, moved. The
  item before this one has already taken the starting bound out of it.

Rejected:

- *A copy of the controller in `DP5`.* Two controllers side by side, for
  one mechanism.
- *A type parameter for the order, with `cbrt` kept for `BS3` by
  dispatch.* It existed only to preserve `BS3`'s bits. The item before
  this one moves `BS3` to a power, so the controller is plain data.

**R4. The constants.**

- `DP5` binds `(1/5, 0.17, 0.04)` as its exponent and gains. The gains are
  OrdinaryDiffEq's defaults for `DP5`, read in the depot
  (`OrdinaryDiffEqLowOrderRK`, `alg_utils.jl`, lines 37 and 39):
  `beta2 = 4//100` and `beta1 = 1/5 − 3·beta2/4`. They are Hairer's
  values. D-461's rule was "OrdinaryDiffEqCore's defaults", and for this
  method these are the defaults. The general formula at order 5 would
  give 0.14 and 0.08.
- `BS3` binds `(1/3, 0.7/3, 0.4/3)`, as today.
- The safety factor 0.9, the factor's bounds `[0.2, 10]`, the strongest
  shrink 0.2 and the memory floor `1e-4` become `STEP_*` constants, shared.
  OrdinaryDiffEqCore's defaults for the safety factor and the bounds do
  not depend on the method (`alg_utils.jl`, lines 412, 433 and 804). That
  `dopri5` uses all four values is from memory.
- The default tolerances are `BS3`'s, the ones MATLAB, SciPy and
  OrdinaryDiffEq share.

**R5. Two savings stay refused**, as D-461 left them.

- The last stage is not the next step's first.
- `k₇` is not handed to the localization loop as its arrival derivative.
  The `Model` evaluates that derivative again, one sweep per validated
  trigger. D-461 measured the saving as 6 sweeps of 667.

**R6. The commits, in order.**

1. The controller's refactor, bit for bit against the tip the item before
   leaves. `test/test_adaptive.jl` reads `stepper.proposal` and
   `stepper.memory` at about eight sites, which were lines 33 to 36, 235,
   257, 329 and 395 to 397 at `55170d09`. Those become
   `stepper.control.proposal` and `stepper.control.memory`. The criterion:
   the suite passes with those field paths renamed and no expected value
   touched.
2. `DP5`.

The ruling's docs commit comes before both, by the increment rules.

**R7. The precompile workload gains a `DP5` run** beside `BS3`'s in
`src/precompile.jl`, so a user's first `DP5` run pays no compilation of
the stepper. The user ruled it on 2026-12-22. The coordinator's own
addition: the prototype reports what the run adds to the precompile time.

## What the tests show

- **The tableau.** A script proves the order conditions in rational
  arithmetic, as `pairs_algebra.jl` of the embedded-pairs report did:
  order 5 for the solution, order 4 for the embedded one, order 4 for the
  extension.
- **Convergence.** Slope 5 under equal steps, and the error proportional
  to the tolerance under the integral gain alone.
- **The dense output.** The mid-step error falls as h⁵, and a localized
  event with a known crossing time lands on it.
- **What `BS3`'s tests show, for `DP5`.** Zero allocation in the attempt
  loop and in `dense!`, at `Float64` and at `LinearizeDual`. A `Dual` run
  that takes the `Float64` run's steps. A replay from a checkpoint bit for
  bit. One attempt's estimate and shrink in literals.
- The tests of the `Model`'s side, the shaping rule and the floor, need
  no copy.

## The sites

- `src/deployment.jl`: the token, `proposes`, `show`, the `algorithm`
  keyword's list.
- `src/stepper.jl`: the controller, both steppers, `dense!` and
  `_hermite!`.
- `src/diagnostics.jl`: three messages name `BS3`, at lines 1522, 2563
  and 2734 at `55170d09`.
- `src/checkpoint.jl`: the docstring's line on the carried state.
- `src/precompile.jl`: a `DP5` run beside `BS3`'s (R7).
- `docs/src/api.md`: the list.
- The spec: §10.2's in-house backends and its "case for low order",
  §10.4's passages on the interpolant, the glossary's "interpolant".
- The log: a new entry, and annotations on D-018 and D-461.
- `DP5`'s docstring says who the method is for and what it costs here.

## The frame, and what the guide owes

An offline run wants long steps, and no step crosses a frame top. The
discussion first took the frame as long as the run, then settled on a
coarse fraction of it (R8). These are the spec's facts behind both.

- The log writes every published boundary, and every accepted step ends
  in one (§11.2, D-528). A long frame loses no output.
- Localization brackets a crossing between a step's two ends, not a
  frame's. Two of its constants scale with the frame. A crossing is
  located to `localization_tol·Δt_frame`, and `localization_budget` allows
  8 localizations a frame (§10.4). On a step shorter than that width
  `_crossing` (`src/frame.jl`) runs no trial, and the crossing folds into
  the step's end with no warning.
- A run ends at the first frame top at or after its end time, and the
  last frame is never shortened (§2.4). The longest useful frame is the
  run's length.
- A stop, a pause or an interrupt takes effect at the next frame top. A
  stop request from the model is read after every boundary.
- Checkpoints and `step!` work in whole frames, and root inputs drain at
  frame tops.
- `StepFloor` files once a frame at most.
- The clock's resolution depends on `h_min` and the run's length, not on
  the frame (§10.5).
- The log holds the instants the controller chose, not a regular grid. A
  user who wants output every Δ sets `Δt_frame = Δ`, which caps the steps
  at Δ.

**R8. The frame is the period of supervision, and an offline run takes a
coarse fraction of the run as its frame**, not the whole run. The frame is
chosen so that a healthy model has a handful of events in it. An orbit
study takes one orbit a frame, for example.

- Supervision is what stays tied to the frame: inputs drain, stops and
  pauses take effect, checkpoints are possible, warnings fold, and
  chattering is bounded.
- Under such a frame the cap on the steps rarely binds, the default
  budget of 8 keeps its meaning, and an interrupt takes effect within a
  frame.
- A user may still run one frame. The budget then counts the run's
  localizations in total, so that user raises it.

**R9. The localization tolerance stays a fraction of the frame, and the
budget a count per frame.** D-446 stands, and nothing in the spec or the
log changes. A frame chosen as R8 says measures the model's own time
scale for events. A millionth of it is then a sensible resolution with no
number of seconds to choose, which is D-133's reason for a relative
tolerance. An orbit a frame locates to about 5 ms on a 90-minute orbit,
far below the steps.

Rejected, for the tolerance:

- *Relative to the last integration step*, a fixed width in θ. D-446
  rejected it. A sliver would pay every trial, where today it pays none,
  which also keeps a chattering frame cheap. The resolution would not be
  known from the deployment. Every fixed-step multi-rate run with events
  would move.
- *Relative to the step bound*, `h_max` when set and the frame otherwise.
  It stays a quantity the deployment fixes and never vanishes on a
  sliver. It helps only a deployment that sets `h_max`, and it moves
  every deployment that sets one and has events.
- *Absolute, in seconds.* The rule is already a fixed width in seconds
  for a deployment, so D-446's reasoning would survive. The trouble is
  the default. Derived from the frame, it leaves a keyword with two
  meanings. With none, every model with a localized event takes one more
  keyword. A fixed one is silently coarse for a model at microsecond
  frames. Under R8 the gain is small, for amending D-133 and D-446 and
  changing the unit of a recorded constant.

Rejected, for the budget:

- *A count per step.* D-446 rejected it. Under a proposing method it is
  also empty, since a `t*` ends its step.
- *A count of consecutive localized steps, reset by a quiet step.* It
  condemns a healthy model that switches faster than its natural step,
  such as a relay, whose count never resets.
- *A window in seconds.* It is a new keyword with no universal default. A
  sliding window carries state across frame tops, so the checkpoint grows
  a field. A tiled one is a second frame in all but name.
- *Spacing against the tolerance.* Crossings closer than the tolerance
  mark a pile-up, and the rule needs no keyword. It does not bound a
  paced frame's work, so the count per frame would stay beside it.

What stays exposed: a user who runs one frame gets coarse events without
a warning. The guide says so, beside its advice on the frame.

The user guide owes a section on offline studies under an adaptive
method. It says:

- the frame: a coarse fraction of the run, chosen so that a healthy model
  has a handful of events in it, and what waits for frame tops;
- a run of one frame: its events are located to a millionth of the run,
  with no warning where a step is shorter than that, and its budget
  counts the whole run's localizations;
- the first step: the method estimates it from the model at the start, at
  two evaluations;
- `h_min`: it caps the run's reach;
- `h_max`: set it when the model has events, or when a late change in its
  inputs could meet a step grown long over a quiet stretch;
- reading the log: it is uneven, so weight by time, and do not
  difference across slivers;
- repeated runs: a restore keeps the proposal, where `init!` estimates the
  first step again;
- which method: when order 5 pays, and when a kinked model starves it.

## Open

- The inspector's pin. The descriptor records the algorithm as text and a
  `proposes` flag, so its format should not change. The inspector's repo
  was not checked.
- Whether `dopri5`'s four shared constants match, as R4 says from memory.

`design/increments/roadmap_variable_step.md` listed this method under
"Later, when wanted". It took a line on 2026-12-22 that points here, as
the user ruled.

## Out of scope

- A regular output grid sampled from the log through the interpolant. It
  would lift the cap a fine frame puts on the steps. It is a separate
  feature.
- Any reuse of the last stage.
