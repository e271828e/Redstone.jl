# Notes: the base tick's sources

The increment that makes the code conform to D-484 and D-485: a deployment
takes `Δt_base` from the keyword or from the structure's anchors and never
from `Δt_frame`, `Δt_base = :derive` and `GridUtilization` retire, and a
schedule row's `Δt` becomes the float nearest its exact period. The item is
the first bullet of `../../pending.md`. This file holds the state reached,
the rulings the spec and the log do not carry, the coordinator's own
rulings while the user is away, the findings behind them, and the scratch.
When the prototype settles it takes the record sections of
`../../rules/brief_rules.md`'s template.

## 1. The state on 2026-11-28

- The docs are settled in two commits, local and not pushed: `3c61361e`
  for D-484 and the commit that carries this file for D-485.
- The code is not started. The prototype is launched from the session
  `redstone-jl-2c`, which coordinates, in the worktree of section 7.
- The user left on 2026-11-28 after ruling U1 to U4 and delegated the rest:
  "please work autonomously. Record any findings or decisions you consider
  relevant, I'll review them later." The coordinator's rulings are section
  4. Nothing is pushed while the user is away.
- The coordinator stood at about 240k tokens of context at the launch,
  against the stopping point of 450k.

## 2. The user's rulings

The spec and the log carry the design: §9.2, §13.9, D-484 and D-485. These
are the rulings they do not carry.

- **U1. The change lands before the inspector's release, which takes it in
  a third pin bump.** The descriptor's `dt_base` leaves the schema's
  `required` list, which breaks a reader, and the format changes freely
  only until that release (D-483). The user agreed to the third bump in the
  inspector's session, which amends its increment 11's ruling 6.
- **U2. The row's `Δt` fix folds into this increment, ahead of the binding
  change.** It was the first bullet of `pending.md`'s unordered list.
  Derivation changes the base tick of every anchored structure deployed
  with no keyword, and the row's float followed the base tick (finding F3).
  With the fix first, figures move once, in a commit of their own, and the
  binding change moves none of them.
- **U3. `GridUtilization` retires whole**, the kind included, and the
  deployment's warnings list stays. It is D-485.
- **U4. The refusal's reason stays `:unanchored`**, and `show` prints a
  deployment with no base tick as D-484's last bullet says. The user
  approved both with the drafts.

## 3. The order of the work

1. The docs, done.
2. The prototype, by one high-tier agent in the worktree. It builds the
   row's `Δt` fix first and saves its patch apart, then the rest.
3. The readings round. With the user away the coordinator rules, each
   ruling entering section 4 with its reason.
4. The record here, the patches beside it, and the landing on the real
   tree as two code commits, the row's `Δt` first.
5. One cold review over both commits, the fixes, the delta check.
6. The user's review of this file and the diff of the arc, then the push.
7. The hash to the inspector's session (section 5).

## 4. The coordinator's rulings

Taken by the coordinator. C1 was put to the user before leaving, with no
objection. The rest are for the user's review.

- **C1. A test that deploys an unanchored model passes `Δt_base` equal to
  the frame it had.** Its figures then hold, and the diff shows which
  deployments the required keyword reaches. A structure whose discrete
  components are all anchored, deployed with no keyword, takes the derived
  counts and its pins are re-pinned.
- **C2. The row's `Δt` takes no entry of its own.** D-454 already rules
  that the loop reads the `Float64` nearest an exact time, and §9.2 now
  applies it to the row in one sentence. The alternative, a new entry,
  would decide nothing D-454 does not.
- **C3. D-485 is an entry of its own, and D-484 is annotated.** D-484 was
  committed an hour earlier and not pushed, so rewriting its sixth bullet
  in place was possible. `log_rules.md` rule 1 annotates a settled entry,
  and the retirement has rejected alternatives of its own.
- **C4. The companions' three sentences on the old default changed in the
  docs commit `3c61361e`**, in `time_quantities.md` and
  `flight_case_studies.md`. Both stated the old rule as the spec's. The
  coordinator had first listed one of them under the code.
- **C5. `Δt_base = :derive` gets no refusal of its own after it retires.**
  A `Symbol` falls to the existing `:not_a_quantity`. No release ever
  carried the value.

## 5. The inspector

- The session `inspector-increment-11` coordinates the inspector's release.
  It holds the README's captures and the landing push for the third bump.
- It pins a commit of the core only once that commit is on GitHub master
  with the four workflows green: `CI`, `Coverage`, `Documenter` and
  `Examples`. The coordinator owes it the hash then.
- It has the spec and log locations of D-484 as of `3c61361e`. It does not
  yet know of D-485. Its fixture `timing_deployment` carries a
  `GridUtilization` warning, which `frontend/e2e/drawer.spec.ts` and
  `frontend/src/lib/diagnostics.test.ts` read, so the bump drops those two
  checks or points them at a build warning.
- What the bump absorbs, as that session confirmed against its tree:
  `scripts/fixtures.jl` passes `Δt_base = :derive` for `timing_deployment`;
  `approach_deployment` deploys an unanchored model with no keyword;
  `closed_loop_deployment`'s `dt_base` moves from `1//100` to `1//50` and
  its counts halve; `frontend/src/lib/timing.ts` reads `dt_base`
  unconditionally. `library_deployment` and `events_deployment` pass no
  keyword and are unchecked for unanchored components.
- The page needs a ruling of its own on what the timing tab, the frames
  table and the chart show with no base tick. The coordinator advised it to
  key "no grid to draw" on empty `rows`, not on a missing `dt_base`, since
  a deployment can carry a base tick that nothing reads.

## 6. Findings

Each from a probe under `probes/`, run on the real tree at `08c38aa1`'s
code, before any of this increment's code.

- **F1. `Δt_frame` as the meaning of silence refuses a sound deployment.**
  The README's loop, anchored at `1//50`, deploys at a frame of `1//1000`
  and is refused with `:anchor_period` at a frame of `1//10`. Under
  `:derive` it binds at `1//50` (`p01_silence_and_derive`).
- **F2. A `Relative` child under an anchored scope is anchored.** Two
  controllers at `Relative(1)` and `Relative(5, 2)` inside a scope anchored
  at `1//200` carry anchor 1, and derivation binds `1//200` with the rows
  `(1, 0)` and `(5, 2)` (`p01_silence_and_derive`).
- **F3. The row's `Δt` follows the base tick.** Two anchors at `3//10`
  under a frame of `1//10` read `0.30000000000000004` with the base tick at
  the frame and `0.3` derived (`p02_advisory_and_row_float`).
- **F4. `GridUtilization` fires on ordinary anchored models.** Anchors at
  50 Hz and 30 Hz derive `1//150` and warn at 3×. Two anchors at 50 Hz, one
  offset by half a period, derive `1//100` and warn at 2×
  (`p02_advisory_and_row_float`).
- **F5. The loop never reads the `Deployment`'s `Δt_base`.** Its readers
  are `_lattice`, `==`, `hash`, the descriptor's writer and `show`, by a
  grep of `src/` at `08c38aa1`. `_lattice` already ignores the base tick
  when the schedule has no rows.
- **F6. `GridUtilization` is the deployment's only warning.** The
  constructor's `raised` list has one `push!`, by a grep of
  `src/deployment.jl` at `08c38aa1`.
- **F7. Not measured: how many test deployments the required keyword
  reaches.** About 970 of the suite's call sites pass `Δt_frame` with no
  `Δt_base` on the same line, by a grep. The prototype counts the ones that
  deploy an unanchored model.

## 7. The scratch

- The worktree is
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/base_tick`, detached at
  the commit that carries this file, with the prototyper's notes
  `base_tick_notes.md` and its probes `base_tick_probes/` beside it.
- The coordinator's two probes are `probes/` here, each with its output.
  Its copies in the session's scratch directory are disposable.
