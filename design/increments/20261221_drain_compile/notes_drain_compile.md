# The drain's compile at the door: the increment's notes

The first bullet of `../../pending.md`'s work order on 2026-12-21. The
prototype is the implementation, so this file is the increment's record and
there is no brief. It holds the rulings and what the spec and the log do not
carry.

## State, 2026-12-21

Stage reached: the readings are ruled. The probes, their outputs and the
prototype's patch are committed beside this file as `5857467a`. The record's
other sections, the docs commit and the code are left.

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
