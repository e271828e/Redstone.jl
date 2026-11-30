# Notes: the spec without Flight.jl

A docs sweep of `design/spec.md`. Outside the Origins paragraphs of §1 the
spec stops naming Flight.jl, stops arguing from it, and stops using its
types and its aircraft model as if the reader knew them. This file is the
sweep's record and its handover: the state reached, the rulings with their
reasons, the stages, the figures, the files beside it, what is open, what
comes next and what is out of scope. The stage brief is
`brief_classify.txt` beside this file.

## 1. The state at the end of 2026-11-30

- The rule is landed. `rules/spec_rules.md` carries "The spec stands
  without Flight.jl", "An example introduces itself" and "A size is stated
  in framework units" since `1d355064`.
- The spec, the log and the companions are untouched. Every line number in
  this folder is the spec's at `1d355064`.
- Every proposal is written: the body, §12.5's full text, the appendices,
  the notation revision, the log debts, the four consistency fixes and the
  coordinator's repairs. No agent is out.
- `apply_proposals.py` merges them onto a copy of the spec: 202 spans, 180
  hunks, +710 −503. `spec_proposed.diff` beside this file is that merge.
- On the merged copy the predecessor's names stand only in Origins, lines
  208 to 216, and the subscripted notation only in §8.6.
- The owner has seen the classes, the figures and samples, and has ruled
  on everything in section 2. The owner has not read `spec_proposed.diff`.
  Nothing is applied until the owner has.
- The next step is section 7.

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
  The coordinator adjudicates, and delegates whatever is token-intensive.
- **R5. The cast**, `cast.txt`: the illustrative names that stay, those
  renamed and those retired. The aircraft's systems assembly is `Systems`,
  the name §6, §8.8 and §13.7 already use.
- **R6. Body pointers go.** Neither the body nor the appendices point to
  `companions/flight_case_studies.md` or `companions/migration_outline.md`.
- **R7. Log debts are paid before the cuts.** D-069 and D-058 each take a
  dated annotation. §12.5's survey of the demo scripts and the LQR evidence
  behind D-475 go to `companions/flight_case_studies.md`, since the rule
  puts evidence there.
- **R8. §12.5 is rebuilt** on the outline of block P117 in
  `proposals_E.txt`. The full text is `proposals_S12_5.txt`.
- **R9. No glossary entry for reference frames or for the kinematic
  notation.** A domain-specific entry takes the aerospace flavor too far.
- **R10. Four inconsistencies are fixed in the same arc**, though they do
  not concern Flight.jl: `"vehicle/airdata"` becomes `"vehicle/airflow"`;
  §8.6's path ends in `trn_field`; §8.4's messages list the faces §8.2's
  `Engine` declares, and walkthrough 5's typo is `M_shft` for `M_shaft`;
  §14.10's sentence on the linear state-space component is a spec error
  describing the predecessor's `LinearizedSS`, corrected to what the
  library's `StateSpace` does. §14.10 names `StateSpace`, and §13.7's list
  gains it.
- **R11. The notation.** Outside §8.6 the subscripted notation goes, in
  favor of plain names introduced in a few words. None of those passages
  needs the convention to make its point. §8.6 keeps its symbols and gains
  a reading key local to it. The owner is a stickler for notation where
  navigation is concerned.
- **R12. Left as they are**, on the coordinator's recommendation: D-373's
  Position may keep naming `should_close`; D-045 gains no cost line;
  "aircraft-shipped" stays in D-068's ruling on baselines and its echoes.
- **R13. Taken**, on the coordinator's recommendation: §11's opening
  sentence on reference frames changes as the glossary's *frame* entry
  does (C-8), and Appendix A glosses "unpokeable" (E-2).
- **R14. The repo's longitudinal aircraft is not used** to ground §14's
  examples. This is the coordinator's reading of the two §14 classifiers:
  it fits §14.10's tap sketch and nothing in §14.2 to §14.7. The owner did
  not object.
- **R15. `AirData` leaves the spec.** The coordinator's, reported to the
  owner and not answered. Every read addresses `:EAS` as a port of
  `airflow`, so §4.4 says `Airflow` emits air-relative quantities such as
  `EAS`, not one `AirData` bundle.

## 3. The stages

1. **Detect.** A grep for the predecessor's names, and ten mid-tier cold
   readers over bounded ranges, one pilot first. Done.
2. **Classify and propose.** Six high-tier agents for the body, then one
   each for §12.5, the log debts with the consistency fixes, the notation
   and the appendices. Done.
3. **The owner reads the diff.** Next.
4. **Apply.** The log annotations and the companion paragraphs first, then
   the spec by ranges from the last to the first, the battery after each,
   one commit each.
5. **Verify.** Mid-tier cold readers over the changed subsections, and a
   per-subsection diff of D-citations and glossary links.
6. **Guard.** A check that allows the predecessor's names only in Origins.

## 4. The figures

- Detection: 177 grep lines and 266 reader lines, 384 distinct lines in
  188 passages. The coordinator dropped 45 passages as noise.
- Body proposals: 145 blocks. introduce 74, generalize 32, rename 10,
  restate 9, regloss 7, delete 7, rebuild 3, keep 3.
- Appendix proposals: 13 blocks. introduce 8, regloss 1, keep 4.
- The notation: 65 uses in 10 subsections before, 46 of them in §8.6.
- Context peaks: readers 73k to 97k, classifiers 114k to 143k, the later
  agents 78k to 181k.

## 5. The files

`apply_proposals.py` reads the proposal files in the order below. A later
file's block supersedes an earlier block with the same id, and a later span
supersedes any earlier span it overlaps. The script prints each
supersession and each skip, and writes only where it is told.

| File | What it holds |
|---|---|
| `brief_classify.txt` | the brief of stage 2 |
| `cast.txt` | the cast of illustrative names, and the notation ruling |
| `inventory.txt` | the 188 passages of stage 1: `G` a grep line, `R` a reader's finding, `R?` one the reader thought borderline |
| `proposals_A.txt` | §1 to §7, §9, §10 |
| `proposals_B.txt` | §8 |
| `proposals_D.txt` | §11 |
| `proposals_E.txt` | §12, §13 |
| `proposals_F1.txt` | §14.1 to §14.6 |
| `proposals_F2.txt` | §14.7 to §14.10 |
| `proposals_S12_5.txt` | §12.5's full text, and the companion paragraph that takes its survey |
| `proposals_APP.txt` | Appendices A to D |
| `proposals_logdebts_fixes.txt` | the annotations for D-069 and D-058, the companion paragraph for the LQR evidence, and R10's four fixes |
| `proposals_notation.txt` | the revised blocks under R11, §8.6's reading key, and a check table of §8.6's symbols for the owner |
| `proposals_coordinator.txt` | the coordinator's repairs, which win over every other file |
| `apply_proposals.py` | the merge, with an optional line range |
| `spec_proposed.diff` | the merge as a diff against the spec at `1d355064` |

The passages the coordinator dropped from `inventory.txt` are P001, P002,
P007, P014, P019, P023, P025 to P027, P030, P031, P033 to P035, P067 to
P069, P071 to P073, P075, P078, P081, P091 to P093, P095, P096, P101,
P110, P112, P119, P121, P136, P159, P163, P172 to P174 and P177 to P182.

## 6. Open

For the owner, each with the coordinator's recommendation:

- **§8.6's reading key**, block P050 in `proposals_notation.txt`. It has
  four long sentences, each with more than one burden. Six short sentences
  would follow the spec rules better. The check table at the end of that
  file lists every symbol of §8.6 with its reading. Read both.
- **Two corrections the notation agent made in §8.6**, both merged by
  default. "The same body rate" becomes "the same case rate", since the
  rate is the case's. "Gravity" becomes "gravitational attraction" in the
  prose, since the source subtracts gravitation. The matching change to the
  code comment at line 4237 is not merged. Recommended: take all three.
- **§14.4's label `q`** for the pitch rate becomes `pitch_rate`, because
  `q` is now the attitude quaternion in the same subsection. Recommended.
- **§4.2's path `"dyn/f"`**. The map gives `f` for specific force, and `f`
  is also the spec's flow. Recommended: `"dyn/acc"`, "its acceleration".
- **The LQR paragraph for the companion** claims the design "carries over
  with cosmetic changes". Nobody verified that. Recommended: drop the
  phrase when the paragraph is applied. The paragraph cites
  `c172x_design.jl`, where the spec had said `c172x_ctl`.
- **R15**, if the owner wants the bundle instead.
- **Readings taken from names**: `h` as height, `wind_N` as the north
  wind, `e`, `a`, `r` as elevator, aileron and rudder, `damaged` as a
  gear-damage output, `J` as an inertia matrix.

For whoever applies:

- P124 leaves two bold spans citing D-060 in one sentence pair. Check it
  against the spec rules on bold, and every other `restate` with it.
- The companion paragraph of `proposals_S12_5.txt` holds one sentence that
  is not from the old span, "a `u`-write in disguise", quoted from D-031.
- `docs/src/glossary.md` carries glossary entries. Find what generates it
  and regenerate it after Appendix D changes.
- `rules/spec_rules.md` could gain one line saying the kinematic notation
  stands only in §8.6. Not proposed to the owner yet.

## 7. What comes next

1. The owner reads `spec_proposed.diff` and the items of section 6.
   Rulings go into section 2 as they are made, and into
   `proposals_coordinator.txt` as spans where they change text.
2. Regenerate the merge after any change:
   `python3 apply_proposals.py OUTDIR` from this folder. Read what it
   prints: a skip or an unexpected supersession is a defect to fix in
   `proposals_coordinator.txt`, never in an agent's file.
3. Apply the log annotations (D-069, D-058) under `rules/log_rules.md`,
   and the two companion paragraphs. Battery, commit.
4. Apply the spec by ranges from the last to the first, for instance the
   appendices `14999-17840`, then §14, and so on up. Each run is
   `python3 apply_proposals.py OUTDIR LO-HI` against the spec as it then
   stands, the output copied over `design/spec.md`. Battery after each,
   one commit each. `linkify.jl` runs first, since the new text adds
   citations.
5. Stages 5 and 6 of section 3. The pattern `BAD` in `apply_proposals.py`
   is the seed of the guard.
6. Bring this file and the `pending.md` bullet up to date at each stop.

Nothing is pushed unless the owner asks. Peer sessions share this working
tree, so stage explicit paths only.

## 8. Out of scope

- The log beyond R7's annotations, the companions beyond the two
  paragraphs, the reports and the increments' records.
- `docs/` beyond the generated glossary, and the docstrings.
- Code. Three places follow the spec's old spellings and would change only
  in a later code commit: `src/readers.jl` lines 284, 406 and 407, and
  `test/test_diagnostics.jl` lines 412, 575 and 576, use the subscripted
  names; the `input_wires` docstring at `src/declare.jl` line 298 writes
  `"left/trn"`.
