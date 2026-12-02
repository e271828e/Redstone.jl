# Cold review of 850274ae (D-492, staged write refusal)

## Milestone 1, reading and sentence check (2026-12-02)

- Read: AGENTS.md, spec §11.4 Diagnostic sites, §11.8 writers, §13.2, App. B/C rows, D-492, the diff,
  code_rules.md, docstring_rules.md, code_map entries, the record.
- Candidate F1: a harness write to a CLAIMED face whose value cannot convert to the root input's
  declared type is recorded as ClaimedFaceEntry, not refused. Spec §11.4 / D-492 / App. C
  EntryTypeMismatch row say the harness refuses a value that cannot convert to its root input's
  declared type, a fact of the build. Probe r01 section 1: headless the same line is refused.
  The report's _refuse_writes skipped claimed faces too.
- Candidate F2: ruling 5's survivor premise ("no deterministic test reaches the race") is false:
  _normalize on a writer compiled before a detach! reaches the race arm deterministically (r01 sec 2).
- Candidate F3: companion inbound_periphery_walkthrough.md:222-224 still says the harness raises
  OutOfClaimEntry for a face that names no root input; line 213-216 "with a runtime warning".
- Candidate F4 (nit): stage! docstring says "nothing of the call is staged"; the spec says staged
  nor recorded; the claimed-face paragraph says the finding goes to the cell, false beside a refusal.
- Nit: sim.jl map entry's Spec line lacks D-492 though stage!'s comment cites it (D-192 also absent: lax convention).
- Readings: findings list +32 B per device _normalize call over 496 B base (r02); type names read
  alike only when a module is re-evaluated (r03), which ConditionResolution shares.
- Pre-existing: a key with \0 throws a bare ArgumentError from Symbol(key) (r01 sec 4).

## Milestone 2, probes (2026-12-02)

- r01_edges: F1 confirmed (claimed + "high" returns, ClaimedFaceEntry recorded; headless refused).
  Race arm reached deterministically through _normalize with a stale writer.
- r02_cost: device _normalize two entries 496 B -> 528 B (+32 B), 564 -> 602 ns least-of-7, loaded machine.
- r03_same_name: module re-evaluated -> "takes Main.R03.M.Mode ... ::Main.R03.M.Mode" alike; the
  ConditionResolution message spells it identically.
- r04_race_pin: proposed deterministic test, passes at tip (2/2).
- builders' p06, p09, p10 re-run on tip: exit 0, p09 matches. p08 segfaulted in GC during inference
  (signal 11) with 5 julia processes running; to re-run alone.
- App. B stage! row and App. C EntryTypeMismatch row state the unconvertible refusal unqualified: F1 is
  a departure unless "A write to it alone stays a recorded ClaimedFaceEntry" is read to cover it.

## Milestone 3, mutants (2026-12-02)

First batch was cut by the coordinator's stop (m03-m06 terminated, signal 15); m03-m17 re-run 3 at a time.
Over `dataplane roster diagnostics` under the gate's flags:
- red: m01 (dataplane 70-81, roster 193-194), m02 (dataplane 70-81), m03 (dataplane 82, roster 206),
  m04 (roster 205), m05/m06 (roster 203), m07 (roster 193-202), m08 (roster 92-93,112),
  m09 (roster 92-144), m13 (roster 132-177), m14 (roster 209-216), m15 (roster 132-177),
  m16 (dataplane 81).
- survive: m10 index rule, m11 race arm silent, m12 race arm refused, m17 claimed face drops the
  rest of a staging batch. r04_race_pin kills m10, m11, m12 (logs/*.r04.log).
- running: survivors over the full routed subset, then gate, examples, docs (run_rest.sh).

## Milestone 4, gate and examples (2026-12-02)

- Survivors m10, m11, m12, m17 over the full routed subset plus diagnostics: 2840 of 2840, all survive.
- Gate on tip copy, Julia 1.13.3, gate flags: 11372 of 11372, 11m14.7s by the suite's clock, exit 0.
- Examples: Longitudinal 340 of 340, exit 0.
- builders' p08 re-run alone: exit 0, same lines as theirs (the first run's segfault was load, not the code).
- Docs: the scratch copy has no git repo; Documenter refuses (remote, then HEAD commit). Running
  docs/make_review.jl, make.jl plus `remotes = nothing`, nothing else changed.

## Milestone 5, docs and cleanup (2026-12-02)

- Docs build (docs/make_review.jl = make.jl + `remotes = nothing`): exit 0 in 77 s, doctests,
  cross-references and checkdocs = :exports green; warnings only about the missing git repo and
  deployment skipped. stage!'s docstring renders with its six glossary links resolved.
- Scratch copies tip/, base/ and mutants/m*/ removed. Kept: probes/, mutants/*.py|*.sh, logs/, this file.

## Milestone 6, delta check of 977c054b (2026-12-02)

- Read the fix diff, D-494, §11.4 as amended, the pending claim-index bullet, the fixer's notes.
- r01 adapted (probes/r01_edges_977c054b.*): claimed "high" and 2.5 now refused, ring empty, pending
  false; race arm reached and recorded; other sections unchanged. r04 adapted: 2/2.
- r05_harness_cost: stage! one on-surface entry 304 -> 352 B, 422 -> 411 ns; claimed + on-surface
  848 -> 912 B, 636 -> 736 ns. r01's 1264 B harness figure was the global access in its g().
- Delta mutants d01-d08 (mutants/make_mutants_977c054b.py) over dataplane roster diagnostics: all red.
- Scratch copies delta_tip/, prev_tip/ and mutants/d0*/ removed.
