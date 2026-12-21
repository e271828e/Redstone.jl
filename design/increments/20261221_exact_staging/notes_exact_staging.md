# Exact types at staging: the increment's notes

The rulings on exact types at staging, made on 2026-12-21. The first three came
beside the landing of staging's garbage
(`../20261221_staging_garbage/notes_staging_garbage.md`), and the rest during
the prototype. This file holds the rulings and their reasons until the spec and the log carry
them.

## State, 2026-12-21

Stage reached: the design is landed as D-546 (`918627cf`), this record as
`8a54b93b`, and the code as `3449c576`, none of it pushed. On `3449c576`'s tree
the gate passed with 13 824 assertions in 37 files and the examples with 344.
The cold review reported, as `reports/report_cold_review.md`, its probes in
`probes/review/`, and the user ruled on its findings, under "Rulings on the
review". The docs half is `dab9700d`. The fixer landed the code half as
`e454a00e` and the delta check's three as `790071d9`. On `790071d9`'s tree the
gate passed with 13 826 assertions in 37 files and the examples with 344. The
reviewer checked both fix commits, rerunning its probes, and found nothing new
and no survivor (`probes/review/notes_review.md`, milestones 4 and 5). Left:
the user's diff, the push and the scratch. The spec, the log and the code are unchanged, and the spec edit is
part of the item. Staging's garbage is closed and pushed.

- The worktree is `../Redstone.jl-worktrees/exact_staging/wt`, detached at
  `dc9a7427`, whose code is what was pushed. The probes and the prototyper's
  notes are beside it.

## Where the item stands

- A value that must convert takes `_stage_findings!`. An `Int` staged to a
  `Float64` face costs 496 B and 796 ns on either writer, against 0 B and 76
  to 79 ns for a value of its declared type. Nothing reports it. The
  docstring of `stage!` is the only notice.
- `stage!(sim, …)` asserts nothing about the run's state. Its docstring says
  "from any task at any moment", §11.3 says that the harness writer stages
  from any task (D-200), and §12.7 reasons about a harness writer staging from
  another task during an advance. A task may therefore feed a paced run
  through the harness writer.
- A clean `stage!(sim, …)` measured 0 B on the prototype of staging's garbage
  (`../20261221_staging_garbage/probes/harness_alloc.out`). Ruling 6 of that
  increment gave the harness writer no budget, and no test pins the figure.

## The rulings

The user's, on 2026-12-21.

1. **A staged value is of its root input's declared type, or its entry is
   refused. Neither writer converts.**
   - The two fates stay as they are. A device's entry is discarded as
     `EntryTypeMismatch`, and the rest of its batch stands. The harness
     writer throws `ArgumentInvalid` at its caller and stages nothing
     (D-492). The line moves from a value that cannot convert to a value
     that is not of the declared type.
   - A declared type is concrete, since every signal is a bits type (D-518).
     The rule is therefore the comparison the shim's fast path already makes,
     `types[position] === value_type`, and the fast path's test becomes the
     contract.
   - The stage return's check at the nominal activation is already an exact
     match with no convert-on-write (§9.5, D-053), and its message names the
     integer literal where a real was declared.
   - Every call that leaves the budget then carries a finding, in a kind
     that exists.
   - No user code runs on a staged value, since `convert` was the only one. A
     face key of the caller's own type still runs that type's code as it
     becomes a `Symbol`, before the word is taken, found by the prototype.
     The code stands, by the user's ruling on the readings.
   - A condition keeps its conversion (§14.3). A condition is applied at a
     door, on a stopped simulation. Staging is a live write path on both
     writers. That is why `1` is accepted in a condition and refused in a
     `stage!` on the same root input.
   - *Rejected, a warning kind reported once per face and per run:* a kind
     costs a member of `KINDS`, a field of `KindCounts`, a row of Appendix C
     and a flag per face on the writer, and the conversion stays as a
     fallback that allocates. A warning at every conversion would make each
     boundary noisy and move the garbage into the loop's publication.
   - *Rejected, a fast path for a fixed list of targets, such as any `Real`
     to `Float64`:* a special case beside the mechanism, and a `Float32` for
     an `SVector` face would still convert silently.
   - *Rejected again, the handle's type carrying the writer's:* the shim
     would leave the package's cache and compile per batch type at a
     device's first `stage!`, the harness writer's type changes at every
     roster change, and the gain was this one case. Ruling 2 of the readings
     round of staging's garbage stands.
   - *Rejected, refusal on the handle alone:* it rested on the harness
     writer being a path for a stopped simulation, which it is not.
2. **The fifth budget of §9.8 covers every writer.** A `stage!` that stands
   allocates nothing, through a handle or through the harness writer, and a
   test pins `stage!(sim, …)`. This replaces ruling 6 of staging's garbage.
   - A user who drives a paced run through the harness writer needs the
     promise as a device's author does.
   - The coordinator proposed it without having checked that the roster's
     lock allocates nothing under contention. The prototype checks that.
3. **`peek` and `pending` are removed before the first release.** The user
   intends no built-in GUI.
   - §11.7's four functions assume an in-process GUI whose widgets keep no
     state and call `peek` at every render. D-310 parked that GUI.
   - The inspector's stage 2 puts the widgets in a browser. Its client keeps
     a pending map of its own and composes the peek itself
     (`RedstoneInspector.jl/design/initial_design.md`, "Stage 2: the
     bridge"). `port_views` and `incumbent_status` keep their jobs there.
     `peek` has no caller, and `pending` was an echo that record called
     optional.
   - In this repo only `src/devices.jl` and three test files name the two.
   - With rulings 1 and 2, staging keeps one kind of allocating call, a
     `stage!` with a finding. A read that finds a value allocates 80 to
     128 B today, with no budget.
   - The removal takes a taker of the cell's word away, so no read can make
     a drain skip.

4. **The budget is bounded at 32 pairs a call.** §9.8 and the docstrings of
   both `stage!` methods state it, and a pin holds it at 32 pairs. Ruled by
   the user on 2026-12-21, during the prototype, on the coordinator's
   recommendation.
   - Past 32 pairs a splat allocates at the caller, before `stage!` runs, so
     nothing inside `stage!` can end it: 1376 B at 33 pairs and 17 kB at 300.
     The finding is F5 of
     `../20261221_staging_garbage/reports/report_cold_review.md`.
   - A device wider than that stages in several calls, and a frame top may
     fall between two of them, or in one call that allocates.
   - *Rejected for now, an entry that takes the tuple unsplatted:* a second
     way to call `stage!`, and the shim's offsets, which allocate past 64
     pairs, would need rework. It can be added after the release without
     breaking a caller.

5. **A pair whose own type hides its value's is refused, on both writers.**
   The rule compares the declared type with the pair's type parameter, so a
   `Pair{String,Any}` holding a `Float64` is refused on a `Float64` face.
   Ruled by the user on 2026-12-21, during the prototype.
   - Hidden allocations are what this item set out to end. Such a pair took
     the slow path, was staged and carried no finding: 432 B for one through
     the harness writer at `dc9a7427`, and 800 B for two splatted from a
     `Dict{String,Any}`. With the refusal, a call within 32 pairs either
     allocates nothing or carries a finding, as ruling 1 reasons.
   - The kinds and the fates are ruling 1's. The message says that the pair's
     type hides the value's, and gives the remedy.
   - It costs a bridge little. JSON does not carry Julia's types, so a bridge
     converts each value to its face's declared type under ruling 1 anyway,
     and `face => value` built from the converted value has the exact type.
     The declared type is `typeof(signal(snapshot, "", face))`.
   - It also refuses the pairs of a `Dict` of mixed values and of `pairs` over
     a `NamedTuple` of mixed types. The remedy is
     `(k => v for (k, v) in dict)...`.
   - *Rejected, staging the pair under a budget worded for a pair whose type
     names its value's:* the coordinator's first recommendation. The
     allocation would stay, and nothing would report it.

6. **The harness writer's refusal takes the reason `:type_mismatch`.** It
   matches `EntryTypeMismatch`, the device's kind for the same fault. A
   condition's entry keeps `:unconvertible`, since a condition converts.
   Ruled by the user on 2026-12-21, during the prototype.

7. **`TableBinding` does not cast, and the loop builds its datum at the faces'
   declared types.** `map_input`'s docstring says so. `_condition` returns
   `float(value)`'s type through one `oftype`, so a `Float32` axis under a
   deadzone no longer comes out `Float32` inside the band and `Float64` outside
   it, which would have made the stick's position decide the refusal. Ruled by
   the user on 2026-12-21, on the prototype's reading.
   - *Rejected, a binding that always returns `Float64`:* it refuses every
     `Float32` face.
8. **`PortView.addr` goes with `PortView.slot`.** Only `peek` read either. The
   view's source names the same cell, read as `signal(snapshot, view.source...)`.
   Ruled by the user on 2026-12-21, on the coordinator's recommendation.
9. **A pin holds a device's first one-pair `stage!` in the package image.**
   The `precompile(stage_writes!, …)` line saved nothing and is removed: a
   device's first `stage!` took 4.27 ms at the median of 20 fresh processes with
   the line and without it, and 106 ms without the workload's harness `stage!`
   as well. That workload line is then what keeps the device's route compiled,
   and the pin holds it. Ruled by the user on 2026-12-21.
10. **The peek rule leaves §11.7.** The core offers no read of a staging cell,
    and a front end that shows its own unapplied writes keeps track of them
    itself. Ruled by the user on 2026-12-21, on the coordinator's
    recommendation. The inspector's stage 2 already keeps a pending map on the
    client.

The docs commit that carries rulings 1 to 10 is D-546, with its passages in
§9.8, §11.2, §11.3, §11.4, §11.6, §11.7, §13.2 and Appendices B, C and D, and
annotations on D-026, D-047, D-104, D-105, D-270, D-310, D-492, D-494, D-539
and D-545.

## Open

- **The inspector.** Its `src` holds no `stage!` call today. How the bridge
  of its stage 2 types what a browser sends is checked before the code lands.
- **The read the bridge needs.** The inspector's record was amended on
  2026-12-21, as its `8fce7ae`, and no longer cites `pending`. What tells a
  client that the loop has taken its write is a pending question of its
  stage 2, with a candidate acknowledgement
  (`RedstoneInspector.jl/design/initial_design.md`). The candidate needs a
  read on the handle that does not exist. It is ruled when that stage
  reaches it, and nothing is added before.

## Rulings on the review, 2026-12-21

The user's, on the coordinator's recommendations. The findings are F1 to F6 of
`reports/report_cold_review.md`. The coordinator checked each against the code
and the review's probes before recommending.

1. **F1: the budget is stated for a face given as a `String`, a
   `SubString{String}` or a `Symbol`.** Another key type, a `Char` or a string
   type of the caller's own, allocates 32 B or 128 B as it becomes a `Symbol`.
   §9.8, D-546 and both `stage!` docstrings say so. D-546 is not pushed, so it
   is corrected in place. No code changes.
2. **F2: the message names a cast only where the cast cannot throw**, a real
   value for a floating-point face, as `Float64(4)`, `Float64(1//3)` or
   `Float64(true)`. Every other mismatch reads "write a value of the declared
   type" and names that type. `Int64(1.5)`, `Bool(2)`, `Float64(1.0 + 2.0im)`
   and the `convert` of an `SVector` of another length were named casts that
   throw, 8 of the review's 25 cases. A rendering test holds `1.5` on an `Int`
   face.
   - *Rejected, trying the `convert` when the message renders:* it runs user
     code at render.
3. **F3: the pin on a device's first `stage!` counts only the specializations
   with compiled code.** A code-less MethodInstance planted for the device route
   kept the pin green while the first `stage!` compiled for 106 ms. The count by
   `invoke` reads 1 on that mutant and 0 on the tip.
4. **F4: `code_rules.md`'s caveat on a staged root input** is worded for the
   rule that nothing converts.
5. **F5: the reviewer's wording for `map_input`'s docstring and `_condition`'s
   comment.**
6. **F6: D-546, and §9.8 where the budget is stated, join the `# Design:` lines
   of both `stage!` methods, `stage_writes!` and `_stage_findings!`.**

The user's, later that day, on the delta check, which found the six fixes
right and raised F7 and F8 of the same report:

7. **F7: a cast is named only for a value of Base's number kinds**, an
   `Integer`, an `AbstractFloat`, a `Rational` or an `AbstractIrrational`, on an
   `AbstractFloat` face. A `ForwardDiff.Dual` is a `Real`, and `Float64(dual)`
   throws. A rendering case holds it.
8. **F8: the pin counts a specialization only once a native CodeInstance valid
   in the current world has code**, walking the chain. Reading the newest
   instance alone counted an invalidated one: a method that invalidates the
   shim's image code let the first `stage!` recompile for 26.5 ms with the pin
   at 0.
9. **The fallback names the declared type once.** Both messages open with it,
   and no expected string then prints a full type.
10. **An `SVector` of another element type gets no named `convert`.** The
    message still names the declared type, and a branch for static arrays
    would be the special case ruling 2 avoids.

The docs half, F1's spec and log wording and F4, lands as one commit. A fresh
fixer lands the code half, F1's docstrings, F2, F3, F5 and F6, as one commit,
and the reviewer checks the delta.

## The shape built

The patch is `patches/prototype.patch`, 16 files, 294 lines added and 300
removed, from `git diff` of the worktree over `dc9a7427`. It applies to
`918627cf`. The prototyper's notes are `reports/notes_prototype.md`, and its two
reports are `reports/report_prototype.md`.

- **`src/dataplane.jl`.** `_stage_findings!` has no `convert` and no `try`. It
  compares `fieldtype(typeof(write), 2)` with the declared type, the comparison
  `_typed_position` makes, so the two paths cannot disagree. A device's entry
  becomes `EntryTypeMismatch` and the rest of its batch stands. The harness
  writer throws `ArgumentInvalid` `:type_mismatch` for the whole call, the type
  judged before the roster (D-494). The `::declared` assertion is gone.
- **`src/diagnostics.jl`.** `_staging_remedy` ends both messages, in three
  cases: the cast to write where a `convert` method exists, as "an integer where
  a real is declared ... write the cast, `Float64(4)`"; a value of the declared
  type to write where none does; and a pair whose type hides its value's.
- **`src/devices.jl`.** `pending`, `_pending_slot`, `_copy_slot!`, `peek`,
  `PortView.slot` and `PortView.addr` are gone. `PortView`'s docstring points to
  `signal(snapshot, view.source...)`. The `stage!` docstring states the exact
  type, the hidden pair and the bound of 32 pairs.
- **`src/sim.jl`.** The harness `stage!`'s docstring, the same three points and
  that a condition converts.
- **`src/bindings.jl`.** `_condition` returns `float(value)`'s type through
  `oftype`, and `map_input`'s docstring says the loop builds the datum at the
  faces' types.
- **`src/precompile.jl`.** The `precompile(stage_writes!, …)` line is gone.
- **`docs/src/api.md`**, **`test/imports.jl`**: `pending` and `peek` are gone.
- **The tests.** `NarrowConvert` and `LockWitness` are gone. D-498 is pinned by
  three deterministic parks: a stager parked on a busy cell with the lock read,
  and two waits until a task is queued on the lock. The old 0.2 s window is gone.
  The tests that read a cell through `pending` read `staged_batch(writer)`. The
  tests of `pending` and `peek` themselves go, among them the edge widget's
  multi-click. `test/test_precompile.jl` gains `fresh_julia()` and the script
  `DEVICE_STAGE_ON_WORKLOAD_MODEL`, in a process of its own, since the existing
  filter on traced "stage" lines would see the device's handle compile.

## The figures

The prototyper's, from the probes in `probes/`, Julia 1.13.5 on Apple Silicon.

| what | figure | conditions |
|---|---|---|
| `stage!(sim, …)` parked on the roster's lock | 0 B at its own call | 1000 deterministic parks under `Profile.Allocs` at rate 1, with a positive control |
| the same, by bytes | 336 B parked and 336 B free, all the spawned task's | 1000 each, `-t 4` |
| 2, 4 and 8 harness stagers on one writer | about 0.002 B a call | 200 000 calls each, `-t 8` |
| `stage!(sim, …)` beside 600 roster changes | nothing allocated under `stage!` | 119 calls found the lock held |
| 32 pairs | 0 B written out, 0 B splatted | both writers |
| 33 pairs | 0 B written out, 1376 B splatted | both writers |
| 64 and 65 pairs | 0 B written out, 2624 B and 2656 B splatted | both writers |
| 96 pairs | 1632 B written out, 5552 B splatted | both writers |
| a call written out starts to allocate | between 81 and 88 pairs | both writers |
| a splatted one-pair `Vector`, `Dict{String,Float64}` | 64 B, 96 B | harness writer |
| a device's first `stage!` | 4.19 / 4.27 / 4.91 ms with the `precompile` line, 4.20 / 4.27 / 4.85 ms without | least, median, most of 20 fresh processes each, interleaved, display asleep |
| the same without the workload's `stage!` too | 98 / 106 / 115 ms | as above |
| calls through a handle, the harness writer and the harness writer beside a claim | 22 clean at 0 B, 458 with a finding, none outside | `probes/partition.jl`, 480 calls |

- The record of staging's garbage put the shim's own allocation past 64 pairs.
  A call written out stays at 0 B up to 81.
- User code inside a `stage!` (`probes/keys.jl`): none runs on a value.
  `Symbol(key)` runs a key type's own `print`, `Symbol` method or `iterate`,
  before the word is taken and, on the harness writer, under the roster's lock.
- Every type mismatch the suite raised, logged before the ruling on hidden
  pairs, was one a test intends (`probes/audit.out`, `probes/audit2.out`). The
  log was not repeated after it.

## What the tests pin

Each with the mutant that turns it red, from `probes/mutants.py` and
`probes/mutants_precompile.py`, their outputs in `probes/mutants/`.

| pin | mutant |
|---|---|
| a value converts on neither writer | `convert_back` |
| a pair whose type hides its value's is refused, the rest of a device's batch standing | `hidden_pair_stands` |
| the harness writer judges the type before the roster, with an `Int` on a claimed face | `roster_before_type`, `convert_back` |
| a clean `stage!(sim, …)` allocates nothing | `harness_vararg` |
| 32 pairs splatted allocate nothing, on both writers | `map_positions`, `harness_vararg` |
| D-498, the lock held as far as the merge | `harness_no_lock`, `harness_lock_released_early` |
| D-498, a roster change parks on the lock | `reclaim_no_lock` |
| D-498, a stage reads the writer only under the lock | `harness_reads_writer_first` |
| conditioning keeps the datum's float type | `condition_no_oftype` |
| the messages name the cast and explain the hidden pair | `cast_unnamed`, `hidden_unexplained` |
| a drained cell starts fresh, and a stager merges | `no_mask_clear`, `mask_always_cleared` |
| a device's write waits in its own cell, and a paused one too | `drain_leaves_pending` |
| the late discard empties the cell | `late_discard_gone` |
| `binding` passes a safepoint | `binding_no_safepoint` |
| a device's first one-pair `stage!` adds no specialization of the shim | `no_workload_stage`, which also turns the traced-lines pin red |

- Dropping either type check in front of the raw store was run by
  `probes/narrow_pin.jl` on a copy of the pin's body, with no value wider than
  its face, since a dropped check writes past the value. Both went red and no
  worker was left.
- `stop!`'s safepoint was not mutated.

## Verification

- On the final tree the gate passed with 13 824 assertions in 37 files, under
  the gate's exact command, and the examples with 344. The routed subset
  `precompile devices` after the last two changes passed with 341.
- The Documenter build, `docs/make.jl` without `deploydocs`, doctests and
  `checkdocs = :exports` included, exited 0 with no warning.
- `comment_check.jl` is clean on `src/`. It reports `test/test_precompile.jl`
  at lines 36 and 45, two script constants read as a docstring, the false
  positive the last increment recorded.
- Not run: the suite at `-t 1`.

## Bookkeeping

- D-546, with its passages and the annotations of D-026, D-047, D-104, D-105,
  D-270, D-310, D-492, D-494, D-539 and D-545: `918627cf`.
- `../../pending.md`: the item's bullet goes at the close. The Julia 1.15
  interrupt bullet names a bare `catch` in `_normalize`, which no longer exists,
  and a staging cell's busy span, which stays. The code's commit corrects the
  first.
- The inspector's source and tests name none of `pending`, `peek`, `PortView`'s
  fields or `stage!`, so no pin bump is owed.

## Out of scope

- An entry that takes the tuple of pairs unsplatted (D-546, Rejected).
- A key of the caller's own type running its code under the roster's lock.
- The read that tells the bridge the loop took its write, and how the bridge
  types what a browser sends: both are the inspector's stage 2.

## The cold review's charter

- The partition: within 32 pairs, a call allocates nothing or carries a
  finding. Look for a call that is neither, a key type and a container
  included.
- The raw store: no path stores a value whose type is not the face's.
- D-498's three parks: that each can fail, and that none waits by timing.
- The messages, against §9.5's register and the remedy each case gives.
- `_condition`'s `oftype` against every combination of deadzone and expo, and
  integer data.
- Every test removed with `pending` and `peek`: what property it held, and
  whether another test still holds it where the property survives.
- The pin on a device's first `stage!`: whether it can pass for the wrong
  reason, for example from a specialization made earlier in the process.
- The docstrings and comments against D-546 and its passages.
- The gate on the tip, and the suite at `-t 1`.

## Scratch

Under `../Redstone.jl-worktrees/exact_staging/`, on one machine. All of it goes
when the increment closes.

- `wt`, the worktree, detached at `dc9a7427` with the increment as its diff.
- `probes/` and the mutants' outputs, copied here, and `mutants/tree`, a
  throwaway copy of the tree, not copied.
- `notes_prototype.md`, copied to `reports/`.
