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
- The sweep is applied. The log annotations and the two companion
  paragraphs are in `88cfc3ce`. The spec went in as eight commits by range,
  `41a02625` to `2ea4c453`, the battery green after each. At `2ea4c453` the
  spec equals the accepted merge byte for byte.
- The accepted merge had a defect, which the owner has not seen: thirteen
  span ends lost words and one doubled a word. `dde0956e` restores them.
  Section 9 lists them.
- The predecessor's names stand only in Origins, and the subscripted
  notation only in §8.6.
- Six mid-tier cold readers read the 63 changed subsections,
  `verify_readers.txt`. Their other findings wait for the owner, section 6.
  None is applied.
- The gate ran green once for the increment, 11294 of 11294, on the code
  of `bb75870e` with the spec at `2ea4c453`. The repair commit landed
  while it ran, against `rules/increment_rules.md`. It touched only
  `design/spec.md`, which no test reads, so the result stands.
- The guard is dropped, R20. Its draft, `check_predecessor.jl`, stays
  beside this file as a record and runs from here. It passes on the spec
  as applied, reports 217 violations on the spec before the sweep, and
  catches a name planted in prose and one planted in a code fence.
- Nothing of the sweep is pushed. Master stood 21 commits ahead of
  `origin/master` at `a549daea`, the tutorial session's among them.
- Line numbers in the proposal files and in `inventory.txt` are the spec's
  at `1d355064`, before the apply. Those in `verify_readers.txt` are the
  spec's at `2ea4c453`. Section 6 cites the spec at `dde0956e`, where §14's
  lines sit up to three below the readers'.
- The code spots of R17 are committed, `bb75870e`.
- The next step is the owner's reading of section 6.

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

- **R16. Accepted in the evening of 2026-11-30**, each on the
  coordinator's recommendation: §8.6's reading key in short sentences
  (C-13); "case rate" for "body rate" and "gravitational attraction" for
  "gravity" in §8.6, the code comment at line 4237 included; `pitch_rate`
  for §14.4's label `q`; `"dyn/acc"` for §4.2's path (C-12); R15.
- **R18. "With cosmetic changes" is dropped** from the LQR paragraph for
  the companion, in `proposals_logdebts_fixes.txt`. Nobody verified it. Its
  last sentence ends "carries over (D-475)". The paragraph cites
  `c172x_design.jl`, where the spec had said `c172x_ctl`.
- **R17. The code follows.** The three code spots of section 8 are fixed
  in their own commit, apart from the spec's. Done in `bb75870e`: seven
  lines in `src/readers.jl`, `src/declare.jl` and
  `test/test_diagnostics.jl`. The routed subset ran green, 4464 of 4464,
  as a stage commit asks. The gate was owed once for the increment and
  ran green after the apply, section 1.
- **R19. The diff is accepted.** The owner read `spec_proposed.diff` as
  committed in `3b728683` and found it fine. Applying it is the next step.
- **R20. The guard is dropped**, on 2026-12-01. With the predecessor's
  names out of the spec, the owner sees little risk of their return and
  wants no further machinery in the pipeline. The coordinator agreed. The
  likelier relapse is a sentence that argues from the predecessor without
  naming it, and a name check cannot see that.
- **R21. A gloss is owed when the sentence's point depends on the word**,
  on 2026-12-01, on the coordinator's recommendation. It is not owed
  where the word is one item in an illustrative list, or where its role
  as an input or a flag is plain. Of the readers' thirty-odd gloss
  findings one meets the test: §14.10 had lost the expansion of NED, and
  it is restored. The rest stay as they are.
- **R22. The notation rule goes into the spec rules**, on 2026-12-01:
  "The kinematic notation stands only in §8.6", under Terms. It carries
  R11 now that no guard does.

## 3. The stages

1. **Detect.** A grep for the predecessor's names, and ten mid-tier cold
   readers over bounded ranges, one pilot first. Done.
2. **Classify and propose.** Six high-tier agents for the body, then one
   each for §12.5, the log debts with the consistency fixes, the notation
   and the appendices. Done.
3. **The owner reads the diff.** Done, R19.
4. **Apply.** The log annotations and the companion paragraphs first, then
   the spec by ranges from the last to the first, the battery after each,
   one commit each. Done, with the repair of section 9.
5. **Verify.** Mid-tier cold readers over the changed subsections, and a
   per-subsection diff of D-citations, glossary links and bold spans. Done.
   The findings are in section 6.
6. **Guard.** A check that allows the predecessor's names only in Origins.
   Drafted, then dropped, R20.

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
| `verify_readers.txt` | the six cold readers' reports of stage 5, on the spec at `2ea4c453` |
| `brief_verify.txt` | the brief of stage 5, the split into six manifests and what a re-run should change |
| `verify_subsections.py` | the manifest rows and the per-subsection diff of D-citations, glossary links, section citations and bold spans against a base commit |
| `check_anchors.py` | the check that found section 9's lost span ends |
| `check_predecessor.jl` | the guard drafted for stage 6 and dropped under R20 |

The passages the coordinator dropped from `inventory.txt` are P001, P002,
P007, P014, P019, P023, P025 to P027, P030, P031, P033 to P035, P067 to
P069, P071 to P073, P075, P078, P081, P091 to P093, P095, P096, P101,
P110, P112, P119, P121, P136, P159, P163, P172 to P174 and P177 to P182.

## 6. Open

For the owner, from before the apply:

- **Readings taken from names**: `h` as height, `wind_N` as the north
  wind, `e`, `a`, `r` as elevator, aileron and rudder, `damaged` as a
  gear-damage output, `J` as an inertia matrix.

For the owner, from the cold readers. Each is a reader's finding the
coordinator checked against the text and judged real. None is applied,
and no rewrite is drafted for any. Under R4 a high-tier agent drafts the
rewrites the owner asks for. The readers' full rows, the mild ones
included, are in `verify_readers.txt`.

- **A size in a named model's scale.** §8.8, line 4806: "A light-aircraft
  model can reach four seams, with roughly ten fed faces". The rule asks
  for framework units.
- **Referents the new text cut loose.** §8.6, line 4137: "It is a
  mixed-tier assembly" now follows the reading key, and "It" no longer
  points at the IMU assembly. §14.2, line 13300: "Its child `aero`" reads
  as the powerplant's child, and the code makes it a child of
  `AircraftSystems`.
- **One thing under two names.** `α_a` and then "α" at lines 13245 and
  13246. "air-flow component" in prose against the path `airflow` in §14.7
  and §14.10. "browser inspector" at line 9125 against "browser cockpit" at
  lines 9127 and 9718. `A` as the second parameter of `Aircraft{K, A}` at
  line 3729 and as the generic assembly of `local_wires(::A)` at line 3733.
- **§8.6's reading key** says what `q`, `ω` and `f` denote and how the
  subscripts read. It does not say what `r`, `a` and `α` denote, and §8.6
  uses `r_eb_e`, `a_ib_b` and `α_ib_b`.
- **§12.5.** The lead-in "The component mapping is strictly richer than a
  per-step callback holding the same script" heads four bullets, and the
  last two compare with no callback. "Corresponding widgets" at line 10604
  and "Cheap composition" at line 10611 point at nothing in the subsection.
- **A gloss that misstates.** §14.7 glosses the pitch constraint as "the
  attitude that the angle of attack and the requested..." where the
  subsection derives the pitch angle from it.
- **§14.10 lost its only glossary link for *component*.** The strict
  glossary check passes.

Found by the readers in lines the sweep did not change:

- Line 13398: "and is no longer named after it", a rule stated as a rename.
- Lines 4587 and 4588: "remains a deployment choice" and "remains its
  answer", which a reader took for persistence from an earlier system.
- Line 9717: "The built-in GUI's parking (D-310) made the client the
  browser cockpit" presupposes a GUI the subsection never introduces.
- Line 4553: "these two declarations" above a block of four.
- Line 8726: the pointer to "the worked example at the end of this
  section" for the `flaps` and `gear` hazard, where the worked example is
  a first-order filter.
- §14.6, line 14060: "contains no call to it", where "it" is the
  `probe_value` synthesis two sentences back. The sweep lengthened the
  sentence between them.
- Appendix A, line 15495: "and on one the condition writes directly from
  a decision it is always zero" does not parse.

Settled while applying:

- P124's two bold spans both stand. D-060's Position chains three rulings
  with semicolons, and the two spans mark two of them. The spec had two
  spans there before the sweep. Every `restate` swaps one bold span for one
  bold span, and the bold check passes.
- The companion paragraph keeps "a `u`-write in disguise", cited to D-031.
- The readers' gloss findings are settled by R21.
- `docs/src/glossary.md` is ignored by git. `docs/make.jl` writes it from
  Appendix D through `docs/glossary.jl` at every docs build. A run on the
  new appendix gives 200 entries, no dangling link and no predecessor
  name. Nothing is committed for it. The Documenter workflow runs on a
  push that changes `design/spec.md`, so the published page follows the
  spec.

## 7. What comes next

1. The owner reads section 9's repairs and section 6's findings. Each
   finding taken becomes a small spec edit: battery, commit. After the
   edits, `python3 verify_subsections.py <the commit before them>` shows
   what each subsection lost or gained.
2. `apply_proposals.py` is spent. Its line numbers are the spec's before
   the apply, and it replaces whole lines where an anchor marks part of
   one. Do not run it against the spec again.
3. Retire the `pending.md` bullet once 1 is done.

Nothing is pushed unless the owner asks. Peer sessions share this working
tree, so stage explicit paths only.

## 8. Out of scope

- The log beyond R7's annotations, the companions beyond the two
  paragraphs, the reports and the increments' records.
- `docs/` beyond the generated glossary, and the docstrings.
- Code, beyond R17's three spots: `src/readers.jl` lines 284, 406 and 407
  and `test/test_diagnostics.jl` lines 412, 575 and 576 used the
  subscripted names, and the `input_wires` docstring at `src/declare.jl`
  line 298 wrote `"left/trn"`.

## 9. The apply, and the defect it carried

`apply_proposals.py` replaces whole lines `a` to `z`. A proposal's two
quoted anchors mark where its passage starts on line `a` and ends on line
`z`. Where the passage started or ended in the middle of a line, and the
proposal's new text covered only the passage, the words outside the anchors
were lost. The diff showed each loss as part of a changed line, and nobody
caught it in reading. Verification caught it twice over: the readers
reported cut sentences in §11.5 and §14, and the citation diff showed §14.10
one D-072 short.

A check of every anchored span against the spec at `1d355064` found
thirteen lost ends in eleven spans. `dde0956e` restores each word for word
and rewraps the lines it touches.

| Span | Section | Restored |
|---|---|---|
| P097 | §11.5 | "The init/trim" before "services own root-input initialization" |
| P146 | §14.4 | "face `a.b`." |
| P153 | §14.7 | "The service packs and" before "unpacks by field order" |
| P154 | §14.7 | "The assignment is the" before "pure `trim_condition(ac, params, d)`" |
| P160 | §14.8 | "It is a well-scaled valley where a raw" |
| P161 | §14.8 | "`(:elevator, :upper)`." |
| P162 | §14.8 | "including \"never initialized\"." |
| P165 | §14.9 | "wired from provider components." and "There is one mechanism. The \"root\" case is the shallowest world, and" |
| P168 | §14.10 | "(D-072)." after "`at(prefix, taps)`" |
| P170 | §14.10 | "component matrix with no rows or no columns." and "Without" |
| P171 | §14.10 | "The coordinate choice" before "belongs to the tap author" |

The same commit removes one doubled word. P159's new text ended "one
keyword away from the default" and the next line still opened with "away".
P165's rewrap also takes a `+` off the start of a line, where Markdown
would have read a list item.

The three spans without anchors, §12.5's full text, fix-4's line in §13.7
and P148, replace whole lines by design and lost nothing.
