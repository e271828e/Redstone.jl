# Notes: the fixer of the staged write refusal review

## M1, setup (2026-12-02)

- Worktree staged_write_refusal: its diff matched 850274ae on src, test, code_map, code_rules (0 lines). Discarded, detached at 2e35d2e2, root Manifest.toml copied from the real tree.

## M2, red first (2026-12-02)

- Tests in test_roster.jl (fixes 1, 2, 3), source at 2e35d2e2, `dataplane roster` under the gate flags: dataplane 48 of 48; roster 79 passed, 1 failed (216, the claimed unconvertible value not thrown), 2 errored (217, diagnostics of the Fail value; 250, `_normalize` takes no `layout` keyword). Log red_first.log. Fix 3 passes at the source, as expected: it pins a mutant (m17), not a defect.

## M3, the fixes (2026-12-02)

- Fix 1: `_normalize` takes `layout` (the one the `Writer` takes its types from, `_port_type(layout.addr[("", f)])`) in place of `root_inputs`; `stage!` passes `sim.model.exec.act.layout`, `reclaim!` its `layout`. A harness face off the surface: no root input -> `:unknown_root_input` (vocabulary from `layout.root_inputs`, the structure's order); else convert to the declared type, failure -> `:unconvertible` with `related`, success -> `ClaimedFaceEntry` or the race arm, value as written. Device path unchanged.
- Fix 1 green: dataplane 48, roster 92, diagnostics 1131 (green.log).
- Fixes 4-7 edited; code_rules caveat judged imprecise after fix 1 (a claimed face's unconvertible value now goes to the caller), qualified with "its value converting".
- Battery: linkify, check_refs, check_rows, check_glossary --strict, check_bold all OK; second linkify a no-op (diff hash unchanged). battery.log.
- Gate and the five mutants launched in the background.

## M4, mutants (2026-12-02)

Scratch copies of the fixed worktree, `dataplane roster diagnostics` under the gate flags (mutants/make_mutants.py, run_mutants.sh, logs/<name>.log). All red; copies removed.

- f1_no_value_check (an off-surface harness face's declared type read as `Any`): roster 81 passed, 1 failed, 1 errored; red at test_roster.jl:216 (`@test_throws` on the claimed face's "high"), errored at 217. The literal revert of fix 1's source is the red-first run (M2).
- m10_index_rule (no root input judged by the claim index): roster 90 passed, 1 errored; the race pin's `_normalize` call throws at 250.
- m11_race_arm_silent: roster 91 passed, 1 errored; `only` of an empty ring at 253.
- m12_race_arm_refused: roster 90 passed, 1 errored; throws at 250.
- m17_claimed_drops_batch: roster 89 passed, 3 failed; 182 (fix 3, `b` not applied), 236 (D-494 testset, `b` not applied), 252 (race pin's batch mask).

## M5, examples (2026-12-02)

- Examples runner in the worktree: Longitudinal 340 of 340, exit 0, 71 s (examples.log).

## M6, gate and patch (2026-12-02)

- Gate in the worktree, julia 1.13.3, the code_rules command: 11385 of 11385, 11m40.1s by the suite clock, 945 s wall, exit 0 (gate.log). +13 over 11372: 11 in the D-494 testset, 2 in the race pin, 0 for fix 3.
- Patch: staged_write_refusal_fix.patch, the worktree diff at 2e35d2e2, 7 files changed, 127 insertions, 61 deletions. `git apply --check` on the real tree accepted it; the real tree had moved to 2cfd9ff4, clean.
- Scratch copies removed; kept: patch, notes, logs, mutant scripts.
