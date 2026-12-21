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

- The drain's compile grows faster than the writer's width. One writer of
  300 faces costs 760 ms with the trace on, and two of 150 cost 325 ms
  together (`probes/paced_first.out`, `probes/paced_device.out`).
- The first `stage!` on a writer type compiles on the caller's task. It is
  on staging's bullet in `../roadmap_publication_garbage.md`.
