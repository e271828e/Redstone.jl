# Exact types at staging: the increment's notes

The rulings on exact types at staging, made on 2026-12-21. The first three came
beside the landing of staging's garbage
(`../20261221_staging_garbage/notes_staging_garbage.md`), and the rest during
the prototype. This file holds the rulings and their reasons until the spec and the log carry
them.

## State, 2026-12-21

Stage reached: a prototype of the whole item is being built, and has not
reported. The spec, the log and the code are unchanged, and the spec edit is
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
   - No user code runs inside a `stage!`, since `convert` was the only one.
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

## Open

- **What the `precompile` statement saves.** `src/precompile.jl` ends in a
  `precompile` of `stage_writes!` on a device's route. No test pins it and
  nobody measured it. The fixer of staging's garbage found a device's first
  `stage!` to trace the same with the statement and without it, since
  `--trace-compile` names only the root of a compile. The prototype times a
  device's first `stage!` in a fresh process both ways, and the line goes if
  it saves nothing. If it stays, the reviewer of staging's garbage proposed a
  pin: in a fresh process, the delta of `stage_writes!`'s specializations
  across a device's first one-pair stage reads 0 with the statement and 1
  without it. Nobody built it.
- **The message.** Didactic, in the manner of §9.5's, and it names the cast.
- **`LockWitness`.** The fixture of `test/test_roster.jl` pins D-498 by
  reading the roster's lock from inside its own `convert`. With no conversion
  at staging it needs another witness. A candidate is a roster change parked
  with the lock held, and `stage!` shown to block on it.
- **`TableBinding` passes the datum's type through.** `_condition` returns
  the value as it came when the entry has no deadzone and no expo, and
  `float(value)` keeps a `Float32` otherwise. A device bound by a table
  casts its datum, or the binding's docstring says so.
- **The inspector.** Its `src` holds no `stage!` call today. How the bridge
  of its stage 2 types what a browser sends is checked before the code lands.
- **What goes with the two.** `PortView.slot` exists to feed `pending`.
  Whether it goes, and which passages of §11.4, §11.7, D-270 and D-545 name
  the read, is not sized.
- **The read the bridge needs.** The inspector's record was amended on
  2026-12-21, as its `8fce7ae`, and no longer cites `pending`. What tells a
  client that the loop has taken its write is a pending question of its
  stage 2, with a candidate acknowledgement
  (`RedstoneInspector.jl/design/initial_design.md`). The candidate needs a
  read on the handle that does not exist. It is ruled when that stage
  reaches it, and nothing is added before.

## What it touches, by a grep

Not sized by a prototype.

- The spec: §9.8, §11.1, §11.3, §11.4, §11.7 and Appendix C. One log
  entry, which amends D-104, D-105, D-270, D-492, D-494 and D-545.
- The code: `_stage_findings!` in `src/dataplane.jl`, whose `try` and
  `convert` go, the docstrings of both `stage!` methods, and `peek`,
  `pending` and the read behind them in `src/devices.jl`.
- The tests: seven `stage!` lines pass an integer literal, four through a
  handle and three through the harness writer. `docs/` and `examples/` hold
  none. Beside them, `LockWitness` and the tests that assert
  `:unconvertible` on a `stage!`.
