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
