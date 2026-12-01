# Notes: a staged write that cannot apply

The increment that makes the harness writer refuse, at its caller, a write
no run of the build could apply: a face that names no root input, and a
value that does not convert to its root input's type. The item is the
bullet "A staged write that cannot apply" of `../../pending.md`. The
finding, the reach and the options are
`../../reports/20261201_staged_write_dropped/report.md`, and the user
accepted its option D on 2026-12-01, which amends D-200 and D-105. This
file holds the rulings with their reasons and the state reached. When the
prototype settles it becomes the increment's record.

## 1. The state on 2026-12-01

- The amendment lands with the commit that brings this file to this
  state: §11.3, §11.4, §11.8, §13.2, Appendices B, C and D, D-492, the
  annotations on D-200, D-105, D-104 and D-044, and `../../pending.md`.
  The user approved its wording.
- The code is prototyped and not landed. A high-tier agent built it in
  `../Redstone.jl-worktrees/staged_write_refusal`, cut at `c2fefa78`,
  with its probes, mutants and notes in
  `../Redstone.jl-worktrees/staged_write_refusal_probes/`. Its gate passed
  11348 of 11348 there, 15 over the baseline, and the examples 340 of
  340. Its patch is `staged_write_refusal_tip.patch` in that folder.
- The prototype moves to master's tip once the classifier's review fixes
  land, since both touch `src/diagnostics.jl` and
  `test/test_diagnostics.jl`. Then the record's sections enter this file
  with the patch and the probes, the code lands, and the cold review
  follows.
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

## 3. Outside the increment

- A roster change rewrites the claim index in place while a `stage!` on
  another task reads it, the bullet "A staged call reads the claim index
  while a roster change rewrites it" of `../../pending.md`.
- The status on the simulation's display, the report's option B, a bullet
  of its own in `../../pending.md`.

## 4. The shape built

From the prototyper's report, at `c2fefa78`: 9 files, 139 lines added and
71 removed.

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
  its docstring and design comment state the refusal.
- `src/roster.jl`. `reclaim!` passes the root inputs, built once per
  attach.
- `src/diagnostics.jl`. Two message arms of `ArgumentInvalid`, `:stage!`
  in the call's comment, `related` also holding the declared type, and
  `EntryTypeMismatch`'s docstring no longer saying "for every writer".
- `test/test_dataplane.jl`, `test/test_roster.jl`,
  `test/test_diagnostics.jl`: the testsets of section 6.
- `design/code_map.md`, the entries of `src/dataplane.jl` and
  `src/diagnostics.jl`, and `design/rules/code_rules.md`, the test caveat
  on `stage!`, which now says that a misspelled face is refused at the
  caller and a claimed face is discarded into the cell.

## 5. Measurements

The prototyper's, at `c2fefa78` under the gate's flags, to be taken again
at the tip the code lands on.

- Red before the cure: `dataplane roster` 115 passed, 1 failed, 1
  errored, all in the refusal testset.
- The gate: 11348 of 11348 in 12 min 5 s, the baseline 11333 plus 15. It
  ran before two docstring-only edits, after which
  `dataplane roster diagnostics` passed 1258 of 1258.
- The examples' runner: Longitudinal 340 of 340, the baseline.
- A two-entry `stage!`, least of 7 runs of 200,000 calls on a loaded
  machine, probe `p11_cost`: 749 to 794 ns and 704 B at the base, 1016 to
  1149 ns and 864 B under the report's patch, 840 to 945 ns and 752 B
  under the cure.
- The race, probe `p07_concurrent_attach` at `-t 4`: over 200,000 calls
  against a device attaching and detaching, the cure refuses none, and
  10,000 to 13,000 calls per run land off both the call's surface and the
  claim index.

## 6. What the tests pin, by property

Mutants ran on scratch copies, `mutants/make_mutants.py` and
`run_mutants.sh` in the prototyper's probes folder, with `summary.txt`.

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
- No pin: "names no root input" judged against the structure and not the
  claim index. The mutant survives, the two rules differing only under a
  roster change racing the call. Ruling 5 accepts it.

## 7. Probes the record keeps

In `../Redstone.jl-worktrees/staged_write_refusal_probes/`, to be copied
to `probes/` here with the record's commit: `probe_common.jl`;
`p06_vocabulary_rostered`, `p07_concurrent_attach` with its `_base.out`,
`p08_replay`, `p09_after_last_frame`, `p10_keys_and_mixed` and `p11_cost`,
each `.jl` with its `.out`; the `mutants/` scripts with `summary.txt`;
`notes_prototype.md`; and `staged_write_refusal_tip.patch`.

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
- Whether `design/code_map.md` records the race arm of `_normalize`,
  which the spec does not state.
- Every remaining statement of the old rule in `src/`, `test/`, `docs/`,
  `examples/` and the companions.
- The docs build, which the prototyper did not run.

## 9. Handover, 2026-12-01

The coordinating session hands this increment on here, near its context
stop, with the classifier's increment still in its review fixes. An agent
answers only the session that launched it, so the successor cannot
resume the prototyper.

- Landed: the amendment and D-492, with this file's rulings 1 to 9.
- Not landed: the code. The patch applies to `c2fefa78`. Master has since
  taken `3a6d95ac` and will take the commit "Fix the classifier
  increment's review findings", which touches `src/diagnostics.jl` and
  `test/test_diagnostics.jl` in other hunks. The increment lands after
  that commit.
- Open, in order: a fresh high-tier agent moves the worktree
  `../Redstone.jl-worktrees/staged_write_refusal` to master's tip, cites
  D-492 in the two `code_map.md` entries, checks that the `dataplane.jl`
  entry names the race arm, reruns the gate and the examples' runner, and
  rewrites the patch; the coordinator brings sections 4 to 6 to the new
  figures, copies the patch and the probes here and commits the record;
  shows it to the user; applies the patch and commits; launches the cold
  review of section 8; a fixer lands its findings; the reviewer checks
  the delta; the user diff-verifies and asks for the push; the scratch is
  cleared: the worktrees `staged_write_refusal` and
  `staged_write_refusal_docs` and the folder
  `staged_write_refusal_probes`, all under `../Redstone.jl-worktrees/`.
- The bullet of `../../pending.md` retires after the review's fixes.
