# The cycle classifier under a selector: prototype notes

Worktree: `../classifier_selector`, detached at `772b4fde`.
Source of the cure and the red tests:
`design/reports/20261201_limit_cycle_and_select_verdict/probes/g04_*.patch`.
The chapter 9 pin (`g04_red_test_examples.diff`) is left out.

## Stage A

### A1. Red, then green

- 2026-12-01: `g04_red_tests.patch` applied alone. Run `build library`,
  log `a1_red_build_library.log`.

### Probes run before the cure (red tests applied, `src/` untouched)

- `b4_docstrings_before.out`: every loop through a `Select` picking the
  other arm is `:artificial`, dead `("s", :AUTO, :y)`: `DiscretePID` and
  `DiscreteLQRTracker` (`v` and `z_ref`), the continuous `PID` and
  `LQRTracker` too. The two discrete docstrings are false here today.
- `b2_nested_before.out`: a selector in a `NamedTuple` face, a struct face
  from outside, a struct face on the loop, a nested enum mode, a bare `Bool`
  mode: all `:artificial` with the loop's hop dead.
  Side finding, not the cure's: a struct face on the cycle with no
  zero-argument constructor ships the cluster unclassified, since the
  classifier synthesizes it through `probe_value`'s default `P()` (§9.3).
  The probe adds `Command{T}()` to isolate the cure.
- `b3_throw_before.out`: `GearPick` (a ratio table covering two of three
  gears) is classified, artificial through `a`; `ArmThrows` real.
- `b1_cap_before.out`: `FlagsPick{N}`, `ModesPick{N}`, `WidePick`: all
  `:artificial` before the cure, through `a` (wrong) and through `c`
  (right: `c` is never routed).

### A1 result, red

- `a1_red_build_library.log`: 4073 passed, 8 failed, all 8 in the three new
  testsets (`test_build.jl:268`, `:280`; `test_library.jl:962`, `:963`,
  `:1059` and `:1060` twice). The case through `b`, the probe point's arm,
  passes. Same figures as the report's `g02`.
- Cure applied as shipped. Routed subset run, log `a2_green_routed.log`.

### Probes after the cure as shipped (`*_after.out`)

- B4 docstrings: `DiscretePID` and `DiscreteLQRTracker` (`v`, `z_ref`) through
  a `Select` now `:real`, empty `dead`: the two docstrings are true again.
  The continuous `PID` and `LQRTracker` with `v` through the `Select` stay
  `:artificial`, but only on `("controller", :v, :u)`: the `Select`'s hop
  is no longer listed. `LQRTracker` `z_ref` through `Select`: real.
- B2 nested: `NamedTuple` face, struct face from outside, struct face on
  the loop (tagged gain with the `Bool` inside), nested enum mode, bare
  `Bool` mode: all `:real`, global. `_choose` rebuilds a tagged struct.
- B3 throw: `GearPick` (table covers 2 of 3 gears) and `ArmThrows` both ship
  unclassified, through `a` and through `b`, though `ArmThrows` and
  `GearPick` through `b` were correctly real before. The message is the
  unclassified form, whose remedy is the same `_BREAK_CYCLE` as real. The
  model with a `UnitDelay` builds.
- B1 cap: 6 flags (64 combinations), inputs or modes: through `a` real,
  through `c` artificial (right). 7 flags (128) and a 65-instance enum:
  structural, real through `c` (sharpness lost; before the cure the `c`
  verdict was right). Cost: a refused build with 64 combinations 1.4 ms
  against 1.3 ms with 2, so the cap is not set by cost.
- B5 residue: `IntPick` (branch on an `Int`) through `a`: artificial,
  global, as before. Four wordings rendered for three cases.

### A1 result, green

- `a2_green_routed.log`, the cure as shipped, routed subset under the gate's
  flags: 6997 of 6997 (library 3555). The pinned `PID` standby verdict
  (`test_library.jl`, dead `("a", :v, :u)`, `("b", :v, :u)`) and the clamp
  loop's stand.

### A2 review of the cure (edits in the worktree)

- `_choose` mutates its `choice` argument (`popfirst!`) without a `!`:
  renamed `_assign_selectors!`.
- `_combinations` saturated at 65 while its caller compared `> 64`: two
  sites holding one cap, so a change of the cap at the call would silently
  keep 65. Removed; the call counts in `Float64`
  (`prod(...; init = 1.0) > 64`), which cannot overflow, with a comment.
- The trailing comment `# no traceable hop: structure alone` was stale on a
  condition that now also holds the cap: rewritten on its own line.
- `mergewith!(|, routes, try … end)` split into `combination_routes = try …`
  then the merge; `values_chosen` (`values` is a Base function the package
  calls, and the name held one combination) renamed `combination`;
  `Any[values_chosen...]` became `collect(Any, combination)`.
- `_trace_direct`'s docstring said "at the probe point" unqualified, with
  `choice` in a trailing sentence: the first sentence now carries it.
- Left alone: the file head's comment on SparseConnectivityTracer ("a branch
  on … a mode … decides at the probe point") is still true of `Int8` modes
  and of state and time; `_decide`'s docstring likewise.

### A3 new tests in the worktree

- `test_build.jl`: "a selector inside a struct-valued face …" (`CommandPick`,
  `CommandPacker`, `Command{T}` in `fixtures.jl`); "past 64 combinations …"
  (`AllFlagsPick{N}`, parametric, outside the `Dual` sweep); a second case in
  "a member that throws ships the cluster unclassified" (`ThrowingArm`).
- Run: `a3_green_routed_reviewed.log`.

### Mutants (`mutant_tree/`, a copy of the worktree; `run_mutants.sh`, `mutate.py`)

Each run is `test/runtests.jl build` on the reviewed tracer plus one change.
- `m1_cap_128` (`> 64` to `> 128`): 1 failure, `test_build.jl:305`, the
  7-flag member traced `:global`.
- `m2_inputs_only` (modes dropped from the selectors): 1 failure,
  `test_build.jl:280`, `ModePick`.
- `m3_top_level_only` (a selector only at a face's or the mode store's top):
  5 failures, `:280` (`ModePick`'s named store), `:290` (`CommandPick`),
  `:301`, `:304`, `:305` (the flags `SVector`).
- No mutant for the throw case: it pins the patch's reading, under ruling.

### The modes seam, probed (`b7_modes.jl`, `b1_cap.jl` under `m2_inputs_only`)

- `Latched`: `saturated` set only once `q ≥ 1`, its arm `sqrt(q - 1)·a`.
  With modes (the patch): unclassified through `a` and through `b` (the arm
  throws at `q = 0`). Inputs only: through `a` artificial (the mode can
  route `a` once set, so that verdict is the old mislabel), through `b`
  real (right).
- `ModesPick{6}` and `{7}` under inputs only: global, artificial through `a`
  (wrong) and through `c` (right). With modes: 6 real/artificial (both
  right), 7 structural real/real (`c` sharpness lost).

### A3 result

- `a3_green_routed_reviewed.log`, the reviewed cure plus the three new
  testsets, routed subset under the gate's flags: 7005 of 7005 (build 534,
  526 before; library 3555). Dual sweep: 151 covered, 63 skipped (unchanged
  pin), the three new zero-argument fixtures built at `ProbeDual`.

### Stage A handed back

Report to the coordinator holds the seams, the wording candidates and the
list of what the increment still owes. Nothing in `design/` edited.

## Stage A′: the user's rulings applied (record:
`Redstone.jl/design/increments/20261201_classifier_selector/notes_classifier_selector.md`)

### Changes

- Names, "selector" gone from the code: `_is_bool_or_enum`, `_every_value`,
  `_substitute_leaves!`, the local `bool_enum_leaves`; section header "the
  `Bool` and enum leaves"; testset titles and fixture docstrings reworded;
  `test_library.jl`'s Switch comment says `select` and carries the (f)
  reading (the verdict speaks for the switch's code, whatever feeds `select`).
- Throw: `_trace_member` (new) holds everything a member's trace runs: the
  tier and face-count test, `declarations` at `Tracer{true}`, the walking-leaf
  test, `_member_inputs` (face seeding, `probe_value`), the cap, every
  evaluation and the sampled fallback. `_classify` calls it under its own
  `try`: an `InternalInvariant` rethrows, anything else is `:structural`,
  every hop held. The outer `try` stays the guard for the prefix probe,
  `cell_layout`, `_workspaces`, the face and port lists and the graph.
- Cap: `> 65_536`, in `_trace_member`, counted in `Float64`.
- Message: global dead hop on an artificial verdict takes "(on the branches
  taken at the build's probe; if a branch on a number, the state or the time
  routes it, the loop is real)"; `_modes` says "traced from their code".
- Tests: throw testset flipped and retitled (TypedGain pair structural,
  real; `ThrowingArm` beside `DerivativeFed`: artificial, `d`'s dead hop kept,
  `p` structural; `Latched` through `b`: real, `p` structural); cap pins at
  16 and 17 flags; `test_descriptor.jl` TypedGain case now classified real,
  and the absent `classification` key pinned on a hand-made carrier;
  rendering rows in `test_diagnostics.jl`.
- Design edits in the worktree: `code_map.md`'s `src/tracer.jl` entry,
  `rules/code_rules.md`'s "a cluster of discrete members". Battery in the
  worktree's `design/`: check_refs, check_rows, check_bold, check_glossary
  --strict all OK; linkify a no-op.

### Figures

- `c1_cap_time.out` (`--check-bounds=yes`): `AllFlagsPick{16}` refused in
  1.44 s first, 1.07 s again (16.3 µs per combination); `{17}` structural,
  0.17 s first.
- `c2_heavy_stage.out`: `LQRTracker` with hold and tracking, its `engaged` an
  `SVector{NU, Bool}`. NX 12, NU 6, NZ 6: 1.85 ms over 64 combinations,
  28.8 µs per combination (the build's fixed cost included). Examples' size,
  NX 5, NU 2: 0.72 ms over 4. Worst case at the cap from 28.8 µs: 1.9 s
  plain, 15 s under the sampled factor of eight.
- `*_ruled.out`: b6 NamedTuple face on the loop real, `p` structural, `q`
  global; b3 GearPick and ArmThrows real, `p` structural; b7 Latched real
  through `a` and `b`, `p` structural; b5 renders the ruled wording.
- Gate: `d1_gate.log`. Mutants: `run_mutants2.sh`, `mutate2.py`.

### Gate (`d1_gate.log`, full suite, gate flags)

- 11329 of 11329, 0 failed. Baseline at `772b4fde` 11294 (master's tip
  `60d27148` is 11297, three assertions this worktree lacks). Delta +35:
  build +15 (521 → 536), library +17 (3538 → 3555), descriptor +2
  (934 → 936), diagnostics +1 (1119 → 1120: the artificial row's two
  `occursin`s merged into one with the clause, one `!occursin("exactly")` on
  the real row, one `!occursin("build's probe")` on the sampled row).
  Dual sweep: 152 covered (`Latched` joined), 63 skipped (pin unchanged).

### Mutants under the rulings (`run_mutants2.sh`, `mutate2.py`, `mutant_tree/`, deleted after)

Failing assertions per mutant (`test_build.jl` unless named):
- `r1_cap_131072` (cap doubled): 1, `:305` (17 flags traced `:global`).
- `r1_cap_32768` (cap halved): 1, `:302` (16 flags `:structural`).
- `r2_inputs_only` (modes dropped): 2, `:280` (`ModePick`), `:353` (`Latched`
  no longer throws, traced `:global`).
- `r3_top_level_only` (leaves read at a value's top only): 6, `:280`, `:290`
  (`CommandPick`), `:301`, `:304`, `:305` (flags), `:353`.
- `r4_no_member_catch` (a member's throw reaches the outer catch): 8,
  `:333`, `:334`, `:343`, `:344`, `:345`, `:352`, `:353`,
  `test_descriptor.jl:495`.
- `r5_skip_throwing_combination` (the throwing combination dropped):
  4, `:333`, `:334`, `:345`, `:353`.
- `w1_no_global_clause`: 1, `test_diagnostics.jl:1435`.
- `w2_clause_on_real_chord`: 1, `test_diagnostics.jl:1445`.
- `w3_exactly_back`: 3, `test_diagnostics.jl:1445`, `:1447`, `:1463`.
- `w4_sampled_takes_global_clause`: 1, `test_diagnostics.jl:1472`.

### After the gate

- Three statements of the old throw rule corrected: the comment above
  `hypot` in `tracer.jl` (a `MethodError` or `StackOverflowError` from an
  unlisted function now traces the member structurally), `AlgebraicCycle`'s
  docstring and `src/descriptor.json`'s `Cycle` description ("absent when a
  failure outside the members' traces threw"). Rerun `build diagnostics
  descriptor`: `d2_after_text_fix.log`.
- `d2_after_text_fix.log`: build 536, diagnostics 1120, descriptor 936, all passed. `mutant_tree/` deleted.

## Stage A″: interrupt, move to master's tip `4abf785c`, chapter 9 pin

- Interrupt: both catches read `(err isa InternalInvariant || err isa
  InterruptException) && rethrow()`. The parentheses matter: `a || b &&
  rethrow()` parses as `a || (b && rethrow())` and would stop rethrowing an
  `InternalInvariant`; caught before any run. Fixture `InterruptingArm`
  (zero-argument; its throw sits under `flag` true, which only the
  classifier tries, so it builds alone at `Float64` and `ProbeDual` and the
  skipped pin stays 63). Testset "an interrupt inside a member's trace
  leaves the build, never the verdict". The outer guard's line is reached
  through the member catch's rethrow, so one test pins both lines.
- Move: `git stash`, `git checkout --detach 4abf785c`, `git stash pop`, no
  conflict. Root `Manifest.toml` kept by the checkout, identical to the real
  tree's. `examples/test` instantiated once.
- `code_map.md`'s tracer entry cites D-491 beside §13.8 (bullet and Spec
  line). Battery skipped at the coordinator's word (D-491 is not in this
  worktree's log).
- Chapter 9 pin in `examples/test/test_longitudinal.jl` (landed file, testset
  "chapter 9: the tracking wires without the delays close one real algebraic
  loop …"): `classification === :real` and `isempty(cycle.dead)`.
- Runs: `e1_gate_tip.log` (gate), `e2_examples_tip.log` (examples
  `Pkg.test()`), `e3_red_chapter9.log` (`red_tree/`, the tip's `tracer.jl`
  without the cure, `runtests.jl longitudinal`).
- Red chapter 9 (`e3_red_chapter9.log`): 338 passed, 2 failed, exactly
  `test_longitudinal.jl:838` and `:839`; `dead` held the four `Select` hops
  (`select_δe` and `select_δt`, each `CASCADE` and `TRACKER`).
- Interrupt mutants (`run_mutants3.sh`, `mutate3.py`, on `red_tree/`, deleted
  after): member catch swallowing it, 1 failure, `test_build.jl:359`; guard
  swallowing it, 1 failure, `test_build.jl:359`.
- Gate at the tip (`e1_gate_tip.log`): 11333 of 11333. `test_trim.jl` holds
  331 before and after the tip's change, so the tip's baseline is 11297 and
  this increment's delta is +36 (build +16, library +17, descriptor +2,
  diagnostics +1). Dual sweep 153 covered (`InterruptingArm` joined), 63
  skipped.
- Examples `Pkg.test()` at the tip (`e2_examples_tip.log`): Longitudinal 340
  of 340 (339 at the tip; the pin adds one assertion).
- Patch: `classifier_selector_tip.patch`, `git diff` of the worktree against
  `4abf785c`, 11 files, +372 −82; `git apply --check` clean on an export of
  `4abf785c`.
