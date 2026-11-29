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
  for D-484 and `cb47c437` for D-485.
- The prototype is settled after one round of rulings (section 9). It is
  the implementation, so this file is the increment's record and no brief
  is written. The patches beside this file are
  `prototype_row_period.patch`, the worktree's commit `92aad7bf` against
  `cb47c437`, 3 files, +23 −6, and `prototype_base_tick_sources.patch`,
  the worktree's diff against `92aad7bf`, 33 files, +574 −529.
- The prototyper's gates, in the worktree on Julia 1.13: the core's gate
  reads 11079 of 11079 at `cb47c437`, 11081 after the first patch and
  11093 after the second; the examples read 215 of 215; the docs build
  exits 0.
- The coordinator checked only that each patch equals the worktree's diff
  and that the first applies to the real tree. Every gate and figure is
  the prototyper's. No mutant has been run.
- The prototyper ended at 351k tokens of its 450k stop. It answers only
  the session `redstone-jl-2c`, which coordinates.
- Landed since, all local and none pushed: the record as `3a973add`, the
  row's `Δt` as `854c98d1` and the rest as `7137d984`. The coordinator ran
  the routed runners on the real tree: `discrete show` after the first,
  539 of 539, and `discrete diagnostics show descriptor build` after the
  second, 3086 of 3086. The full gate on the landed commits is the cold
  reviewer's.
- The cold review, its fixes as `f1176882` and its delta check are
  section 15. The gate at `f1176882` reads 11095 of 11095 by the fixer's
  run on the real tree. The coordinator ran the examples there, 215 of
  215, and the docs build, which exits 0.
- What is left is the user's: the review of this record and of sections 4,
  9 and 15, the diff of the arc from `08c38aa1` to the tip, the push, the
  hash to the inspector's session (section 5), and then the scratch of
  section 7.
- The user left on 2026-11-28 after ruling U1 to U4 and delegated the rest:
  "please work autonomously. Record any findings or decisions you consider
  relevant, I'll review them later." The coordinator's rulings are section
  4. Nothing is pushed while the user is away.
- The coordinator stood at about 240k tokens of context at the launch,
  against the stopping point of 450k.
- On 2026-11-29 a closing session of the coordinator fixed the review's F4
  as `51ff7d98`, local and not pushed, with D-486. Section 16 holds it. The
  gate there reads 11099 of 11099. What is left is still the user's, as two
  bullets above, with `51ff7d98` now inside the arc.
- Closed on 2026-11-29. The arc is pushed as `08c38aa1..ecae8cb9`, the four
  workflows are green on `ecae8cb9`, the inspector's session has the hash,
  the bullet is retired and the scratch is gone. Section 16 ends with the
  close.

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
- It has the spec and log locations of D-484 as of `3c61361e` and of D-485
  as of `cb47c437`, the second sent after the prototype's launch. Its
  fixture `timing_deployment` carries a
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

## 8. The shape built

The patches are the reference. Per file:

- **`src/deployment.jl`, first patch.** A row's `Δt` is
  `_nearest(Int128(D) * numerator(Δt_r), Int128(denominator(Δt_r)))`.
  `_nearest` is `store.jl`'s helper for the float nearest an exact
  quotient (D-458), so no mechanism is added. Both factors fit `Int`, so
  the product fits `Int128`.
- **`src/deployment.jl`, second patch.** `bind_schedule`'s branch on
  `Δt_base` never reads `Δt_frame`. A given value passes `_exact` and
  `_positive_finite` as before. Absent with an unanchored discrete
  component, it pushes `:unanchored` with the paths and the grid. Absent
  otherwise, it takes `grid.admissible`, which is `gcd(pool)` or `nothing`
  for an empty pool. The branch's failure is read off the growth of the
  diagnostics list, as the anchor loop's is. Gone: the `:derive` arm,
  `:no_constraint`, the `grid` and `derived` fields of the returned tuple,
  the `@info` line, the `GridUtilization` block, and the constructor's
  local `raised` list with its logging loop. `Deployment.Δt_base` is a
  `Union{Nothing,Rational{Int}}` and `_lattice` takes it. `==` and `hash`
  are unchanged.
- **`src/diagnostics.jl`.** `GridUtilization` goes whole, and the
  `:no_constraint` arm. The `:unanchored` message says that the deployment
  needs the base tick, names the components, and gives the two repairs:
  pass `Δt_base = …`, or anchor the scope with `Absolute`. The grid block
  follows.
- **`src/show.jl`.** The parameter line omits `Δt_base` where none is
  bound. The `A₀` row then prints `Δt_base` symbolic, and
  `_seconds_label(::Int, ::Nothing)` gives the dash under `Δt` and `τ`.
- **`src/descriptor.jl`, `src/descriptor.json`.** The writer merges
  `dt_base` only where one is bound. The schema takes it out of `required`
  and says why. The format stays at 1.0.
- **`src/structure.jl`.** One docstring.
- **`test/`.** `fixtures.jl` gains `unticked_scope()`, a `Relative(2, 1)`
  key on an assembly that holds one `Gain`, with no anchor. `imports.jl`
  drops `GridUtilization`. The testsets on the three cases, the given
  value, derivation and the grid attribution are rewritten in
  `test_discrete.jl`. Twenty files take the keyword of C1.
- **`examples/test/test_longitudinal.jl`.** One comment.
- **`design/code_map.md`**, five entries. **`design/increments/roadmap_tutorial.md`**,
  R27's one stale sentence.
- Not reached: the README, whose loop is anchored and derives `1//50`, and
  `docs/src`, which holds no sentence on why the tutorial passes
  `Δt_base`, since the pages of chapter 5 do not exist yet.

## 9. The readings and their rulings

The prototyper's nine readings, ruled by the coordinator for the user.

| | The seam | Ruling |
|---|---|---|
| R1 | the constructor's local `raised` list and its logging loop | removed, as taken. Nothing fills the list, and the coverage rules flag a loop that never runs. The `warnings` field and `warnings(::Deployment)` stay (D-485) |
| R2 | the carrier of the branch's failure | the growth of the diagnostics list, as taken, since the anchor loop already reads it so |
| R3 | four anchored fixtures whose test asserts a refusal only the old default produced | each passes `Δt_base` at its old frame, as taken, so the refusal under test still happens |
| R4 | unanchored refusal tests with an unsound frame | each passes a sound `Δt_base`, as taken, and keeps its one refusal |
| R5 | three helpers that deploy discrete and continuous models through one call | the call gains the keyword, as taken. The continuous deployments carry a given base tick that nothing reads or pins |
| R6 | the "anchors sever" test, re-pinned to `(3, 0)` under C1 | **changed.** It passes `Δt_base = 1//500` and keeps `(30, 0)`. At the derived `1//50` the anchor's count is 1 and the row cannot show the composition law |
| R7 | the `:unanchored` message | **changed in one place.** The wording stands, and the literal example `Δt_base = 1//100` became `Δt_base = …`, since a pool with an anchor at `1//30` does not admit `1//100` |
| R8 | the fixture for a deployment with no base tick | `unticked_scope()` in `fixtures.jl`, as taken. `test_show.jl`'s older local `scoped` is the same case and stays where it is |
| R9 | `_admissible_line` | its signature takes the union, as taken |

## 10. Measurements

- **The required keyword reaches 253 test call sites**, in 20 files. The
  largest are `test_library.jl` with 51, `test_trace.jl` with 46 and
  `test_discrete.jl` with 42. The count comes from an instrumented run of
  the suite that logged every deployment with no keyword:
  254 lines unanchored, 12 anchored, 698 with neither, 14 with `:derive`
  (`probes/prototype/p05_sites_summary.txt`).
- **The examples have no unanchored deployment without the keyword.**
  Three anchored ones move from `1//200` to the derived `1//50`, and all
  215 assertions hold.
- **The first patch moved one pin**, `test_show.jl`'s three base ticks of
  `1//10`, which print `0.3` where they printed `0.30000000000000004`. No
  trajectory figure moved, in the suite or the examples.
- **Derivation moved two pins**: `test_descriptor.jl`'s `held`, from
  `(10, 5)` to `(2, 1)`, and the precompile workload's base tick, which
  nothing pins.
- **No allocation figure changed.** Six allocation testsets gained the
  keyword in their setup.

## 11. What the tests pin

The mutants are the prototyper's, named and not run. The cold review runs
them.

- A row's `Δt`: `Relative(3)` at `1//10` reads `0.3`; a `3//10` anchor
  reads `0.3` at two base ticks; `Relative(3·2^60+1)` at `3//10` reads
  `1.0376293541461623e18`. Mutant: `D * Float64(Δt_r)`, and for the last
  also `Float64(D * Δt_r)`, which overflows.
- The unanchored refusal carries the paths and the grid. Mutants: the
  frame default restored; `grid = grid` dropped.
- Anchors at 50 Hz and 30 Hz derive `1//150` with rows `[3, 5]` at frames
  of `1//500` and `1//10`. Mutant: the frame default.
- That path logs nothing and warns nothing. Mutant: the `@info` line or the
  advisory restored.
- With neither, `Δt_base === nothing`, and two such deployments are equal
  and hash alike. Mutant: `something(grid.admissible, Δt_frame_r)`.
- A given value: `1//300` is kept, `1//100` is refused as `:anchor_period`,
  and `1//7` on a continuous model is kept and differs from the unbound
  deployment. Mutants: the anchor loop skipped for a given value; a given
  value dropped where nothing is discrete.
- An absent keyword ignores an unsound frame. Mutant: the absent branch
  reading `Δt_frame_r`.
- `Δt_base = :derive` is `:not_a_quantity`. Mutant: the arm restored.
- `show`: the compact form omits the base tick; the `scoped` block prints
  `A₀ Δt_base` and dashes; a given base tick on `unticked_scope` prints its
  seconds. Mutants: `Δt_base` always printed; `repr(nothing)` on the `A₀`
  row.
- The descriptor: the unbound body has no `dt_base`, empty `anchors` and
  `rows`, one scope row, and validates against the schema; the derived
  body has no warning. Mutants: `dt_base` always written; `dt_base` kept
  in `required`.
- The `:unanchored` message is pinned whole. The trace's header check on a
  continuous model reports no `Δt_base` mismatch.

## 12. Bookkeeping

- The record's commit carries this file, the two patches and `probes/`.
- The code lands as two commits, the row's `Δt` first.
- `../../pending.md`'s first bullet is retired by the user after the
  review of this record, as the tutorial's bullets were.
- The tutorial's friction lists are records and stay as they are: item 13
  of increment 1 and item 4 of increment 1b are closed by D-484.

## 13. Out of scope

- The inspector's third pin bump, which is its session's (section 5).
- The pages of the tutorial's chapter 5, which increment 3 writes. They
  pass `Δt_base` because the cascade is unanchored, and R27 now says so.
- The `§` references in diagnostic messages, a later item of
  `../../pending.md`. The new message cites §9.2 as the others do.

## 14. The cold review

One independent high-tier agent over both code commits, on the Julia
floor, with probes outside the tree and "empty is acceptable". It runs the
gate, the examples and the docs build. It runs each mutant of section 11
on a scratch copy and reports any survivor. It checks the code against
§9.2, §13.9, D-484 and D-485, and sweeps `src/`, `test/`, `examples/`,
`docs/` and `README.md` for what still states the old default, `:derive`,
`:no_constraint` or `GridUtilization`. It weighs R1 and R8 afresh, and
whether any of the 253 placed keywords hides a test that should have
exercised derivation.

## 15. The review's record

One cold reviewer, a high-tier agent, on Julia 1.13.3 in the worktree
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/base_tick_review`, with
its probes in `base_tick_review_probes/` beside it. Its conformance probe,
its mutant scripts with their summary and its notes are copied to
`probes/review/` here. It read the spec, the log and the two diffs before
this file.

**No conformance defect.** Its gate at `31b46826` read 11093 of 11093, the
examples 215 of 215, and the docs build exited 0. Every case of §9.2 it
probed conforms: the three cases with and without the keyword, an anchor
over continuous components, `:derive`, and a derived base tick the lattice
refuses. Its sweep of `src/`, `test/`, `examples/`, `docs/` and the README
found nothing that still states the old default, `:no_constraint` or
`GridUtilization`. Of the second commit's 308 test hunks, 242 only add the
keyword at the old frame, and it read every other one: the tests whose
subject was the default or `:derive` were rewritten in the open. It counts
265 occurrences of the keyword in the diff, where section 10's 253 counts
call sites from the instrumented run.

**The mutants.** 25 run, section 11's sixteen among them. 23 died on the
first run. Two survived the full gate and are F1 and F2.

**Fixed in `f1176882`**, by a separate fixer, with the gate at 11095 of
11095.

- F1, a missing test. `Float64(Rational{Int128}(D) * Δt_r)` survived as
  the row's `Δt`, though that conversion does not round to nearest: 32,892
  of 200,000 random wide products differ from the nearest float. The new
  case is `Relative(2^54 + 5)` at `1//10`, which reads
  `1.801439850948199e15`, confirmed with the real code.
- F2, a missing test. A lattice whose unit read a given base tick with no
  discrete row survived. The new pin is `given.lattice == unbound.lattice`.
- F3, a stale docstring. `warnings(::Deployment)` and the comment above it
  said the constructor logged each warning. They now say the list is empty
  today and nothing is logged.
- F5, one fixture for one case, against R8. The schedule block's pin moved
  onto `unticked_scope()`, whose `Φ₀ = 1` separates the columns, and
  `test_show.jl`'s local `inner` and `scoped` are deleted. The second
  commit had rewritten that pin's lines already, so keeping them was no
  reason to keep the fixture.
- F6. A clause of `code_map.md` that recorded a removal is dropped, and two
  overlong lines are rewrapped.

**Left for the user.**

- F4. When the lattice refuses a derived base tick, the message advises
  coarsening a `Δt_base` the caller never passed, and only `Δt_frame`
  repairs it. A fix needs the refusal to know the value was derived, which
  touches Appendix C. It is a bullet of `../../pending.md`'s unordered
  list.
  Closed on 2026-11-29 by another shape, with no such field (section 16).
- §9.2's sentence that a deployment warning is logged once at return
  stands beside "no diagnostic is one today". The code has no loop to log
  one, by R1. The coordinator read the sentence as the rule for the next
  deployment warning, which must bring the loop back, and left it.

**Rejected.** A test of derivation through `Model(build; Δt_frame)`
itself, which the reviewer named as a possible gap: `Simulation` forwards
the same keywords and is pinned.

**Noted, out of scope.** `code_map.md`'s `src/diagnostics.jl` entry holds
another clause that records a removal, about the reasons D-445, D-449 and
D-450 retired. The fixer left it.

**The delta check**, by the same reviewer at `f1176882`. F1, F2, F3, F5
and F6 are closed as proposed. Its two survivors now die, each on the line
of its new pin, and the two `show` mutants still die on the moved pin. It
found nothing left behind.

**Not checked by the review.** The gate at one thread, on Linux or under
coverage. Allocations beyond the gate's own testsets. The docs commits
`3c61361e` and `cb47c437`, beyond a search for the retired names. The
inspector's tree.

## 16. The closing session, 2026-11-29

A new session of the coordinator, `redstone-jl-2c`, with the user present
at its start. It read this file, gave its view on the open points, and
fixed the review's F4.

**The user's rulings.**

- **U5. F4 is fixed before the push**, in the shape of finding G3 below.
- **U6. The clause of `code_map.md` that section 15 noted goes with it.**
- The user then left and delegated the rest in section 1's words.

**The coordinator's view on the review's points, given to the user and not
ruled on.** It would accept each as it stands.

- R5. D-484 lets a given `Δt_base` stand on any structure, and the review's
  pin `given.lattice == unbound.lattice` shows nothing reads it. Splitting
  the shared calls would add test code that checks nothing.
- R6. At the derived `1//50` the row is `(3, 0)` with or without the
  anchor's law. Only `(30, 0)` separates them.
- R1 and §9.2's sentence on logging. The sentence is a rule with no
  instance, and the code conforms while the list is empty.
- F5 over R8. One fixture for one case.
- The rejected test. `Model(build; kw...)` and `Simulation(build; kw...)`
  are each one line that forwards to `Deployment(build; kw...)`
  (`src/model.jl`, `src/sim.jl`).
- C2 to C5.

**Findings.**

- **G1. F4 broke a rule of §9.2, not only a message.** §9.2 says that every
  `DeploymentInvalid` names a keyword the caller can change to repair it
  (D-465). Under a derived base tick the lattices' refusal named `Δt_base`.
  The keyword admits only `gcd(pool)/Q`, and a finer base tick makes
  `gcd(Δt_frame, Δt_base)` finer or leaves it. So no value of the named
  keyword repaired it.
- **G2. Under derivation the frame is the only cause.** The build's trial
  binding fits every count at `Δt_frame = Δt_base = gcd(pool)` (D-465). A
  schedule the checked multiply-add cannot hold therefore never reaches the
  lattices' refusal with a derived tick, and a frame that binds always
  exists.
- **G3. The fix needs no field.** The pending bullet said the refusal had
  to know that the value was derived. `bind_schedule` knows, since it holds
  the keyword as passed. The refusal then lands on `Δt_frame` with the
  derived tick as `related`, and the parameter itself says which case it
  is.
- **G4. The fix changes no descriptor.** A refusal reaches one only as its
  kind and its rendered message, in a failure body (D-434). The format and
  the inspector's fixtures do not depend on D-486.
- **G5. A stale count in `code_map.md`.** Its `src/deployment.jl` entry
  called the lattices' two refusals "the two `:range`s that carry a related
  value". `h_min`'s has been a third since D-463, and D-486 adds a fourth.
  Left as found in `51ff7d98`. The user asked for the fix the same day, and
  the commit after `3b034a1f` drops the clause.

**The coordinator's rulings.**

- **C6. The fix takes an entry of its own, D-486.** It rejects three
  alternatives, which is C3's reason. No older entry's Position names the
  parameter of this refusal under derivation, so none is annotated.
- **C7. The clause of `code_map.md` shares the fix's commit.** The fix
  rewrites the sentence that held it.
- **C8. No cold review of the fix.** It is a loose fix under
  `code_rules.md`, which asks its author for the gate. The coordinator ran
  the gate and four mutants itself.
- **C9. Nothing is pushed.** The delegation named no push, and the review
  of the arc is still the user's.

**The shape built**, as `51ff7d98`.

- `src/deployment.jl`. At the lattices' `:Δt_base`, `bind_schedule` pushes
  `DeploymentInvalid(parameter = :Δt_frame, reason = :range)` with the
  frame as value and the derived tick as `related` where the keyword was
  absent, and the refusal as it was otherwise. One docstring sentence.
- `src/diagnostics.jl`. One message arm for `:range` on `Δt_frame` with a
  related value, ahead of the unit's arm, and the comment on `related`.
- `test/test_discrete.jl`. An anchor at `1//2^40` under a frame of
  `1//3^25`: the refusal's four fields with no keyword, the same with the
  tick given, and a binding at a frame of `1//2^10`.
- `test/test_diagnostics.jl`. The message, pinned whole.
- `design/spec.md`, §9.2's list of refusals and Appendix C's row.
  `design/log.md`, D-486. `design/code_map.md`, two entries and the dropped
  clause. `design/pending.md`, F4's bullet retired.

**The gates**, all by the coordinator on the real tree, Julia 1.13.3, on the
working tree that became `51ff7d98`.

- The routed set `discrete diagnostics lattices`: 1629 of 1629.
- The gate: 11099 of 11099, the 11095 of `f1176882` and the four new tests.
- The examples: 215 of 215. The docs build exits 0. The battery passes.
- One line of `code_map.md` was rewrapped after the gate and before the
  commit, with the battery run again.
- A slip: the coordinator stashed the tree for a few seconds while the
  routed set ran, to compare a battery tool against the commit. The gate
  ran later on the restored tree, so no figure rests on that routed run
  alone.

**The mutants.** Four, on a scratch copy, each against the routed set. All
die. `probes/closing/` holds the script and the summary.

- The refusal always on `Δt_base`, which is the code before the fix: dies
  at `test_discrete.jl:626`.
- The refusal always on `Δt_frame`: dies at `test_discrete.jl:630` and on
  six older pins.
- Value and `related` swapped in the derived arm: dies at
  `test_discrete.jl:626`.
- The new message arm removed: dies at `test_diagnostics.jl:849`.

**Not checked.** The gate at one thread, on Linux or under coverage, as in
section 15. The fix by anyone but its author.

**The scratch.** Section 7's two worktrees and the files beside them stand
as they were. The prototyper's and the reviewer's notes and the two patches
there are byte-identical to the copies committed here. What exists only
there is gate outputs, edit scripts, two tree copies and the mutants'
directory. The `base_tick` worktree is dirty with the prototype, which
`prototype_base_tick_sources.patch` holds, so its removal needs `--force`.

**The inspector.** The hash it is owed is the tip the user pushes, once the
four workflows are green on it. The session `inspector-increment-11` was
idle and reachable on 2026-11-29.

**The close.** The user reviewed the record and the arc on 2026-11-29,
asked for no change, and asked for the push, the hash, the closing commit
and the removal of the scratch.

- Pushed: `08c38aa1..ecae8cb9`, eleven commits, the last being the fix of
  G5.
- The four workflows are green on `ecae8cb9`: `CI`, on Linux and Windows,
  `Coverage`, `Documenter` and `Examples`. That closes the first line of
  what sections 15 and 16 list as not checked, but for the gate at one
  thread.
- The hash went to the session `inspector-increment-11` with a line on
  D-486, which it had not heard of. It was told to pin `ecae8cb9` and not
  the later tip, which is docs only.
- The scratch of section 7 is removed: the worktrees `base_tick` and
  `base_tick_review`, the two probe folders, the two notes and the two
  patches beside them. Before the removal the `base_tick` worktree's diff
  was checked equal to `prototype_base_tick_sources.patch`.
- `../../pending.md`'s first bullet is retired, and the inspector's bullet
  reads again that this repo owes it nothing before the release.
- The inspector's session committed `a1649857` to local master meanwhile,
  one bullet of `../../pending.md`'s unordered list on `show(::Deployment)`'s
  schedule block where nothing ticks. It is pushed with the commit that
  carries this paragraph.
