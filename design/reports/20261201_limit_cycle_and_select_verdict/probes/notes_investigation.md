# Investigator's notes: the two findings of the tutorial's increment 4

Worktree `../tutorial_4_inv`, detached at `9b33047a` with the prototype's patch. Probes beside
these notes. Runs: `julia --startup-file=no --project=examples/test ../tutorial_4_inv_probes/<script>`
from the worktree. `common.jl`, `variants.jl`, `scenarios.jl`, `old_closed_loop.jl` are copies of the
prototyper's, `common.jl` pointed at this worktree.

## Milestone 1: finding 1, the 50 Hz tracker (2026-12-01)

Verdict so far: not a framework fault. A property of the loop: a rate-saturation limit cycle.

- `f01_reproduce.jl` (`.out`, `f01_cycle_trace.csv`). True state, noise off, 50 m step. Tracker 50 Hz,
  limiters 200 Hz: every signal of the pitch loop cycles at 0.76 s (1.32 Hz). The elevator limiter's
  output is a triangle of ±0.19 rad about 0.023, slewing at 1 rad/s in every frame where it moves.
  The raw command swings ±0.483 about 0.031 and meets the ±0.5 clamp in 5 % of samples. q ±0.45 rad/s,
  θ ±0.055 rad, h ±0.11 m about 1060.4 m. Throttle ±0.0015, not saturated. Steps of 0, 0.1, 1, 2, 5 m
  settle under either limiter rate; 10, 20, 50 m cycle with the 200 Hz limiter and settle with the
  50 Hz one. So the loop is stable in the small and cycles in the large.
- `plain_loop.jl`, `f02_plain.jl` (`.out`). The loop as plain difference equations, RK4 at 1/400 s,
  the spec's order (§5.3: sweep in topological order with the due discrete stages, then the due
  updates, discrete outputs held across the step). Against the framework frame by frame: to 5 s
  2.3e-11 m, to 10 s 3.2e-11 m (h), 4e-13 on the limiter; to 120 s 1.3e-4 m inside the cycle.
  The plain loop gives the framework's figures: 1068.016 m, swing 0.190, period 0.760 s at 50/200;
  1052.313 at 50/50; 1052.327 at 200/200. The rate grid: every pair with the tracker at 100 Hz or
  faster settles; 50 Hz and 25 Hz trackers cycle unless the limiter ticks at the tracker's rate or
  slower.
- `f03_plain_experiments.jl` (`.out`). A: the cycle handed at 60 s to 200/200, 50/50, 400/400 or
  100/200 dies: it is no attractor of those loops. B: tracker and limiter at 3200 Hz with the
  command delayed: settles to 6.25 ms, cycles from 7.5 ms. C: both at 50 Hz, limiter offset: 0 and
  2.5 ms settle, 5 ms on cycle. E: with no limiter the loop settles at 200, 50, 25 and 10 Hz; an
  elevator rate of 3 rad/s settles at 50/200, 2 rad/s cycles.
- `f04_describing.jl` (`.out`). Linear loop cut at the elevator limiter: stable, gain crossover
  18.95 rad/s, phase margin 46°, delay margin 42 ms. Closed-loop poles with the lag: −9.48 ± 20.26i
  and slower. Describing function of a limiter slewing all the time: N = (4R/πωa) exp(−i acos κ),
  κ = πR/2ωa. Harmonic balance reads Re L(jω) = −π²/8 = −1.234. Re L bottoms at −1.01 near
  10 rad/s with no delay: no solution. Solutions appear between 7.5 and 10 ms of delay: at 10 ms,
  0.67 s and a triangle of 0.167 rad; at 15 ms, 0.78 s and 0.195 rad. Measured: 0.76 s, 0.19 rad.
- `f05_margins.jl` (`.out`). F: the framework with both at 50 Hz and the limiter at `Relative(4, Φ)`:
  Φ = 0 settles, Φ = 1 and 2 cycle, as the plain loop. G: 200 Hz tracker behind a 3200 Hz limiter
  settles with 2.5 ms more delay, cycles with 5 ms; the chapter's 200/200 settles with 5 ms, cycles
  with 7.5 ms. I: the chapter's model as built, noise on, settles on 50, 100 and 200 m steps.
- `f06_phase_gap.jl` (`.out`). The one disagreement of F (Φ = 1: 1052.440 against 1052.722) is
  roundoff amplified near the threshold: the gap is 3e-11 m to 10 s, 2e-5 at 15 s, 0.45 m at 20 s.
  No jump at a tick.
- `f07_smallest.jl` (`.out`). Smallest loop that cycles: the plant's linearization, the elevator row
  of `K_fbk` sampled at 50 Hz, the clamp, a 200 Hz limiter at 1 rad/s, the 50 ms lag. No throttle
  loop, no integral term, no sensors. Half the gains (r from δe = 0.1 rad, fastest pole −9.1) settle.

Mechanism: the discrete `RateLimiter` grants a whole tick of slew at the tick, so it leads a
continuous limiter by half its period. The tracker's hold lags by half its own. Equal rates cancel;
50 Hz behind 200 Hz leaves 7.5 ms, past the loop's 5 to 7 ms margin against the rate-limit cycle.

## Milestone 2: finding 2, the mechanism and the reach (2026-12-01)

- Mechanism, read in `src/tracer.jl` and `src/library.jl`. The classifier evaluates each continuous
  member once, at the probe point, with tags on the in-cycle walking faces only (`_trace_direct`,
  `_seed_face`). `Switch` is `ifelse(u.select, u.in1, u.in2)`, and `tracer.jl:67` overloads
  `ifelse(::Bool, ::Tracer, ::Tracer)` to unite both sets. `Select` is a generated chain of
  `select === K ? … : …` on an enum: a real branch, no tracer value in the test, so the arm of the
  probe point's `select` alone reaches `y`. The latch's stage-1 value is `MANUAL`.
- The build refuses the cycle whatever the label: Kahn's stall throws in `_outputs`
  (`build.jl:234`), and `classification` is read by `message` (`diagnostics.jl:1049`) and the
  descriptor (`descriptor.jl:143`) alone. No door lets an artificial cycle through.
- Spec: §13.8 and D-343 say the trace speaks for the branches its evaluations took, and
  `test_build.jl:307` pins a branch decided on an untagged prefix value as `:global`. D-349 calls
  the global tracer a sound over-approximation, exact in one evaluation. The two cannot both hold
  for a member that routes by an untagged value. The message says "checked exactly from their
  code" and qualifies sampled hops only.
- `code_rules.md`: the sentence holds for a cluster of discrete members. Chapter 9's cluster has
  three continuous members, and the dead hops are all `Select`'s.
- Library docstrings broken by it: `DiscretePID` (`library.jl:2656`) and `DiscreteLQRTracker`
  (`library.jl:3007`) promise `:real` for a tracking input computed memorylessly from `u`.
- `g01_reach.jl` (`.out`). Selector at the arm outside the loop → `:artificial`, traced `:global`:
  `Select{Float64}`, `Select` behind a latch, `Switch{SVector{2, Float64}}` (the `ifelse` overload
  covers scalars only), a user branch on a `Bool` input, on its own `Bool` mode, on the sign of a
  `Float64` fed from outside the loop. `:real` at either arm: `Switch{Float64}`, a user `ifelse`.
- `g03_severity.jl` (`.out`). Selector between a pilot's value and half its own output. Latch at
  PILOT: artificial, hint "split `s`, or narrow…". Latch at AUTO: real, hint "break it with a
  state…". The hint's `narrow` read literally (wire into AUTO dropped): refused, `UnconnectedInput`.
  With a `UnitDelay` in the loop it builds, and under AUTO y halves each tick: 8, 4, 2, 1, …
- Red tests written in the worktree before the cure: `test/fixtures.jl` (`FlagPick`, `ModePick`),
  `test/test_build.jl`, `test/test_library.jl` (two testsets), `examples/test/test_longitudinal.jl`
  (chapter 9's cycle pinned `:real`, `dead` empty). Red run: `g02_red_library_build.log`.
- Cure prototyped: `apply_cure.py` edits `src/tracer.jl`; the classifier evaluates a member under
  every combination of its `Bool` and enum leaves, inputs and modes, and unites the maps; past 64
  combinations the member traces structurally.

## Milestone 3: the cure prototyped, the runs, and the close (2026-12-01)

- `f08_old_loop.jl` (`.out`), the prototyper's `p03` rerun here: old `closed_loop` 1052.311 to
  1052.313 under three deployments; new model at rate 4 δe std 0.347 to 0.351; limiters at 4 1052.313.
- `f02` and `f03` rerun on the final `plain_loop.jl`: outputs byte-identical to the first runs.
- Red, before the cure: `g02_red_library_build.log`, 4073 passed, 8 failed, all in the three new
  testsets; `g02_red_examples.log`, 312 passed, 2 failed, both in chapter 9's cycle testset.
- The cure: `g04_cure_tracer.patch` (`src/tracer.jl`, 150 lines of diff), tests
  `g04_red_tests.patch` and `g04_red_test_examples.diff` (the last against the prototype's file,
  kept as `test_longitudinal.before.jl`). `apply_cure.py` is how the patch was made.
- Green, on the final patch: `g05_green_routed.log`, the row of `tracer` plus `library` under the
  gate's flags, 6997 of 6997; `g05_green_examples.log`, 314 of 314. The full gate was not run.
- `g01_reach_cured.out`: every row of `g01` reads `:real` at both arms except the branch on the
  sign of a `Float64` from outside the loop, still `:artificial`. `test_build.jl:307` pins that
  reading as designed.
- The worktree holds the cure and the tests, uncommitted, over the prototype's patch.

Handed on: the full gate on the cure; the spec and log text for it; the mode half of the cure if
the user wants inputs only; the outside-`Float64` branch; nothing of finding 1 is open in the
framework, the chapter's wording on the tracker's rate is the coordinator's.

## Milestone 4: the design study for a robust tracker (2026-12-01)

The user ruled the tracker is to be retuned. Scripts under the `h` prefix; nothing in
`examples/src/` edited.

- `h_common.jl`, `h_candidates.jl`: gains from Bryson excursions, design poles, the elevator loop's
  linear margins, the plain loop's settle test and delay margin. `plain_loop.jl` gained `measured`,
  the sensors' sample-and-hold without noise.
- `h01_sweep.jl` (`.out`): 30 designs over δe, the angles and q. Angles at 0.1 rad and q at
  0.5 rad/s take the fastest pole from -23.5 to -6.7 and keep the step's figures.
- `h02_margins.jl` (`.out`, `_E.out`): added-delay margins in the plain loop on 50, 100, 200 m.
- `h03_framework.jl` (`.out`, `_E.out`): the chapter's figures and the delay margin on the built
  model, measured state and noise on, a `Delay` of K base ticks before `actuators`.
- `h04_linear_margins.jl` (`.out`, `_E.out`): crossover, PM, GM with the lag, with and without the
  tracker's hold.
- `h05_eigen_B.jl` (`.out`): the prototyper's `p07` with B's weights; the continuous loop matches
  the design's eigenvalues to 1.9e-14.
- Recommended: B, `qx` with γ = θ = 0.1 rad and q = 0.5 rad/s, the rest as today.
