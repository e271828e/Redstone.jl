# Exact types at staging: the increment's notes

Three rulings on staging, made on 2026-12-21 beside the landing of staging's
garbage (`../20261221_staging_garbage/notes_staging_garbage.md`), with a
sketch that came up with them. Nothing here is prototyped. This
file holds the rulings and their reasons until the spec and the log carry
them.

## State, 2026-12-21

Stage reached: ruled, not started. The spec, the log and the code are
unchanged, and the spec edit is part of the item. The item waits for staging's
garbage to close, whose code is `e2185ca0`.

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
     `peek` has no caller, and `pending` is an echo that record calls
     optional.
   - In this repo only `src/devices.jl` and three test files name the two.
   - With rulings 1 and 2, staging keeps one kind of allocating call, a
     `stage!` with a finding. A read that finds a value allocates 80 to
     128 B today, with no budget.
   - The removal takes a taker of the cell's word away, so no read can make
     a drain skip.

## Open

- **The reason's name.** The harness writer's refusal takes `:unconvertible`
  today. A condition's entry keeps that word, and staging needs one that
  says mismatch.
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
- **The inspector's record.** Its settled passage on the peek rule cites
  `pending(handle, slot)`. It owes an amendment, and the sketch below is the
  candidate for what replaces the echo.

## The bridge's acknowledgement, a sketch

The coordinator's, unverified, kept for the inspector's stage 2. Without
`pending` the bridge needs another way to tell a client that its write was
taken. The client already holds the value it sent, so the bridge needs one
fact from the cell: whether the loop has taken its writes.

1. The client sends a write with a sequence number, and the bridge stages it.
2. The bridge later reads the cell empty. Every write so far was drained at
   some frame top.
3. The next snapshot the bridge receives was published after that drain, so
   it carries those writes.
4. With that snapshot the bridge tells the client the last number applied,
   and the client drops its entries up to it.

A loop that orders its two reads has no window between a drain and that
frame's publication, which §11.7 admits for the in-process peek.

- For a device that stages from one task, the fact is one atomic load of
  the cell's word, with no take and no allocation.
- **Empty is not always applied.** A door drops a pending batch and replay
  discards it. The sketch does not say what the bridge tells the client
  across a door.
- **It assumes one staging task.** With a second stager a busy word is a
  drain or a merge, and one load cannot tell which.
- **It needs a read on the handle that is not public today.** It is ruled
  when stage 2 reaches it, and nothing is added before.
- *A rival that needs nothing from the core:* a device is the only writer of
  its claimed faces, so a face's value in the snapshot is the device's last
  drained write, and the client compares. It fails on a quick change from A
  to B and back to A.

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
