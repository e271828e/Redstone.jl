# Notes: tutorial increment 3, half b (chapters 6 to 8), prototyper

Worktree `Redstone.jl-worktrees/tutorial_3b`, detached at 1d355064. Commit nothing.

## Milestone 1 (start)
- docs env instantiated (40 s cold, Redstone precompile 33 s).
- examples tests at tip: Longitudinal 227/227, 43 s wall.
- p01/engage_probe.jl: the draft `selection` (latch + switches, δe_prev wired
  straight from the switch) under the final `piloted` is refused at
  `Simulation(...)` with 2 AlgebraicCycle, 930 chars, 3 lines, cites §5.5.
- `show` of a `Group` prints the raw struct (one huge line): a block must not
  end on a group value. Ends on a definition instead.
- Plan: page `piloted` written once; `selection` twice (draft, then cured).
  `cascade` redefined whole with the keyword (option i).

## Milestone 2 (three skeletons build, placeholders still bare)
- `make_dev.jl <pages...>` builds only the named tutorial pages into
  `build_dev/`; `extract_outputs.py <html> <txt>` writes the outputs files.
- engage.md: every pin of the testset reproduces (2002/12002 via t_plus,
  latch 30.2, jumps -0.00063/0.0106, gaps 0.0048/0.0255, recapture 0.060,
  by hand 988.02..1016.74). New number shown: δe_steady = 0.00236 over
  [80, 90) (companion's 0.0024), extrema by hand. Check vs package: true.
- approach.md: touchdown 726.6468115368581, h at stop -1.95e-10, γ at stop
  -0.030258, V 50.0034, contact true, stop inside frame (726.645, 726.6475),
  log 65538 snapshots of 290660 (thinned, stride 20 ms early, 10 ms later),
  tracking 0.2462 on the thinned log, last h_ref -0.05. Check vs package: true.
- replay.md: trace opened at frame 0, 6670 records (3 by hand + 6667),
  last frame 290659, writers ["harness" => [h_ref, V_ref, δe_pilot,
  δt_pilot, engage]]. Replay bitwise true. Checkpoint frame 24000,
  boundary 24001. Second approach 559.9669062395417, frame 223987.
  Restored again at 1.5: same touchdown, true.
- `show` of Checkpoint, Trace, TerminationRecord, Group: raw structs. Only
  TerminationRecord is short enough to print (one line).
- restore! of the approach's checkpoint onto `piloted`: 4 CheckpointMismatch,
  3365 chars, long path lists. Not shown on the page.
- log_max = Inf on the approach: +404 MB live. Not set on the page.

## Milestone 3 (placeholders written, pins added, mutants running)
- Placeholders: engage 24, approach 21, replay 16, index 3 lines.
- make.jl: three pages numbered 6 to 8 after linearize (room for 4, 5).
- Pins: 16 new assertions (227 -> 243 green). See the report's list.
- Mutant runner `mutants/run_mutants.py [M1 M2 ...]` mutates
  examples/src or the test, runs Pkg.test(), restores; logs per mutant.
  NEVER build the docs while it runs: the docs load the mutated examples.
- First run (loose regex): M1 elevator lag left the extrema pin green
  (atol 0.01); M2 Bool guard turned the in-frame pin red; M3 q_ctl Kp
  turned the steady-jitter pin red. M8 Cmq and M9 rate limit added for the
  extrema pin.
- @ref: a Library name needs `[`Library.Switch`](@ref)` or
  `(@ref Redstone.Library.Switch)`; bare `UnitDelay` does not resolve on a
  CurrentModule = Redstone page (probe reftest/).
- hunks/ship_scenario.patch: the alternative of shipping fly_by_hand! and
  descend! in the examples package (not applied).
- p03: `step!(sim; t_end = 1)` alone advances ONE frame and returns 1, run
  open (the default count is one frame; t_end is only a stop policy). With
  `frames` large enough, reaching t_end closes the run (EndTimeReached,
  terminal). So no call advances to an absolute instant and keeps the run
  open; the pages sum durations with `t_plus` (5, 2, 23).
- p03: `series(a, …) == series(b, …)` is false for bitwise-equal logs
  (`Series` has no `==`; `isequal` false too); compare `.t` and `.columns`.
- The checkpoint's instant is the documented `cp.state.t`; replay.md prints
  (t = 60.0, frame = 24000, boundary = 24001). Pin to add after mutants.

## Milestone 4 (gates)
- Mutants (mutants/*.out, per-mutant logs M8.log, M9.log): M2 Bool guard ->
  in-frame pin red; M3 q_ctl Kp -> steady-jitter pin red; M4 default prefix
  -> boundary pin red; M5 V_ctl Ki 0 -> γ and V at the stop red; M6 test
  descent 1.6 m/s -> γ red; M7 piloted's inputs swapped -> boundary and
  trace schema pins red; M8 Cmq -11 -> both by-hand extrema red. M1 (lag
  0.1) and M9 (rate limit 0.05) left the extrema green. Sources restored
  (git diff examples/src empty, test cmp equal).
- Pin added after the runs: `descent_top.state.t == 60.0` (244 total).
- Docs gate (docs/make.jl, all pages): green, 52 s wall, 1 warning (deploy
  skipped). Outputs files regenerated from docs/build.
- Option (ii) for cascade (p03/cascade_option_ii.jl): `setdiff` of the
  input wires prints 4 pairs (θ_meas, q_meas readers, δe_track, δt_track).
- make_full_variant.jl times the full build with pages dropped.

## Milestone 5 (done)
- Build times (make_full_variant.jl, full site, warnonly): no new page
  33.6 s; one page kept +7 s each (engage 40.6, approach 40.5, replay 40.9);
  all three 50.2 s (+16.6 s); the docs gate itself read 52.3 s. The flights
  cost under a second each; the rest is compiling the new model types and
  the first figures. No page needs to fly less.
- Examples gate final: 244/244, 41.5 s wall (tip 227/227, 43 s).
- Outputs files: engage_outputs.txt, approach_outputs.txt,
  replay_outputs.txt, extracted from docs/build by extract_outputs.py.
- Left for the coordinator: all prose; whether chapter 8 ends without an
  import; the readings in the report.
