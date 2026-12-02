# Notes: the input mark `NoFeedthrough{V}`, prototype

Prototyper's notes, appended at each milestone. Worktree
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/input_mark` at `a1f8656a`,
root `Manifest.toml` copied in. Probes in
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/input_mark_probes/`.

## Milestone 0 (start)

- Read: AGENTS.md, increment_rules.md, code_rules.md, code_map.md whole,
  roadmap_input_feedthrough.md, pending.md head, spec §5.2–§5.5, §8.2 input
  contracts and stage membership, §9.3, §13.2, §13.8, log D-006, D-033,
  D-341, D-493, D-495, pid_anti_windup.md §3, §9–§11, lqr_tracker.md §4,
  §6, §7, roadmap_tutorial.md R5, R13, R33 and its page rules.
- Worktree created.

## Milestone 1: the mechanism and the library marks, first cut

- `src/leaves.jl`: `NoFeedthrough{P}` beside `Pinned`, `_withholds`,
  `_unmarked`, `retype_entry`'s method, `_holds_marker` finds either marker.
- `src/declare.jl`: docstring; `contract_at` strips the mark on both tiers;
  `withheld_faces`, `feedthrough_faces`; `bundle_names` gives
  `y_feedthrough` a `u` iff some face is received; `bundle_read_reason`
  (`:no_feedthrough`); `invoke_probed` gains the face arm.
- `src/model.jl`: `_species` gains the two arms.
- `src/assembly.jl`: `classify_tier`'s entry checks (`:mark_on_port`, the
  nested arm over both markers, the top mark stripped before the rest).
- `src/build.jl`: `_outputs` iterates `feedthrough_faces`; `probe_stage2` and
  `compile`'s stage-2 entry take the received faces.
- `src/show.jl`: `_feedthrough(structure, outputs)` over `feedthrough_faces`.
- `src/descriptor.jl`/`.json`: input faces carry `no_feedthrough`; format 2.1.
- `src/diagnostics.jl`: `BundleFieldError` `:no_feedthrough`,
  `IllegalPortType` `:mark_on_port` and the nested message over both markers,
  `AlgebraicCycle`'s message names the mark.
- `src/library.jl`: `axis_ports` marks its three; PID marks `Ki`, `Tt` ports,
  trackers `z`, `K_int`, `Tt`; `parameters(c, u, names)` with the direct
  rosters `PID_DIRECT_PARAMETERS`, `LQR_DIRECT_PARAMETERS`.
- Probe p01: standby siblings with no delay build for `PID` and `DiscretePID`
  under `(Float64, LinearizeDual)`; feedthrough line `a/u → sel/in1, b/u → sel/in2`.

## Milestone 2: examples and pages (code only)

- `examples/src/longitudinal.jl`: `selection()` and `mode_selection()` lose
  `solution`, the two `UnitDelay`s and the faces `δe_prev`, `δt_prev`;
  `piloted` and `flight_modes` wire `selection/δe`, `selection/δt` straight to
  the `δe_track`, `δt_track` faces. Docstrings follow.
- `examples/test/test_longitudinal.jl`: divisors drop `command_δe/δt`; the
  chapter 6 and 9 refusal testsets become "the tracking wires close no loop"
  (wire present, feedthrough line names no edge into a `v`). Pinned flight
  figures not yet re-run: they may move, since the cascade now tracks the
  current command, not one tick old.
- `docs/src/tutorial/engage.md`: first `selection` block becomes the one;
  the refusal `@repl` and the delayed `selection` go; the two loop sections are
  replaced by a placeholder heading "The tracking wires" with an R10 comment.
- `docs/src/tutorial/tracker.md`: `mode_selection()` without the delays.
- Coordinator at 365k context reading: stopping soon; see milestone 3.

## Milestone 3: tests, first run, fixes

- Routed run 1 (declare assembly build diagnostics leaves show descriptor
  library), before the test edits: 100 failures, 6 errors. Expected: the
  cycle tests the mark cures, the format version, the cycle message. Found:
  the narrowed stage-2 entry allocated 832 to 2208 B per sweep in every model
  with a controller. Cause: `parameters(c, u, names)` took the roster as an
  argument, so `NamedTuple{names}` was dynamic. Fix: `direct_parameters(c, u)`
  with the roster a constant in its body, one per family.
- Tests added: `test_build.jl` `build_input_mark()` with fixtures `MarkedSum`,
  `UnmarkedSum`, `marked_loop`, `MarkedReader`, `LateMarkedReader`,
  `BareMarkedReader`, `MarkedPort`, `NestedMark`. `test_library.jl`: the
  refusals the mark cures now build under `(Float64, LinearizeDual)`; u_types
  equalities carry the marks; `scheduled_pid_cycle(:Kp)` and the trackers'
  `z_ref` cycle stay refused (unmarked faces). `test_diagnostics.jl`: the cycle
  message, `:no_feedthrough`, `:mark_on_port`. `test_descriptor.jl`: 2.1.
- Gate 1 launched (gate1.log) and the examples' longitudinal tests
  (examples1.log), concurrently.

## Milestone 4: gate 1 and the last fixes

- Examples run 1: 336 of 337. One figure moved: the throttle's jump at the
  hand-back to the cascade at 120.2 s, 7.07e-3 to 8.16e-3. Repinned. Every
  other chapter 6 and 9 pin held within its tolerance, the engage's 6.28e-4
  and 1.059e-2 among them.
- Gate 1: 11222 pass, 9 fail, 2 error of 11233, 10m42s. All test-side: five
  more `u_types` equalities in test_library.jl; the `MarkedSum` closed form,
  which had the wrong ODE (`ẋ = 0.5 x + 2`, so `x = 4(e^{t/2} - 1)`, and the
  run read 4.5949); and `diagnostic` on a collected carrier, now
  `only(diagnostics(...))`. Fixed. A regex slip touched unrelated lines in
  test_build.jl. The file was restored from HEAD and only the new block was
  re-applied.
- Run 2 (build diagnostics library) launched to confirm.
- Handed on: the docs build of engage and tracker (rule 17's numbers), the
  full gate after run 2, mutant runs, `code_map.md` entries.

## Milestone 5: stop

- Run 3 (build diagnostics library): library 3537 of 3537, diagnostics
  1117 of 1117. The build file was then corrected (readers built as roots;
  fail-fast carriers read with `diagnostic`) and rerun: build 456 of 456,
  Dual sweep 147 covered, 63 skipped (unchanged), 115 refused.
- Not re-run since: the full gate (gate 1 was 11222/9 fail/2 error of 11233,
  all since fixed test-side), the examples after the repin, the docs build.
- Mutants not run. Reported now; the rest handed on.

# Successor

## Milestone S0 (start)

- Read: AGENTS.md, increment_rules.md "The prototype and its probes" and
  "Running agents" (its "Long agents" bullet), code_rules.md and code_map.md
  whole, the roadmap's sections 1–3, 7–12, the predecessor's report and notes,
  the worktree's `git diff`. Worktree unchanged at `a1f8656a`, 20 files dirty.

## Milestone S1: the fixtures and pins (task 1), the roster checks

- `test/test_library.jl`: `tracker_siblings(controller)`, the trackers' twin of
  `standby_siblings(delay = false)` (two holding and tracking trackers through a
  `Switch{SVector{2,Float64}}`, `engaged` from `mode` through two `Fn`s, a zero
  code `free`); `MarksStripped{C}`, a user wrapper forwarding a `PID`'s or a
  `DiscretePID`'s declarations with `u_types` unmarked (parametric, so outside
  the `Dual` sweep's count). New testset "tracking trackers switched as
  siblings…": builds under `(Float64, LinearizeDual)` on both tiers, feedthrough
  line `a/u → sel/in1, b/u → sel/in2`, standby `a/u` within 1e-3 of `sel` at
  20 s (probe 1.6e-4; 0.549 at 2 s). The standby testset gains the wrapper's
  refusal on both tiers, wires `a/u → sel/in1, sel/y → a/v, sel/y → b/v,
  b/u → sel/in2`, and its delayed build.
- `test/test_descriptor.jl`: testset "an input face carries `no_feedthrough`…"
  on `marked_loop()`: `a` false, `b` true, the output `y` omits the field.
- Probe p03 (`p03_fixtures.jl`) gave the figures above.
- Docstring roster (`docstring_roster.jl`): 201 entries, 221 docstrings, every
  check empty; `NoFeedthrough` summary 14 words, `u_types` 19 (unchanged).
  Base (real tree, read-only): 200 entries, 220 docstrings, every check empty.
  `docstring_signatures.jl`: output identical to the base's (13 lines).
- Run 4 (`library build descriptor`, gate flags) launched: run4.log.
- Sweeps 1 and 2 delegated read-only to a mid-tier agent.

## Milestone S2: run 4, two descriptor fixes, the code map, the mutants launched

- Run 4 (`library build descriptor`): library 3549/3549 (4m50s), build 456/456
  (Dual sweep 147 covered, 63 skipped, 115 refused), descriptor 928 of 930.
  Two failures the predecessor never saw (its run 3 skipped descriptor):
  - `test_descriptor.jl:608`, `PinnedGain`'s input face now carries
    `no_feedthrough = false`. The equality gains the field.
  - `test_descriptor.jl:916`, `!occursin(r"\(@ref [A-Z]", pid.docstring)`:
    the four controllers' docstrings linked `(@ref Redstone.NoFeedthrough)`.
    `Library` imports the name, and the file links its other imports bare
    (`[`Pinned`](@ref)`, `[`StopFlag`](@ref)`), so the four links became bare.
- Run 5 (`descriptor`): 930/930.
- Sweeps returned (mid-tier, read-only); spot-checked Motor, DerivativeFed,
  GearReader against `test/fixtures.jl`.
- `design/code_map.md` entries written: leaves, declare (docstring,
  `contract_at`, the mark's readers, `invoke_probed`), model (`_species`),
  assembly (`classify_tier`), build (`_outputs`, `probe_stage2`, `compile`),
  show (`_feedthrough`), descriptor (`no_feedthrough`, 2.1), diagnostics (the
  mark's arms), library (`direct_parameters`, the rosters, the marks); §8.2
  added to five Spec lines, §5.2 and §13.8 to diagnostics'. `check_refs` and
  `check_rows` from `design/`: OK. No entry for `test_build.jl` or
  `test_library.jl` exists, so their fixtures get none.
- Mutant driver `mutants/driver.jl` (exact replacements, applied alone,
  restored in `finally`), M01–M22, launched in the background; results in
  `mutants/results.tsv`, logs `mutants/Mxx.log`.

## Milestone S3: the three rulings applied (coordinator's message), M01–M15

- Mutants M01–M15 ran before the rulings' edits to the files they mutate:
  all killed but M12 (`_species`' first arm classified by
  `classify_bundle_field`), which survived. Test added for it:
  `LateBareMarkedReader` (test_build.jl), a bare marked contract read whole
  past the probe, `StepError{BundleFieldError}` `:no_feedthrough`, field `:u`,
  legal `[:x, :t]`. Rerun of M12 owed.
- Ruling 1, format 3.0: `DESCRIPTOR_FORMAT = (major = 3, minor = 0)`; schema
  `major` const 3, its description "Version 3.0" with a sentence on
  `no_feedthrough` and why the bump is major; the two `format_version` pins;
  testset name "at version two" → "from version two"; code map "format 3.0".
- Ruling 2, the cycle message ends "… mark that input `NoFeedthrough` in
  `u_types`. Otherwise split or refactor that member (§5.4, §8.2)":
  diagnostics.jl, test_diagnostics.jl's pin, README.md's quick start (the
  docs' index.md is copied from it by make.jl, untracked). Grep "split or
  refactor": the one other copy is a frozen increment record
  (notes_drop_cycle_classification.md:732), left. Mutant M15 retargeted to
  the new text, rerun owed.
- Ruling 3: linearize.jl's `_seeded_tap` names the pinning entry through
  `_unmarked`, with a comment. test_linearize.jl: fixture `MarkedPinnedSum`
  (`e = NoFeedthrough{Pinned{Float64}}`) and `lin_marked_pinned()`; the
  pinned-root-input testset pins `pinning == [("g", :continuous,
  Pinned{Float64})]`. Mutant M23 drops the `_unmarked`.
- These src/test edits landed while the library mutants M16–M22 were
  queued; none touches library.jl or a library pin.

## Milestone S4: M16–M22, gate 2 launched

- M16–M22 all killed (library runner, 7–8 min each). M21, the argument roster,
  turns 38 allocation pins red. M19 (`z` unmarked) and M20 (the trackers'
  `K_int`, `Tt` unmarked) die only on the `u_types` equalities: no behavioural
  pin, accepted (a loop through `z` or a scheduled `K_int` from the tracker's
  own `u` is not a model any test or example builds).
- Gate 2 (full suite, gate flags) launched: gate2.log. Then M12, M15 (new
  text) and M23 against the green base.

## Milestone S5: gate 2 green, the final cycle wording

- Gate 2 (the format at 3.0, ruling 2's first wording, ruling 3, the new
  fixtures): 11257 of 11257, 11m44s. Dual sweep 149 covered (+2:
  `LateBareMarkedReader`, `MarkedPinnedSum`), 63 skipped, 115 refused.
- The coordinator's second message replaced ruling 2's text. Applied by
  `apply_ruling2b.py`: the message now ends "If a member's `y_feedthrough`
  does not read its input on the loop, mark that input `NoFeedthrough` in
  `u_types`. If it reads that input only for an output off the loop, split or
  refactor that member (§5.4, §8.2)", in diagnostics.jl, the
  test_diagnostics.jl pin, README.md and mutant M15. No other copy outside the
  frozen record.
- Probe p05 runs README's quick start and finds its printed refusal in the
  run's error text. Its first version also ran the README's `Pkg.add` block in
  the test environment: Pkg fetched the GitHub repo, then failed on an
  assertion before writing anything; Manifest.toml is unchanged (identical
  to the real tree's). The probe now skips that block.
- Mutants M12 (against the new test), M15 (final text) and M23 launched.

## Milestone S6: the last mutants, the examples

- M12 killed by `LateBareMarkedReader` (build), M15 killed on the final text
  (diagnostics, 1116 of 1117, the pin alone), M23 killed (linearize, the
  pinned-root-input testset). 23 mutants, 23 killed.
- Examples runner (`--project=examples/test examples/test/runtests.jl`)
  launched: examples2.log.

## Milestone S7: examples green, the hand-back jump explained

- Examples (`examples2.log`): 337 of 337.
- Probe p04 (`p04_handback.jl`, `p04.log`) flies chapter 9's tour on the
  patched model and on a twin with the old one-base-tick delays on the four
  tracking wires. The twin reproduces the old pin: jump −7.068e-3; patched
  −8.155e-3. V_ctl ticks every 0.1 s, Tt = 0.02 s, so β = 1 − e^{−5} ≈ 0.993
  and its `u_raw` at a tick ≈ the `v` its last update read + its P step on
  the new airspeed sample. At 120.2: −Kp·ΔV_meas = −8.199e-3 in both runs.
  The `v` read at the 120.1 update: patched sel(120.1) = 0.371748, delayed
  sel(120.095) = 0.372860, before the tracker's own step at the 120.1 air
  data sample (−1.112e-3). sel(120.1975) − sel(120.1) = −2.35e-5. So
  patched jump ≈ −8.199e-3 + 2.35e-5, delayed ≈ −8.199e-3 + 1.112e-3 +
  2.35e-5. The stale target offset part of the cascade's step by chance. No
  fault in the patch.
- Docs build of engage and tracker launched: docs1.log.

## Milestone S8: the pages, rule 17, the last runs launched

- Docs build `make.jl engage tracker` (docs1.log): exit 0, only the
  pages-only build's expected warnings (links to pages left out). Rule 26's
  `page_outputs.jl` over `docs/build_pages/tutorial/{engage,tracker}.html`:
  engage_outputs.txt, tracker_outputs.txt.
- engage.md: every prose number holds (0.0006 ← −6.28e-4, 0.011 ← 1.059e-2,
  0.005 ← 4.79e-3, 0.026 ← 2.55e-2, 0.0024 ← 2.36e-3, 988 to 1017 m, 0.06 m ←
  5.96e-2, 5.0025, 30.0025, 30.2 s).
- tracker.md: two numbers made false, corrected: "0.0025, 0.0028 and 0.0058
  rad" → "0.0026, 0.0027 and 0.0058 rad" (outputs 2.566e-3, 2.681e-3,
  5.842e-3). Everything else holds. "agree to 2e-14" against 9.7e-15 is
  untouched by the patch (the design loop has no selection).
- examples/test/test_longitudinal.jl: the hand-over pins' centres and comment
  moved to the probed values (2.566e-3, 2.034e-2, 2.681e-3, 5.842e-3,
  8.359e-3), tolerances unchanged.
- Owed to the coordinator: longitudinal_aircraft.md:557 quotes 0.0025, 0.0028.
- Examples 3 then gate 3 launched (examples3.log, gate3.log).

## Milestone S9: final state

- Examples 3: 337 of 337. Gate 3: 11257 of 11257, 12m51s; Dual sweep 149
  covered, 63 skipped, 115 refused.
- Worktree at `a1f8656a`, 24 files changed (+652 −373), uncommitted, no
  stash, no untracked file. The cycle message in the worktree is the user's
  final wording ("If a member's `y_feedthrough` does not read …").
- Reported to the coordinator.
