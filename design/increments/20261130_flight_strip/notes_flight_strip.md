# Notes: the spec without Flight.jl

A docs sweep of `design/spec.md`. Outside the Origins paragraphs of §1 the
spec stops naming Flight.jl, stops arguing from it, and stops using its
types and its aircraft model as if the reader knew them. This file is the
sweep's record: the state reached, the rulings with their reasons, the
stages, the figures, the files beside it, what is open and what is out of
scope. The stage brief is `brief_classify.txt` beside this file.

## 1. The state on 2026-11-30

- The rule is landed. `rules/spec_rules.md` carries "The spec stands
  without Flight.jl", "An example introduces itself" and "A size is stated
  in framework units" since `1d355064`.
- The spec is untouched. Every line number in this folder is the spec's at
  `1d355064`.
- Detection is done: `inventory.txt`.
- Classification and the rewrite proposals are done for the body:
  `proposals_A.txt` to `proposals_F2.txt`. The owner accepted them in
  principle on 2026-11-30, subject to the open items of section 6.
- Two agents are out: one writes §12.5's full text and the companion
  paragraph that takes its survey, one drafts the three log debts and the
  four consistency fixes of R10.
- Nothing is applied.

## 2. The rulings

Each is the owner's, made on 2026-11-30, unless marked as the
coordinator's.

- **R1. The aim.** The spec assumes no familiarity with Flight.jl. It does
  not rely on Flight.jl to support a design decision, by likeness or by
  contrast, and it uses no Flight.jl type or function in an example or a
  discussion. Origins may mention Flight.jl as history. An example built
  from Flight.jl material may stay if it is useful in itself, with a
  self-contained introduction. The owner's own instance of the defect is
  §3.1's "such as stall hysteresis inside the aero component".
- **R2. The rule text**, as landed in `1d355064`. It replaces the rule of
  the 2026-09-23 pass, under which a Flight.jl name stayed once the spec
  said what it was.
- **R3. Agent size.** Every agent stays below 250k tokens of context.
- **R4. Tiers.** Mid-tier agents detect. High-tier agents classify and
  propose rewrites, as `rules/brief_rules.md` says for a vocabulary sweep.
  The coordinator adjudicates.
- **R5. The cast**, `cast.txt`: the illustrative names that stay, those
  renamed and those retired. The aircraft's systems assembly is `Systems`,
  the name §6, §8.8 and §13.7 already use.
- **R6. Body pointers go.** The spec body does not point to
  `companions/flight_case_studies.md` or `companions/migration_outline.md`.
- **R7. Log debts are paid before the cuts.** Where a cut drops an argument
  the log does not carry, the entry is enriched first. Four are known:
  D-069 (the scratch `s_update` point), D-058 (the reason behind "the
  `compact_backtrace` lesson"), D-072 or D-475 (the downstream LQR
  evidence), and §12.5's survey of the demo scripts, which goes to
  `companions/flight_case_studies.md`.
- **R8. §12.5 is rebuilt** on the outline of block P117 in
  `proposals_E.txt`.
- **R9. No glossary entry for reference frames.** A domain-specific entry
  takes the aerospace flavor too far. How the subscripted notation is
  handled is open, section 6.
- **R10. Four inconsistencies are fixed in the same arc**, though they do
  not concern Flight.jl: `"vehicle/airdata"` against `"vehicle/airflow"`;
  the path ending in `trn` against the face `trn_field`; §8.4's messages
  against §8.2's `Engine`; and §14.10's unnamed linear state-space
  component against the library's `StateSpace`.
- **R11. The repo's longitudinal aircraft is not used** to ground §14's
  examples. This is the coordinator's reading of the two §14 classifiers:
  it fits §14.10's tap sketch and nothing in §14.2 to §14.7.

## 3. The stages

1. **Detect.** A grep for the predecessor's names, and ten mid-tier cold
   readers over bounded ranges, one pilot first. Done.
2. **Classify and propose.** Six high-tier agents, one class and one
   replacement text per passage, the log checked before each cut. Done for
   the body.
3. **Settle the open items** of section 6 and revise the proposals they
   touch.
4. **The appendix pass.** The eight appendix passages and the echoes of
   the body's changes.
5. **Apply**, chapter by chapter: the log and companion amendments first,
   then the spec, the battery after each, one commit each.
6. **Verify.** Mid-tier cold readers over the changed subsections, and a
   per-subsection diff of D-citations and glossary links.
7. **Guard.** A check that allows the predecessor's names only in Origins.

## 4. The figures

- Detection: 177 grep lines and 266 reader lines, 384 distinct lines in
  188 passages. The coordinator dropped 45 passages as noise. Eight
  appendix passages wait for stage 4.
- Proposals: 145 blocks. introduce 74, generalize 32, rename 10, restate 9,
  regloss 7, delete 7, rebuild 3, keep 3.
- Applied to a scratch copy, 171 of 178 spans splice cleanly. Four spans
  have anchors that do not match their lines: P046, P059, `new-3` of
  `proposals_D.txt` and `new-2` of `proposals_F1.txt`. P117 is an outline,
  P169 is a deletion stated in words, and `new-1` of `proposals_B.txt` is
  folded into P062.
- Every D-citation, § citation and glossary link of a replaced span
  survives, with two exceptions: P171 drops a duplicate glossary link, as
  its block says, and `new-1` of `proposals_F2.txt` loses `[§13.5]` to a
  splice slip.
- Context peaks: readers 73k to 97k, classifiers 114k to 143k.

## 5. The files

| File | What it holds |
|---|---|
| `brief_classify.txt` | the brief of stage 2 |
| `cast.txt` | the cast of illustrative names |
| `inventory.txt` | the 188 passages of stage 1: `G` a grep line, `R` a reader's finding, `R?` one the reader thought borderline |
| `proposals_A.txt` | §1 to §7, §9, §10 |
| `proposals_B.txt` | §8 |
| `proposals_D.txt` | §11 |
| `proposals_E.txt` | §12, §13 |
| `proposals_F1.txt` | §14.1 to §14.6 |
| `proposals_F2.txt` | §14.7 to §14.10 |

The passages the coordinator dropped from `inventory.txt` are P001, P002,
P007, P014, P019, P023, P025 to P027, P030, P031, P033 to P035, P067 to
P069, P071 to P073, P075, P078, P081, P091 to P093, P095, P096, P101,
P110, P112, P119, P121, P136, P159, P163, P172 to P174 and P177 to P182.

## 6. Open

- **The kinematic notation.** `q_eb`, `ω_eb_b`, `f_c_c` and the like occur
  65 times in 10 subsections, 46 of them in §8.6's worked IMU. The
  proposals gloss each first use in words. The owner asks whether the
  convention is needed anywhere. The passages this touches are P008, P009,
  P013, P039, P050 to P053, P090, P145, P148, P149, P153 and P167.
- The four anchors and the splice slip of section 4.
- A reading several classifiers took from names and asked to have
  confirmed: `c` as the IMU sensors' frame, `h` as height, `wind_N` as the
  north wind, `e`, `a`, `r` as elevator, aileron and rudder.
- Rulings the classifiers asked for and the coordinator has not put to the
  owner: whether D-373's Position should stop naming `should_close`;
  whether D-045 should record "no poke of unexported inputs" as a cost;
  whether "aircraft-shipped" in D-068's ruling on baselines should read
  "model-shipped".

## 7. Out of scope

- The log beyond R7's debts, the companions beyond the one paragraph, the
  reports and the increments' records.
- `docs/` and the docstrings. `src/readers.jl` and
  `test/test_diagnostics.jl` use the subscripted notation in three places
  each; they follow the spec's examples only if a later code commit says
  so.
