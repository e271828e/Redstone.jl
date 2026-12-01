# Fix notes: the classifier increment's review findings

## Milestone 0: setup and reading (2026-12-01)
- Worktree `classifier_selector_fix` detached at 33523832, clean.
- Read: AGENTS.md, code_rules.md whole, code_map entries for tracer.jl and diagnostics.jl,
  §13.8, D-491 and annotations, increment notes rulings 1-11, reviewer's notes, extra tests,
  mutant harness and probes r2, r3, r5, r6.
- Plan per fix:
  1. clause text in message(::AlgebraicCycle) + rendering row; build pin `PhasePick` fed by
     `PhaseSelector` (Symbol face from the prefix) -> :artificial, :global.
  2. throw before the first evaluation: an author's `probe_value` override that throws a
     MethodError for a face type on the loop (`MisprobedCommand`), over StructuredFed/Packer.
  3. SampledFlag / SampledFirst in the sampled-fallback testset.
  4. InvariantArm beside the interrupt test.
  5. README.md:115.  6. comment in _trace_member.  9/10. docstrings and comments.
  7. FlagPick both faces on the loop; GearPick (enum input, Bool + enum modes) in the
     Bool-or-enum testset (also its enum case, item 9c); FlaggedGain: a Bool port beside a
     walking one feeding FlagPick's flag (kills both m24 and m25).
  8. one-instance enum out of the product: in `_is_bool_or_enum`, which both collection and
     substitution call.

## Milestone 1: probes before the fixes (tip 33523832, unmodified src)
- r2 (Symbol root input on a member): guard catches DiagnosticError IllegalPortType
  `:handle_at_root` from cell_layout; the cycle ships unclassified, that diagnostic lost.
- r5 (SVector{8,Solo} root input): guard catches DiagnosticError MissingProbeValue from
  cell_layout; unclassified, diagnostic lost. Both as the review read them; 3a6d95ac did not
  reach this path (it changed the in-cluster face's synthesis, not cell_layout).
- r6 before: SoloModes{8} 1.17 s, {64} 1.63 s, {256} 14.06 s (first includes compile).

## Milestone 2: edits made
- diagnostics.jl clause + its comment; tracer.jl `_decide` docstring, `_is_bool_or_enum`
  (one-instance enum excluded, docstring), comment in `_trace_member`, its docstring sentence.
- README.md:115. test_library.jl select comment.
- fixtures.jl: GearPick, PhasePick, SampledPick{S}, FlaggedGain, `@enum Solo alone`, SoloPick,
  MisprobedCommand{T} (override throws parse MethodError at the tracer scalar), InvariantArm.
- test_build.jl: cases in the Bool-or-enum testset (FlagPick both faces, GearPick), new
  testsets (one-instance enum; Symbol held at the probe; Bool face and port beside walking
  ones), MisprobedCommand case in the throw testset, InvariantArm in the interrupt testset
  (title gains "or an internal invariant"), SampledPick loop in the sampled testset.
- test_diagnostics.jl rendering row.
- Baseline through the driver: cycles + diag 1219/1219.

## Milestone 3: mutants and probes after the fixes
- mutants_run1.out: every mutant killed but m35 (the one-valued fix reverted), which changes
  cost alone and is pinned by the r6 timing instead. Logs in mutant_logs/.
- r6 after: SoloModes{8} 1.07 s (compile), {64} 0.34 s, {256} 0.36 s (was 14.06 s).
- r2 and r5 after: unchanged, unclassified, the IllegalPortType / MissingProbeValue swallowed
  by the guard. r5's one-instance enum leaves never reach the trace: cell_layout throws first.
- Gate and examples launched in background (gate.log, examples.log).

## Milestone 4: gate, examples, patch
- Gate: 11357/11357 in 11 min 08 s (baseline 11339, +18: all in build). Dual sweep 156
  covered, 63 skipped (pinned count unchanged).
- Examples: Longitudinal 340/340 (+0).
- code_map.md untouched (no entry made false), so no battery run.
- Patch: classifier_selector_fix.patch, applies to 33523832.
