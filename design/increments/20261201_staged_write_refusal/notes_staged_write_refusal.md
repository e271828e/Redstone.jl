# Notes: a staged write that cannot apply

The increment that makes the harness writer refuse, at its caller, a write
no run of the build could apply: a face that names no root input, and a
value that does not convert to its root input's type. The item was the
bullet "A staged write that cannot apply" of `../../pending.md`, retired
at the close. The
finding, the reach and the options are
`../../reports/20261201_staged_write_dropped/report.md`, and the user
accepted its option D on 2026-12-01, which amends D-200 and D-105. This
file holds the rulings with their reasons and the state reached. It is
the increment's record.

## 1. The state on 2026-12-02

- The amendment landed as `9d737d82`: §11.3, §11.4, §11.8, §13.2,
  Appendices B, C and D, D-492, the annotations on D-200, D-105, D-104
  and D-044, and `../../pending.md`. The user approved its wording.
- The code landed as `850274ae`, the patch of section 7 applied to
  `fdcb7244`. A high-tier agent built it in
  `../Redstone.jl-worktrees/staged_write_refusal`, cut at `c2fefa78`,
  where its gate passed 11348 of 11348. A second one moved it to
  `9d3ddd7c`, master's tip with the classifier's review fixes, and took
  every figure again there, section 9. The gate passed 11372 of 11372
  there and again on the real tree, and the examples 340 of 340.
- The cold review is done, section 10. D-494 rules its one design
  finding and landed as `2e35d2e2`. Its fixes landed as `977c054b`,
  where the gate passes 11385 of 11385, and the reviewer's check of that
  delta is clean.
- This file is the increment's record, and no brief was written. The
  patch and the probes sit beside it, section 7, with the review's and
  the fix's records in `review/` and `fix/`.
- The user pushed master on 2026-12-02, `e91a9278..75aa0c9f`, which
  carries the increment up to `7ec9ebb5`.
- Open: the scratch is cleared, section 10.
- The report's option S, the account reset, landed on its own as
  `60d27148`.

## 2. The user's rulings

Each is the user's, made in conversation on 2026-12-01, with the reason
given at the time.

1. **One bad entry refuses the whole call.** The throw carries every bad
   entry of the call, and no entry of the call is staged or recorded, the
   ones that would have stood included. The alternative staged the
   surviving entries and then threw. Reasons: the entries of one call are
   one batch and reach the model at one frame top, so half a batch is a
   scenario nobody wrote, and a paced run driven from the REPL would fly
   it; a condition with one bad leaf is refused whole before any write,
   and the cure's premise is one fate for one mistake on both paths; a
   caller that catches the error knows that nothing changed; and §13.1
   already makes the call the unit a check collects over. The costs
   accepted: a claimed face keeps its recorded `ClaimedFaceEntry` with the
   rest of its batch standing, so one harness call can meet two fates, a
   refusal for what no roster could apply and a discard for what this
   session's roster overrides; each value converts twice on the harness
   path; and a script that counts on the discard needs a guard.
2. **The refusal is an `ArgumentInvalid`** with `call = :stage!`. The
   alternatives were `ConditionResolution`, a new kind and a plain Julia
   exception. Reasons: the kind is the one for a refused argument and its
   payload already fits, `argument` the face, `vocabulary` the root's
   inputs, `related` the declared type; a `TableBinding` already collects
   it over its entries; and `live!` already refuses with it a call that
   would silently do nothing. `ConditionResolution` lost because the two
   paths share the checks and not the machinery, and §14 owns that kind's
   readers. A new kind lost because it costs an Appendix C row for one
   raiser.
3. **The reason for a face that names no root input is
   `:unknown_root_input`**, the name `ReadResolution` uses for the same
   fact at the root, in place of the prototype's `:no_root_input`. The
   other reason stays `:unconvertible`, the condition's own. The
   coordinator proposed this inside ruling 2 and the user agreed to the
   whole.

4. **One pass.** `_normalize` decides each entry once, and for the
   harness writer throws what it collected before it records or stages
   anything. The report's `_refuse_writes` beside `_normalize` was a
   second site that looked up each face and converted each value again.
   The prototyper's reading on the shape the coordinator asked it to
   weigh, ratified.
5. **A face is judged against the build's root inputs, never against the
   roster's claims.** The report's patch asked the claim index. Under a
   roster change racing the call the index is briefly empty for a face
   that is a root input: over 200,000 calls against a device attaching
   and detaching, the index rule would have refused 10,000 to 13,000
   valid writes and the build rule none, probe `p07_concurrent_attach.jl`.
   No deterministic test reaches the race, so the mutant that restores
   the index rule survives, an accepted survivor. A face that such a race
   releases keeps the fate it had, a recorded `OutOfClaimEntry` with no
   incumbent.
6. **The vocabulary is every root input, the claimed ones included**, in
   the structure's order. The harness writer's surface is empty under a
   greedy claimant.
7. **The harness writer refuses whichever task calls it.** A device task
   that calls `stage!(sim, …)` with a bad entry now ends as a
   `DeviceCrash`, where the harness cell recorded it. A device stages
   through its handle, where every finding is recorded. A task-aware path
   would be speculative.
8. **A key that is not a name is refused as `:unknown_root_input`**, under
   the symbol it coerces to. A reason of its own would cost one more arm.
9. **A single refusal travels in the collected carrier**, as §13.2 orders
   for a check that collects.

The prototyper took two more readings the user did not need to rule: the
findings list is made eagerly, 48 B per call on a device's staging too,
and the `:unconvertible` message prints the declared type and the value's
as `ConditionResolution`'s does. The cold review weighs both.

Three more are the user's, made on 2026-12-02 on the cold review's
findings.

10. **The harness writer checks a value before it consults the roster**,
    D-494. The code decided a claimed face's fate before it looked at the
    value, so one faulty line was refused headless, recorded while a
    front end claimed the face, and refused again once it detached. The
    alternative judged a claimed face by the roster alone. Reason: a
    value of the wrong type is a fact of the build under any roster,
    D-492's own argument.
11. **The race arm's record is the pending bullet "A staged call reads
    the claim index while a roster change rewrites it"**, and the bullet
    of `design/code_map.md` goes. The arm departs from §11.8 and from
    Appendix C's `OutOfClaimEntry` row, which give that kind to a device
    alone. The coordinator proposed an entry in the Deviations list. The
    user's reason: the arm is the by-product of the defect that bullet
    files, the user takes the item soon, and its fix decides the arm's
    fate.
12. **The race arm takes a deterministic pin**, and ruling 5's survivor
    goes. The review reached the arm with no race: it keeps the harness
    writer from before a `detach!` and calls `_normalize` with the index
    from after. Ruling 5's position stands, and its premise that no
    deterministic test reaches the race does not. A lock on the read
    would delete the pin with the arm.

## 3. Outside the increment

- A roster change rewrites the claim index in place while a `stage!` on
  another task reads it, the bullet "A staged call reads the claim index
  while a roster change rewrites it" of `../../pending.md`.
- The status on the simulation's display, the report's option B, a bullet
  of its own in `../../pending.md`.

## 4. The shape built

The patch at `9d3ddd7c`: 9 files, 147 lines added and 74 removed. This is
the shape `850274ae` landed. The review's fixes changed two points of
it, section 10: `_normalize` takes the activation's layout in place of
`root_inputs`, and the map's bullet for the race arm is gone.

- `src/dataplane.jl`. `_normalize` decides each entry's fate once and
  collects the findings. For the harness writer it throws the
  `ArgumentInvalid`s collected over the call before it records or stages
  anything; for a device it records every finding. Its out-of-surface arm
  reads: a device's entry is `OutOfClaimEntry`; a harness face that is no
  root input is refused as `:unknown_root_input`; a claimed face is
  `ClaimedFaceEntry`; and a face that a roster change racing the call
  released is `OutOfClaimEntry` with no incumbent, as before. It takes a
  new keyword `root_inputs`. No `_refuse_writes` exists.
- `src/sim.jl`. `stage!(sim, …)` passes the structure's root inputs, and
  its docstring and design comment state the refusal. The comment cites
  D-492.
- `src/roster.jl`. `reclaim!` passes the root inputs, built once per
  attach.
- `src/diagnostics.jl`. Two message arms of `ArgumentInvalid`, `:stage!`
  in the call's comment, `related` also holding the declared type, and
  `EntryTypeMismatch`'s docstring no longer saying "for every writer".
- `test/test_dataplane.jl`, `test/test_roster.jl`,
  `test/test_diagnostics.jl`: the testsets of section 6.
- `design/code_map.md`. The entries of `src/dataplane.jl` and
  `src/diagnostics.jl` name the refusals and cite D-492, and the first
  takes a bullet for the race arm of `_normalize`, which the spec does
  not state.
- `design/rules/code_rules.md`, the test caveat on `stage!`, which now
  says that a misspelled face is refused at the caller and a claimed
  face is discarded into the cell.

## 5. Measurements

Taken at `9d3ddd7c` on Julia 1.13.3, the floor, under the gate's flags.
The figures at `c2fefa78` are in `probes/notes_prototype.md`.

- Red before the cure, the three test files' hunks on the tip's source:
  `dataplane roster` 115 passed, 2 failed, 2 errored, in the two refusal
  testsets, one of each file.
- The gate: 11372 of 11372 in 11 min 12 s by the suite's clock, the
  baseline 11357 plus 15. It ran before the citation entered the comment
  above `stage!`, after which `dataplane roster` passed 127 of 127.
- The examples' runner: Longitudinal 340 of 340, the baseline.
- A two-entry `stage!`, least of 7 runs of 200,000 calls, two rounds at
  a load average near 3.5, probe `p11_cost`: 699 to 797 ns and 704 B at
  the base, 983 to 1063 ns and 864 B under the report's patch, 769 to
  784 ns and 752 B under the cure. The cure's time lies inside the
  base's spread, and its 48 B are the findings list.
- The race, probe `p07_concurrent_attach` at `-t 4`, three runs: over
  200,000 calls against a device attaching and detaching, 7,756 to 8,170
  roster changes, the cure refuses none, and 14,790 to 15,359 calls per
  run land off both the call's surface and the claim index. Ruling 5's
  10,000 to 13,000 are the runs at `c2fefa78`, beside fewer roster
  changes.

## 6. What the tests pin, by property

Mutants ran on scratch copies of the worktree at `9d3ddd7c`, under the
gate's flags over `dataplane roster diagnostics`:
`probes/mutants/make_mutants.py` and `run_mutants.sh`, with the verdicts
and the red lines in `summary.txt`. The scripts name the scratch paths
they ran in. Each verdict and each red line is unchanged from
`c2fefa78`.

- The rendering row and exact text of `:unknown_root_input`,
  `test_diagnostics.jl`. The arm removed: red.
- The rendering row and exact text of `:unconvertible`,
  `test_diagnostics.jl`. The arm removed: red.
- "a claimed face beside a refused one is neither staged nor recorded
  (§11.4)", `test_roster.jl`, new. Findings recorded before the throw:
  red on the empty cell. The harness surface as the vocabulary: red on
  `[:a, :b]` with `a` claimed. A fail-fast carrier for one refusal: red
  on the carrier's type.
- "the harness writer refuses at its caller a write no run of the build
  could apply (§11.4)", `test_dataplane.jl`, the report's. The survivors
  staged before the throw: red on the empty staging cell, here and in
  `test_roster.jl`.
- The device's unconvertible value recorded as `EntryTypeMismatch`,
  `test_roster.jl`. The device path refusing too: red.
- "Names no root input" judged against the structure and not the claim
  index had no pin in `850274ae`, and its mutant survived, as ruling 5
  accepted. The fix commit pins it, ruling 12 and section 10.

## 7. Probes the record keeps

In `probes/` here: `probe_common.jl`; `p06_vocabulary_rostered`,
`p07_concurrent_attach` with its `_base.out`, `p08_replay`,
`p09_after_last_frame`, `p10_keys_and_mixed` and `p11_cost`, each `.jl`
with its `.out`; the `mutants/` scripts with `summary.txt`; and
`notes_prototype.md`, whose section M7 is the move to the tip. A plain
`.out` is the run at `c2fefa78`. `p07_concurrent_attach` and `p11_cost`
ran again at `9d3ddd7c`, and each has a `_tip.out` with the machine's
load in a `_tip.load`. The patch is `staged_write_refusal_tip.patch`
beside this file, the worktree's `git diff` at `9d3ddd7c`.

What the probes showed beyond the pins: under `:replay` a call with a bad
entry is refused and a valid batch is still discarded as
`ReplayDiscardedStaging`; a bad write after the run has ended is refused
where the next run's status showed it; and no `stage!` call in `docs/`,
`examples/` or RedstoneInspector.jl counts on the discard.

## 8. The cold review's charter

An independent high-tier agent reviews the code commit with an open mind,
and an empty review is acceptable.

- The gate on the Julia floor and the examples' runner.
- Each rule reverted alone on a scratch copy: the refusal of each fault,
  the whole call refused, nothing recorded, the vocabulary, the carrier,
  the device path left recording.
- The code against §11.4 as amended and D-492, sentence by sentence, in
  both directions, and against `../../rules/code_rules.md` and
  `../../rules/docstring_rules.md` for `stage!`'s docstring.
- The two readings no ruling covers: the findings list made eagerly, 48 B
  per call on a device's staging too, and the `:unconvertible` message's
  spelling of two types of one name.
- The bullet of `design/code_map.md` that records the race arm of
  `_normalize`, which the spec does not state. The map's header sends
  how a construct behaves to its docstring, and `code_rules.md` puts a
  construct the spec does not state in a map entry. Whether the bullet
  satisfies both.
- Every remaining statement of the old rule in `src/`, `test/`, `docs/`,
  `examples/` and the companions.
- The docs build, which the prototyper did not run.

## 9. The move to the tip, 2026-12-02

The first coordinating session handed the increment on at its context
stop on 2026-12-01, with the classifier's increment in its review fixes.
A second session took it from this file. An agent answers only the
session that launched it, so a fresh high-tier agent moved the prototype.

- The patch of `c2fefa78` applied to `9d3ddd7c` with no merge, its
  changed lines identical. Master's hunks in `src/diagnostics.jl` and
  `test/test_diagnostics.jl` lie elsewhere.
- Three edits beyond the carried patch, none to behavior: D-492 cited
  in the two entries of `design/code_map.md` and in the design comment
  above `stage!`, the race arm's bullet in the map, and one paragraph of
  `_normalize`'s docstring refilled to the file's width. The coordinator
  asked for the comment's citation, since the comment now states that
  decision's rule and no rule orders it either way.
  `ArgumentInvalid`'s citation list keeps §11.4 alone.
- The battery passed in the worktree, and every figure of sections 5
  and 6 was taken there.
- Seen and left: line 399 of `src/dataplane.jl`, in `_normalize`'s
  docstring, is 82 characters wide on master too.
- What followed is section 10.

## 10. The cold review and its fixes, 2026-12-02

An independent high-tier agent reviewed `850274ae` by section 8's
charter. Its report is `review/report_review.md`, with its probes, its
mutant scripts and its notes beside it.

- The verdict: the code does what §11.4 and D-492 ask on every path the
  suite reaches. Its gate passed 11372 of 11372 on a scratch copy, the
  examples 340 of 340, and the docs build, which nobody had run, with
  `stage!`'s links resolved.
- Seven findings. A harness write to a claimed face was never checked
  for convertibility, ruling 10 and D-494. The race arm was reachable
  with no race and had no pin, ruling 12. The arm departs from §11.8
  and Appendix C, where the map said the spec did not state it, ruling
  11. A companion stated the old rule. `stage!`'s docstring said
  "staged" where the spec says "stages nothing and records nothing". No
  test staged a claimed face beside one that stands. The `sim.jl` entry
  of the map did not cite D-492.
- Its mutants at `850274ae`, 17 of its own: 13 red, and four survivors,
  the index rule, the race arm dropped, the race arm refused, and a
  claimed face that drops the rest of its batch.
- The two readings no ruling covered, both left. The eager findings
  list costs 32 B and 6% on a device's two-entry staging, against about
  500 B the path allocates already. The `:unconvertible` message prints
  module-qualified types, which read alike only when one module is
  evaluated twice in a session, and `ConditionResolution` prints the
  same way.

The fixes, by a fresh high-tier agent in the worktree at `2e35d2e2`,
landed as `977c054b`. Its patch, notes and mutant scripts are in `fix/`.

- `src/dataplane.jl`. `_normalize` takes the activation's `layout` in
  place of `root_inputs`, the source the writers' types come from. For
  the harness writer a face off the surface is first judged against the
  layout's root inputs, then its value is converted to the declared
  type, and only then is the roster read. A value that converts goes on
  to `ClaimedFaceEntry` or to the race arm, carried as written. The
  device's arm is unchanged.
- `src/sim.jl` and `src/roster.jl` pass the layout. `stage!`'s docstring
  says "staged or recorded", and its design comment cites D-494.
- `test/test_roster.jl`. A testset for D-494, the race arm's pin, and a
  claimed face staged beside one that stands.
- `design/code_map.md` loses the race arm's bullet and cites D-494, and
  its `sim.jl` entry cites D-492 and D-494.
  `design/companions/inbound_periphery_walkthrough.md` states the
  refusal. The test caveat of `design/rules/code_rules.md` says a
  claimed face is discarded "its value converting", since the old
  wording had become untrue.
- Red first, the new tests on the unfixed source: `roster` 79 passed, 1
  failed, 2 errored. The gate in the worktree: 11385 of 11385, the 11372
  plus 11 in the D-494 testset and 2 in the pin. The examples: 340 of
  340. On the real tree at `977c054b`, `dataplane roster diagnostics`
  passed 1271 of 1271.
- The reviewer checked the delta, resumed with its context intact, and
  found every finding closed and nothing new. Its eight mutants of the
  new shape are all red, the four old survivors among them.
- The harness path's cost, the reviewer's probe `r05_harness_cost`: one
  entry on the surface, 304 B and 422 ns before the fix, 352 B and 411 ns
  after. A claimed face beside one on the surface, 848 B and 636 ns
  before, 912 B and 736 ns after, the conversion D-494 asks for.

Seen and left, none of it the increment's:

- A key that holds a NUL character throws a bare `ArgumentError` from
  `Symbol(key)`, on the device's path too.
- The `catch` around `convert` takes any exception a user's `convert`
  method throws.
- The `sim.jl` entry of the map does not cite D-192, which the comment
  above `stage!` cites.
- The `ClaimedFaceEntry` bullet of the walkthrough does not say that the
  value converts.
- A harness caller of `_normalize` that left `layout` out would fail at
  its first face off the surface. Both callers pass it.
- Line 399 of `src/dataplane.jl` is 82 characters wide.

The bullet of `../../pending.md` retired with the commit that brings
this file to this state. The race arm's record is the pending bullet "A
staged call reads the claim index while a roster change rewrites it",
which also files the window and a write lost into a staging cell that
`reclaim!` has taken.

The user pushed master on 2026-12-02, `e91a9278..75aa0c9f`. The push
carries this increment up to `7ec9ebb5`, and above it the four commits
of the increment that drops the cycle classification, D-493.

Open: the scratch is cleared, all of it under
`../Redstone.jl-worktrees/`: the worktrees `staged_write_refusal` and
`staged_write_refusal_docs`, and the folders
`staged_write_refusal_probes`, `staged_write_refusal_review` and
`staged_write_refusal_fix`. Nothing there is uncommitted work. The first
worktree's diff is the fix's patch, the second's is the amendment as
`9d737d82` landed it, and the folders hold logs beside files that
`probes/`, `review/` and `fix/` here keep. The six
`drop_cycle_classification*` entries beside them are the other
increment's and stay.
