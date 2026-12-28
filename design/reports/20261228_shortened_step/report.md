# What a shortened step teaches the controller, 2026-12-28

An adaptive method proposes the length of its next step from the error of the last. The
loop can take less than the proposal, to meet a tick, an instant of `land_at` or the end of
a step that a localized event divided. This report weighs what `BS3` and `DP5` should then
learn from the short step. **Nothing was built.** The item is deleted from `pending.md`.

Pinned: the tree at `4cf5720a`, Julia 1.13, with the candidate rules of
`probes/rules.patch`. Only counts and errors were compared. No time was measured, and the
suite was not run on any rule.

## Summary

- **Today's rule is slow at worst.** After a step far shorter than its proposal, the
  controller climbs back by a factor of ten a step. That costs 2 to 14 attempts.
- **The full rule gains little.** Under ticks it saves `BS3` 4% to 12% of its attempts at
  equal error, and `DP5` nothing. It costs up to 11% where stability bounds the step.
- **Either rule makes runs throw that do not throw today.** It saves the climb, but the climb
  also protects a model that changes at the short step.
- **The worst case has a cure in the caller's hands.** Instants summed by `t += 0.1` cost up
  to nine times the attempts, and the range `0:0.1:60` costs none. The docstring of `init!`
  says so already.

## The mechanism

Let `h` be the step taken, `p` the proposal, `e` the scaled error and `k` the order. The
integral gain alone proposes `0.9·h·e^(-1/k)`, which does not depend on `h` where the error
goes as `h^k`. Three things break that. The proportional-integral law has a net exponent
well under `1/k`. The memory keeps the short step's small error. And no proposal passes
`10·h`. After a step of 1e-7 s in a run of steps of 0.03 s, the next ones were 1e-6, 1e-5,
1e-4, 0.001 and 0.0042 s, and the thirteenth was the first back at 0.028 s.

## The rules

| Name in the patch | On an accepted step with `h < p` |
|---|---|
| `now` | today's law, at `h` |
| `rawscale` | the law as if `p` had been taken, with `e·(p/h)^k` |
| `bounded`, the full rule | the same over `L = min(p, 10h)`. Past a scaled error of 1 it proposes from `h` and keeps the memory. Within it, and with `p > 10h`, it keeps proposal and memory |
| `simple` | `bounded`, but with `p > 10h` it keeps both without looking at the error |
| `sliver`, the narrow rule | keeps both where `p > 10h` and the error allows tenfold growth, else today's law |

`rawscale` is what the deleted item asked for. With a state at rest under a tick every
0.1 s the proposal grows tenfold a step until `0·Inf` gives `NaN`. The run ends in an
`InternalInvariant` at 10.3 s under `BS3` and 6.2 s under `DP5` (`rest.jl`).

Three more were measured and dropped (`dropped_rules.jl`). The integral gain alone on short steps jumps at
`h = p`. A proposal that never falls takes many more rejections. One frozen on every short
step took up to 110 times the attempts.

## The gains

**Ticks, the full rule** (`ticks.jl`, two oscillators and two van der Pol models, five
periods, nine tolerances). Equal error reads today's attempts at the rule's own error, off
today's measured curve. Figures are geometric means of the ratio to today.

| Today's attempts per span | `BS3` | `DP5` |
|---|---|---|
| under 2 | 0.97 (n = 3) | 0.99 (n = 56) |
| 2 to 5 | 0.89 (n = 29) | 1.02 (n = 57) |
| 5 to 10 | 0.94 (n = 28) | 0.98 (n = 34) |
| over 10 | 0.98 (n = 114) | 1.02 (n = 32) |
| all | 0.96 (n = 174) | 1.00 (n = 179) |

A second set of models, mostly at a few attempts per span, gave 0.875 for `BS3` (n = 50) and
0.994 for `DP5` (n = 40). Under `land_at` it gave 0.875 and 0.955 (`second_set/`). Single
cells scatter from 0.5 to 1.3. Most of the drop in raw attempts, 11% for `BS3`, is accuracy
given up, since a short step overshoots its tolerance today.

**Short steps** (`slivers.jl`). Each costs 4 to 14 extra attempts today for gaps of 1e-4 s or
less, and 1 to 2 under either rule.

**Instants that drift off the ticks** (`drift.jl`, `events.jl`), attempts over 60 s with a tick
every 0.1 s:

| | no `land_at`, or `0:0.1:60` | `t += 0.1`, today | `t += 0.1`, narrow rule |
|---|---|---|---|
| Oscillator, `BS3` 1e-3 | 1205 | 6725 | 1727 |
| Oscillator, `DP5` 1e-6 | 604 | 5614 | 1126 |
| Van der Pol, `BS3` 1e-3 | 1250 | 7105 | 1772 |
| Van der Pol, `DP5` 1e-5 | 690 | 5620 | 1212 |

**Localized events** leave a short remainder with no fault of the user's. The narrow rule
saved 0% to 10% of the attempts of event-heavy runs, and 25% in one (`events.jl`).

## The costs

**Stability** (`stability.jl`, the full rule). A fast mode at a rate of 200 beside an
oscillator took `DP5` up to 11% more attempts and `BS3` up to 8% more at 1e-3. Today's low
proposals stay inside the stability bound by accident.

**Throws.** Both probes fly a state at rest whose flow calls `sqrt(x)`, and then make it
decay. The true state never falls below zero, but a stage of a long attempt does, and the
model throws. They are built to provoke it, so their counts are no frequency.

In `throws_after_cuts.jl` the run lands every few milliseconds, the decay starts among those
cuts, and the cuts stop later. Throws on the first free step, of 480 cases: today 0, narrow 0,
full 3, `simple` 73. So a step under a tenth of its proposal cannot confirm the proposal, but
it can refute it.

In `throws_at_changes.jl` a tick or an event starts the decay right at a short step:

| The change comes | Cases | Today | Either rule | Today, with no short step |
|---|---|---|---|---|
| at a tick that ends the short step | 576 | 0 | 384 | 384 |
| at an event just before one | 288 | 144 | 267 | 176 |
| at an event just after one | 288 | 288 | 288 | 176 |
| at an event between two instants | 288 | 0 | 267 | 176 |

Each rule adds 774 throws, the same count row by row. In 618 of those cases today's rule throws as well once the
short step is gone, so there the short step only hides an exposure that is there. In the
other 156 it does not.

## Why nothing was built

A run that is slow still ends with the right answer, and one that throws does not. A model at
rest or in trim that changes suddenly is an ordinary flight. The large saving belongs to
instants that a range spells right, and what is left is a tenth of the attempts of some runs
of one method.

Dropping the kept proposal at every tick and event would avoid most of the throws. It would
also lose most of the saving, since the short steps beside a tick start or end at one. This is
argued, not measured.

Taking the question up again would want a real model that loses time here, a measurement in
seconds, and an answer to the last table.

## The probes

Apply `probes/rules.patch` to a copy of `4cf5720a`, never to the working tree, and run
`julia --project=<copy> <probe>.jl` from `probes/`. `ticks.jl` takes a method and the models'
indices, as in `ticks.jl BS3 1,2`, and `throws_at_changes.jl` the rule, `sliver` or `bounded`. `results/` holds the outputs. `ticks.csv` lists method,
model, period, tolerance, rule, attempts and attempts at equal error over today's, today's
attempts per span, and the error over today's. `second_set/` is an independent probe with
rules of its own. It redefines the controller itself and runs on `742ad34a`, and `groups.py`
sums up its outputs.
