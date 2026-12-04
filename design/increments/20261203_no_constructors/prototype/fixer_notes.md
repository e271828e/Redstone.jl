# Fixer notes: no-constructors review findings

Worktree no_constructors_fix at 21f64677. Probes in no_constructors_fix_probes/.

## 2026-12-04 start
- Read AGENTS, code_rules, increment_rules 5-7, brief_rules Scope and Tests, notes 12/15/18-21/23, review report, D-507, spec 4.3/8.2/13.9/14.4.

## Fixes applied (src)
- F1: leaves.jl `_leaf_values` generic arm `isbits(value) && !_opaque(typeof(value))`.
- F2: linearize.jl docstring sentence on root input not converting deleted.
- F3: readers.jl `resolve_leaf` index arm refuses `_opaque` SArray as :opaque_leaf; descriptor.jl `_kind_marker` SArray arm opaque when `_opaque`.
- F5: leaves.jl `_pin_hint` new arm when `_accepts(P, V, T, true)` (lift admits once allowed into opaque leaves) -> handle's two cures. No new field needed.
- F9: diagnostics.jl :primitive at position "" reads "which is a primitive type".
- Probe f01_probe.out: F1 builds+linearizes A=-1 C=1 for tuple and struct; F3 opaque_leaf + opaque marker; F5 hint; F9 text; MutCallable opaque false, unstorable ("",T).
## Tests added
- test_leaves: closure _leaf_values one value (+tuple), MutableScaler !_opaque + unstorable. imports.jl gains _opaque.
- test_build: Scaler/ScalerHolder/ScalesInput fixtures; testset function type beside walked Float64; MutableScaler root input :mutable.
- test_readers: SVector{2,Symbol} [1] -> :opaque_leaf. test_descriptor: kinds_model syms marker opaque.
- test_diagnostics: Complex wrong_type (M20), Char top primitive (F9), pin hint both arms (F5), Pose3 vector tap (M17).

## Runs
- Routed subset (leaves build diagnostics readers descriptor linearize), gate flags: 3422/3422 green.
- Gate: 11697/11697, 10m54s, Dual sweep 158/63/118. Diff SHA before gate 4aee853e.
- Base export of 21f64677 (git archive, since deleted), five files: leaves 211, build 586, diagnostics 1157, readers 320, descriptor 932. Mine: 217, 592, 1163, 321, 933 -> +20. Master = 11661 (review at 6d9f7c47) + 12 build + 4 diagnostics (walk-refusals 8f16d269, 06c7b97d) = 11677, not 11675.

## Done
- Mutants X1 X3a X3b X5 X9 M17 M20 M21 all RED; diff SHA 4aee853e before and after.
- Examples 344/344. Patch written, SHA 4aee853e, 11 files +123 -14, apply --check -R OK.
