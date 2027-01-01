# The θ = 0 validation: input drains, epochs, and the localization trigger

*Companion explainer, non-normative. The design document ([§10.4][s10-4], [§10.6][s10-6]; context in [§2.3][s2-3], [§11.4][s11-4]) wins
wherever the two disagree. Here tₙ and tₙ₊₁ are the ends of one substep, the stretch the
integrator advances in one accepted attempt, and tₙ is taken to be a step's start, since
only a step's start has a drain. Written against the design as of [D-180][d-180]–[D-182][d-182] and [D-566][d-566]: detection
policy declared on the event, honest priors under budgeted re-firing,
`localization_budget`/`firing_budget` as the two event budgets.*

This document explains one small mechanism — a single extra guard evaluation at the
start of every localization — and why it matters: it closes a correctness hole
in the localization trigger, supplies a value the root-finders always needed but the
design document never sourced, and draws the jurisdictional line between the two kinds of edges a
guard can exhibit. The mechanism is easy to state and easy to implement; what is worth
preserving is the *reasoning*, because every piece of it follows from timing rules
settled elsewhere in the design document, and a future change to any of those rules should be
checked against this chain.

## Section 1 — The problem: the prior and the trials straddle an input epoch

The ordering of operations at tₙ, where one step ends and the next starts, is:

> boundary sequence of the completed step → input drain → integrate the next step

Priors — each event's record of its predicate at the last boundary — are sampled at
the boundary's *quiescence*, before the drain. Localization trial evaluations during
the next step evaluate guards by running sweeps against the *post-drain* inputs. So
the prior and the trial evaluations sit on opposite sides of a jump in the inputs:

```
      boundary tₙ                        step [tₙ, tₙ₊₁]                 boundary tₙ₊₁
──────┬────────────────────┬──────────────────────────────────────┬──────
      quiescence:          drain:          integrate under u_new  guards see u_new
      priors sampled       u_old → u_new   trials: σ(x̂(θ), u_new)
      under u_old
```

The localization trigger is "prior not-holding, holding now" ([§10.4][s10-4]). Its original
endpoint argument claimed the bracket's left end stays strictly not-holding because
the interpolant reproduces the endpoint exactly (x̂(0) = xₙ) and trial sweeps are
deterministic. That argument silently assumes the θ = 0 trial evaluation reproduces
the prior's *sample*. Determinism only guarantees it reproduces the prior's *state*. The two
coincide only if everything else the guard reads is also unchanged — and one input is
not.

## Section 2 — Only `u` can differ: the availability audit

Enumerate every channel a guard can read, and compare its value in the prior's
evaluation context (tₙ's quiescence) against its value at a θ = 0 trial evaluation:

| guard input | at θ = 0, comes from | consistent with the prior's context? |
|---|---|---|
| `x` | xₙ, written into the state buffer | yes — x̂(0) = xₙ exactly (the interpolant's endpoint) |
| `y`, `ws` | recomputed by the interior sweep from xₙ | yes, *if* the sweep's other inputs match |
| `m` | current mode stores | yes — handlers only run at boundaries, and priors are sampled at quiescence, after the last one |
| discrete cells | the signal table, ZOH-held | yes — interior sweeps exclude discrete entries, so the cells still hold the step's values |
| `t` | the clock written back to tₙ, the value it had at the boundary | yes |
| `u` | the current root inputs — **post-drain** | **no** — the prior was sampled pre-drain |

Sweeps are deterministic, so the audit is exhaustive: if the θ = 0 evaluation
disagrees with the prior, the drain is the only possible culprit. (Under the retired
deferral design there was a second source — the manufactured not-holding prior. With
[D-181][d-181]'s honest priors, the prior is unconditionally the quiescent sample, and the
drain is the *sole* source of disagreement. This is what makes the validation trial
evaluation a conclusive discriminator rather than a heuristic.)

One ordering rule makes the "still consistent" rows true, and the design document makes it
explicit ([§10.4][s10-4]): the localized-event trigger checks run against the **arrival sweep**
at tₙ₊₁ — *before* the boundary's due-gated sweep refreshes any discrete cells. So
trial evaluations see the same held cell values the step actually evolved under,
and t\* firings strictly precede tₙ₊₁'s boundary sequence.

## Section 3 — Input epochs, and the two kinds of edges

The drain runs once per step, at its start, so the root inputs are piecewise
constant in model time. Call each maximal span of constant root inputs an
**input epoch**; the drain at a
step's start is an epoch seam. A guard σ(x, u, …), viewed as a function of model time
along the run, can change for exactly two reasons:

- **Within an epoch** — only the trajectory moves. A not-holding → holding transition
  inside a step is a **trajectory-caused edge**: there is a genuine crossing instant
  t\* ∈ (tₙ, tₙ₊₁] at which σ passed through zero. Root-finding it is meaningful.
- **At an epoch seam** — `u` steps discontinuously, and σ can jump from negative to
  positive *at the seam itself*, with no state motion and no zero crossing anywhere.
  It teleported across zero rather than passing through it. This is an
  **epoch-caused edge**.

A concrete pair, for a localized event with guard σ = x.ω − u.ω_ref (state crossing a
commanded threshold):

- *Trajectory-caused:* ω_ref stays 100; ω climbs 95 → 103 during the step. Prior:
  σ = −5. Arrival: σ = +3. The state moved past the threshold; ω(t\*) = 100 exists
  and is localizable.
- *Epoch-caused:* ω holds at ~95; the drain lands a new command ω_ref = 90. Prior
  (pre-drain): σ = 95 − 100 = −5. Arrival: σ = 95 − 90 = +5. An edge is observed —
  but the *threshold moved past the state*. Under u_new, σ was ≈ +5 for the entire
  step. There is no root; a bracketing root-finder cannot even initialize (both ends
  positive).

The gate idiom for localizing mixed predicates — `(gate) ? σ : -one(σ)`, with the
gate reading `u`/`m` — is blessed by [D-290][d-290], so `u`-reading localized guards are a
supported class, not a corner. Epoch-caused edges are therefore ordinary events, and
the trigger must handle them by design, not by accident.

## Section 4 — The validation sequence

Nothing per-guard is stored across the boundary — the detection registers hold
predicate samples and a counter, never values (detection bookkeeping, not model
memory). The validation is a *reconstruction*, using the standard trial-evaluation
mechanics (write a state into the buffer, run the interior sweep, call the guard):

1. Integration lands at tₙ₊₁; arrival sweep; each localized event's guard is
   evaluated. Event E: prior not-holding, σ₁ = σ(tₙ₊₁) holding → trigger.
2. **θ = 0 trial evaluation, before anything else is built**: write xₙ into the
   state buffer — xₙ is already retained by the stepper, because every
   interpolant needs (xₙ, ẋₙ, xₙ₊₁, ẋₙ₊₁), so the trial requires no new retention —
   run one interior sweep, evaluate E's guard → σ₀. No interpolant is needed for
   this trial: x̂(0) = xₙ *identically*, so it runs before the interpolant exists.
3. **σ₀ < 0 (not-holding)** — trajectory-caused. Genuine bracket. Now pay the lazy
   costs — one sweep for ẋₙ₊₁, build the interpolant — and hand ITP/Brent the
   bracket **with both endpoint values**, (tₙ, σ₀) and (tₙ₊₁, σ₁), σ₁ retained
   transiently from step 1's evaluation. This is where the left bracket value comes
   from: ITP and Brent are value-based, the prior stores only a predicate, and the
   design document previously never said who supplies σ(tₙ). The validation trial evaluation
   *is* its source.
4. **σ₀ ≥ 0 (holding)** — epoch-caused. The drain flipped the guard at the step's
   start; no crossing exists inside the step. Discard the localization: E fires inside
   tₙ₊₁'s ordinary iteration. Mechanically this is almost nothing — *not localizing
   is the action*: skip and fall through, and the boundary's event phase detects the
   edge (prior not-holding, sample holding) and fires E exactly as a
   non-localized event.
5. The buffer is overwritten by the next trial evaluation or restored as usual —
   trial evaluations own the buffer during localization.

Cost accounting for the degenerate path: one interior sweep total. ẋₙ₊₁'s sweep is
never paid, the interpolant is never built, `localization_budget` is untouched (it
counts localizations performed; none was), and no warning is emitted.

The validation runs for every triggered substep until the step's budget is spent, but only
a substep that opens a step can fail it. A substep that starts at a t\* has no drain before it, so its σ₀
reproduces the prior and its edges are always trajectory-caused.

## Section 5 — Why boundary firing is the *correct* outcome, not a concession

The cause of an epoch-caused edge is the jump of the input, and input timing is known to
one step by construction. The input arrived asynchronously while an earlier step ran, and
the drain moved it to the next step's start. This is the same doctrine that
forbids draining at t\* boundaries. Inputs change only where a step starts, so a step's
inputs hold across every piece that a t\* leaves ([D-577][d-577]). An event whose cause is only defined to step resolution has
a firing time that is only defined to step resolution. **There is no finer truth for
localization to recover — t\* doesn't exist**, not merely "isn't worth computing."

This is the discrete-driven exactness doctrine ([§10.4][s10-4], [D-365][d-365]) resurfacing: for edges
caused by a jump of a root input or a mode, non-localized detection is not a cheap approximation, it *is*
the semantics. Localization's jurisdiction is trajectory facts; the θ = 0 trial
evaluation is the jurisdictional check at its door. That is also why the degenerate
path warns nothing:
an input-gated event firing at boundary granularity is correct sampled-input timing,
and a warning would fire on every such event — pure noise.

Note the symmetry with the *right*-end degeneracy already in [§10.4][s10-4]: t\* = tₙ₊₁
exactly → localization result discarded, event fires inside tₙ₊₁'s ordinary
iteration. The θ = 0 validation is its left-end mirror, discharging into the same
mechanism: when localization has nothing to say, the event falls back into the
ordinary boundary iteration — one boundary, one snapshot, no special path.

## Section 6 — What the validation repairs in the design document's own argument

Before: "t\* = tₙ is structurally impossible" rested on the prior's *testimony*
(not-holding at quiescence) plus determinism — and the testimony is about the wrong
epoch for `u`-reading guards. After: the argument rests on the *observed* left end.
The validation trial evaluation either establishes σ₀ strictly not-holding — from
which everything downstream follows unconditionally: the returned endpoint (the
smallest trial point where the predicate holds) is strictly later than tₙ, the guard
observably holds at t\*, and the post-fire prior records an actual observation — or
it routes the event to boundary firing, where none of those claims are needed.
Observation replaces testimony at exactly one point, and the whole endpoint-policy
chain becomes unconditional.

A closing remark on design method: the trial never asks *why* the prior disagrees
with the left end — drain-staled, or (in the retired deferral design)
manufactured. It replaces the register's account of the left end with an observation
of the left end under the current epoch, and lets the ordinary machinery act on it:
bracket → localize, no bracket → boundary firing. One observation, no case analysis
over the register's history. Mechanisms with that shape tend to survive redesigns of
the bookkeeping around them — this one survived the replacement of deferral by
budgeted re-firing ([D-181][d-181]) without changing a single step.

<!-- citation link definitions — generated by tools/linkify.jl; do not edit -->
[d-180]: ../log.md#d-180--bank-per-event-direction-as-an-unbuilt-guarded-addition
[d-181]: ../log.md#d-181--replace-once-per-boundary-firing-with-budgeted-re-firing
[d-182]: ../log.md#d-182--add-a-θ0-validation-probe-to-the-localization-trigger
[d-290]: ../log.md#d-290--localizations-exact-detection-left-end-discriminator-endpoint-and-t-boundary
[d-365]: ../log.md#d-365--narrow-exact-boundary-detection-to-guards-over-modes-root-inputs-and-held-discrete-outputs
[d-566]: ../log.md#d-566--declare-an-events-detection-policy-and-hold-its-guard-to-it
[d-577]: ../log.md#d-577--run-the-loop-by-steps-and-remove-the-frame
[s10-4]: ../design.md#104-localization-mechanics
[s10-6]: ../design.md#106-event-iteration-at-boundaries-to-quiescence-budgeted
[s11-4]: ../design.md#114-inbound-per-device-staging-representation-and-the-drain
[s2-3]: ../design.md#23-events-two-detection-policies
