# Cold review notes: condition-entry increment (81f69487, docs 3baf7938)

Worktree: ../condition_entry_review at da4bd812. Probes: ../condition_entry_review_probes/.

## Milestone 1: reading done (2026-12-04)
Read AGENTS.md, code_rules.md, increment_rules.md (pipeline, probes), notes §2,3,13-21, D-509, spec §8.2 obligation, §13.2 framing para, §14.3, App C rows, src diff.
Suspicions to probe:
- S-a: `_conversion_frame` calls `leaf_types(d.inner)` unconditionally; an s/m field type with an abstract field (Pair{Symbol,Any}, struct with ::Any/::AbstractVector) may throw inside `message` -> showerror crash.
- S-b: `_carries` skips Union parameters (`p isa DataType`): Vector{Union{Nothing,Dual}} reads as constant.
- S-c: `_carries` true for Val{DualType} (type parameter that is the Dual type, not a value).
- S-d: App C UserCodeFraming row still says "Error · build"; service now raises it. §14.3 line ~13672 "A value that does not convert is ... :unconvertible" now partial.
- S-e: `_unconvertible` now gets `target` (D for step 2) as declared; check payload `declared` for u at D8 step 3 vs old port_type.

## Milestone 2: probes p1-p4 (2026-12-04)
- p1_carries.log: `_carries` never throws over 35 value kinds. Misses a `Union` parameter
  (`Vector{Union{Nothing,Dual}}` -> false) -> reads as constant. True for `Val{DualType}`/phantom param naming Dual (nit).
- p2: s/m store values must be isbits or Symbol (IllegalStoreField), so `leaf_types(d.inner)` in the
  frame's message is safe. S-a closed.
- p3_steps.log: 284 cases (Tuple/NT mixed, reordered NT, nested struct, non-scalar params, Pinned,
  SMatrix, enum, Bool, Int, Rational/Float32/BigFloat, bare x and s, nested `at`) x 4 homes x 2 acts:
  all AGREE across paths, values per the rule. Clean.
- p4_framing.log: assertion framed (TypeError) at resolution and later apply!, all homes. The three
  pass-through exceptions stay raw on both paths; DomainError framed. Clean.
- Doc gap candidate: §14.7 (spec ~14912-14929) and trim! docstring list throws (StepError / problem's
  own fns propagate); the conversion's frame from the condition's apply! is neither. Check wording.

## Milestone 3: p5, p6, p6b (2026-12-04)
- p5_operating_point.log: scatter_cell!(D8 cell, nominal value) === _embed(...) for Float64, SVector,
  strict FieldVector, plain struct, Tuple, NT, SMatrix, struct w/ Bool/enum/Int, Bool, Int; plain,
  Pinned and cont+discrete consumers; default linearize ẋ₀/A correct. Opaque root input refused at build. Clean.
- p6/p6b messages: no-clause head at u/x/m/s at resolution and apply!; bare s reads "`s.s` at `d`".
  Clause A fires for foreign tag (u, x scalar, GPair{D8}). Clause B for foreign into m/s, activation Dual
  at F64, Vector{Any} (resolution and apply!). :unconvertible messages ok at both causes. Frame alone ok.
  FINDING: same-tag width-4 Dual into D8 cell -> cause MethodError(convert, Tuple{4}->Tuple{8}) -> no
  clause, though clause text says "tag or width". FINDING: Vector{Union{Nothing,D8}} gets clause B
  "type does not declare its Duals", but it does (Union param missed by _carries).

## Milestone 4: sweep and docs (2026-12-04)
- Sweep of `convert` in src/ ext/: conditions.jl:633/:820 (the rule); :481/:866 whole-store s/m (notes §8,
  fields already P so identity); dataplane.jl:478 stage! (§8); dataplane.jl:391/392/496 and trace.jl:246/258
  Writer/replay at sims' Float64 layouts only (identity of scalar). ext/ has none. Clean.
- FINDING doc: companions/linearization_walkthrough.md §4.3 (l.286-303) quotes the removed
  `convert(L, walk_steps(...))` Authored and says every leaf's converter is its cell type and the
  docstring states the held-fixed limit. Stale since 81f69487.
- Nits: §14.3 l.13672 "A value that does not convert is ... :unconvertible" (a throw is now framed);
  conditions.jl:711 comment "§14.3's converter table" (table now of steps). App C UserCodeFraming row
  header "Error · build" while a service raises the conversion frame.
- Citations sized (see report): §-cites right; D-507 wrong where it stands for the entry's rule
  (test_conditions.jl section header, :859 testset, test_linearize.jl:498 testset); D-509 missing.

## Milestone 5: mutants launched (2026-12-04)
- 18 mutants in ../condition_entry_review_probes/mutants/mutants.py, runner run_mutants.py (applies,
  runs routed tests under gate flags, reverts with git checkout, asserts empty diff). Logs in
  mutants/logs/, outcomes in mutants/logs/summary.txt. Launched `run_mutants.py all` in background.
- Waiting to run (worktree busy while mutants run): p8_trim.jl (framed iterate vs stage throw on
  init'd sim), then the gate (background), then p7_latency.jl on HEAD and on a 3baf7938 worktree.
- D-509 letter on Union: a Union param does not "carry" by the stated definition, so code matches the
  letter; only clause B's wording misleads for Vector{Union{Nothing,Dual}}.

## Milestone 6: mutants done (2026-12-04), mutants/logs/summary.txt
RED: G2b (:915,:961), G3b (:621,:915, trim:785), G4 (:934,:951,:979,:1015,:1021), R4 (:961,:972,:1002, trim:1147),
R5 (:984), R6 (:915), R8 (diagnostics:1396), B1 (:524,:859), B4 (:1002,:1030,:1036,:1037).
SURVIVED: G1a, G1b (U2 assertion both paths), G2a (V<:S arm; equivalent for bits Duals), G2c (bits arm),
G3a (pinned check after convert), R1 (args check), R2/R3 (pass-through at resolution / hot path), R7 (_embed; acceptable).
Running p9_survivor_stakes.jl under each survivor to size the stakes.

## Milestone 7: stakes and trim (2026-12-04)
- p9_survivor_stakes.log: G1a (no ::L at resolution) -> dynamic path raises RAW MethodError at the write
  for a lying convert (specialized still framed). G1b alone: masked by resolution's assert (same tree type).
  R1 -> NamedTuple with Symbol field becomes :unconvertible (framed on clean). R2/R3 -> InterruptException framed.
- p9b_g3a.log: G3a + a lossy convert (drops partials) -> a decision's Dual silently lands as Float64 in a
  frozen m field (clean: :unconvertible). Real stake for the unpinned order.
- p8_trim.log: framed iterate leaves sim untouched and lifecycle unchanged (built/initialized), like a stage
  throw; but arrives as DiagnosticError{UserCodeFraming}, not StepError; §14.7/trim! docstring don't list it.
- Next: gate (background), then latency.

## Milestone 8: gate and latency (2026-12-04)
- Gate (exact code_rules command, Julia 1.13.3): 11947/11947, exit 0, 11m16s. gate.log.
- Latency p7_latency.log, 6 interleaved fresh processes each (--startup-file=no, after a warm-up run that
  precompiled): compile_plan 0.471-0.480 s (median 0.476) on 81f69487 vs 0.394-0.403 s (median 0.398)
  on 3baf7938, +78 ms; first specialized apply! 52.3-53.7 ms vs 56.3-60.7 ms (median 52.8 vs 56.9).
- Parent worktree removed.

## Milestone 9: report written (2026-12-04)
Findings F1-F10 as in the report; nothing handed on. Worktree clean at da4bd812, parent worktree removed.

## Delta check on bdcdfc1a (2026-12-04)
- Worktree detached at bdcdfc1a. Delta read: src (C2 arms, comments), trim docstring, tests (5 testsets),
  spec (§14.3 Union + order reason, §14.7, App C, l.13671, l.13689), D-509 (bullet + Rationale), walkthrough §4.3.
- p10_c2.log: Union vector -> step 3 with partials both paths, m/s refused; nothing element -> framed;
  abstract Vector{Dual} at m/s -> framed, and with a lossy AbstractVector{<:Dual} convert lands LossyV(2.0,0.5)
  silently (the stake the Rationale names); _carries throws on nothing hostile.
- p3 rerun identical (284 AGREE); p1 only the two Union cases flip to true.
- Mutants G1a G1b G2c G3a R1 R2 R3 C2a C2b running (mutants/run_delta.out, logs/summary.txt).
- Delta mutants all RED (logs/summary.txt): G1a :1047-1053; G1b :1062-1063; G2c :971-977; G3a :991-996;
  R1 :1068-1074; R2 :1081-1083; R3 :1089; C2a and C2b :971-977. Diff empty after each.
- D1 nit: walkthrough l.352-354 "plan writes them as authored because they are already at T" holds for a
  T-typed leaf only; a struct root input takes step 3.
- Delta check reported; worktree clean at bdcdfc1a.
