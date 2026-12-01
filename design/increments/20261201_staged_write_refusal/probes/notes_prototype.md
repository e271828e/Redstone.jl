# Prototype notes: a staged write that cannot apply

Worktree `../staged_write_refusal`, detached at `c2fefa78`, root Manifest copied.

## M1. Tests applied (2026-12-01)

- `tests_red_today.patch` applied with `--exclude=test/test_diagnostics.jl`:
  `test/test_dataplane.jl` (the refusal testset) and `test/test_roster.jl`
  (the device's `EntryTypeMismatch` through the real shim).
- Ruling 3 applied to the test: the reason `:no_root_input` reads
  `:unknown_root_input`.

## M2. Red, then the cure (2026-12-01)

- Red on c2fefa78 source: `dataplane roster` 115 passed, 1 failed, 1 errored
  (`red_tests.log`): the refusal testset; roster green.
- Shape built: ONE pass. `_normalize` decides each entry's fate once and
  collects its findings; for the harness (`device === nothing`) it throws the
  `ArgumentInvalid`s collected over the call before recording anything, else
  records every finding. No `_refuse_writes`. "Names no root input" is decided
  against `root_inputs` (the structure's list), passed by `stage!(sim)` and by
  `reclaim!`; the claim index only names the incumbent.
- First cut built `ClaimedFaceEntry` whenever the face was a root input;
  p07 showed a racing detach leaves the face off the call's surface AND off
  the index, so the incumbent is `nothing` and the constructor threw a
  MethodError at the caller. Fixed: the original arms stand, the refusal arm
  inserted before them; the old `OutOfClaimEntry(…, nothing)` harness arm is
  kept as the race's fate, commented.
- Subset `dataplane roster bindings devices trace lifecycle log diagnostics`
  green 2828/2828 on the first cut (`green_subset.log`).

## M3. Probes so far

- p06: vocabulary is the structure's root order whatever the roster; payload is
  a copy.
- p07 (-t 4, 200k calls beside ~4-8k roster changes): 0 refusals under the
  build rule; 10-13k calls land as the race's OutOfClaimEntry, each one a call
  the patch's claim-index rule would have refused as `:no_root_input` while
  the face IS a root input. Pre-existing: the live `Dict` index read during
  `reclaim!`'s `empty!`/refill throws `UndefRefError` (3-7 per run, on
  c2fefa78 too: `p07_concurrent_attach_base.out`).
- p11 cost (load avg ~11, rough): base 749/794 ns 704 B; report patch
  1016/1149 ns 864 B; cure 945/840 ns 752 B (+48 B: the findings vector).

## M4. Pins, probes, design edits

- New pins: two rendering rows in `test_diagnostics.jl` (occurrence list and
  exact text in the rendering testset); `test_roster.jl` testset "a claimed
  face beside a refused one is neither staged nor recorded (§11.4)" (carrier
  type `DiagnosticError{Vector{Diagnostic}}`, vocabulary with a claim, cell and
  staging cell empty).
- Mutants m1-m8 under `mutants/`, runner `mutants/run_mutants.sh`.
- p08 replay: bad entry refused under `:replay`; valid entry discarded as
  `ReplayDiscardedStaging`. p09 (both trees): after the run ended base records
  (next run shows 1), cure refuses; in a device's `shutdown!` the cure's throw
  surfaces as the "shutdown! threw" warning; a device loop staging through the
  harness writer crashes the device (`DeviceCrash` in the residue) where base
  recorded `OutOfClaimEntry` in the harness residue. p10: any key goes through
  `Symbol(key)`; `1`, `nothing`, `1.5`, a Pair are refused as
  `:unknown_root_input`; a non-Pair stays a MethodError; mixed claimed and
  refused: nothing staged or recorded; claimed alone: recorded, rest stands.
- Greps: docs, examples, RedstoneInspector.jl: no `stage!` counts on the
  discard; no text there states the old rule. In src: `EntryTypeMismatch`'s
  docstring said "for every writer": corrected.
- `design/code_map.md` (dataplane, diagnostics entries) and
  `design/rules/code_rules.md` (the test caveat) edited; battery green, linkify
  a no-op.
- Real tree moved to e7837e50 (pending.md only); spec unchanged since c2fefa78.

## M5. Mutants (dataplane roster diagnostics, gate flags)

m1 no `:unknown_root_input` arm: red test_diagnostics.jl:921. m2 no
`:unconvertible` arm: red :925. m3 record findings before the throw: red
test_roster.jl:205. m4 vocabulary = surface: red test_roster.jl:203. m5
fail-fast carrier for one refusal: red test_roster.jl:193, :200. m6 stage the
survivors, then throw: red test_dataplane.jl:82, test_roster.jl:206. m7 claim-
index rule for "names no root input": survives (equivalent with a consistent
index; p07 is its evidence). m8 device refuses too: red test_roster.jl:92.

## M6. Gates and the tip

- Gate (gate flags, full suite): 11348 of 11348, exit 0, 12 min 5 s
  (`gate.log`); 11333 at c2fefa78, delta +15 (dataplane testset 6 -> 8,
  roster device +1, roster new testset +4, diagnostics 2 occurrences x 3 loop
  asserts + 2 texts = +8). The gate ran before two docstring-only edits
  (`EntryTypeMismatch`'s, `_normalize`'s race sentence); `dataplane roster
  diagnostics` rerun on the final tree: 1258 of 1258 (`final_subset.log`).
- Examples runner: Longitudinal 340 of 340, exit 0 (`examples.log`).
- `staged_write_refusal_tip.patch`: the worktree's `git diff`, applies to
  c2fefa78 (master is at e7837e50, which touched only `design/pending.md`).
- Scratch trees removed: `scratch_base` = `git archive c2fefa78` plus the root
  Manifest; `scratch_patch` = the same plus the report's
  `cure_harness_refusal.patch`; mutant copies = `python3 mutants/make_mutants.py`.

## M7. The move to 9d3ddd7c (2026-12-01)

- Moved: old patch kept as `staged_write_refusal_c2fefa78.patch` (identical
  to the worktree's diff at c2fefa78); worktree reset, detached at
  9d3ddd7c, patch applied plainly (no 3-way needed); changed lines
  identical to the old patch. Root Manifest copied again (byte-equal). The
  9 files modified, no others.
- Docs edits: `code_map.md` cites D-492 in the dataplane.jl and
  diagnostics.jl entries (bullet and Spec line each) and gains a bullet
  naming `_normalize`'s race arm. Neither rules file asks the `# Design:`
  comment of `stage!` or a touched docstring to cite D-492: left alone.
  `_normalize`'s "out-of-schema kind" paragraph reflowed to 80, words
  unchanged.
- Battery from the worktree's `design/`: linkify (no file changed), check_refs,
  check_rows, check_glossary --strict, check_bold all exit 0
  (`battery_tip.log`); advisories only (one walkthrough §7, three glossary
  terms unmatched).
- Red before the cure at the tip (scratch = `git archive 9d3ddd7c` + root
  Manifest + the three test files' hunks, removed after): `dataplane roster`
  under the gate's flags, Julia 1.13.3: 115 passed, 2 failed, 2 errored
  (`red_tests_tip.log`). Red: the dataplane refusal testset (1 fail at :76,
  1 error at :69) and the roster testset "a claimed face beside a refused one
  ..." (1 fail at :200, 1 error at :193). The c2fefa78 red (1/1) predates
  that roster testset (added at M4).
- Gate at the tip, Julia 1.13.3, the exact command: 11372 of 11372, exit 0
  (`gate_tip.log`); the suite's own clock 11 min 12 s, the process 922 s
  (15 min 22 s) wall, precompile included. Baseline 11357, delta +15 as at
  c2fefa78 (dataplane 48, roster 79, diagnostics 1131).
- Examples runner at the tip: Longitudinal 340 of 340, exit 0, 66 s
  (`examples_tip.log`; `examples.log` kept as the c2fefa78 run).
- Mutants: the scripts copy from the worktree and pin no commit, so they ran
  unchanged. The c2fefa78 logs and summary were renamed with a `_c2fefa78`
  suffix first, since the runner overwrites the logs and appends to
  `summary.txt`. `dataplane roster diagnostics` under the gate's flags, the
  same verdicts and lines as at c2fefa78 (master's test_diagnostics.jl hunks
  kept line counts): m1 red test_diagnostics.jl:921; m2 red :925; m3 red
  test_roster.jl:205; m4 red test_roster.jl:203; m5 red test_roster.jl:200
  (fail) and :193 (error); m6 red test_dataplane.jl:82, test_roster.jl:206;
  m7 survives, 1258 of 1258 (ruling 5); m8 red test_roster.jl:92 (error in
  the testset). Mutant copies removed. The runner's `summary.txt` line
  carries the exit code only: its `rg` reads `../$m.log` from `mutants/`,
  which names the probes folder, not the log.
- p11 cost at the tip, nothing else of mine running, load average 3.1 to 3.8
  (`p11_cost_tip.out`, `.load`): two rounds, each the least of 7 runs of
  200,000 calls. Base (scratch `git archive 9d3ddd7c` + Manifest) 797 and 699
  ns, 704 B; the report's `cure_harness_refusal.patch` (applies cleanly to
  the tip) 983 and 1063 ns, 864 B; the cure (worktree) 769 and 784 ns, 752 B.
  Scratch copies removed.
- p07 at `-t 4` on the worktree, three runs, load average 3.3
  (`p07_concurrent_attach_tip.out`, `.load`): 200,000 calls beside 7756 to
  8170 roster changes; refused by the build rule 0 in each; OutOfClaimEntry
  (the race arm) 14,790 to 15,359; ClaimedFaceEntry 119,649 to 121,243;
  UndefRefError 2 to 21 per run (the pre-existing index race).
- `staged_write_refusal_tip.patch` rewritten from the worktree's `git diff`
  at 9d3ddd7c: 9 files, 146 insertions, 73 deletions; `git apply --check`
  on the real tree (clean 9d3ddd7c) passes.
- Follow-up: D-492 added to `stage!`'s `# Design:` line in src/sim.jl; `dataplane roster` under the gate's flags 127 of 127 (48, 79, `subset_tip.log`); patch rewritten, 9 files, 147 insertions, 74 deletions, `apply --check` passes.
- `run_mutants.sh`'s summary line fixed (log path, verdict, red test lines); `summary.txt` rebuilt from the eight tip logs by the loop's summary lines alone, the exit code read off the log, no rerun.
