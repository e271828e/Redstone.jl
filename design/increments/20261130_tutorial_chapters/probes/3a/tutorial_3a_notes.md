# tutorial_3a notes (chapters 4 and 5, code side)

Worktree: ../tutorial_3a, detached at 1d355064. Nothing committed.

## Milestone 1, read and baseline
- Examples gate at the tip before any change: 227 of 227 (not 215: the read-surface increment added pins). 50 s.
- docs env instantiated (23 s).
- p01_ch4.jl: by-hand closed loop A, B equal linearize's to 0.0. Margins of L = (Kp + Ki/s) G(s):
  ω_c 7.3809 rad/s, PM 38.76 deg, delay margin 0.0917 s, no phase crossover (GM infinite).
  ZOH at 50 Hz costs ω_c T/2 = 4.23 deg. Continuous loop + 1st-order Padé of T/2 = 10 ms: θ peak 0.08205
  against the discrete 0.08200 (continuous 0.07991). Padé of T = 20 ms: 0.08442 (too much).
  Discrete θ_ctl/u changes only at 0.02 s multiples, 450 changes over 9 s.
- p02: build(pitch_hold()) prints a readable structure; show(::Group) prints the raw struct (friction).
  Discrete sim shows `Δt_base = 1//50` derived from the one anchor. Refusal text captured.
  Condition with x on the discrete PID: ConditionResolution names s.
- p03 (examples env): ControlSystemsBase margin gives wpm 7.3834, pm 38.739, gm Inf, delaymargin 0.09157.
- p04: autopilot without Δt_base is refused (DeploymentInvalid, lists 14 unanchored). Deployment show
  prints the schedule with a chart of the three rates.
- Inspector fixture is built at core ecae8cb9; since then only Measurement's input `signal` -> `truth`
  changed in autopilot (eeb3be37). Fixture script imports `aircraft`, gone at the tip.

## Milestone 2, both pages built
- docs/src/tutorial/loop.md and autopilot.md written with TODO-PROSE placeholders; make.jl and index.md
  carry the two pages. First full docs build green, 48 s wall (build1.log).
- extract_outputs.py turns the built HTML into <page>_outputs.txt (block code, output, figure names).
- Ch4 order departs from the brief: linearize at rest before the step (ẋ₀ shows the rest).
  The Group block ends on build(model), since show(::Group) prints the raw struct.
- Ch4 grid margins: ω_c 7.3824 (grid), PM 38.748, delay margin 0.0916, phase range (-178.17, -8.81).
- Ch5 numbers match the testset's: rest 2.36e-10 m, 3.98e-11 m/s, 3.74e-12 rad; peak 1050.0633,
  within 1 m at 24.3325 s, excursion 3.92436, late 0.07951 m, 0.02351 m/s; h noise rms 0.13218 vs 0.13416.
- Both closing checks true.
Next: pins in examples/test/test_longitudinal.jl, mutants, timing per page, reading hunks.

## Milestone 3, pins
- examples/test/test_longitudinal.jl: helpers pitch_hold_taps() and pitch_loop_parts(); four new chapter 4
  testsets and two new chapter 5 testsets, 24 assertions. Gate 251 of 251 (was 227), 40 s.
- mutants.py runs six source mutants on examples/src/longitudinal.jl and restores it; output mutants.out.
- Reading hunks kept as hunk_*.md beside this file.

## Milestone 4, mutants (mutants.out, mutants2.out, mutants3.out; source restored, git diff examples/src empty)
New pins (test file lines at the time) and what turned them red:
- 400 rest ẋ₀ <= 1e-10: pitch_hold reading plant/γ.
- 403/404 hand-built A, B: Kp -2.5 (both), reading γ (403).
- 407/408 ωn, ζ: Kp -2.5, Iyy 2000, reading γ.
- 418/419 ω_c, PM: Iyy 2000. 420 delay margin (tightened to 1e-4): SURVIVES Iyy 2000. 421 phase in (-180, 0): not killed.
- 425 Δt_base 1//50: anchor 1//100; tier dropped (error). 434/435 ConditionResolution: tier dropped.
- 440/441 450 changes on 50 Hz grid: anchor 1//100.
- 451 peak at 0.42 s: Kp -2.5, Iyy, reading γ. 453 gap 0.0021135: Kp, anchor 1//100, Iyy, γ. 462 Padé: Kp, anchor 1//100, γ.
- 579-582 DeploymentInvalid kind/reason: not killed by a run mutant. 583 fourteen paths: q_ctl anchored at 1//200.
- 590 peak, 591 within 1 m: h_ctl Kp 0.012 (591 also seed 8). 595 noise rms: seed 8.

## Milestone 5, final state
- Final docs build green, 50 s; a baseline without the two pages stops at the cross-references at 34 s
  (index.md links them), so the two pages cost about 16 s. page_timing.out: in one warm process with
  CairoMakie loaded, loop.md 10-19 s and autopilot.md 6.5-18 s, the first page carrying the shared compile.
- Examples gate 251 of 251 after the delay-margin tolerance went to 1e-4.
- p05_bode.png renders the Bode alternative. page_timing.jl needs invokelatest (world age) for show.
- Outputs regenerated from the final build: loop_outputs.txt (23 blocks), autopilot_outputs.txt (18).
- Left: prose (coordinator); rulings on the readings in the report; rule 18 entry for a measurement.
