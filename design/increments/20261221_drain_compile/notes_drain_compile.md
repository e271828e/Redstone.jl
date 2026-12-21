# The drain's compile at the door: the increment's notes

The first bullet of `../../pending.md`'s work order on 2026-12-21. The
prototype is the implementation, so this file is the increment's record and
there is no brief. It holds the rulings and what the spec and the log do not
carry.

## State, 2026-12-21

Stage reached: closed, and not pushed. The code is committed, reviewed cold
and fixed, and the reviewer verified the fix. The user approved the arc on
2026-12-21, with one more assertion. The bullet is retired from
`../../pending.md`.

| what | commit |
|---|---|
| the bullet corrected to what the probes measured, with the probes | `5857467a` |
| the six rulings | `1dc99e0a` |
| the growth with a writer's width, corrected, and the trace write's floor | `410d4d62` |
| the trace write's generators built in loops, a loose fix | `b6891594` |
| D-544 and its passages in §9.7, §11.4 and §12.7 | `88fd25c3` |
| the audit of the generated functions, filed | `31209c47` |
| the patch moved onto the tip, with its mutants and gate | `f1f4a225` |
| the audit's two rewrites on the work order | `853d9be0` |
| the figures in §11.4 and D-544's Rationale | `8663dbd1` |
| this record | `00dfae79` |
| the code | `b177a09a` |

| the review's ruling in D-544 and §12.7, and the review's record | `472d24b1` |
| the review's fixes | `ec118d9d` |
| the fixer's evidence, in this folder | `6b19e2f0` |
| the delta's verification, and its one figure in D-544 | `9e344523` |
| the assertion the user approved from the reviewer's remark | `c9f3e10a` |

- None is pushed.
- The fixer's gate passed on the content of `ec118d9d` with 13 766
  assertions in 37 files.
- The user read the record and approved landing the code on 2026-12-21.
- The gate passed on `b177a09a` with 13 764 assertions in 37 files.
- Left: the gate on the tip to be pushed, the push when the user asks, and
  the scratch. The tip also holds commits of two other sessions:
  `8bf5864f`, staging's rulings, and `38b835f9` and `dc1a05c4`, the
  generators' helpers, whose gate passed with 13 767 assertions.
- The scratch to clear after the push, all under `../Redstone.jl-worktrees/`
  on the machine that ran the work: the worktrees `drain_compile/wt`,
  `drain_compile/review` and `generator_audit/wt`, by `git worktree remove`,
  and the folders `drain_compile/probes`, `drain_compile/review_probes`,
  `drain_compile/fix_probes` and `generator_audit/probes`. What the record
  rests on is already in this folder and in
  `../../reports/20261221_generator_compile/`.

## Rulings of the readings round, 2026-12-21

The user approved all six as the coordinator recommended them.

- **R1. A door compiles each drain thunk.** The thunk's type holds the run's
  trace, which only a door creates, and a door follows every roster change
  (D-522).
  - Rejected: `attach!`, where the trace's type is unknown.
  - Rejected: the advance's entry, ahead of the pacer's anchor. It adds a
    lookup per writer to every `step!`.
- **R2. Every door pays, and no keyword turns it off.** A session that opens
  a run and never advances pays the compile for nothing, once per process,
  per writer type and per trace switch. A later door's call costs 0.005 to
  0.02 ms.
- **R3. The replay door compiles one replay thunk per recorded writer, and
  the live drains too.** The live ones serve `live!` and the recording's
  end. The call sits in `_open_run!`, since the thunk's argument type is the
  run's trace.
  - Rejected: compiling in `_compile_feed` for both trace types, one of them
    unused.
- **R4. `precompile`'s result is ignored.** Where it returns `false` the
  frame compiles the thunk, as it did before.
  - Rejected: an `InternalInvariant` at the door, which fails a door over a
    latency.
- **R5. §11.4 and §12.7 state the rule, §9.7's compile-cost passage points
  to it, and it takes a new log entry.** §9.7's three measures reduce a
  cost, and this rule places one. §11.4 already says that the drain's
  compile is incurred at stopped-sim points.
- **R6. The pins take writer widths no other test drains**, 21, 23 and 25
  `Float64` faces. A test that later drains one of them makes its pin fail
  loudly.
  - Rejected: a fixture with a port type of its own, which joins
    `test_build.jl`'s `Dual` sweep.
  - Since the review's fix the widths are 20, 21 and 23 in the roster pin,
    and 18, 22, 24, 25 and 27 in the replay pin.

## The cold review, 2026-12-21

An independent high-tier agent read `b177a09a` cold in a worktree at
`2adac9ff`. Its gate passed with 13 764 assertions, and it edited nothing.
Its probes of the first finding are in `probes/`: `paced_replay.jl`,
`paced_replay_devices.jl`, their outputs and `candidate_cure.out`.

- **F1, a defect: a replayed frame still compiles per writer type.**
  `_replay_drain!` calls `_discard_staged!` once per rostered writer and once
  for the harness writer, through abstractly typed values, so the first
  replayed frame compiles one method per writer type. A first paced replay
  with two `Pad`s and a `TailProbe` carried 79 to 99 ms of debt, and none
  with the discards compiled first. No probe of the builder paced a replay.
  - **R7. The replay door also compiles `_discard_staged!` for each
    writer.** The user ruled it on 2026-12-21, over narrowing D-544's and
    §12.7's wording. It is the same ruling on the path it missed, and its
    cost follows R2. D-544 and §12.7 carry the clause.
  - A trap for its pin: `replay!` to boundary 0 compiles `_discard_staged!`
    in its tail, in `_discard_late_staging!`, cure or not.
- **F2, F3, F4, missing tests.** A `_precompile_feed` that stops after the
  first recorded writer passed the pins, as did a `_compile_drains!` that
  compiled the first device alone, and one that skipped the devices at a
  replay door. Accepted: a second recorded writer, a second device, and a
  device in the replay pin.
- **F5, §11.4 said the compile is incurred "at stopped-sim attach points"**,
  beside D-544's door. Accepted: "attach" goes.
- **F6, two statements of D-544's Rationale lacked their basis.** The
  300-face run with the trace off was not run with the patch on the tip. The
  reviewer measured it at 0 (`probes/paced_first_300_off.out`). The 1.2 % is
  from `11b68e95`, which the paragraph now names.
- **F7, the bullet's lead in `../../pending.md` is false since the code
  landed.** The bullet retires at the close.
- **F8, `_open_run!`'s citation tag** lacks §12.7 and D-544. Accepted.
- **Acceptable survivors.** Dropping `_precompile_feed`'s `BitSet` skip: a
  repeat call compiles nothing and costs about 0.005 ms. Compiling only the
  records past the feed's cursor: a record before it never applies in that
  run.
- Found sound: no drain or replay thunk compiled inside an advance on any of
  the four doors, with the trace on and off, with devices, or in a
  continuation by `live!` or by the recording's end. `precompile` returned
  `true` for every face type tried, and a door called from an older world
  left the frame nothing to compile.

### The delta, verified

The reviewer, resumed with its context, read `472d24b1` and `ec118d9d` and
reran mutants on a scratch copy (`probes/review_delta_mutants.out`,
`probes/review_delta_paced.out`). It did not rerun the gate, which the fixer
had.

- F1 to F6 and F8 are closed, and D-544's Position and §12.7's paragraph say
  what `_precompile_feed` does.
- One docs mismatch, fixed: the harness-only figure of the discard, 4 to
  10 ms, holds with the trace on. With it off at 300 faces the reviewer read
  4 to 13 ms. D-544's Rationale now says "the trace on".
- The `DoorProbe` pin is sound. `_init_devices!` calls a device's `init!` on
  the caller's task, past the door and ahead of every device task and frame,
  so the thread layout cannot reorder it. The pins pass under `-t 1`.
- Eight mutants of its own: seven go red, among them every door compiling
  the discards, the discards compiled for the abstract `Writer`, and the
  discards compiled past the devices' `init!`.
- An acceptable survivor: no discard compiled under `trace = false`. The
  discard's signature does not hold the trace, so only a branch on the trace
  written on purpose would bring it about.
- A remark, taken on the user's word: the replay pin's name says the
  replayed frames compile none, and no assertion reread the discard's count
  after the frames. The pin now asserts `discards() == discard_count + 3`
  after them. It compares with the door's count, since `step!` calls the
  device's `init!` again and refreshes what the probe found.

## The shape built

`patches/prototype.patch`, 23 source lines in three files, on `88fd25c3`.

- `_compile_drains!` (`src/roster.jl`) calls `precompile(thunk, ())` on each
  rostered writer's thunk and on the harness writer's, as it builds them.
- `_precompile_feed` (`src/trace.jl`), new, calls
  `precompile(record.thunk, (typeof(trc),))` on the first record of each
  recorded writer. A writer's thunks share one type, so one call serves all
  its records. A `BitSet` holds the writers done.
- `_open_run!` (`src/sim.jl`) calls it after `_compile_drains!`, where a
  feed is attached. All four doors open their run there, and it is the first
  point that holds the run's trace.

- Since the review's fix, `ec118d9d`, `_precompile_feed` takes the plane
  too. After the thunks it calls
  `precompile(_discard_staged!, (typeof(writer), DiagCell, Int))` for each
  rostered writer and for the harness writer (R7). It runs only where a feed
  is attached, so a live door compiles no discard.
  - Rejected by the fixer: `_compile_drains!`, which runs at every door and
    would need a flag for replay, and a helper of its own beside the two.

## The figures

Measured on the tip, the real tree at `853d9be0` and the worktree with the
patch, in two fresh processes each (`probes/tip_figures.out`). The harness
writer has `Float64` faces, and a paced run has frames of 10 ms. Times are
in ms.

| | 4 faces, trace on | 4, off | 300, on | 300, off |
|---|---|---|---|---|
| a first paced run's debt, no cure | 4.0 to 4.4 | 0 | 748 to 750 | 489 to 496 |
| the same with the patch | 0 | not run | 0 | not run |
| a replay's first applied record, no cure | 13 to 16 | 3.1 | 760 to 769 | 489 to 494 |
| what the door pays | 16 to 19 | 6.3 to 6.4 | 756 to 764 | 496 to 504 |
| what a later door pays | 0.004 to 0.005 | 0.005 to 0.006 | 0.005 to 0.006 | 0.006 to 0.007 |

- With a `Pad` and a `TailProbe` rostered and the trace on, a first paced
  run's debt is 26 ms at 4 faces and 286 to 303 ms at 300 with no cure, and
  0 with the patch.
- A replay's first applied record with the cure was measured before the
  generators' fix only, through the probe's own `precompile`: 0.01 to
  0.04 ms (`probes/first_drain.out`). On the tip the pin stands for it.
- The gate on the worktree at `88fd25c3`: 13 764 assertions in 37 files, 0
  failed (`probes/gate.out`). The baseline at `11b68e95` had 13 754, and the
  ten more are the two pins.
- The files' summed times, baseline against the patch on `11b68e95`: 625.4 s
  and 633.2 s, with single files moving 2 to 4 s both ways.
- The figures of `probes/first_drain.out`, `probes/paced_first.out` and
  `probes/paced_device.out` predate the generators' fix, which took about
  20 ms off every writer type with the trace on.

## What the tests pin

Both pins read `test_build.jl`'s `specialization_counts` as deltas, on
writer widths that no other test drains. A script reverted each compile site alone.

| pin | what it asserts | the mutant that turns it red |
|---|---|---|
| `test_roster.jl`, "a door compiles every writer's drain, and the run's frames compile none" | `init!` adds two specializations each to `_drain!`, `_apply!` and `_record!`, for a device writer of 21 faces and a harness writer of 23. Two frames that drain both add none. A door under `trace = false` adds two to `_drain!` alone, and its frames none. | no `precompile` of a device writer's thunk: 4 red. No `precompile` of the harness writer's: 5 red, one of them in the replay pin. |
| `test_trace.jl`, "replay!'s door compiles each recorded writer's thunk, and the replayed frames compile none" | `replay!` to boundary 0 adds one each to `_record_and_apply!`, `_apply!` and `_record!`, for a recorded writer of 25 faces. The two replayed frames add none. A replay under `trace = false` adds two to `_record_and_apply!` alone, the recorded writer's and the harness writer's drain. | no call of `_precompile_feed`: 4 red. |

- The pins show that inference reached each function at the door. They do
  not show native code. The paced probes show that: a compile left for the
  frame would be a debt.
- No test covers `precompile` returning `false` (R4). Nothing in the suite
  makes it do so.

### After the review's fix

The table above describes `b177a09a`. In `ec118d9d` the roster pin has two
devices and the replay pin two recorded writers, the second with its first
record in frame 2, and two devices. A new device fixture in `test_trace.jl`,
`DoorProbe`, reads the discard's specialization count from its `init!`,
which an advance calls past the door and ahead of the first frame top. The
advance's tail discards too, in `_discard_late_staging!`, and would compile
what the door left, so a count read after `replay!` returns proves nothing.

`probes/mutants.jl` runs each mutant alone in a fresh process, and
`probes/mutants.out` is its output. None survives.

| mutant | red |
|---|---|
| no discard compile | the probe's count, `1 == 4` |
| no device writer's discard, no harness writer's, only the first device's | the probe's count |
| only the first device's thunk compiled | 4 in the roster pin, 1 in the replay pin |
| `_precompile_feed` stops its thunks after the first writer | 4 in the replay pin |
| no device drains at a replay door | 1 in the replay pin, under `trace = false` |
| no `precompile` of a device writer's thunk, or of the harness writer's | 4 in the roster pin, 1 in the replay pin |
| no call of `_precompile_feed` | 5 in the replay pin |

A first paced replay with two `Pad`s and a `TailProbe` carries no debt on
the fixed tree, in three fresh processes
(`probes/paced_replay_devices_fixed.out`). It carried 79 to 99 ms before.

## Bookkeeping

- `src/roster.jl`, `src/sim.jl`, `src/trace.jl`, `test/test_roster.jl`,
  `test/test_trace.jl`: the patch.
- `design/pending.md`: the door's bullet retires with the code's commit. No
  deviation was listed, so none retires.
- `sim` is in the routing table's last row, so the commit's routed run is
  the gate.
- The inspector calls none of the names touched, and the descriptor's format
  does not change, so it takes no pin bump.
- No docstring of an exported name changes.

## Out of scope

- Chunking the scatter (D-544's last rejection).
- The audit's two rewrites, the next bullet of `../../pending.md`.
- The first `stage!`'s compile on the caller's task, on staging's bullet in
  `../roadmap_publication_garbage.md`.
- The compile of a device's own code on its task.

## The cold review's charter

An independent high-tier agent reads the increment cold, with an open mind,
and an empty review is acceptable.

- The commits: the code's commit, and of the docs `88fd25c3` and `8663dbd1`.
  `b6891594`, the generators' loose fix, is in range and may be read too.
- It checks the code against §11.4, §12.7 and D-544, and against
  `../../rules/code_rules.md`, the comment and naming rules included.
- It looks for a door or a path that hands the loop a thunk that
  `_compile_drains!` or `_precompile_feed` did not compile: each of the four
  doors, `replay!` under `restore = false`, a replay continued by `live!`
  and by the recording's end, a recorded writer with no record after the
  feed's cursor, and a run under `trace = false`.
- It asks whether `precompile` can return `false` or compile for a world the
  loop does not run in, and what a door then costs.
- It reverts each compile site alone on a scratch copy and shows a pin go
  red, and names any survivor.
- It runs the gate on the Julia floor that `Project.toml` declares.
- Its probes stay outside the tree, and it edits nothing.

## Found beside the increment

Looked into on 2026-12-21, at the user's request. The figures are the
compile of types new to the process, from `probes/width_scaling.out` and
`probes/record_fixed.out`, two runs each.

- **The drain's compile grows a little faster than the writer's width.**
  With the trace off the thunk is the scatter `_apply!`. It costs about
  0.7 ms a face up to 64 faces, 1.3 ms at 128 and 1.7 ms at 512: 55 ms at
  64 faces, 398 ms at 256, 890 ms at 512. About 90 % of it is LLVM. The
  trace adds a floor of about 35 ms and 0.9 ms a face, in step with the
  width.
  - An earlier line of this file and of the bullet read the growth off "one
    writer of 300 faces, 760 ms, against two of 150, 325 ms together".
    That was wrong. The two writers of `probes/paced_device.jl` have one
    type, since a cell's address holds its offset in a field, so their
    thunks compile once. One writer of 150 costs about 330 ms.
  - A scatter that hands each run of 16 faces to a function barrier, as
    three sliced tuples, compiles 2 to 3 times faster from 64 faces up, and
    the whole thunk 25 to 35 % faster with the trace on: 646 ms to 406 ms at
    256 faces. Its inference then grows faster than the width, 35, 110 and
    400 ms at 128, 256 and 512 faces against 19, 38 and 100. It allocates
    nothing. A dense scatter of 512 faces takes about 250 ns against 125 to
    166 ns, on a timer of 41 ns.
  - The coordinator's reading: not worth an item. A door pays it once per
    process, the gain at 300 faces is about 290 ms, and it costs the frame
    path a slower scatter. A cure that removed the growth would nest
    `Batch` in chunks, which reaches staging, the merge, the trace's write
    and replay.
- **The trace's write has a floor of about 20 ms per writer type that a
  loop removes.** `_record_size` and `_store_entries!` (`src/trace.jl`)
  build their statements in a comprehension and a `map` whose bodies read
  `fieldtype(V, i)`. The closure captures `V`, a type, so it is a type of
  its own per batch type, and the `collect` over it compiles again for
  each. Each piece costs 13 to 15 ms at 4 to 16 faces. With the statements
  pushed in a `for` loop each costs 3 to 5 ms, and the pieces of a writer
  of 8 faces fall from 42 ms to 23 ms. The slope per face does not change.
  `_apply!` and `_merge` capture no type and have no such floor.
  - The user ruled the rewrite on 2026-12-21, as a loose fix in a commit of
    its own. It has no pin, since the closure's type cannot be named, and a
    return to the comprehension survives the suite. The trap is an authoring
    caveat in `../../rules/code_rules.md`. The routed files passed with 1976
    assertions.
  - The other generated functions of `src/` went to an audit by a high-tier
    agent, at the user's request. Its record is
    `../../reports/20261221_generator_compile/report.md`. It found the trap
    in one more place, `_bundle_expr` in `src/executor.jl`, and a larger cost
    of another kind, the four expression builders of `src/leaves.jl`, which
    compile again per type they walk. Nothing in it is ruled.
- **`_record!` inlines the page's growth into every writer type's body.**
  Behind a function that takes no batch, `_record!` compiles in 5.5 ms
  against 9 ms, and the thunk gives most of that back. No gain.
- **With two devices rostered, a first paced run at 4 faces carried 70 ms of
  debt**, where one thunk of that width compiles in about 40 ms
  (`probes/paced_device.out`). The cause was not looked for. A device's
  task compiling its own code at the same time is the likely one. With the
  doors' compile the debt is zero.
- The first `stage!` on a writer type compiles on the caller's task. It is
  on staging's bullet in `../roadmap_publication_garbage.md`.
