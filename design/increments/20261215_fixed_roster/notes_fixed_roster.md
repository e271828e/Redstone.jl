# A run fixes its roster: the increment's record

The bullet is "A run fixes its roster" in `../../pending.md`. The prototype
is the implementation, so this file is the record and there is no brief. The
patch is `fixed_roster.patch`, against `a807a805`.

## Rulings

- The roster is fixed from a run's door to the next (D-522, 2026-12-14).
- A door alone writes the trace's schemas and compiles the drain thunks
  (D-524, 2026-12-15).
- A roster change drops a pending harness batch, and `ClaimedFaceEntry` loses
  its `site` (D-525, 2026-12-15).
- The trace is built with its whole schema list, not filled after. The user
  approved this step beyond D-524's minimum on 2026-12-15.

## The shape built

- `assert_configurable` admits `ROSTER_LEGAL`, `built` and `stopped`. Its
  refusal in `initialized` has a message of its own, which names
  `stop!(sim)` then `step!(sim)`, and `init!` or `restore!` after the change.
- `reclaim!` takes the plane and the layout. It rebuilds the index of claims
  and the harness writer under the lock of D-498, and nothing else.
- `_open_run!` takes the schemas a replay inherits, and joins the run's own
  set behind them with `vcat`. `replay!` therefore no longer copies the
  recording's list.
- `_compile_drains!` replaces `_install_writers!`. A writer's index is the
  inherited count plus its place in the drain's order.
- After a roster change in `stopped`, the entries left on the roster keep the
  closed run's thunks until the next door. Nothing can call them, since only a
  frame drains and a frame needs a door.

## Measurements

- The gate passed on the final text, 13459 assertions in 37 files.
- 38 call sites of the suite attached or detached in `initialized`, 5 of them
  after a step. The touched files gained 12 assertions net, 11 of them in
  `roster`, 4 in `diagnostics`, and `trace` lost 3.

## What the tests pin

`mutants.py` applies each mutant alone to a copy of the worktree. All ten
go red, the last two since the review's fixes.

| mutant | file that goes red |
|---|---|
| the guard admits `initialized` | `roster` |
| a thunk's index ignores the inherited schemas | `trace` |
| a replay drops the inherited schemas | `trace` |
| a replay grows the caller's recording in place | `trace` |
| a roster change appends to the closed run's trace | `trace` |
| a roster change carries the pending batch over | `roster` |
| `step!` clears the stop word | `roster` |
| the refusal in `initialized` has no message of its own | `diagnostics` |
| a door skips a thunk already compiled | `trace` |
| `replay!` under `restore = false` drops the inherited schemas | `trace` |

The sequence `checkpoint`, `stop!`, `step!`, `attach!`, `restore!` is a test of
`test_roster.jl`, bit-identical to the run without it.

## Bookkeeping

The landing commit takes `src/` and `test/`, and retires the bullet of
`pending.md`. The line in "Publication's garbage" that waits for this item is
updated with it. The inspector calls neither `attach!` nor `detach!`, and
`ClaimedFaceEntry` is in no descriptor, so no pin bump is owed.

## Out of scope

The log's one list of writer names, set at the door, belongs to
"Publication's garbage".

## The cold review's charter

Read the patch against D-522, D-524 and D-525, with an open mind on the shape.
Look for a path from a roster change to a drain with no door between, for a
thunk that outlives its run, and for a sentence of `docs/`, `src/` or the spec
that still lets a roster change inside a run. Empty is acceptable.

## The cold review

The review of `df7cd728` passed the gate and kept the shape. Its findings:

- Ctrl-C between the run's install and the thunks' compilation leaves stale
  thunks. It did harm before this increment too, and does more since. The user
  ruled on 2026-12-15 that it is not fixed here. It is weighed
  with an older cut of the same window, in one unordered item of `pending.md`.
- Two mutants survived the whole suite, the last two rows of the table. Each
  has a test now.
- Two sentences of the inbound walkthrough, a comment of `test_trace.jl` and
  `_open_run!`'s docstring were stale or wrong, and are corrected.
- `stop!` then `step!` is refused as `ArgumentInvalid` on the last frame the
  clock can carry, since `step!` checks its frame count first. It takes an
  origin near 2^50 at `Δt_frame = 1`, and it is accepted.

The gate passed with the fixes, 13462 assertions.

The reviewer checked `03fceff7` and found nothing against a push. The entry of
`pending.md` was corrected on its reading.
