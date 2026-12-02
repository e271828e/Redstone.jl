# Cold review of 850274ae, the staged write refusal (D-492)

Reviewer: an independent high-tier agent, 2026-12-02. Folder:
`Redstone.jl-worktrees/staged_write_refusal_review/`. Sections 1 to 7 are the report handed to the
coordinator, unchanged in substance. The delta check of the fix commit 977c054b follows them.

## 1. Verdict

850274ae does what §11.4 as amended and D-492 ask on every path the suite reaches. It refuses
both faults of a write to an unclaimed face at the caller and collects them over the call. A
refused call stages and records nothing, and the device path records as before. The gate, the
examples and the docs build are green. There is one departure from the design: a harness write to
a *claimed* face is never checked for convertibility, so a value that does not convert is recorded
and not refused. Beside it stand two missing tests, a companion that still states the old rule,
and two wording nits. Ruling 5 calls one of the missing tests impossible, and it is not.

## 2. Findings, most severe first

**F1. A harness write to a claimed face skips the convertibility check (a departure from the
design that needs a ruling).**

- **Where.** `src/dataplane.jl` `_normalize`, in two arms. The claimed arm (`elseif incumbent !==
  nothing` → `ClaimedFaceEntry`, about lines 445–446) and the race arm (447–448) both `continue`
  before any `convert`.
- **What the design says.**
  - §11.4 (spec 8875–8878): "Two entries are such writes. One names a face that is no root input.
    The other carries a value that cannot convert to its root input's declared type."
  - D-492: "a value that cannot convert to its root input's declared type".
  - Appendix B's `stage!` row (16020–16022): "A face that names no root input, or a value that
    does not convert, is refused as `ArgumentInvalid`".
  - Appendix C's `EntryTypeMismatch` row: "The harness writer refuses the same fault as
    `ArgumentInvalid` `:unconvertible`".
  - None of these exempts a claimed root input, and the fault is a fact of the build: "no run of
    the build could apply" it.
- **Evidence.** `probes/r01_edges.out`, section 1:
  ```
  count claimed, value "high": returned
    ring: [(:ClaimedFaceEntry, :count, "high")]
  count claimed, value 2.5 beside gain => 1.0: returned; pending true
  same line, headless: threw `stage!` writes root input `count`, which takes Int64, and the value is "high"::String, which does not convert …
  ```
- **Consequence.** The same faulty line is refused headless and recorded once a front end claims
  the face. It starts throwing again when the front end detaches. This is the reverse of D-492's
  "same mistake, same fate".
- **The opposite reading.** One sentence could be read the other way: "A write to it alone stays
  a recorded `ClaimedFaceEntry`". I read "alone" as "not beside a refused entry". The report's
  `_refuse_writes` skipped claimed faces too, so nobody weighed the case.
- **Fix I would make.** Pass the root inputs with their declared types. In the claimed and race
  arms, run `convert(declared, value)` before recording, and refuse `:unconvertible` on failure.
  Add one test: a claimed face given `"high"` is refused. The alternative is a spec sentence that
  a claimed face is judged by the roster alone.

**F2. Ruling 5's survivor rests on a false premise (a missing test).**

- **The premise.** The record says "No deterministic test reaches the race".
- **Evidence.** A test does reach it. Keep `sim.plane.harness` while a device holds a claim, call
  `detach!`, then call `_normalize` on the stale writer with the post-detach `claimedby`. That is
  exactly the state a racing call sees. `probes/r04_race_pin.jl` is the test as I would add it to
  `test_roster.jl`. It passes at the tip (2/2) and kills three mutants that survive the whole
  routed subset:
  - m10, the index rule. It throws "`a` is no root input face — the root's inputs are `a`, `b`",
    ruling 5's harm in its own message.
  - m11, the race arm made silent.
  - m12, the race arm made to refuse.
- **Fix.** Add r04's testset, and the accepted survivor disappears.

**F3. The race arm contradicts two spec sentences, not one the spec leaves out (a departure from
the record and a rule; it concerns the map bullet).**

- §11.8 (spec 9763–9767): the device task writes `OutOfClaimEntry`, and the harness task writes
  `ClaimedFaceEntry` into its cell.
- Appendix C's `OutOfClaimEntry` row (16713–16718): "A device's write raises it."
- The arm makes the harness writer record `OutOfClaimEntry`, which shows in its status.
- The bullet in `design/code_map.md` 297–300 calls the arm "which the spec does not state". That
  is imprecise. My judgment on the bullet is in section 5.

**F4. A companion still states the old rule (a docs nit).**

- `design/companions/inbound_periphery_walkthrough.md` 222–224: "The harness writer raises it
  too, for a face that names no root input at all."
- Lines 213–216 say that everything outside the surface "is rejected in `stage!`'s normalization
  … with a runtime warning".
- Neither 9d737d82 nor 850274ae touched these lines.

**F5. `stage!`'s docstring is imprecise on a refused call (a nit under docstring rule 23).**

- `src/sim.jl` 2641–2652. Paragraph 2 says "nothing of the call is staged". Paragraph 3 says a
  claimed face's "finding goes to the harness writer's diagnostic cell". Beside a refused entry
  that is false, since the spec says the call "stages nothing and records nothing".
- Fix: "…and nothing of the call is staged or recorded."
- If F1 were ruled the other way, the first sentence would need "to an unclaimed face".

**F6. No test pins "the rest of its batch stands" for a claimed face at staging (a missing
test).**

- Mutant m17 adds, after recording, `device === nothing && site === :staging &&
  !isempty(findings) && return nothing`. It survives the routed subset plus diagnostics,
  2840/2840.
- Every harness test stages its claimed face in a call of its own. Only the renormalization site
  mixes a claimed face with others.
- Fix: stage `"a" => 1.0, "b" => 2.0` in one call in "the harness surface is the unclaimed
  complement…".

**F7. code_map's `sim.jl` entry does not cite D-492 (a nit, partly predating the increment).**

- The `# Design:` comment above `stage!` now cites D-492. The entry's Spec line (code_map
  1414–1418) does not.
- D-192, cited in the same comment, is also absent, so the convention was already loose.

**Predating the increment.**

- P1. `Symbol(key)` on a key containing `\0` throws a bare `ArgumentError` (r01 section 4), not the
  collected `ArgumentInvalid` that ruling 8 implies. On the device path it would crash the device.
- P2. The bare `catch` around `convert` swallows any exception a user's `convert` throws.

## 3. The mutants (850274ae)

I wrote 17 mutants with one edit each (`mutants/make_mutants.py`) and ran each under the gate's
flags over `dataplane roster diagnostics`. The survivors ran again over the full routed subset
plus diagnostics.

| Mutant (rule reverted) | Red at |
|---|---|
| m01 unknown face not refused | test_dataplane.jl 78/80–81 (and 70), test_roster.jl 193–194 |
| m02 unconvertible recorded as EntryTypeMismatch | test_dataplane.jl 78, 81 |
| m03 survivors staged, then throw (whole call) | test_dataplane.jl 82, test_roster.jl 206 |
| m04 recordable findings written before the throw | test_roster.jl 205 |
| m05 vocabulary = harness surface | test_roster.jl 203 |
| m06 vocabulary = unclaimed root inputs | test_roster.jl 203 |
| m07 single refusal fail-fast carrier | test_roster.jl 193 (type), 200 |
| m08 device's unconvertible value refused | test_roster.jl 92–93, 112 |
| m09 device's out-of-claim face refused | test_roster.jl 92–93, 108, 132–144 |
| m10 index rule (ruling 5) | survives (2840/2840); killed by r04 |
| m11 race arm silent | survives; killed by r04 |
| m12 race arm refused | survives; killed by r04 |
| m13 claimed face refused (option E) | test_roster.jl 132–177 |
| m14 `reclaim!` omits `root_inputs` | test_roster.jl 209–216 |
| m15 `stage!` passes the surface as `root_inputs` | test_roster.jl 132–177 |
| m16 `related` = the value's type | test_dataplane.jl 81 |
| m17 claimed face drops the rest of a staging batch | survives (2840/2840): F6 |

The builders' `probes/mutants/summary.txt` agrees on the mutants we share. Ruling 5 is right that
the two rules differ only under a race. It is wrong that no deterministic test reaches the race
(F2).

## 4. Gate, examples, docs (850274ae)

- **Gate.** 11372 of 11372 in 11m14.7s by the suite's clock, exit 0. Julia 1.13.3 under the
  gate's flags, on a scratch copy (`logs/gate.log`).
- **Examples.** Longitudinal 340 of 340, exit 0 (`logs/examples.log`).
- **Docs.** The command is `julia --project=docs docs/make.jl`, from
  `.github/workflows/Documenter.yml`, after `Pkg.instantiate()`.
  - Documenter refuses a scratch copy that has no git repository: it wants a remote, then a HEAD
    commit. I made no commit. Instead I ran make.jl with one added line, `remotes = nothing`
    (`mutants/docs_make_review.jl`).
  - It exited 0 in 77 s. Doctests, cross-references and `checkdocs = :exports` were green. The
    only warnings concerned git and the skipped deployment (`logs/docs.log`).
  - `stage!`'s docstring renders in `api.html` with its glossary links resolved.

## 5. The two unruled readings, and the code_map bullet

- **The eager findings list: acceptable.**
  - On the device path, `_normalize` with two entries allocates 496 B at the base and 528 B at the
    tip, +32 B rather than 48. Time goes from 564 ns to 602 ns, the least of 7 runs of 200k at a
    load near 3.5 (`probes/r02_cost.out`).
  - Device staging already allocates about 500 B per call, and no allocation invariant covers it.
- **The `:unconvertible` message's two type spellings: acceptable, and no finding against the
  increment.**
  - Julia prints types qualified by module, so two types of one name in different modules print
    differently (`Main.R01.A.Mode` against `Main.R01.B.Mode`, r01 section 3).
  - They read alike only when a module is evaluated again in the session
    (`probes/r03_same_name.out`).
  - `ConditionResolution`'s message reads the same way, so any remedy belongs to both kinds.
- **The race-arm bullet (code_map 297–300).** It satisfies code_rules but not the map's header,
  and its first clause is inaccurate.
  - Its second sentence restates behaviour that the docstring and the comment at the site already
    carry.
  - "which the spec does not state" understates the departure from §11.8 and Appendix C (F3).
  - I would settle the arm in the spec, or record it as a `pending.md` deviation naming the spec
    shape it replaces.

## 6. Checked and found sound (850274ae)

- The code against §11.4, D-492, §11.3, §11.8, §13.2 and Appendices B, C and D, sentence by
  sentence, apart from F1 and F3.
- The naming rules of code_rules.md, and the section cited in each testset name.
- The docstring's shape and its citation sets, by docstring_rules.md.
- The callers of `_normalize`. There are three, and `reclaim!` cannot throw.
- Edges: a call before `init!`, an empty call, a `nothing` value, a duplicate face.
- The builders' probes p06, p08, p09 and p10 re-run on the tip (`probes/builders/*.tip.out`), all
  exit 0. p08's first run segfaulted under load and passed when run alone.
- The sweep for the old rule found only F4.
- RedstoneInspector.jl, read-only, has no `stage!` call outside `design/`.

## 7. Paths

- `notes_review.md` and `diff_code.patch`.
- Probes: `probes/r01_edges.jl|.out`, `r02_cost.jl|.out`, `r03_same_name.jl|.out`,
  `r04_race_pin.jl`, `r04_race_pin_tip.out`, and `probes/builders/`.
- Mutant and run scripts: `mutants/make_mutants.py`, `run_one.sh`, `run_rest.sh`,
  `docs_make_review.jl`.
- Logs in `logs/`: m01–m17, `*.r04.log`, `*.routed.log`, and the gate, examples and docs logs.
- The scratch copies are removed.

## The delta check: 977c054b, "Fix the staged write increment's review findings"

### Verdict

977c054b closes every finding as ruled: F1 through D-494, F2, F3 through the `pending.md` bullet,
F4, F5, F6 and F7. It opens nothing new that I can show. `_normalize`'s new control flow matches
§11.4 as amended and D-494 sentence by sentence. Every mutant I adapted to the new shape goes red,
the ruling-5 mutant included. My probes give the expected new behaviour.

### The delta against D-494 and §11.4 as they now read

- **"checks a value against its root input's type before it consults the roster."** The order is
  now face then value then roster. The value of a harness face off the surface is converted
  against `_port_type(layout.addr[("", face)])`, and only then is `claimed_by` read.
  - `Writer(layout, faces)` takes its types from the same `layout.addr[("", f)]`. The declared
    type is therefore the one the writer would hold, and the key exists for every face that
    passed the `layout.root_inputs` check.
- **"so it refuses such a value on a claimed face too."** r01 section 1 at 977c054b
  (`probes/r01_edges_977c054b.out`):
  ```
  count claimed, value "high": threw `stage!` writes root input `count`, which takes Int64, and the value is "high"::String, which does not convert — nothing of the call is staged (§11.4)
    ring: Tuple{Symbol, Symbol, Any}[]
  count claimed, value 2.5 beside gain => 1.0: threw … 2.5::Float64, which does not convert …; pending false
  ```
- **"A write to it of a value that converts stays a recorded `ClaimedFaceEntry`, and the rest of
  its batch stands."** The code records the entry and the test pins it (test_roster 230–236). The
  entry carries the value as written, as Appendix C's "the discarded value" reads. Mutant d06,
  which carries the converted value instead, is red at test_roster 233.
- **"A refused call stages nothing and records nothing."** The throw still precedes every
  `report_cell!` and `stage_batch!`.
- **D-494, "The attach's renormalization cannot meet the fault."** True, since its entries were
  converted when they were staged. `reclaim!` still needs `layout` for its claimed arm: d07 is red
  at test_roster 258–265.
- **The device arm.** It is the first test and the only one a device writer meets off its schema.
  It never reads `layout`, so the `layout = nothing` default is safe for devices: d08 is red at
  test_roster 92–144.
  - On the harness path, a caller that omitted `layout` would raise a `FieldError` on `nothing` at
    its first face off the surface. Both callers pass it. I note this as seen and file no finding.
- **Is `sim.model.exec.act.layout` the right layout in every state `stage!` is legal in?** Yes.
  - `Simulation.model` and `Model.exec` are both `const` (sim.jl 286, model.jl 100).
  - `DataPlane` is built from the same `model.exec.act.layout` (sim.jl 384).
  - `attach!` and `detach!` pass the same layout to `reclaim!`, which compiles the new harness
    writer from it.
  - The layout object is therefore the one every writer is compiled from: before `init!`, while
    stopped, during `:replay`, and after an error. r01 section 4 shows the call before `init!`.
- **The vocabulary.** It is built from `layout.root_inputs`, which build.jl 426 fills in
  `structure.root_inputs` order, the claimed faces included. The test pins `[:a, :b]` with `a`
  claimed.
- **The race arm.** It now records `OutOfClaimEntry` only once the value converts, and refuses an
  unconvertible value as D-494 implies.

### The findings

| Finding | Ruling | State at 977c054b | Evidence |
|---|---|---|---|
| F1 claimed face's value unchecked | D-494, code fix | closed | r01 section 1 above; new testset "the harness writer checks a value … before the roster (§11.4, D-494)", test_roster 210–237; d01 red at 216–217 |
| F2 race arm unpinned | accepted | closed | testset "a face a racing roster change released is recorded, never refused (§11.4, D-492)", test_roster 239–255, my r04 as written; d02/d04 red at 250, d03 at 253; adapted r04 2/2 |
| F3 race arm against §11.8 and App. C; map bullet | the pending bullet is the record, map bullet deleted, spec not amended | closed as ruled | `pending.md` "A staged call reads the claim index while a roster change rewrites it" now cites §11.3, §11.4, §11.8, Appendix C, says "where §11.8 and Appendix C give that kind to a device alone. This bullet is the arm's record."; the code_map bullet is gone; the test's comment names the bullet |
| F4 companion | accepted | closed | walkthrough 213–228 now says the harness refuses at its caller (D-492, D-494) and that a claimed face whose value converts is the recorded warning; `OutOfClaimEntry`'s bullet says the harness refuses a face that names no root input |
| F5 docstring | accepted | closed | `stage!`: "…nothing of the call is staged or recorded."; the claimed paragraph says "A write to it of a value that converts is discarded as `ClaimedFaceEntry` … The rest of the batch stands, unless another write refuses the call." Checked by docstring_rules 4, 20–25 and 32: the summary is unchanged, glossary links are kept, no § or D- in the docstring, and the `# Design:` comment adds D-494 |
| F6 claimed face, rest of call | accepted | closed | test_roster 177–182 now stages `"a" => 1.0, "b" => 2.0` in one call; d05 red at 182 (and 236, 252) |
| F7 sim.jl map citation | accepted | closed | the code_map `sim.jl` Spec line now ends "D-474, D-492, D-494"; D-192 is still absent, as before the increment |
| P1, P2, the two readings | left | unchanged | r01 section 4 at 977c054b still shows the bare `ArgumentError` for a `\0` key |

### Mutants at 977c054b

Each mutant is a scratch copy of 977c054b with one edit (`mutants/make_mutants_977c054b.py`),
run under the gate's flags over `dataplane roster diagnostics`.

| Mutant (rule reverted) | Red at |
|---|---|
| d01 no value check off the surface (F1; declared read as `Any`) | test_roster.jl 216–217 |
| d02 index rule (m10, ruling 5) | test_roster.jl 250 (and r04) |
| d03 race arm silent (m11) | test_roster.jl 253 (and r04) |
| d04 race arm refused (m12) | test_roster.jl 250 (and r04) |
| d05 claimed face drops the rest of a staging batch (m17) | test_roster.jl 182, 236, 252 |
| d06 `ClaimedFaceEntry` carries the converted value | test_roster.jl 233 |
| d07 `reclaim!` omits `layout` | test_roster.jl 258–265 |
| d08 device arm skipped | test_roster.jl 92–93, 108, 132–144 |

There are no survivors. The fixer's own five, in its folder, agree on the four we share.

### Anything new

- **Cost.** `probes/r05_harness_cost.out` measures the harness path through `stage!`, 850274ae
  against 977c054b, at load near 3.5:

  | Call | 850274ae | 977c054b |
  |---|---|---|
  | One on-surface entry | 304 B, 422 ns | 352 B, 411 ns |
  | A claimed face beside an on-surface one | 848 B, 636 ns | 912 B, 736 ns |

  The claimed path pays one more `convert` and a scan of `layout.root_inputs`, which is the price
  D-494 sets. It is no finding.
- **An artifact in r01, not a regression.** The adapted r01 section 5 reads 1264 B for the
  harness `_normalize`. That figure comes from the probe's global access in `g()`, and r05 replaces
  it.
- **Not re-run by me.** The coordinator was content with the fixer's gate (11385/11385) and its
  own `dataplane roster diagnostics` run (1271/1271), so I did not run the full gate. The mutant
  runs' totals (1270 + 1 and 1271) agree with 1271.

### Paths added this round

- `probes/r01_edges_977c054b.jl|.out`, `probes/r04_race_pin_977c054b.jl|.out` and
  `probes/r05_harness_cost.jl|.out`.
- `mutants/make_mutants_977c054b.py` and `mutants/run_one_977c054b.sh`.
- `logs/d01`–`d08*.log` and `logs/d02`–`d04*.r04.log`.
- The scratch copies `delta_tip/` and `prev_tip/` and `mutants/d0*/` are removed.
