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

- Nothing is built beyond the report's `probes/cure_harness_refusal.patch`
  and `probes/tests_red_today.patch`. No worktree is cut: the increment
  follows the classifier's, since both add a log entry and edit the spec,
  `../../code_map.md` and `../../rules/code_rules.md`.
- The report's option S, the account reset, is a loose fix of its own and
  no part of this increment.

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

## 3. Shape for the prototyper to weigh

- The report's patch adds `_refuse_writes` beside `_normalize`, and both
  look up each face and convert each value. Whether one pass can serve
  both is a question of shape and no ruling.
