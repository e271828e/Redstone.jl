# What a shortened step teaches the controller: notes for the implementer

The user ruled the item on 2026-12-26. The ruling, its reason and the first figures
are in `design/increments/20261226_frame_removal/notes_frame_removal.md`, under
"Found on the way". These notes add how to build it, what it moves and what it is
worth. "Step" here is the integrator's, as the spec has it today.

## State, 2026-12-26

- Not started. Nothing in the spec, the log, `src/` or `test/` has changed.
- The code was read at `4b2aeabe`, and the probes ran on it.

## The idea in one paragraph

A proposal is a prediction from the last step's error, and only the attempt measures
the real one. A rejection is always about the tolerance, whatever shortened the
attempt. A cut says nothing about the tolerance, so an accepted one is to leave the
controller as the proposed step would have.

## How the stepper knows

It compares the length it tried with its own proposal. The seam does not change.
`_decide!` is the one place that replaces `control.proposal` in a run, so the proposal
still stands when `_decide!` reads the attempt's error. The accepted branch gains a few
lines:

```julia
ratio = control.proposal / h
if isfinite(ratio) && ratio > 1          # the Model shortened the step
    ratio > limit && return true         # too short to judge
    scaled_error *= ratio^3              # the error at the proposed length
    h = control.proposal
end
```

| Case | `ratio` | Effect |
|---|---|---|
| The step as proposed | 1 | today's rule |
| Shortened by a due instant, a frame top, a stop or `h_max` | above 1 | scaled |
| Lengthened by the floor | below 1 | today's rule, on the length tried |
| First attempt of a run, an infinite proposal today | infinite | today's rule |

- An estimate of the first step is to replace the infinite proposal, and the floor start
  that would have done so is withdrawn. Where `h_max` or an instant shortens the
  estimated step, the ratio is finite and above 1, so the estimate's item rules whether
  a first attempt is scaled.
- The rejected branch does not change. It shrinks from the length tried.
- The test `ratio > 1` needs no slack. The rule is continuous there, so a ratio an ulp
  above 1 changes nothing that matters.
- Equal division shortens nearly every step a little. So most steps take the new
  branch, and nearly every `BS3` trajectory moves.
- A `t*` needs no case. `_decide!` reads the full attempt before the event is located.
- The checkpoint pair stands, since the proposal and the memory are all it needs.
- The power is the estimate's order, 3 for `BS3` and 5 for `DP5`. In the shared
  controller of `design/increments/20261222_dp5/notes_dp5.md` it is `1 / exponent`.

## Ticks, and why the first figure was too high

`cut_control.jl` imitated ticks and raised no discontinuity notice. A real tick raises
one, which clears the memory (`src/model.jl`, `boundary!`). With no memory the
controller takes `h·err^(-1/3)`, and the scaling cancels out of that formula. The two
rules then differ only in the growth limit, ten times the length tried against ten
times the proposal. So real ticks gain less. `probes/ticks.jl` ran the loop as it
stands, 60 s of the oscillator and 120 s of the aircraft of `docs/`:

| Run | Attempts, today | Attempts, scaled |
|---|---|---|
| Oscillator, ticks every 1 s | 931 | 865 |
| Oscillator, ticks every 0.3 s | 991 | 855 |
| Oscillator, ticks every 0.1 s | 1365 | 946 |
| Oscillator, ticks every 0.02 s | 3009 | 3009 |
| Aircraft, frames of 1 s | 419 | 348 |
| Aircraft, frames of 0.2 s | 642 | 627 |
| Aircraft, frames of 0.05 s | 2433 | 2414 |

Where every tick caps the step far below the proposal, there is nothing to gain. The
gain is largest across slivers. Two components that tick every 0.5 s, 1e-7 s apart,
took 2295 attempts today and 990 scaled (`probes/slivers.jl`). There the growth limit
makes the controller climb back from each sliver by tens.

**The aircraft's gain is the frame's doing.** The model is continuous and nothing in it
is due, but a frame top is a mandatory instant, so equal division shortens nearly every
step. In 1 s frames the proposal is typically 1.24 times the length tried. In one frame
of 1000 s it is 1.0004 times, and the two rules agree, at 2512 attempts and 2520
(`probes/frames.jl`). Once the frame is removed, the rule serves models with ticks or
stops, and a continuous one without stops gains nothing.

## What it is worth at equal accuracy

Today's rule is timid after a shortened step, so it often beats its tolerance by
accident. The scaled rule uses the tolerance it was given, so the error at a given
`reltol` can rise. `probes/precision.jl` compares work against error.

- The aircraft gains nothing at equal accuracy. Today's 527 attempts reach 2.5e-4 m/s,
  and 524 scaled ones reach 2.7e-4 m/s, at a tolerance three times tighter.
- The oscillator, with ticks every 0.1 s, does gain. At the default tolerance it takes
  946 attempts for 1365, and its rms error falls from 7.4e-3 to 3.3e-3. By a `reltol`
  of 1e-5 the gain is 13% in attempts at about the same error.

So the case for the rule is that the tolerance means the same whatever shortens the
steps, and that a sliver costs nothing. A lower count on a smooth model is not a
saving by itself.

## The limit

Its value hardly matters. Limits of 3, 10, 100 and none gave the same counts within 1%
in every run of `ticks.jl`, and 10, 1000 and none did across the slivers. Its one use is
to keep round-off out of the scaling. The estimate's round-off falls as `h` and the
scaling grows as `1/h³`, so their product grows as the square of the ratio. By that
estimate, not a measurement, it reaches the tolerance near a ratio of 1e7 at the default
`reltol` and near 1e4 at 1e-9. Any limit from 10 to 1000 is safe. The recommendation is
to reuse `STEP_GROWTH`, which is 10, rather than add a constant.

A step past the limit leaves the proposal as it was, perhaps for long under fast ticks.
That is harmless. The proposal is unused while every step is shortened, and a stale one
costs a rejection when a longer span opens.

## What moves

The suite's `adaptive`, `stepper` and `diagnostics` files and the examples' tests ran
with the rule switched on by `probes/rule.jl`. The rest of the suite did not run. The
runs were made with the frame in place.

- `test/test_adaptive.jl`, lines 223 and 227. Their helpers `elementary` and
  `proportional_integral` compute the proposal from the length tried. They are to scale
  as the rule does, which needs the proposal before the attempt in the `Watched`
  record.
- The tutorial's flight, but only while the frame stands. `examples/test/test_longitudinal.jl`
  pins it at lines 317, 318 and 328, and `docs/src/tutorial/linearize.md` quotes its 418
  steps and 4e-4 m/s. Under the scaled rule it takes 338 steps, its gap is 1.07e-3 m/s
  against a pin of 1e-3, and some steps reach 0.5 s.
- The allocation test of the attempt loop passes.

The frame's removal comes first in the work order, and it moves the flight's figures
itself. After it nothing shortens the flight's steps, so this rule should barely touch
them. The exception is a chapter that declares stops with `land_at`, to compare flights
at whole seconds, since a stop shortens a step. The tutorial is therefore no reason to
land this item with another.

A test worth writing states the principle. With an error that follows the cube exactly,
an accepted step cut to any fraction above the limit leaves the same proposal and the
same memory as the whole one.

## Rejected

- *A flag from the `Model` that the step was shortened.* The stepper has both lengths,
  and the seam would grow for nothing.
- *The proposal restored after a cut, with the error as measured,* which is
  OrdinaryDiffEqCore's rule. The small error then stands for the long step, so the
  next proposal overshoots. It was not measured here.
- *An accepted shortened step ignored.* Equal division would then freeze the
  controller, as the ruling's table shows.

## What it does not cure

A replay still has to know from when a `t_end` applied. A cut attempt that is rejected
gives a slightly different retry than the whole one, since the cube law is approximate.
In the case worked out the two retries were 0.03302 s and 0.03255 s long.
