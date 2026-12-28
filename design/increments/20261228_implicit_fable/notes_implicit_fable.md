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
