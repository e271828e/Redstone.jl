# Prototyper's notes: the table's type as a parameter

Worktree `wt/` detached at `31da09d9`; probes in `probes/`; gate logs beside.
Julia 1.13.5. Brief: `design/increments/20261218_table_type/prototype/prompt.md`
(real tree).

## Milestone 0, 2026-12-18: reading done, base gate launched

- `Pkg.instantiate()` under `--project=examples/test` done (without
  `JULIA_LOAD_PATH="@"`, which cannot load Pkg).
- Base gate: `gate_base.log` (command of code_rules.md "The gate").
- D-537 is the next free number (last entry D-536).
- D-534's Position does not say `Simulation` takes one parameter. That ruling
  lives in `design/increments/20261216_model_stepper/notes_model_stepper.md`,
  "Rulings, 2026-12-16". So the new entry relates to D-534 but amends no
  sentence of it.
- The spec says nothing today on who holds the table's type. §12.6 "The run
  and the simulation" lists `Simulation`'s four fields; §11.2 the `latest`
  reference; §11.6 the handle.
- Inspector (`RedstoneInspector.jl` at `ba01225`): only `Simulation(...)`
  constructor calls; no type spelled. No break expected.

## Milestone 1: base figures, the shape built

- Base gate (`gate_base.log`): 13 658 assertions, all pass, exit 0.
- `base/` is an rsync copy of the untouched worktree (no `.git`), for the
  base side of every probe.
- Built (diff in `wt/`):
  - `Snapshot{ST<:SignalTable}` (was `S`), `Published{ST}` with
    `latest::Union{Nothing,Snapshot{ST}}` (dataplane.jl).
  - `DataPlane{ST}`, `published::Published{ST}`, constructor
    `DataPlane{ST}(layout)` (roster.jl).
  - `DeviceHandle{B,G,ST}`, `published::Published{ST}`; `_record_received!`
    gone, its line inlined in `wait_next_snapshot` (devices.jl).
  - `Simulation{M,ST}`, `data_plane::DataPlane{ST}`, one inner constructor
    `Simulation(model, control, run)` that reads `ST` off
    `typeof(model.exec.table)` and builds the plane; the keyword constructor
    calls it (`M` dropped from its signature, unused). `_stop_hit` reads
    `latest(sim)` with no assertion (sim.jl).
  - Roster untouched: `RosterEntry.handle::Any`, `_handle`'s `::DeviceHandle`.
  - `publish!`'s re-read kept: `probes/publish_reread.jl` shows passing the
    local costs a second box, 976 -> 1200 B a publication (1000-frame run
    976 400 -> 1 200 400 B).
- Probe `probes/infer.jl` (base `infer_base.out`, proto `infer_proto.out`):
  - base: latest(sim), latest(handle), wait: `Union{Nothing,Snapshot}`;
    take-then-gather `Any`; device gather 80 B a pass; wait dynamic call
    `_record_received!`; publish! one dynamic call, `log!`.
  - proto: all three `Union{Nothing,Snapshot{SignalTable{…}}}`;
    take-then-gather `Float64`, wait-then-gather concrete NamedTuple; device
    gather 0 B; wait past 511 0 B, no dynamic call; `_stop_hit` 0 B, no
    dynamic call; publish! still only `log!` dynamic, 1344 B both trees.
- Tests: +4 dataplane (types and inference), +2 devices (wait past 511),
  readers' gather pin now through `latest(handle)` with no barrier. Subset
  `dataplane devices readers roster`: 1030 pass.
- bitid base: `probes/bitid_base.out`, 23 670 lines.

## Milestone 2: docs drafted, mutants launched

- Spec: §11.2 (the `latest` reference holds one table type), §11.6 "The
  device handle" (the handle's type carries the table's, after the binding's),
  §12.6 "The run and the simulation" (bold ruling: two parameters, model
  first; constructor reads the table's type off the model).
- Log: D-537 "Carry the signal table's type from the `Model` to the
  periphery". No "Amends" line: D-534's text never says one parameter.
- code_rules.md: the `Simulation{M}` caveat after the `SMatrix` one.
- Battery from `design/`: linkify (no-op on rerun), check_refs, check_rows,
  check_glossary --strict, check_bold all OK.
- `comment_check.jl` on the four touched src files: OK.
- Mutants: `probes/mutant.py` (six), driver `probes/mutants.sh`, results in
  `probes/mutants.out` and `probes/mutant_<name>.log`, run against
  `dataplane devices readers`.
- Seams taken (see report): letter `ST` (as `NT<:NamedTuple`), Snapshot's
  `S` renamed `ST`; derive in the inner constructor, no check;
  `DataPlane{ST}(layout)`; handle `{B,G,ST}`; roster untouched; no show change.

## Milestone 3: mutants, first round (`probes/mutants.out`)

Against `dataplane devices readers`:
- plane_untyped: 1 failed (dataplane, `latest(sim)`'s return type).
- handle_untyped: 41 errored. `ST` then sits in no field, so `attach!` cannot
  build the handle. Replaced by `handle_unparameterized` (the base's handle).
- sim_abstract (`ST = SignalTable`): the package fails to precompile, a
  `convert` of a concrete snapshot into `Published{SignalTable}`. Caught by
  the load itself.
- published_untyped: 5 failed (3 return types, wait 0 B, take-then-gather 0 B).
- handle_param_first: 1 failed, 41 errored (`DeviceHandle{<:Enumerated}`
  and `check_device`'s `DeviceHandle{typeof(b)}` no longer fit).
- record_dropped: 2 failed, the pre-existing "a wait never returns a
  publication the device received" testset.
Added after: test_localization's frame-loop testset gains a watched model
(an honoured requester that never holds), pinning `_stop_hit` at 0 B a
frame. Second round `probes/mutants_named.out` adds `localization`.

## Milestone 4: second mutant round, gate on the prototype

- `probes/mutants_named.out`, files `dataplane devices readers localization`:
  handle_unparameterized 4 failed (test_dataplane.jl:143, :144,
  test_devices.jl:383, test_readers.jl:662); plane_untyped 2 failed
  (test_dataplane.jl:142, test_localization.jl:434); published_untyped 6.
- Gate on the prototype (`gate_proto.log`): 13 666 assertions, all pass,
  exit 0. Base 13 658, +8 (dataplane +4, devices +2, localization +2).
  `precompile` passes (0 Redstone methods compiled after the workload);
  `build`'s specialization pins pass (658).
- Examples' runner launched: `examples_proto.log`.

## Milestone 5: examples, trajectories, allocations, precompile time

- Examples (`examples_proto.log`): 344 pass, exit 0.
- Trajectories (`probes/bitid.jl`, outputs `bitid_base.out`,
  `bitid_proto.out`): `cmp` identical, 23 670 lines a tree. The sibling's
  paths under RK4, Heun, BS3, plus a device staging and gathering through its
  handle frame by frame, and a localized stop request (`overloaded()`).
- Allocations (`probes/alloc.jl`, `alloc_base.out`, `alloc_wt.out`): warm
  `frame!` and every phase body at Float64 and LinearizeDual 0 B on both
  trees, each backend, localized and plain. Paced run (pace 1, 1 ms frames)
  with a device that waits and gathers each publication, slope over 500 and
  1500 frames: base 1499.1 B a frame, prototype 1403.1 B a frame, 96 B a pass
  less (both trees allocate the snapshot by design).
- Precompile time (`probes/precompile_time.sh`, `precompile_time.out`,
  forced `Base.compilecache`, 3 a tree): base 14.8 14.9 14.9 s, prototype
  14.8 15.0 15.0 s.
- First use (`probes/firstuse.sh` -> `firstuse.out`): launched; the first
  attempt failed on my probe (init! without the root input), fixed.

## Milestone 6: first use, state at the stop

- First use (`probes/firstuse.sh`, `firstuse.out`, ten fresh processes a
  tree alternating, `--startup-file=no`, load average about 3): medians
  [min, max] in s.
  | | load | first Simulation+init!+run! | first attach!+init!+paced run! |
  |---|---|---|---|
  | base | 0.235 [0.234, 0.651] | 1.090 [1.084, 1.106] | 0.702 [0.697, 0.702] |
  | prototype | 0.236 [0.234, 0.239] | 1.114 [1.109, 1.120] | 0.699 [0.698, 0.703] |
  The attach column includes 0.5 s of paced wall time on both trees.
  +24 ms on the first run. `--trace-compile` lists 93 Redstone statements on
  the prototype against 96 on the base (gone: `_record_received!`, a
  dynamic `gather`, a dynamic `stage!`). Likely cause, not proven: the
  methods taking a `DataPlane` (`_claim`, `reclaim!`, `_writer_schemas`,
  `_compile_drains!`, `_report_log_memory!`, `report_thread_budget!`,
  `_register_tasks!`) were compiled once in the image for the one concrete
  `DataPlane` and now specialize per table type. Not probed further; an
  `@nospecialize` on the door-time ones is the candidate cure.
- Everything is built, measured and pinned. Nothing handed on in the code.

## Revision round (coordinator, 2026-12-18): readings a-h stand

- The table's type is keyed by the set of leaf eltypes only (`initial_blocks`
  over name-sorted `layout.sizes`), not by the model's structure. Models of
  `Float64` leaves alone share one table type.
- 1a, per table type (`probes/firstuse_multi.jl`, `.sh`, `medians.py`, output
  `firstuse_multi_pre.out`, ten processes a tree): medians [min, max] s
  for A (PID loop), B (another Float64-only loop, same table type as A),
  C (a Comparator's Bool output, a new table type):
  base 1.014 [1.001, 1.017] / 0.796 [0.785, 0.807] / 1.241 [1.223, 1.310];
  proto 1.038 [1.024, 1.052] / 0.798 [0.785, 0.804] / 1.266 [1.253, 1.275].
  So +24 ms, +2 ms, +25 ms: the cost repeats per new table type, not per model.
- 2: `probes/publish_assert.jl`. Without `::Snapshot` the re-read infers
  `Union{Nothing,Snapshot{ST}}`, with it `Snapshot{ST}`; bytes equal, 976 B a
  publication, 976 400 B over 1000 frames, both. Kept by the coordinator's
  criterion (not concrete without it).
- 3: grep found no further recovery. Hits: `log!(…::Snapshot)` (kept, item 2),
  `_handle`'s `::DeviceHandle` (kept, roster unchanged), `gather(::Snapshot,
  @nospecialize(other))` (a signature), `@noinline` barriers in executor.jl,
  table.jl, conditions.jl, build.jl and `_mapped_log` (none about an untyped
  snapshot or table). Nothing removed.
- 1b: cure `probes/cure.py` (apply; `--revert` undoes): `@nospecialize` on
  the plane in `_claim`, `reclaim!`, `_writer_schemas`, `_compile_drains!`,
  `_report_log_memory!`, `report_thread_budget!`, `_register_tasks!`, and a
  two-line trap at `DataPlane`. All run at attach, detach, a door or a run's
  start; none per frame or per publication; none reads `published`.
  Measuring: `firstuse_multi_cure.out`, `firstuse_cure.out`.
- Gate wall times from the logs' `Redstone:` lines: base 326.8 s, prototype
  278.8 s (same machine, different load).
- 1b results, medians [min, max] s, ten processes a tree, alternating:
  cure v1 (`@nospecialize` only): `firstuse_multi_cure.out` A base 1.027 /
  proto 1.042 (+15), B 0.808/0.808, C 1.252/1.264 (+12);
  `firstuse_cure.out` first run 1.075/1.090 (+15), attach 0.697/0.696.
  `probes/plane_specs.jl` showed four of the seven still specialized on the
  table type (inference specializes anyway).
  cure v2 (plus `Base.@nospecializeinfer`, `probes/cure.py` as it stands):
  `plane_specs.jl` then lists none of the seven; `firstuse_multi_cure2.out`
  A 1.026/1.042 (+16), B 0.807/0.799, C 1.249/1.264 (+15);
  `firstuse_cure2.out` first run 1.075/1.093 (+18), attach 0.696/0.716 (+20).
- Verdict: the cure is reverted whole (`probes/cure.py --revert`). It
  recovers at best 9 of 24 ms and the inference-free variant costs 20 ms at
  the first attach. The worktree is back to the gated diff (same stat, 0
  `nospecialize` in roster.jl), so the gate, the examples and the mutants
  were not rerun.
