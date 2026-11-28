# Prototyper notes: the base tick's sources

Worktree `base_tick`, detached at cb47c437. Probes in `base_tick_probes/`.

## M0. Reading done, baseline gate launched (2026-11-28)

- Baseline gate output: `base_tick_probes/gate_baseline.out`.
- Part A plan: row Δt through store.jl's `_nearest(Int128(D)*num, Int128(den))`,
  the one exact-to-float mechanism already in `src/` (D-458). D and num each fit
  Int, so the product fits Int128.

## M1. Part A edited, gates launched

- Lesson: the first baseline run started in the worktree, and Part A's edits
  landed while it precompiled, so it was killed. The baseline now runs on a
  clean `git archive cb47c437` extract, `base_tick_probes/baseline_tree/`,
  output `gate_baseline.out`. Never edit a tree while its gate is loading.
- Part A: `src/deployment.jl` row Δt via `_nearest`; new testset in
  `test/test_discrete.jl` after "the Deployment is the artifact…"; re-pin in
  `test/test_show.jl` (thirds: the schedule now prints `0.3`).
- Probes: p01 (formula), p02/p03 (overflow + ulp case: D = 3·2^60+1 at 3//10,
  nearest 1.0376293541461623e18, old 1.0376293541461622e18, `D * (3//10)`
  overflows Rational{Int}), p04 (Schedule print).
- Instrumented copy `base_tick_probes/instr_tree/` (Part A + logging in the
  default branch) records every keyword-absent deployment to
  `p05_sites_test.txt` as U (unanchored), A (anchored, derived vs frame),
  N (neither), D (`:derive`). Part A gate: `gate_partA.out`.

## M2. Part B drafted in `base_tick_probes/partb_draft/` (a copy, no .git)

Part B is drafted in the copy so the worktree stays Part A only until Part A's
gate is green and committed. Then the draft's Part B files move to the worktree.
Done in the draft:
- src: deployment.jl (branch, Union field, no info/advisory, `raised` and the
  log loop removed, docstrings), diagnostics.jl (GridUtilization gone,
  :no_constraint gone, :unanchored reworded), show.jl (parameters omit
  Δt_base, A₀ symbolic, `_seconds_label(::Int, ::Nothing) = "—"`),
  descriptor.jl (dt_base omitted), descriptor.json (out of required),
  structure.jl docstring.
- tests: imports.jl, test_diagnostics.jl, test_discrete.jl (three cases +
  given rule in "Δt_base comes from the keyword or the anchors"; derive
  testsets rewritten), test_show.jl (anchored_group, group text),
  test_descriptor.jl (client renderer handles no dt_base; derived body;
  unbound body; sweep gains unticked_scope), test_build.jl (warnings(sim)),
  fixtures.jl (`unticked_scope()`).
Left: show testset for unticked_scope (probe p06), the C1 sweep from
`p05_sites_test.txt` (U lines; A lines that assert a refusal take
Δt_base = old frame), examples, docs, README, code_map, roadmap R27, battery.

## M3. Sites measured, C1 sweep applied in the draft

- Instrumented suite (Part A code): 11081 pass. `p05_sites_summary.txt`:
  254 U lines (distinct innermost test lines), 12 A, 14 D, 698 N.
  Examples (`p05_sites_examples.txt`): no U; 3 A (test_longitudinal.jl:26,
  58, 123, frame 1//200 -> derived 1//50); 4 N.
- `sweep_c1.py partb_draft p05_sites_summary.txt` placed 247 keywords
  (`p07_sweep.out`); 7 unsound-frame sites fixed by hand (test_discrete
  cross-validation loop and firing_budget line, test_build counter_build)
  with `Δt_base` given so the test keeps its one refusal.
- Order used for files the draft edits touched: restore Part A file, sweep,
  re-run `edit_*.py` (scripts in base_tick_probes/).
- A sites: test_discrete "anchors sever" re-pinned (30,0)->(3,0); offset,
  AnchoredBank, typemax-24 refusals take `Δt_base` = old frame (their point
  is the refusal); test_descriptor `held` re-pinned (10,5)->(2,1);
  AnchoredBank failure descriptor takes `Δt_base = 1//500`.
- Draft full suite running: `p08_draft_suite.out`.

## M4. Part A green and committed

- Baseline gate at cb47c437 (clean extract): 11079 pass. Part A gate: 11081
  pass (+3 new assertions, −1 removed in test_show). Commit 92aad7bf in the
  worktree; patch `base_tick_row_period.patch`.
- Figures Part A moved: only test_show's thirds pin (the Schedule's row
  prints `0.3`, was `0.30000000000000004`). No trajectory pin moved in the
  suite; the instrumented examples run (Part A code) passed 215.

## M5. Draft suite fixed, landed in the worktree, Part B gate running

- Draft suite (no check-bounds) had 12 failures (`p08_draft_suite.out`):
  sweep misplacements (stepper `refused` helper, a second call on one line in
  test_discrete's hash test, test_descriptor's two_scopes in a tuple), and N
  pins that printed `Δt_base` (test_adaptive show, test_show Simulation line,
  test_show `scoped` block, test_trace header mismatch on a continuous
  model). All fixed in the draft, then copied to the worktree
  (`partb_files.txt`). Part B gate: `gate_partB.out`.
- Left: battery, examples runner, docs build, patch, report.

## M6. Part B gate: one failure fixed, rerun launched

- First Part B gate: 11092 pass, 1 fail (test_show's Simulation testset
  shared `deployment_line` between a continuous run and the discrete
  `tick_alarmed` run; the latter now has its own `ticked_line`). `show` file
  alone then 236/236 under the gate flags. Rerun: `gate_partB2.out`.
- Examples: 215/215 (`examples_partB.out`). Docs build: clean
  (`docs_partB.out`). Battery: all OK, linkify a no-op.
- Patch saved: `base_tick_sources.patch` (33 files). Resave if the rerun
  needs a fix.

## M7. Part B green

- Gate rerun: 11093/11093 (`gate_partB2.out`). Patch resaved:
  `base_tick_sources.patch`, against 92aad7bf, not committed.
- Done. Left for the coordinator: rulings on the readings in the report;
  mutants named, not run.

## M8. Coordinator's rulings applied

- R6 changed: "anchors sever" passes `Δt_base = 1//500`, pin back to (30, 0).
- R7 changed: the `:unanchored` message's example reads `Δt_base = …`;
  test_diagnostics' exact pin updated (no other test reads it).
- R1–R5, R8, R9 accepted as taken.
- Routed `diagnostics discrete`: 1395/1395. Gate: see `gate_partB3.out`.
  Patch resaved against 92aad7bf; Part B not committed.
- Gate after the rulings: 11093/11093.
