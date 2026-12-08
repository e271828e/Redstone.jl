# Code map

One entry per file of `src/` and `test/`, in alphabetical order by path:
which constructs live where, and the sections they answer to. For more, read
the file itself and the sections it cites. The rules the code is written to
are `rules/code_rules.md`; what the code still owes the spec is `pending.md`.

An entry names constructs and cites their sections. It may also state a fact
that spans files, which a reader of the one file cannot see. How a construct
behaves belongs in its docstring or in a comment at the site, never here. An
increment edits an entry only when a construct appears, moves or goes, or
when its citations change.

## What is real here

### `ext/RedstoneComponentArraysExt.jl`

The package's one extension, loaded with ComponentArrays, its weak
dependency in the root `Project.toml`. It adds the one method of
linearize.jl's `labeled`: the arrays of a `Linearization` as component
arrays over axes built from the label tuples, except an array whose tap
lists are all empty, the data unwrapped first (D-475). The suite loads ComponentArrays in `test/test_linearize.jl`, so
every test file runs with the extension loaded.

Spec: §14.10, D-475.

### `src/Redstone.jl`

The package module: the dependencies and the include order the other files load
in: leaves, diagnostics, declare, assembly, structure, store, executor, build,
readers, deployment, dataplane, checkpoint, trace, roster, bindings, control,
devices, conditions, model, stepper, frame, trim, linearize, sim, show,
descriptor, library, precompile. The module's `__init__` stays in
linearize.jl, beside the `labeled` whose hint it registers.
The model layer sits between the executor layer and the runtime, by the rule
in the `src/model.jl` entry.

### `src/assembly.jl`

- Class by declaration shape `classify`, and `_contract`, which reads a
  contract at nominal with its pins stripped (D-263).
- Children and containers, with their collision family. `_children` calls
  `_named_child!` on each child name, each container's field name, a
  transparent one's included, and each key, which refuses a name that is no
  identifier as `IllegalName` (§8.5, D-511). `_check_transparent` refuses a
  tuple container as
  `TransparentContainerUnknown` `:tuple`, and `_container_fields` lists the
  `NamedTuple` containers alone (§8.5, D-211, D-511).
- Paths and §6.1's one-level rule.
- The store-shape read ahead of the classifier in the walk, `check_store_form`,
  which refuses `(;)` as `EmptyStore` and reads that primitive no further
  (§8.2, §9.1, D-438).
- The tier classification `classify_tier` (§8.2), in its own section. It
  records what it finds instead of throwing, the walk reads the tier beside
  the class, and the store decides the tier. It records
  `StatelessWithoutOutputs` and runs the pinned-entry check, both from D-263,
  and holds `IllegalPortType`'s `:mark_on_port` arm, a `NoFeedthrough` in
  `y_types`, its nested-marker arm over either marker (D-265), its arm for
  a marker without its type and its not-a-type arm, a contract declared
  `nothing` kept as one bare entry for it, all on both tiers, each input
  entry read under its top `NoFeedthrough` (§8.2). Its `:scalar_bound` arm,
  on the continuous tier alone, refuses an unpinned entry whose type
  parameters cannot follow the scalar, tested at the marker (D-506).
- Beside it the shape helper `store_fields`, a store's pairs in the keyed form,
  a bare store's one pair under its letter `x`, `s` or `m` and none for
  `nothing`, which build.jl reuses (D-438). The store isbits check
  `check_stores` (§7.3, D-231), the state-leaf vocabulary check
  `check_state_leaves` (§7.1, D-094) and the name check `check_store_names`,
  over a store's keys and the fields leaves.jl's `misnamed_position` finds in
  an `s` or `m` value (§8.2, D-511), iterate it, all taking the component
  unspecialized (D-289).
- `_contract`, a contract at nominal in the keyed form, a bare contract's one
  port under its default face `u` or `y`, read by `pairs` and `haskey` as any
  contract (§8.6, D-437). `check_contract_names` refuses a contract key that is
  no identifier as `IllegalName` (D-511).
- §13.3's `resolve`/`resolve_terminal`/face-list primitives `input_faces` and
  `output_faces`. `resolve_terminal` reads the child segment alone, a
  container element's included, as a child with no port, its name `nothing`,
  which `resolve_source` and `resolve_dest` refuse as `UnknownPort` with that
  side's faces; the face lists list a bare contract as `u` or `y` (D-437). The walk records each assembly's evaluated face lists in
  `StructureDraft.faces`, and `flatten_tree!` binds them as `WALK_FACES` around the
  walk, so the primitives read them once per call (Appendix C) and evaluate a
  body only outside a walk, where they check its shape as the walk does
  (D-477). Beside it `flatten_tree!` binds `WALK_CHILDREN`, a
  fresh cache of each assembly's child list, so endpoint resolution derives a
  list once per walk rather than once per endpoint (§9.7). The two memos and
  `_walked_children` sit in the section before `Group`'s, read by the primitives
  here and bound by the walk in `structure.jl`.
- §8.8's `input_passthrough`/`output_passthrough`, with the three exclusive
  selectors `except`, `only` and `select`, and `EmptyFaceSelection` through the
  channel (D-251). A bare face is labelled as any face (D-437). The default
  `sep` is `_`, and neither `sep` nor `prefix` is checked (D-511).
- The anonymous assembly `Group`, with `_entries`, its copy constructor and
  `_declared`, which calls a wire field that holds a function (D-473),
  written through the
  assembly declarations alone. No build step names it, and `precompile.jl`'s
  workload is its one caller in `src/` (§8.5, D-184, D-472). Its three wire
  declarations and `_declared` take the group unspecialized, so a new root
  type compiles none of them again (§9.7, D-289).
- The class and child readers, the path resolvers and the build primitives
  take components, assemblies and the root unspecialized, and `_children`
  reads a container through `_elements` and `_element_keys`, so a new
  component or root type compiles none of them again (§9.7, D-289).

Spec: §6.1, §7.1, §7.3, §8.1, §8.2, §8.5–§8.8, §9.1, §9.7, §13.1, §13.3,
§14.2, Appendix C, D-061, D-094, D-130, D-171, D-184, D-207, D-209, D-211,
D-212, D-231, D-251, D-263, D-265, D-289, D-437, D-438, D-472, D-473, D-500,
D-506, D-511.

### `src/bindings.jl`

- `TableBinding`.
- `map_input`, generated over the datum's keys with one `_map_channel` call
  each, and the conditioning helper `_condition`.
- The output side's convention name `map_output`, declared for the loop idiom
  with no method.
- The binding reads' contract checks, and `_compile_binding_reads`, which
  resolves the reads through readers.jl's `_compile_reads` for a table source
  at the root (D-406).

Spec: §11.2, §11.4, §11.6, §14.4.

### `src/build.jl`

- `build` owns the structure step's one throw.
- `build` runs the trial binding right after the walk, ahead of the first
  barrier, so its refusals join the walk's in one throw (§9.1, D-465).
- `build` binds the warning channel once around its three steps (D-250):
  - a `DiagnosticError` leaving the build is rewrapped with the warning list
    and with the `Structure` when the throw left past the structure step, a
    requested activation's included (D-434); any other throw passes unchanged;
  - a completed build logs each warning once at return.
- `build` and the probes take components and the root unspecialized, and
  each per-component frame reads the instance inside rather than capture it,
  so a new component or root type compiles none of them again (§9.7, D-289).
- The wire pass (D-236) checks both type clauses, at `Float64` and at the
  marker scalar. It retypes the contracts at each. It also fixes the
  root-input type, which has two refusals, `AbstractAtRoot` and
  `RootInputTypeConflict`. An unpinned continuous abstract co-consumer of a
  root input takes the walk clause against its declared type, refused as
  `WalkingFaceAtFrozenEntry` with an empty producer path (D-506). A wire
  whose two declarations differ at the marker where no leaf does, as a
  `Ptr{Float64}` into a pinned entry, walks nothing: the pass admits it and
  placement refuses the port.
- The probe and the event probe. The dead-stage rule applies at both stage
  probes. `cell_layout` synthesizes each root input's probe value at its
  declared type and lifts it to the cell with `_embed`. It turns the chain's
  `ProbeValueMiss` into `MissingProbeValue`, collected, and fills the face into
  its `UserCodeFraming`, fail-fast (§9.3, §13.2). The lift calls no
  constructor, so it has no frame (§7.1, D-507).
- `ProbeTag`/`ProbeDual`, the canonical probe scalar (§9.4).
- The probe's embedding of products and of root inputs' probe values, `_embed`,
  which rebuilds a value as a gather does.
- The return checks `_check_derivative`, `_check_update`, `_check_state_write`
  and `_check_handler` hold a return to the declared shape, bare or named,
  a bare store's failure on its letter (§9.5, D-438).
- A bare contract in the bookkeeping: `Decls` holds each contract in its
  declared shape, a bare one its one type, which `is_bare` reads, and
  `keyed_ins`/`keyed_outs` give the keyed form, a bare port under `u` or `y`.
  The products are keyed; `_keyed_return` keys a stage's bare return by the
  declared shape and `_bundle_side` hands a bare side's bundle field its
  value, so the stage probes hold a bare return to its port's type alone
  (§5.2, §9.3, D-437).
- The feedthrough graph, the builder's scratch. Each edge keeps its port and
  face. `_outputs` adds edges over declare.jl's `feedthrough_faces`, so a
  `NoFeedthrough` face adds none, and `probe_stage2` and `compile`'s stage-2
  entry hand `y_feedthrough` those faces alone, an empty group where its
  bundle has no `u` (§5.3, §8.2).
- Kahn's execution order, written into the `Outputs` (D-261):
  - one `ComponentOutputs` row per component, in walk order, holding its path
    and the two stage name lists;
  - the order beside the rows, as `ci`s;
  - `_ports`, which concatenates a row into the products' order.
- At a stall, the SCC decomposition into one `AlgebraicCycle` per cluster
  (§13.8, D-012).
- `pinning_consumers`, each root input's consumers whose entry refuses its
  type walked to a scalar, `ProbeDual` by default, read off the `Structure`
  alone; show.jl's input-route marks, descriptor.jl's root inputs and
  linearize.jl's unseedable refusal, at its activation's scalar, share it
  (§8.2, §13.7, §13.9, D-168, D-468). A root input no type walks from keeps
  its declared type in `_root_input_cell`, and an entry pins it when the entry
  refuses its own declaration retyped to the activation's scalar (D-506).
- The layout, with the root-input meet (D-168, D-236), `IllegalPortType`'s
  four layout arms, `:mutable` and `:primitive` read off leaves.jl's
  `unstorable_position` (D-237, D-507), `:handle_at_root` for a root input
  with any opaque leaf, a `Real` that is not isbits among them (D-513), its
  position read off `opaque_position`, and its two stop-request arms (D-316),
  `IllegalName`'s field arm after the unstorable one, read off
  `misnamed_position`, one refusal per entry (D-511), and the flat
  `x` ranges every offset is read from (D-261). `Requester` is one entry of the
  layout's `requesters`, the roster of the `StopFlag` buffer (D-316). The
  layout's `bare_outputs` are the primitives whose `y_types` is bare, which
  readers.jl's `signal_addr` reads for `signal` with its name left out (D-437). Its `component_paths`
  hold every component's path, assemblies and the root included. `refuse_path`
  beside it refuses a value read's path naming none of them as
  `PathResolution` (D-440). Its alias
  pass enters assembly output faces alone, from `terminal_producer`;
  `compile`'s input group reads a primitive input face's address as its
  terminal producer's (D-210, D-315).
- The nominal evaluation `_nominal`. It returns the `Outputs`, the `Events` and
  the nominal activation. The `Events` hold one `ComponentEvents` row per
  component, with its path, policies and bundle.
- `_activate`, for every other scalar.
- The `Build`, holding the structure, the outputs, the events, one activation
  dictionary and `warnings`. `activation` reads that dictionary, and
  `warnings(::Build)` sits beside it.
- `compile`, which turns the deployment's `Schedule` into an `Executor{T}`.
  It derives the per-component gates from the schedule's rows (D-261). The
  executor takes its name lists from the products.
  - An executor is one activation's buffer set, with the bodies closed over
    it. Each set has one owner. `evaluate!`, `_round!` and `apply!` run on it.
  - The executor owns its stepper, its arrival buffers, the `chunk_size` it
    was compiled at and the localized-event key (D-256). `compile` builds the
    stepper from the `algorithm` keyword.
  - The event set takes the phase bodies' chunk size (D-289).
  - A real leaf's cell store starts at zero. An opaque leaf's starts
    unfilled, a `Real` that is not isbits among them, so its type needs no
    `zero` (D-513).
  - An entry's side is `entry_addrs`' one `CellAddr` where the side is bare,
    by the declared shape, a `NamedTuple` group otherwise (D-437).

Spec: §5.3, §5.5, §6.3, §13.8, §6.1, §7.1, §7.3, §8.2, §9.1–§9.4, §9.7, §10.4, §13.2,
§13.5, D-012, D-051, D-179, D-208, D-210, D-229, D-235, D-236, D-237,
D-248, D-250, D-252, D-253, D-256, D-261, D-263, D-289, D-315, D-316, D-437,
D-438, D-465, D-468, D-500, D-501, D-506, D-507, D-511, D-513.

### `src/checkpoint.jl`

- `ModelState{T}`, a model's state as one value (D-274, D-319): the flat
  buffer, the `s` and `m` stores, the signal table with every cell buffer
  copied, the guard priors, the stepper's carried state `stepper`, the
  value `checkpoint_stepper` reads, typed `Any`, `nothing` for a
  fixed-step method and `BS3`'s proposal and memory for it (D-452, D-461),
  the clock's `t` and its exact `t₀` (D-457), and the `Deployment` and the
  structural layout `Fingerprint`.
- `Checkpoint`, a `ModelState{Float64}` beside the run's frame index and
  boundary ordinal, with no scalar parameter (D-317, D-319).
- `Fingerprint` holds the cell sizes, the root-input faces, the component
  paths and the store types, and what a copy by position relies on: each
  component's `x` type, every cell's address with its type and offsets, and
  the event list, taken from the list that sizes the priors.
- What stays out: the derivative buffer, the arrival pair and the
  localization samples, which every frame rewrites before reading them, the
  cursor and the periphery.
- `_restore_state!` on an executor, taking the state, behind `linearize`'s
  default operating point and under the model's restore door. It is strict
  about the scalar, and hands the stepper its carried state back through
  `restore_stepper!` with no discontinuity notice (D-452). `_restore_stores!` is the part of it that writes the `s`
  and `m` stores, shared with `linearize`'s seeded half.
- `_detach`'s two methods, the state's and the checkpoint's over it.
- The mismatch namers behind `_check_checkpoint!` (§12.7): `_check_addresses!`
  over the table's addresses, and `_walk_deployment!`, which names what a
  deployment `==` refused, the nine parameters, the algorithm by its dotted
  field where two tokens of one type differ (D-462), and the schedule's rows
  and scopes by path and column.
- The model-level functions, `_fingerprint`, `checkpoint(model)`, the
  fingerprint check `_check_checkpoint!` and the model's restore doors, are
  model.jl's (D-317, D-319).

Spec: §10.2, §11.5, §12.6, §12.7, §14.10, D-038, D-254, D-273, D-274, D-317, D-319,
D-452, D-461, D-462.

### `src/conditions.jl`

- `condition`, the condition methods' generic (§14.2, Appendix B).
- The condition algebra `set`, `at`, `combine` and `override`. `at`
  also lifts read sets, joining the prefix to their mount chain; trim.jl
  and linearize.jl add its methods for problems and tap sets (D-277).
- One collecting pass behind both ways of applying a plan. Each `at` prefix is
  walked from its authoring level (§13.3). The two ways are:
  - `resolve_condition`, for values, its merge bases the declared defaults
    or the stores a door hands it (D-429), a bare store's base replaced whole
    by `_store_overlay`, shared with `StoreWrite` (D-438);
  - `compile_plan`, with lenses run by `walk_steps` (readers.jl),
    `SpecializedPlan`, whose writes and prefixes `apply!` walks as generated
    unrolls, and `ConditionShapeDrift`.
- A bare payload of any letter: `_payload` refuses `nothing` alone, and
  `_flat` files a bare payload under the letter, by `_bare_field`, where the
  store or input it names is bare, or under no field, which resolution
  refuses as `:store_shape` and flattening as `:port_shape`, the names in hand,
  the role `:assembly_face` at an assembly (§14.2, §14.3, D-437, D-438). The
  letter is `_store_letter`'s, the register's declaration's `default_name`.
- The entry's converter, for a root input and a field of `x`, `s` or `m`
  (§14.3, D-509). `_conversion_target` decides the step on the types: none
  where leaves.jl's `_accepts` admits the value, the cell's or field's type
  where `_carries` finds a `Dual` in the value's type, else the declared
  type, read off the nominal activation. `_converted` runs the step at
  resolution: the pinned refusal on the types, `convert` with its result
  asserted, `:unconvertible` for a missing method on the entry's own
  arguments, and for any other throw `_conversion_framing`'s
  `UserCodeFraming`, fail-fast (§13.2). `Authored{P,L}` carries the step as
  `L` into `compile_plan`'s plan, with the leaf's coordinates, and frames a
  later value's throw on the hot path the same way.
- A state entry's offset in `xbuf` is readers.jl's `_state_location`, so one
  function counts leaves for reads, seeds and conditions (D-510).
- Root-input totality `assert_total`.
- `apply!` and `init!` on a model are model.jl's, and `apply!`'s forwarding
  method on the simulation is sim.jl's.

Spec: §6.3, §9.5, §13.1–§13.3, §14.1–§14.6, §14.9, Appendix B, D-063–D-068,
D-117, D-130, D-148, D-204, D-205, D-207, D-226, D-238, D-277, D-315, D-429,
D-437, D-438, D-509, D-510.

### `src/control.jl`

- The control plane (§12.1) and the pacer riding on the control plane (§10.7).
- `Control` keeps:
  - the stop word, with the pause flag beside it;
  - the two pacing knobs `pace` and `margin`, which the loop reads only at
    frame top (D-269);
  - the running flag `running` (D-317);
  - §12.3's `counter` and condition `wake`, which devices.jl's
    `wait_next_snapshot` waits on;
  - the shutdown cap `join_timeout` (D-256).
- `_request_stop!` is the stop word's one write path (D-203):
  - the first CAS from empty wins;
  - the notify wakes a paused loop.
- `wait_resume!` is the pause block (§12.1, D-268):
  - `resume!` and every stop request wake the block;
  - the tail's `_finish!`, defined in sim.jl, clears the pause flag;
  - the block returns whether it parked.
- The two lifecycle gates `assert_stopped` and `assert_configurable` are
  sim.jl's.
- The `Pacer` holds one `run!` call's schedule and counters. It is never a
  field of anything. `anchor!`, `reanchor!` and the monotonic wall clock
  `_wall_now` sit beside it.
- `wait_deadline!` is §10.7's pacer wait. It runs the hybrid sleep-then-spin
  toward the deadline off the anchor, and `margin` is the one knob of the
  sleep-then-spin. The coarse phase is a task-yielding `sleep` (§12.2, D-027)
  and an unmask point (§12.4), and the spin never yields but takes a safepoint.
- `wait_deadline!` leaves an overrun as debt, counted where the debt grew,
  and re-anchors the pacer in two cases (D-021, D-269):
  - once the debt passes `5·h/p`, a re-anchor forgives the debt and reports
    `DebtReanchor` into the loop's cell;
  - a live pace change re-anchors forward, `Inf` included.
- The copy `PacerStatus(::Pacer)`. The `PacerStatus` record is dataplane.jl's.

Spec: §10.7, §12.1–§12.4, §12.6, D-021, D-027, D-203, D-255,
D-256, D-268, D-269, D-317.

### `src/dataplane.jl`

- The compiled writer `Writer` and `Batch`, and the staging cells
  `StagingCell`, with the staging shim `_normalize`, where every staging
  diagnostic is raised and the harness writer's two refusals are thrown,
  `ArgumentInvalid` with call `:stage!` (§11.4, D-044, D-492, D-494), the
  CAS merge `stage_batch!` over the positional `_merge`, and the drain's
  compiled scatter `_apply!` (D-202).
- `ClaimIndex`, the exclusivity index beside the roster's lock, which the
  plane and every handle share, and `face_incumbent`, one lookup under the
  lock. The lock guards the index and the harness writer: roster.jl's
  `reclaim!` holds it for its body, sim.jl's `stage!` for its call, and a
  device's two reads of the index, the shim's and devices.jl's `port_views`,
  for one lookup each (§11.3, D-498).
- The per-writer drain `_drain!`, which sim.jl's `drain!` reaches through the
  roster's thunks. It returns whether a batch reached the table, the report
  the frame's freshness reads (§10.3, D-447).
- The diagnostic cells, one per writer and one on each model for its frame
  (D-317). The channel's kinds are diagnostics.jl's.
- `WriterAccount`, the loop's private account for one writer, with `_fold!`,
  the frame-top take of a cell into it, and `_reset!`, which zeroes it at each
  door, so that the totals count since the run began (§11.8, D-317).
- `KINDS`, the closed set's one home. The union `DiagValue` is built from it,
  and `KindCounts` and `_kind` are written by hand in its order, one field and
  one method per kind, `StepFloor`'s field `step_floor` after `firing`
  (D-460).
- Snapshots, and the log with re-decimation. The log stores the box
  publication made, which `log!` takes `@nospecialize`d beside its concrete
  type, so the two `boundary` reads stay static (§9.8).
- `signal(snapshot, path, name)`, a published snapshot's read by name, as on
  the live table, and `gather(snapshot, selector)` and `gather(snapshot,
  read_set)`, the evaluation by hand for a table source (§11.2, §14.4, D-440,
  D-488). The method on a tap set is linearize.jl's. A `Snapshot` holds the `Build` it was published from, which both
  resolve against (D-489).
- `Published`, the holder of §11.2's one `@atomic latest` reference, which the
  plane and every handle share (D-256).
- `gather_reads` over a snapshot, a compiled `Reader`'s gather over the
  snapshot's store, here and not in readers.jl for the include order (§11.2,
  §14.4, D-406).
- The published `FrameworkStatus`, which every snapshot carries. It holds the
  per-writer records `WriterStatus` and, beside them, the pacer's frozen
  `PacerStatus` (D-269):
  - the `PacerStatus` reads `Inf` and zeros where no pacer runs;
  - the copy off a live `Pacer` is control.jl's.
- `stale`, §12.2's heartbeat read on a `WriterStatus`, with its threshold
  `STALE_S` (D-133).
- `ResidueRecord`, one writer's share of the tail residue, which sim.jl's
  sweep builds and the termination record holds (§13.5, D-203).

Spec: §10.3, §10.7, §11.1–§11.4, §11.8, §12.2, §12.4, §12.6, §13.2, §13.5, §14.4, D-023,
D-027, D-038, D-044, D-133, D-137, D-202, D-203, D-250, D-255, D-256, D-269, D-316,
D-317, D-406, D-440, D-447, D-492, D-494, D-498.

### `src/declare.jl`

The declaration layer:

- Both tiers' name families.
- `Pinned`'s and `NoFeedthrough`'s docstrings and the one-arity `contract_at`,
  which walks a continuous contract at its scalar and reads a discrete one as
  written in its declared shape, a top `NoFeedthrough` stripped on both tiers
  (D-263, §8.2), with `declared_at`, its keyed form. The one
  mechanism of the five letters: `default_name`, the letter a bare
  declaration's entry takes, `_keyed`, a declaration's value keyed under it,
  and `is_bare`, the shape read off the declared value, never off the keyed
  names (§8.2, D-437, D-438).
- The bundle law, with the legal bundle sets `LEGAL_BUNDLE` and
  `classify_bundle_field` (§5.2, Appendix B).
- The mark's readers (§5.2, §8.2): `withheld_faces`, the marked faces read
  off the declaration as written, the edges' and bundles' one reader of the
  mark, and `feedthrough_faces`, the declared faces less those, which
  `bundle_names`, build.jl's `_outputs`, `probe_stage2` and `compile`,
  show.jl's `_feedthrough` and model.jl's `_species` share.
  `y_feedthrough`'s bundle carries `u` only where some face is received.
  `bundle_read_reason`, `:no_feedthrough` for a read of `u` the marks
  withhold whole, `classify_bundle_field`'s class otherwise, shared by
  `invoke_probed` and `_species`.
- `probe_value`, the synthesis chain, whose methods value a number by `zero`,
  an enum by its first instance, a singleton type by its one instance, and an
  `SArray`, a `Tuple` and a `NamedTuple` from their parts. Any other type is a
  miss, a struct's value being its owner's method. `synthesize_probe_value`, its one call at the root and at
  every part, frames an author's throw as `UserCodeFraming` and refuses a
  value of another type, and the number's method frames a throw of `zero` by
  name. The chain's miss is `ProbeValueMiss`, a private exception on the type
  it failed on, which `_passes_chain` lets through every catch in the chain.
  The chain calls no constructor (§9.3, §13.2, D-501, D-507, D-508).
- The connection declarations `local_wires`, `input_wires` and
  `output_wires`, beside `transparent_container`.
- The optional declaration `stop_reason` (D-316).
- The rate forms `Relative` and `Absolute`, with `sample_times`.
  `_exact_or_nothing`, the one catch of `OverflowError`, `InexactError` and
  `DivideError` the time surface's doors share, each refusing its `nothing`
  under its own reason, and `_declared_quantity`, the constructors' exact
  value or their `ArgumentInvalid` `:range`, `Relative`'s two counts
  included. `Relative`'s second method refuses a float or a rational as
  `:not_a_count` (§8.7, D-459).
- The event surface `StateEvent`, `state_events` and `x_projection`.
- The declaration family `DECLARATION_FAMILY` and `foreign_declarations`.
- The user-code frame `invoke_declaration`, `invoke_probed` and
  `at_component` (§13.2, D-248), the file's last section. `invoke_probed`
  classifies a `FieldError` against the bundle's `u` on a withheld face as
  `BundleFieldError` `:no_feedthrough` (§8.2). `_value_spelling` is the one
  line a frame prints for a value, whatever its `show` does.
- The readers of a component, `has_stage`, `_declares`, `declared_at`, the two
  bundle-name functions and `foreign_declarations`, take it unspecialized, so a
  new component type compiles none of them again (§9.7, D-289).

Spec: §2.3, §5.2, §6.3, §8.1, §8.2, §8.5–§8.7, §9.3, §9.7, §13.5, Appendix B, D-051,
D-179, D-185, D-195, D-211, D-246, D-248, D-263, D-289, D-316, D-437, D-438,
D-459, D-478, D-500, D-501, D-507.

### `src/deployment.jl`

- Deployment binding and its two artifacts (D-254), the `Schedule` and the
  `Deployment`. The binding is `bind_schedule`, with `_exact`.
  `_exact` takes an integer or a `Rational` of any integer type through
  declare.jl's `_exact_or_nothing`, refusing what `Rational{Int}` cannot
  hold as `:range` (§9.2, D-459). The anchor loop's division pair, the
  multiply-add and the frame margin are structure.jl's `_anchor_counts`,
  `_timing_counts` and `_max_frame`, which the build's trial binding runs
  too (D-465).
- The typed `Schedule`, over `ScheduleEntry` and `ScopeEntry` (D-261):
  - the anchor and rates columns beside `(D₀, Φ₀, Δt)`, in `ScheduleEntry`;
  - the rate-scope rows, in `ScopeEntry`;
  - `_gates`, which derives the per-component triple the executor compiles
    over from the rows at `compile`.
- The algorithm tokens `RK4()` and `Heun()` under `AbstractAlgorithm`,
  singletons that carry no step, and `BS3(; reltol, abstol)`, the adaptive
  token holding its two tolerances, which its constructor refuses as
  `ArgumentInvalid` unless positive and finite, with the `show` that prints
  each as spelled (§10.2, D-442, D-449, D-461). The trait `proposes`, with no
  default, says whether a token's method proposes (D-460). Their steppers are
  stepper.jl's.
- The `Deployment` holds the build plus the grid parameters `Δt_frame` and
  `Δt_base`, the step bound `h_max` resolved to the lesser of itself and
  `Δt_frame` (D-449), the three each a `Rational{Int}` (D-454), `Δt_base`
  `nothing` where no source gives one (D-484), the floor
  `h_min`, a `Rational{Int}` or `nothing` (D-460), the algorithm token, the
  three event parameters `firing_budget`, `localization_tol` and
  `localization_budget`, and `attempt_budget` (D-460).
  It is scalar-free. The `Deployment` constructor has one throw per call
  (§9.2, D-229), and fills its warnings list with nothing, since no
  diagnostic is a deployment warning (D-485). It also holds the `Lattice`, the frame loop's index-to-time
  map, derived from the exact periods once (§10.5, D-445).
- The `Lattice`: the exact unit `Δt_unit = gcd(Δt_frame, Δt_base)` (`Δt_frame` alone
  when no discrete component exists), the frame and base tick as whole
  units, the bound `h_max` as an exact ratio to the unit, `max_frame`, the
  last frame index whose positions fit `Int`, and `reach`, the clock bound's
  `2^50·δ` in seconds, `δ` the least gap between two boundaries: the unit,
  or the lesser of it and `h_max / 2` when the bound splits a frame (D-450),
  and under a proposing method, whose `h_min` `_lattice` takes, the lesser of
  the unit and `h_min` (D-460).
  `max_frame` bounds `k·frame` plus the largest period in units, so it is
  one frame conservative: frame `max_frame + 1` would still fit. `_lattice`
  builds it in `Int128` and returns `:Δt_base` when the unit, a period in
  units or one frame's positions leave `Int`, or `max_frame < 1`, and
  `:h_max` when a frame's step count, or that count times the unit's
  denominator, would.
  The bound is not in the unit's gcd (D-449).
- `bind_schedule`'s `Δt_base` branch never reads `Δt_frame` (D-484): the
  keyword is checked on its own; its absence is `:unanchored` with the paths
  and the grid where a discrete component is unanchored, and otherwise the
  grid report's `admissible`, `gcd(pool)`, which is `nothing` for an empty
  pool. Since `nothing` is then a bound base tick, the branch's refusal is
  read off the list's growth, as the anchor loop's is. A schedule row's `Δt`
  is store.jl's `_nearest` over `D₀·Δt_base` in `Int128` (§9.2, D-454).
- `bind_schedule` is strict under D-229: `Δt_frame`, `Δt_base` and `h_max`
  are each a premise of its own, positive and finite (`_positive_finite`),
  every check whose premise holds runs, and nothing relates them (D-445,
  D-449). `h_max` resolves against `Δt_frame`, absent meaning `Δt_frame`.
  `h_min` takes the same door, is required where the token's trait says the
  method proposes, and is refused above half the resolved `h_max` as
  `:range` with `h_max` related, the half taken in `Int128` so no
  `Rational{Int}` overflows (D-460, D-463).
  The lattices come last, with every other check as their premise:
  `_lattice`'s `:Δt_base` is `DeploymentInvalid` on `Δt_base` with reason
  `:range` and `Δt_frame` as `related`, and its `:h_max` the same on
  `h_max`, collected with the event parameters' faults (§9.2, §10.5, D-445,
  D-449). Under a derived `Δt_base` the first is on `Δt_frame`, with the
  derived value as `related` (D-486). The schedule's multiply-add runs in
  checked `Int` under one catch, and a schedule it cannot hold is the
  lattices' `:Δt_base` refusal (D-459).
- `==`/`hash` on a `Deployment` compare by value over everything but the
  build, the `Lattice` and the warnings (§12.7), the
  bound resolved and the time quantities exact, so two that round to
  one `Float64` are two deployments (D-454), `h_min` and `attempt_budget`
  among them (D-460).
- `warnings(::Deployment)`.
- structure.jl's `_grid_report` runs once per call, ahead of the `Δt_base`
  branch, with no catch: a built structure always has a report (D-465). The
  call hands its result to the three refusals whose remedy is a `Δt_base`
  the pool admits, and its `admissible` is the derived base tick. The
  `Deployment` holds none (D-466). Derivation prints nothing and raises no
  warning (D-484, D-485).

Spec: §6.3, §8.7, §9.2, §10.2, §10.5, §12.6, §12.7, Appendix B, Appendix C, D-187, D-229,
D-250, D-254, D-256, D-261, D-442, D-443, D-444, D-445, D-449, D-450, D-454,
D-459, D-460, D-461, D-463, D-465, D-466, D-484, D-485, D-486.

### `src/descriptor.jl`

- `descriptor` on a `Build`, on a `Deployment` and on a `DiagnosticError`,
  the artifact or the carrier rendered to data under the format
  `src/descriptor.json` fixes (§13.9, D-432, D-434): the envelope
  `_envelope` with `DESCRIPTOR_FORMAT`, the build body's three sections
  `_structure_section`, `_outputs_section` and `_events_section` with its
  `warnings`, the deployment body `_deployment_body`, flat after the build's,
  with `_schedule_section` and the anchors' counts through structure.jl's
  `_anchor_counts` (D-467), `dt_base` omitted where the deployment binds no
  base tick (D-484), and the failure body
  `_failure_body` with `policy` off the type parameter and `structure` when
  the carrier holds one.
- A diagnostic as data `_diagnostic`: kind, severity, path and the rendered
  message, then `_function` for the probe-chain kinds, `_marks` as ports and
  wires for the kinds naming a face or a wire, and `_cycle` over
  `_terminal_endpoint` for `AlgebraicCycle`, which splits each end at its last
  `/` into path and port, a bare port's its face; never the payload (D-434,
  D-437).
- The node walk `_nodes`, a pre-order over the level rows' children with the
  primitives read off `components`, and the node's `field` and `key` from
  `membership` on the `Child`.
- The structure section's derived rows: `_root_inputs`, each `pinned` and
  `pinned_by` off build.jl's `pinning_consumers` (D-468), and `_grid_section`,
  structure.jl's `_grid_report` as data, each pool entry's anchor found by
  its scope and key, positions from 1 (D-466, D-467). A primitive node's
  `rates`, its chain by `_rate_link`, and its `timing` and a scope's by
  `_timing`, the fold's `Φ` under the key `phi` (D-478).
- The primitive faces `_primitive_faces`, read off the declarations as written with a
  `Pinned` entry unwrapped and flagged, an input face's `NoFeedthrough`
  unwrapped first and flagged as `no_feedthrough`, which an output face
  omits, from format 3.0 (§8.2), a bare contract's face `u` or `y`, and the kind marker `_kind_marker`,
  §13.9's table in test order, its `struct` row the leaf walk's isbits cut,
  its `tuple` row a tuple inside that cut with its `length`, from format 4.0
  (D-512), and its `vector` row an `SArray` the walk opens, over
  `_static_shape`, one it stores whole opaque and any other static array
  falling to the `struct` row, as readers.jl's `resolve_leaf` reads it (D-433,
  D-507). A `Real` the walk stores whole is opaque, tested ahead of the
  `integer` row (D-513).
- The instance context: `_qualified_name`, `_alias` over the parent module's
  constant bindings, `_type_string`, the parameter
  summary `_parameters` over `_summarize!`, each inert field cut at 80
  characters and a `NamedTuple` field opened into dotted entries (D-439),
  the `types` rows `_type_rows`
  with `_docstring` off the docsystem's meta, each bare `@ref` link targeted
  by `_targeted_link` (D-467), and `_locations` over `LOCATED_DECLARATIONS`.
- Nothing here encodes text. `test_descriptor.jl` holds the round trip, with
  JSON and JSONSchema as the suite's dependencies alone.

Spec: §8.2, §8.5, §9.1, §9.2, §13.2, §13.8, §13.9, D-168, D-211, D-237, D-261, D-432,
D-433, D-434, D-437, D-439, D-466, D-467, D-468, D-478, D-484, D-493, D-500,
D-507, D-512, D-513.

### `src/devices.jl`

- The device contract `init!`, `shutdown!`, `unblock!` and `loop`.
- The handle (D-261):
  - it holds the binding, the writer, the diagnostic cell and the compiled
    gather, a `Reader`;
  - its type carries the binding's and the gatherer's types, so
    `binding(handle)` and `gather(handle, snapshot)` are static inside a
    device's `loop` and allocate nothing;
  - it holds the plane's exclusivity index by reference, never the plane;
  - it holds the build's `Structure` and the nominal `Layout` by reference,
    for the panel kit's bake alone (D-270);
  - the handle's stable id is the roster entry's.
- The handle primitives read the control plane that control.jl defines.
  `running` reads the sticky status, and `wait_next_snapshot` reads the
  counter and the condition.
- The primitive `pending` reads the handle's own staging cell, dataplane.jl's,
  with one acquire load and never takes it (§11.7).
- The panel kit, §11.7's framework half (D-270):
  - `PortView`, one port's baked verdict, its address field abstract;
  - `port_views(handle)`, the `Dict` of views keyed by `(path, port)`, one
    per input face at every level, off `terminal_producer`, and one per
    produced cell;
  - `peek`, the peek rule over `pending` and the snapshot;
  - `incumbent_status`, the incumbent's `WriterStatus` by `who`, and
    `orphaned` on it, exactly `task_state === :done` (§12.2). A crashed
    loop's task ends `:done`, since the wrapper catches the crash.
- The task wrapper, with the guarded release `_shutdown!`, and `_spawn!`,
  one task per live entry.
- `report!(entry, DeviceCrash(…))`, the crash report addressed by the roster
  entry (§12.4). The wrapper and sim.jl's init bracket both file through it.
  It writes the entry's cell with no attachment check and no heartbeat.
- §12.4's run bracket around the spawn, the init bracket, the tail and the
  sweep, is sim.jl's. Nothing here names a `Simulation`, so the file precedes
  sim.jl.

Spec: §11.1, §11.3, §11.6, §11.7, §11.8, §12.1–§12.4, §13.6, D-233, D-244,
D-256, D-261, D-268, D-270, D-315.

### `src/diagnostics.jl`

- The diagnostic kinds, under `Diagnostic`.
- The runtime channel's kinds, the members of dataplane.jl's `KINDS` (§11.8,
  Appendix C), in their own section beside `EmptyGreedyClaim`:
  `MalformedDatum`, the author's bad-datum report (§11.6), the three
  staging kinds (§11.4), the two budget degradations (§10.4, §10.6),
  `DebtReanchor`, the pacer's forgiveness on the loop's own cell (§10.7),
  `UnboundedRun`, the loop's own advisory (§13.5, D-255, D-316),
  `ThreadBudget`, the run-top tightness warning on the loop's own cell
  (§12.2, D-027), `DeviceCrash`, `DeviceJoinTimeout` (§12.4, D-203) and
  `ReplayDiscardedStaging` (§12.7), and `StepFloor`, the floor's
  degradation on the model's own cell, with its two reasons `:rejected` and
  `:budget` (§10.2, D-460). `EmptyGreedyClaim` is reported by
  `attach!` into the roster entry's own cell (§11.6, D-250).
- `_typename`.
- `_named`, the one renderer of a `(path, name)` pair; `_at_port`, a port in a
  message in slash form over it; `EmptyStore`, the refusal of `(;)` (§8.2).
- The shape arms of the five letters: `UnknownPort`'s one-segment endpoint,
  which names no port, `IllegalName`'s empty name, `ReadResolution`'s
  `:store_shape` and `:port_shape` for a headless address against a named
  store, a named contract or an assembly, and `ConditionResolution`'s
  `:store_shape` and `:port_shape` for a bare payload against a named store,
  a named contract or an assembly (D-437, D-438).
- The `DiagnosticError` carrier, its `warnings` (D-250) and its `structure`,
  typed `Any` since `Structure` is declared later and filled by the build's
  door alone (D-434), with `diagnostic`, `diagnostics`, `kinds` and the two
  renderings.
- `logline`.
- The build's warning channel `BUILD_WARNINGS` and `_warn!` (D-250).
- The grid records `GridEntry` and `GridReport`, which structure.jl's
  `_grid_report` fills, `_unfactored`, the one test of a cofactor left
  whole, which `_supplies`, `_grid_block` and descriptor.jl's grid section
  call (D-459), and `_anchor_label`.
- `DeploymentInvalid`'s `grid` payload, rendered by `_grid_block`, which
  prints a cofactor at or above `PRIME_DIVISOR_CAP`'s square as unfactored
  (D-187, D-459). Its `:unanchored` arm says the deployment needs the base
  tick and how to repair it, by `Δt_base` or an `Absolute` anchor.
- The time doors' `:range` arms: `RatesViolation`'s on a `Relative`, a
  composed divisor, and on an `Absolute`, an anchor no base tick counts in an
  `Int`, and `ArgumentInvalid`'s on `Absolute` (§8.7,
  §9.1, §9.2, D-459, D-465).
- `ArgumentInvalid`'s arms off the deployment surface (D-256, D-261).
- The `Trim*` kinds `TrimProblemInvalid`, `TrimCommitEvents`,
  `TrimCommitResiduals` and `TrimCommitChecks` (D-262).
- `ReadResolution`, the read-selector family's refusals, and `_read_message`,
  the message it shares with `TapResolution` (§14.4, D-406).
- `ReadResolution`'s optional label, `nothing` on a lone read, which
  `_read_message` leaves out, its reasons `:input_port_not_output`, with
  `_feeder` and `_feeder_reads`, and `:deriv_at_rest`, and its family
  `:signal` on `:undeclared` and on `:port_shape` (D-488). `_signal_call` tells
  `signal` by its spelling, so its name left out speaks of a name at a
  primitive and at an assembly alike.
- `ReadResolution`'s family `:mode_field`, on `:undeclared`, on
  `:store_shape` and on `:store_selector`, whose message for a mode names an
  output port as its one way into the log (D-490).
- `ServiceLifecycle`'s pointer to `latest(sim)` while running, for the reads
  with a snapshot form, `_snapshot_read`, and the four reads' refusal without
  the roster's reason, `_hand_read` (D-488).
- `TapResolution`'s tap-set reasons alone, with the `tap`, `list`, `pinning`
  and `duplicate_of` fields; `ReadSetMisuse`'s `:not_a_tap_list`, and its
  `:tap_set`, a whole tap set given to `series` (D-488);
  `ArgumentInvalid`'s `:not_a_tap_set`, `:t0_without_about`,
  `:nonpositive_width` and `:non_nominal` (D-272, D-406).
- `_unseedable_clause`, `:unseedable`'s message: a part that keeps its type
  at the seeded scalar, a root input that keeps its own, a real of another
  type, or a pinning consumer (D-510).
- `ReadResolution`'s leaf reasons `LEAF_REASONS`, with the `leaf` and `step`
  fields, and `_leaf_clause` (D-276), whose index reasons take an `SArray` or
  a tuple (D-510).
- `ReadResolution`'s and `TapResolution`'s `mount` field, and
  `ReadResolution`'s `producer` field and reasons `:no_input_face`,
  `:internally_wired` and `:input_face_not_output` (D-277).
- `TierUnreadable` and `StatelessWithoutOutputs` (D-263).
- The mark's arms (§5.2, §8.2, §13.8): `BundleFieldError`'s `:no_feedthrough`,
  its `legal` the faces `y_feedthrough` receives on a withheld face,
  `IllegalPortType`'s `:mark_on_port` and its nested-marker message over
  either marker, and `AlgebraicCycle`'s message naming the mark among its
  exits.
- `IllegalPortType`'s `:scalar_bound`, whose message names two cures, a bound
  widened to `Real` and `Pinned`, and `WalkingFaceAtFrozenEntry`'s arm for
  an abstract entry that walks fed by a producer that does not follow the
  scalar, chosen off the payload by whether the entry walks, with a branch
  for a root input, which takes its type from its concrete consumers (D-506).
- `InternalInvariant`.
- `IllegalName`, the one refusal of a declared name that is no identifier,
  its `site` `:child`, `:face`, `:contract`, `:store` or `:field`, and
  `TransparentContainerUnknown`'s `reason`, `:tuple` for a tuple container
  (§8.5, §8.6, D-511).
- `IllegalPortType`'s `:primitive`, whose message names the type below the
  top at the position it reads off leaves.jl's `unstorable_position` (§4.3,
  D-507), and its `:handle_at_root`, whose message names an opaque leaf
  below the top the same way, off `opaque_position`.
- `MissingProbeValue`, and `UserCodeFraming`'s probe-value frame
  `_probe_value_frame`, which names an author's `probe_value` or `zero` on a
  number (§9.3, §13.2, D-501, D-507).
- `UserCodeFraming`'s conversion frame `_conversion_frame`, taken where the
  payload's `store` is set. It names the leaf a condition's value entered and
  the type converted to, with a clause where the cause is a `MethodError` on a
  `Dual` the type does not hold (§14.3, D-509).
- §13.4's runtime trio `CursorFrame`, `StepError` and `NonfiniteState`, whose
  leaf names a bare state's field `x` (D-438). `CursorFrame` carries the
  attempt, 0 outside integration, which its four-field form spells, and
  `_phase_text` renders it past the first (D-452).
- §12.7's replay trio `CheckpointMismatch`, `ReplaySchemaMismatch` and
  `ReplayUnknownFace` (D-255, D-274).
- `CheckpointMidFrame` (D-274).
- `StepError`'s `host` and its rendered lines, each host's location, recipe
  and interrupt line in `_host_lines`, `:trim` and `:linearize` among them, and
  `_phase_text`'s `:evaluation`, a service's bare evaluation by its ordinal
  (§13.4, D-274).
- `CheckpointMismatch`'s store and clock arms, and `ArgumentInvalid`'s
  `restore` arm.
- `StopRequestInvalid`, the refusal of an `ignore_stop_requests` path (§13.5,
  D-316).
- `ArgumentInvalid`'s `:not_built` and `:claimed`, the `Simulation`
  constructor's refusals of its model, and `:claimed` on a claimed model's
  door (§9.2, D-318).
- `CheckpointMismatch`'s `:scalar` arm naming a `Model`,
  `ServiceLifecycle`'s model arm, the refusal off `:consistent`, and
  `ArgumentInvalid`'s `:non_nominal` raised on a `Model` (D-319).
- `ArgumentInvalid`'s `:scalar` on `Model`, the materialization's refusal of
  its scalar (§9.2, D-320).
- `ArgumentInvalid`'s two arms for the harness writer's refusals,
  `:unknown_root_input` and `:unconvertible` with call `:stage!`, the second
  with the declared type as `related` (§11.4, D-492).
- `ArgumentInvalid`'s `related`, the bound a `:range` value passes, which
  `frame!`'s refusal of `k` fills with the last frame the run may take
  (model.jl's `_last_frame`), and that refusal's message arm.
  `DeploymentInvalid`'s `:range` on `Δt_base` and on `h_max`, each with a
  message arm for the lattices' refusal, a `:range` with `Δt_frame` as
  `related`, and `:inexact`'s wording for `h_max` (§9.2, §10.5, D-445,
  D-449, D-450). Its `:range` on `Δt_frame` with a derived `Δt_base` as
  `related`, the unit's refusal under derivation, with its own message arm
  (D-486). `DeploymentInvalid`'s `h_min` arms, `:missing` under a proposing
  method and `:range` with `h_max` related, a floor above half the bound,
  and `attempt_budget`'s `:range`; `CheckpointMismatch`'s message counts
  nine parameters (D-460, D-462, D-463).

Spec: §5.2, §6.3, §8.2, §8.5, §8.6, §8.7, §9.1, §9.2, §9.3, §10.4, §10.5, §10.6, §10.7, §11.4, §11.6, §11.8, §12.2, §12.4,
§12.6, §12.7, §13.1, §13.2, §13.4, §13.5, §13.8, §14.3, §14.4, §14.8, §14.9, §14.10,
Appendix C, D-027, D-058, D-059, D-157, D-187, D-203, D-214, D-215, D-222,
D-225, D-250, D-255, D-256,
D-261, D-262, D-263, D-272, D-274, D-276, D-277, D-316, D-318, D-319, D-320,
D-406, D-437, D-438, D-444, D-445, D-449, D-450, D-452, D-459, D-460, D-462,
D-463, D-465, D-484, D-485, D-486, D-490, D-492, D-493, D-500, D-501, D-506,
D-507, D-509, D-510, D-511.

### `src/executor.jl`

- Entries `StageEntry`, `RHSEntry`, `UpdateEntry`, `EventEntry` and
  `ProjectEntry`. Each carries its component's path, for the write's
  diagnostic, and an event entry carries its event name beside the path
  (D-249). A side's addresses are `SideAddrs`, a group or a bare side's one
  `CellAddr`, which `_bundle_expr` gathers through `gather_input` (D-437).
- The chunked walk `Chunk` and `chunked_body`. `Chunk` is mutable, so a
  phase body holds one pointer per chunk and a barrier call loads one
  pointer. Every tuple walk, over a chunk's entries, a body's chunks, or the
  event set's chunks and their entries, unrolls through one generated body,
  store.jl's `_unrolled`.
- The interior/boundary split `PhaseBody`. A body with no gated entry has two
  tuples of one type and walks its interior at a boundary.
- The `(n − Φ₀) % D₀` gate `Gated`, with boundary zero's `ESTABLISH` beside
  it.
- `_merge_modes!`, one generated method, which replaces a bare `m` whole and
  merges a named one, a bare one's failure on the field `m` (§9.5, D-438).
- `_store_successor!`, the update entry's write of a discrete successor, held
  to the store's fields at their own types and paired by name, raising
  `ConformanceFailure` (§9.5, D-151, D-235).
- The bundles, from `_bundle_expr`: the stage, RHS and guard bundles gather
  their sides inline, the update entry's and the handler's
  (`make_handler_bundle`) through `gather_input_barrier`, since a body whose
  only writes are field stores is the shape the compiler's escape analysis
  runs on, at about the cube of a gathered value's leaf count
  (`reports/20261106_update_entry_escape_analysis/report.md`).
- The event set, with its registers. It is mutable, so the executor holds it
  by reference. Its `entries` and `projects` hold `EventChunk`s, each a
  mutable chunk of entries, so their `length` counts chunks.
- The guard/fire/project walks `_guards!`, `_fire!` and `_projects!`, each one
  non-inlined call per `EventChunk`, over the executor's buffers the caller
  hands them (D-261).
- `_event_bodies` and `_project_body`, the per-event guard and handler
  callables and the per-projection callables that `phase_bodies` returns
  beside the four blocks (§9.7).
- The execution cursor, which every dispatch stores into. The cursor holds its
  dispatch fields alone, and whether a frame was abandoned is `frame!`'s
  `Bool` return (§13.5, D-261, D-317). Its `attempt` is the step's attempt
  ordinal, which `_phase!` clears and model.jl's attempt loop writes
  (D-452). Its function is a `CursorFn`, an enum, which `_fn_name` turns into
  the name a `CursorFrame` carries. No entry holds the cursor. A `Chunk`
  holds it beside its buffers and the event set's three walks take it as an
  argument, and each walk passes it to its dispatches. `_clear_dispatch!`
  clears its component and function as each dispatch returns (§13.4, D-502).

Spec: §5.3, §6.3, §9.5, §9.7, §10.4–§10.6, §13.4, §13.5, §14.5, D-059, D-205, D-235,
D-249, D-255, D-261, D-289, D-317, D-437, D-438, D-452, D-502.

### `src/frame.jl`

- The model's `frame!(model, k, hooks)` (D-317): the top
  hook, whose `true` raises the stepper's discontinuity notice (D-452), then
  `_frame_steps!`, one stretch hosted by model.jl's `_hosted` with host
  `:loop`, which writes `:inconsistent` and builds the `StepError` for every
  throw, an interrupt included (D-441). The claim's gate and the refusal of a `k`
  past `_last_frame(model)`, the lesser of the `Lattice`'s `max_frame` and
  the clock's resolution from the origin, precede the stretch, so that
  refusal leaves the model `:consistent` (D-318, D-445, D-450).
- `_frame_steps!`, the frame as two nested loops (D-445, D-449). The outer
  one runs over the mandatory instants, the frame tops and the due instants,
  found by integer comparisons over the `Lattice`'s units, each clock
  written from its own index through model.jl's grid. The inner one asks
  `propose` before each step, and never of a model with no continuous state
  (D-156). Under `nothing` it takes a span's
  `cld(units·q, p)` equal steps, `p/q` the bound in units; an interior step
  end's clock is the float nearest the span's exact start plus `i` exact
  steps, store.jl's `_instant`, never accumulated (D-456). Under a proposal it
  shapes the length through model.jl's `_shaped`, and a step a rejection
  shortened ends where `_step_end` says, the clock plus its length (D-452,
  D-460). It resets the frame's floor latch, `floor_reported`, at its top.
  The span's last step runs `run_boundary!` with its tick index when due,
  every other step end with the empty due set. A step whose end's clock is
  known beforehand integrates by the float distance between its two clocks,
  the bare path and the localized one alike, and a proposed step by its
  length (§10.5, D-455).
- The next due instant is recomputed after each due boundary, one `mod` per
  schedule row (`_next_due`, model.jl's). Nothing is cached, so nothing needs
  invalidating at a restore, an overlay or `init!`.
- `_localized_step!`, the localization loop over one step, returning the
  step's end, which a rejection may bring short of the offer but never past
  the span's end, a remainder never past the step's (D-452). It keeps
  `xₙ₊₁` in the trial buffer `xnext` the step was committed from, with the arrival
  sweep, the θ = 0 validation, ITP bracketing `_crossing` over `_trial!`'s
  trial evaluations, `t*` boundaries, the remainder step to the step's end
  under a fixed-step method, a `t*` that ends the step under a proposing
  one, returned as a settled end the frame loop shapes the next step from
  (D-460), the localization budget counted
  across the frame's steps, and the `ChatteringBudget` degradation, reported
  into the model's diagnostic cell (D-446). The report folds at the next
  frame top and its delta rides the first publication after the fold, which
  under subcycling is that frame's first step end, not its top.
- `run_frame!`, the frame behind `frame!`, which takes the caller's word that
  the frame continues the last one (D-452). The freshness flag (D-447): the
  frame's first step is fresh when the frame is continued and `frame_top!`
  returned `false`, every later step and every remainder is fresh, and
  `integrate_step!` arms it.
- The cursor's drain/arrival/validation/trial phases. After a boundary at
  which nothing is due the cursor reads the event round, since no ticks
  block runs (D-445).
- `settled!` at every step end, every `t*` boundary and the frame top. A
  `true` abandons the frame's remainder and is `frame!`'s return (§13.5,
  D-261, D-317).

Spec: §10.2–§10.5, §11.8, §12.4, §13.4, §13.5, D-018, D-059, D-255,
D-260, D-261, D-317, D-318, D-444, D-445, D-446, D-447, D-449, D-450, D-452,
D-455, D-460, D-461.

### `src/leaves.jl`

- The leaf walk includes the enum leaf and D-237's opaque leaf, a function
  type among them (D-433, D-507). `Symbol` counts among the opaque leaves by
  D-243, and an immutable `Real` that is not isbits by D-513, which `_opaque`
  holds for. A static array is a struct to the walk. The walk covers flatten
  `flatten!` and `_mflatten_expr`, reconstruct `reconstruct` and
  `_mreconstruct_expr`, both over `_rebuild_expr`, which rebuilds a struct
  with `new` and calls no constructor (§7.1, D-507), and the activation
  retype. `unstorable_position` finds the first type the walk cannot store, a
  mutable type or one `_unstored_primitive` holds for (D-237, D-507), and
  spells an `SArray` element and a tuple's part by index through
  `_named_parts`, as `leaf_names` does (D-510). `misnamed_position` beside it
  finds the first field the walk opens whose name is no identifier, over the
  same parts, an index naming nothing (D-511). `opaque_position` finds the
  first opaque leaf of a type the walk can store, named as `leaf_names` names
  it. Only a function type sits below the top, since any other opaque leaf
  makes its holder one (D-507).
- `is_identifier`, the one test of a declared name, `Base.isidentifier` as it
  stands, which the build's name checks and readers.jl's `parse_leaf` and
  `parse_steps` share (§14.4, D-511).
  - `Pinned` and `NoFeedthrough` are the contract markers. They are defined
    here because the walk dispatches on them. `_withholds` tests for
    `NoFeedthrough` at the top of an entry and `_unmarked` strips it there
    (§8.2).
  - `retype_entry` strips a marker at the top of an entry alone, a
    `NoFeedthrough` over a `Pinned` both (D-265, §8.2). It
    sits over `retype`, which replaces each `Float64` position by the scalar
    and pins a mutable type's parameters (D-263). A static array's parameters
    walk as any struct's do (D-507). An entry that is no type passes through it as
    written, for the walk's refusal in assembly.jl (§8.2). `_walked_type` is
    `retype`, or `nothing` where a bound among the parameters refuses the
    scalar. The structure walk's `:scalar_bound`, `_root_input_cell`,
    `pinning_consumers`, linearize.jl's `u` tap and `_accepts_wire`'s
    abstract arm read it.
  - `retype_value` is the value counterpart of `retype`, over `_leaf_values`.
  - `_holds_marker` finds either marker below the top, and
    `_marker_without_type` either marker with no one type under it (§8.2).
- The shape walk `nleaves`, `leaf_types` and `leaf_eltypes`, the last fixing the
  order of a cell's per-eltype offsets.
- `StopFlag`, the stop-request enum, beside `Pinned` (D-316).
- `leaf_names`' dotted spelling of a flat position, a matrix leaf by its
  indices and a tuple's part as `[i]`, so every name it prints resolves as a
  leaf address (D-510, D-511).
- Embed-accept's relation `_accepts`, decided on the type (D-238). At a store
  it accepts an opaque leaf by identity (D-237). At a wire it admits an opaque
  leaf as the producer's cell (D-264).
- The wire relation `_accepts_wire`, with its abstract arm, which decides a
  producer with no walked type on its declaration alone (D-236, D-506).
- The checked state write `flatten_state!` (D-235), with its bare arm decided
  at generation for a bare `XT`, its failure on the field `x` (D-438).

Spec: §4.1, §4.3, §4.4, §6.1, §7.1, §7.2, §8.2, §9.5, §13.4, §13.5, §14.4,
D-235, D-236, D-237, D-238, D-243, D-263, D-264, D-265, D-276, D-316, D-433,
D-438, D-500, D-506, D-507, D-510, D-511, D-513.

### `src/library.jl`

The standard component library, the submodule `Redstone.Library`, as its
shell: the import list, the helpers that more than one file calls, and the
includes of the files under `src/library/`, one per group of the inventory,
whose entries follow.

- The reset form's helpers `reset_ports` and `data_input`, shared by the
  integrators of both tiers, and `reset_guard`, the continuous ones' guard
  (D-141).
- The keyword-shape helpers `as_static`, `shape_zero` and `broadcast_keywords`,
  which every component whose keywords share `V` reads them through,
  `GaussianWhiteNoise` and the PID's `shape_type` included (§13.7). `as_static`
  makes the `SArray` of its size of an array keyword of any kind, and warns once
  past `STATIC_WARN_LENGTH` elements.
- `channel_type`, read by `Comparator` and the controllers, and over it
  `saturation_type`, which types the output `saturation` of the limited
  integrators of both tiers and of the PID.
- `saturation_code`, read by `DiscreteLimitedIntegrator`, `LimitedIntegrator`'s
  reset and the discrete controllers; `check_limits`, the limited integrators'
  check on both tiers; and `check_time_constant`, shared by `FirstOrderLag`,
  the PID and the trackers.
- Every component with one state field or one mode declares it bare, and every
  stateless component declares `nothing` (§8.2, D-438). Every component with one
  input or one output declares that contract bare, its face `u` or `y`, the
  `Junction`'s output, both sides of `Fn` and the inputs of `Fields`, `Unpack`, `LimitedIntegrator`,
  `LimitedDoubleIntegrator` and `DiscreteLimitedIntegrator` included; a side
  with two or more ports stays named, as do `Fields`'s outputs at any count,
  since the fields name them, and the inputs of a `Junction` and the outputs
  of `Unpack` at any count, `in1` and `out1` at one (§13.5, §13.7, D-437).

It reaches the parent through its import list alone, as a user's component
file does (D-313), and no file under `src/library/` imports anything. Nothing
in the package depends on it but the precompile workload, so `src/Redstone.jl`
includes it just before `precompile.jl`, the last file.

Spec: §8.1, §8.2, §13.5, §13.7, D-141, D-313, D-437, D-438.

### `src/library/continuous.jl`

The library's continuous dynamics:

- `Integrator{V, R}` and `LimitedIntegrator{V, L, R}`, their reset form
  `R = true` adding the `Bool` input `reset` and one non-localized event
  (D-141), over the shell's `reset_ports`, `data_input` and `reset_guard`;
  `LimitedDoubleIntegrator{V, L}`, the stop on the double integral over the
  named state `(q, v)`, its four events under `limit_events` as
  `LimitedIntegrator`'s; and `FirstOrderLag` (D-313).
- `LimitedIntegrator` and `LimitedDoubleIntegrator` each ship two detection
  policies, localized and non-localized, selected by the type parameter `L`
  (D-179). Both are over `Float64` and static vectors, with `Int8` modes and,
  over a vector, events generated per component. Both publish their mode as
  the output `saturation`, check their limits through the shell's
  `check_limits`, and write their hit guards over `first_nonzero`.

Spec: §2.3, §10.4, §13.7, D-141, D-179, D-313, D-437, D-438.

### `src/library/controllers.jl`

The library's controllers:

- `AbstractAntiWindupController{Hold, Track}`, carrying `axis_ports`,
  `gated_error` and `correction_reference`, over
  `AbstractPID{V, Hold, Track, Fixed}` over `Float64` and static vectors,
  carrying `data_ports`, `u_types`, `y_types`, `parameters` and
  `direct_parameters`, the roster `y_feedthrough` fetches, over `PID` and
  `DiscretePID`, with the marker `AsPort`, the rosters `PID_PARAMETERS`,
  `PID_INTEGRAL_PARAMETERS` and `PID_DIRECT_PARAMETERS`, the
  helper `shape_type`, and the helpers `fixed_parameters`, `check_tracking`
  and `check_output_limits`, shared with the trackers (D-313, D-383, D-384,
  D-385). `DiscretePID` publishes its saturation code from `y_feedthrough`,
  and so does `DiscreteLQRTracker` (D-515).
- `AbstractLQRTracker{NX, NU, NZ, Hold, Track, Fixed}`, an
  `AbstractAntiWindupController`, carrying `data_ports`, `u_types`, `y_types`,
  `parameters` and `direct_parameters`, over `LQRTracker` and
  `DiscreteLQRTracker`, with the rosters `LQR_PARAMETERS`,
  `LQR_INTEGRAL_PARAMETERS` and `LQR_DIRECT_PARAMETERS`, the helpers
  `parameter_types`, `tracker_sizes` and
  `check_shapes`, and `fixed_parameters`, `check_tracking` and
  `check_output_limits` shared with the PID (D-383, D-384, D-385).
- The controllers mark `NoFeedthrough` every input only their integral law
  reads: `axis_ports`' three, the PID's scheduled `Ki` and `Tt`, the
  trackers' `z` and scheduled `K_int` and `Tt` (§8.2).

Spec: §5.4, §6.3, §8.2, §8.7, §13.7, D-313, D-383, D-384, D-385, D-438, D-500,
D-515.

### `src/library/discontinuities.jl`

The library's discontinuities: `Relay` and `Comparator` (D-313), over
`Float64` and static vectors, with `Int8` modes and, over a vector, events
generated per component. The fall of both is strict. `Comparator` ships two
detection policies, localized and non-localized, selected by the type
parameter `L` (D-179).

Spec: §2.3, §10.4, §13.7, D-179, D-312, D-313, D-437, D-438.

### `src/library/discrete.jl`

The library's discrete tier, less the discrete linear systems, which are in
`linear.jl`:

- `UnitDelay` (D-312).
- `Delay{V, K, Taps}`, its taps form `Taps = true` naming the output side
  `(y, taps)` and reading the ring backwards from the cursor,
  `DiscreteIntegrator{V, R}`, `DiscreteLimitedIntegrator{V, R}`,
  `RateLimiter` and `Backlash` (D-313, D-437). The reset form `R = true` of
  both integrators is the level reset in `s_update` (§5.3).

Spec: §5.5, §6.3, §13.7, D-231, D-312, D-313, D-437, D-438.

### `src/library/junctions.jl`

The library's junctions group:

- `Junction`, with the aliases `SumJunction`, `Or`, `And` and, at the fold
  `pack`, `Pack` (D-311, D-313). Its third parameter is the inputs' count or
  their names, read through the generated `resolve_names` and checked at
  construction by `check_ports`. `Pack`'s alias carries the vector's length
  beside it (D-504).
- `Unpack`, its outputs' count or names read and checked through the same
  two helpers (D-504), and `Switch` (D-313).
- `Fn`, the one-input `Junction` with its input bare, its `f` a field typed
  by a parameter; a `Pinned` output is the struct `Freeze`'s spelling
  (D-033, D-266, D-312, D-313).
- `Fields`, its outputs the field names and types of `V`, and `Select`, its
  dispatch the generated chain `selected_input` over `instances(K)` passed
  as a `Val` (D-276, D-308, D-313).
- `Freeze` (D-312).
- `StopRequest` (D-316).

Spec: §2.3, §6.2, §8.2, §13.5, §13.7, D-311, D-312, D-313, D-316, D-437, D-504.

### `src/library/linear.jl`

The library's linear systems, continuous and discrete:

- `AbstractLinearSystem{FT}`, which carries the continuous linear systems'
  stages over their `realization` (D-313, D-437), over `StateSpace` with the
  helper `static_system`, over scalar or `SVector` ports by its matrix shapes,
  its feedthrough class the type parameter `FT`, and
  `TransferFunction`, realized by `realize` into a held `StateSpace`
  (D-313). The helpers `coefficients_from_roots` and `transfer_coefficients`
  resolve the zero-pole spelling for the three transfer functions, the
  discretized one forwarding its keywords to the continuous constructor.
- `AbstractDiscreteLinearSystem{FT}` with the accessors `held`,
  `realization(c, Δt)` and `initial_state`, the held system's `s0` or `x0`,
  over `DiscreteStateSpace`, `DiscreteTransferFunction`, `DiscretizedStateSpace`
  and `DiscretizedTransferFunction` (D-313).

Spec: §5.5, §6.3, §8.7, §13.7, D-313, D-437, D-438.

### `src/library/sources.jl`

The library's sources:

- `Constant` (D-312).
- `Source`, pinned, its `f` fed the time with one `Dual` layer dropped (D-312,
  D-313).
- `Step` and `Sequence`, each shipping two detection policies, localized and
  non-localized, selected by the type parameter `L` (D-179, D-313).
- `GaussianWhiteNoise`, with the helpers `splitmix` and `gaussian` (D-231,
  D-313).

Spec: §2.3, §6.3, §10.4, §13.7, D-179, D-231, D-312, D-313, D-437, D-438.

### `src/linearize.jl`

- `Taps` and `taps`, three labeled selector lists with closed membership.
  `at` on a `Taps` mounts the three lists (D-277). `gather` on a tap set, on a
  model or a snapshot, gathers its three lists in turn, and `series` on one is
  refused as `ReadSetMisuse` `:tap_set` through `_not_a_read_set`'s `Taps`
  method (D-488).
- `LinearizeTag`, `LINEARIZE_WIDTH` and `LinearizeDual`, the default width's
  pre-materializable scalar.
- `Linearization`, the operating point and the four matrices under the tap
  labels, its fields abstract so the plain and the labeled form are one
  type (D-475). `_linearize` returns the plain form, `y₀` converted to
  `Float64`.
- `labeled`, declared with no method, which the ComponentArrays extension
  supplies, and the module's `__init__`, which registers the `MethodError`
  hint naming the package while the extension is not loaded (D-475).
- `linearize` on a `Model{Float64}`, over D-213's two-half scratch world in
  passes of `width` directions, the seeds written at the resolved taps' own
  sites. Each half is a scratch `Model`, built by model.jl's `_scratch`
  (D-317, D-319). The `about` form's round and each pass are stretches hosted
  on their scratch by model.jl's `_hosted`, host `:linearize`, the round at
  round 1 and each pass at phase `:evaluation`, the pointer the checkpoint's
  frame or 0 (§13.4).
- `_check_linearize_call`, the keyword refusals, and `_linearize`, the query
  over a chosen operating point, which the simulation's method in sim.jl
  shares (D-319).
- The misuse fallback on a `Model`, and `ArgumentInvalid`'s `:non_nominal` on
  a `Model` at another scalar (D-319).
- The default operating point is `checkpoint(model)`, or `checkpoint(sim)`
  through the simulation's method (D-319), restored into the
  nominal half with no resolve, no `apply!` and no establishment round, so
  the frozen cells are the checkpoint's held cells. The `about` form keeps
  the resolve, the `apply!` and D-213's round (D-274), and sets both halves'
  clocks at `t0` through store.jl's `_set_origin!` (D-458).
- At the default point each root input's checkpoint value is written to the
  seeded half as it stands, and store.jl's `scatter_cell!` lifts it leaf by
  leaf with no constructor. Nothing is refused there (§14.10, D-507, D-509).
- The collecting tap resolution, with the discrete store, the vector leaf,
  the member in the wrong list, the unseedable root input and a second seed
  at one site refused. The unseedable root input names its pinning consumers
  with their tiers, build.jl's `pinning_consumers` at the activation's scalar
  (D-468), the duplicate the earlier label. `_seeded_tap` names each
  consumer's pinning entry with its `NoFeedthrough` mark stripped, since the
  mark has no part in the pinning (§8.2, D-500).
- `_tap_violation`, the tap-set builder: each of the five refusals is a
  `TapResolution`, its tap set read off the selector's kind by `_tap`. A
  read's own refusal stays the `ReadResolution` readers.jl raised (D-406).
  `get_mode` sits in no list, so its `:tap_kind` refusal names the list and
  no tap set (D-490).
- At a mount the collecting tap resolution mounts each list. The kind check
  reads the selector as authored, and a chain that fails is reported once
  across the three lists. The pinning meet sees the root input the chain
  landed on, and `:no_input_face` and `:internally_wired` join the refusals
  (D-277).
- A seeded tap takes any `Float64` leaf that follows the scalar, at any
  depth of a root input (D-510). `_seeded_tap` of the `u` list checks the
  nominal leaf, then the pinning meet with its witness, then resolves
  readers.jl's `_location` at the seeded activation and checks that the
  slot holds the scalar. `_fixed_part` gives the refusal the nearest struct
  that holds the part that keeps its type, stepping back past a tuple, a
  `NamedTuple` or an `SArray`, and the steps from it, or no step where the
  root input keeps its own type.
- `_seed_site!` writes one slot: the `x` list's `xbuf` slot, and the `u`
  list's sub-address through store.jl's `scatter_cell!`, so no constructor
  runs (D-510). A site is its location, so `[k,l]` and its linear `[k]` are
  one site (D-276). The `y` list resolves its read again at the seeded
  activation. It reads any `Real` leaf, a `Real` the walk stores whole
  included, the one opaque leaf with a tap (D-475, D-514).
- A headless tap on a bare store or port takes the letter as its head before
  the site is resolved, so `"[1]"` on a bare `x` seeds `x[1]` (D-438). The
  pinning meet reads the consumers' contracts keyed, a bare input under its
  face `u` (D-437).

Spec: §8.2, §9.7, §14.4, §14.10, D-036, D-168, D-197, D-213, D-263, D-272, D-274,
D-276, D-277, D-317, D-319, D-406, D-437, D-438, D-458, D-468, D-475,
D-490, D-500, D-507, D-509, D-510, D-514.

### `src/model.jl`

The model layer, between the executor layer and the runtime (D-317). Every
door that writes the model's status lives here. A file sits above `sim.jl` as
soon as nothing in it names a `Simulation` in a signature, and below
`model.jl` as soon as something in it names a `Model`.

- `Model{T,E}`, the deployment and its executor at one scalar, its status,
  its claim flag, its frame's diagnostic cell, the freshness flag `fresh`
  (§10.3, D-447) and the frame's floor latch `floor_reported` (D-460), with
  the materialization
  `Model(deployment, T)` and `Model(::Build)` and `Model(::AbstractComponent)`
  over it (§9.2, §11.8, §12.6, D-254, D-317). `Simulation(model)` sets the
  claim flag once and nothing clears it (D-318).
- The materialization's scalar refusal, `ArgumentInvalid` `:scalar` on any
  `T` but `Float64` and a concrete `ForwardDiff.Dual` over it at any depth,
  `_embeds_float64`, thrown alone (§9.5, D-320). Its
  keyword refusal, `ArgumentInvalid` `:range` on a `chunk_size` that is not an
  integer ≥ 1, is collected (Appendix C).
- The seeded-half scratch world trim.jl and linearize.jl share (§14.8,
  D-213, D-317): `_scratch`, the model's buffer set at another scalar, which
  dies with the call, and `_establish_frozen!`, the frozen copy over the
  `Outputs`' port list. Its model method is `init!`'s nominal half at a
  non-nominal scalar, a stretch hosted on its scratch with host
  `:boundary_zero` before `init!`'s own, with `_drop_partials`, a value rebuilt
  at its nominal cell type with each `Dual` leaf at its value (§9.4, §13.4,
  D-481).
- The frame's hooks `FrameHooks`, with `frame_top!` and `settled!`, and the
  no-op `NoHooks` (§11.2, §13.5, D-317). `frame_top!` returns whether it
  wrote a value, which raises the discontinuity notice and denies the frame's
  first step the table (D-447, D-452).
- The grid (§10.4, §10.5, D-445): `_grid_time`, frame top `k` from the index
  and `t₀`, and `_tick_time`, a due instant from its base-tick index; neither
  accumulated, each the float nearest its exact instant through store.jl's
  `_instant` (D-456). An interior step end is frame.jl's (D-449). `_next_due`, the
  next due instant past a position, one `mod` per schedule row, recomputed
  per due boundary and never cached. The arithmetic over `t`, `t₀` and
  `Δt_frame`, `_frame_slack`, `_frames_to` and `_frame_at` (§12.4, §12.6,
  D-260, D-319), read by `frame!`, the checkpoint and the loop.
  `_last_frame(deployment, t₀)`, the last frame a run from `t₀` may take,
  the lesser of the `Lattice`'s `max_frame` and the frame where
  `|t₀| + 2·(t − t₀)` reaches its `reach`, a few flops per call and never
  stored (D-450). `_frames_fit`, the doors' check that a time's frame count
  stays within `_last_frame` before either rounds it, `_check_origin`'s
  included. Their
  deployment and model methods are what sim.jl's sites call, so no caller
  rebuilds the `(t, t₀, Δt_frame)` triple. They read an exact origin through
  store.jl's `_origin_clock` (D-458).
- The claim's gate `_claimed_gate`, which refuses a claimed model's direct
  call as `ArgumentInvalid` `:claimed`. Its `LoopHooks` method is sim.jl's
  and compiles the check away on the loop's path (D-318).
- The model's doors (D-317), each gated on the claim (D-318):
  - `init!`, whose condition method resolves and whose plan method refuses
    an origin `_check_origin` rejects, the exact origin `_origin` reads off the
    forms `_exact_origin` takes, refusing one whose run the clock's integers
    cannot carry by `_clock_integers`, the checked clock formula at the run's
    two ends (D-457), does the writes, asks the stepper to
    reset its carried state, `reset_stepper!` (D-452), runs boundary zero as
    a stretch hosted by `_hosted`, at a non-nominal scalar after the frozen
    cells' nominal projection and round (D-481), and settles it through the
    hooks (§14.5, D-223);
  - `overlay!`, in the same two methods, whose condition method resolves with
    the stores as the merge bases, `_store_values`, and whose plan method
    raises the discontinuity notice and runs the continuing settling as a
    stretch hosted with host `:overlay` (§12.6, §14.1, D-429, D-452);
  - `apply!` on a model, gated under `NoHooks` before the inner
    `_apply_plan!`, which `init!` and the simulation's forwarding method call;
  - `restore!(model, model_state; hooks)`, whose fingerprint check
    `_check_checkpoint!` and grid check `_check_grid!` precede the ungated
    inner `_restore_state!`, which
    the simulation's door body calls and which hosts the copy and the settling
    as one stretch, writing `:built` under host `:restore` (D-441), with
    the scalar fallback on a state at another scalar (D-274, D-319).
  `frame!` (frame.jl) and `trim!` (trim.jl) are the other two gated doors.
  The stepping primitives `evaluate!`, `integrate!`, `boundary!`,
  `offtick_boundary!` and `boundary_zero!` stay ungated (D-318).
- `phase_bodies`, and `evaluate!` on the executor and the model. The model's
  runs the `x_deriv` block alone when `fresh` is set, and clears it (D-447).
- The one boundary routine `run_boundary!(model, due)` over its due set, a
  tick index, `nothing` or `ESTABLISH`, with `run_ticks!` selecting the
  ticks block by arity (§10.5, §10.6, D-185, D-445). It raises the
  stepper's discontinuity notice where a handler fired, which
  `event_phase!` returns, or its due set is not empty (D-452). `boundary!`,
  `offtick_boundary!` and `boundary_zero!` are thin wrappers over it, and
  `overlay!`'s continuing settling is its empty due set (D-429). Beside it
  `_round!`, `_establishment_round!`, the round at boundary zero's phase that
  the nominal halves of `init!`, `trim!` and `linearize`'s `about` form run
  (D-205, D-213, D-481), and the §10.6 event phase `event_phase!`, with its
  `FiringBudget` degradation into the model's diagnostic cell.
- The seam's framework side (§10.2, D-452): `integrate_step!`, the attempt
  loop, which the frame loop calls with the step's offered length, the
  instant no attempt may pass, its frame index and the freshness flag, and
  which returns the accepted length. It counts the attempts into the cursor,
  commits an accepted trial from `xnext` after the `isfinite` sweep
  `_check_finite!`, and puts a rejected attempt's start back from
  `startpoint`. `_shaped` shapes a proposal into a length by equal division
  over `_shaped_steps`' count, clamped into `[h_min, h_max]` and capped at
  the floor, and refuses one that is not a number as an `InternalInvariant`
  under a cursor that names integration.
  `_at_floor` tests an attempt against `_floor_steps`, the floor's count, and
  the loop accepts a rejected attempt there and takes the floor's attempt
  past `attempt_budget`, each reported once a frame by `_report_floor!` as
  `StepFloor` (D-460). `_step_end` writes where a step ended. The bare primitive `integrate!(model, h)` is
  one step toward `t + h`. `_check_finite!`'s `NonfiniteState` names the
  loop's frame or, off the loop, the frame top the clock rounds to (D-157,
  D-445).
- `warnings(::Model)` (D-250), and the reads `signal`, `state` and `modes` on
  the model, which refuse an unknown path through `_component_index` and
  `refuse_path` (D-440). A value read takes no leaf address, and `gather` on a
  model evaluates for the source `:model` (§14.4, D-488). The method on a tap
  set is linearize.jl's.
- The one host of model code `_hosted`, which runs a stretch on the model it
  is given, a service's scratch included, and on a throw writes that model's
  status by the host and rethrows the `StepError`. Its callers are the
  model's `frame!` (`:loop`), `init!` and its nominal half (`:boundary_zero`),
  `overlay!` (`:overlay`), the inner restore (`:restore`) and the services'
  evaluations in trim.jl (`:trim`) and linearize.jl (`:linearize`). Beside it
  the one `StepError` constructor `_wrap_step`, its one caller `_hosted`, and
  the species rule `_species` with the runtime bundle-field match, a
  withheld face matched against the names of the faces `y_feedthrough`
  receives (§8.2, §13.2, §13.4, D-059, D-221, D-248, D-441).
- The checkpoint's model-level half: `_fingerprint`, and `checkpoint(model)`
  over the rest gate `_assert_at_rest`, the status and the clock on a grid
  top, which `overlay!` and the simulation's doors share, with its two
  refusals, `ServiceLifecycle` and `CheckpointMidFrame` (D-274, D-319,
  D-429). `_check_checkpoint!`, the fingerprint check the restoring
  doors and replay's entry pass share, collecting `CheckpointMismatch`, and
  beside it `_check_grid!`, the grid check the three restore doors share,
  collecting `CheckpointMidFrame` into the same list, and an `ArgumentInvalid`
  on `t0` where a state's origin fails `_clock_integers` (D-457).

Spec: §6.3, §8.2, §9.2, §9.4, §9.5, §10.2–§10.6, §11.2, §11.8, §12.4, §12.6, §13.2,
§13.4, §13.5, §14.1, §14.5, §14.8, D-059, D-157, D-185, D-213, D-221, D-223, D-248,
D-250, D-254, D-260, D-274, D-317, D-318, D-319, D-320, D-429, D-445, D-447,
D-449, D-450, D-452, D-454, D-460, D-481, D-500.

### `src/precompile.jl`

The precompile workload (§9.7, D-289): `workload_loop`, a closed loop of
library components, and `workload`, its run through the loop's path, a run
under `BS3`, `trim!` and `linearize`. The `@compile_workload` call inside `@setup_workload` runs
`workload` while the package precompiles, and `test_precompile.jl`'s child
runs it in a fresh process. Nothing in the package depends on it, so
`src/Redstone.jl` includes it last, after the library it uses.

Spec: §9.7, D-289.

### `src/readers.jl`

- The closed read-selector family `get_state`, `get_deriv`, `get_mode`,
  `get_output`, `get_input_face` and `get_output_face`, each taking a leaf
  address as its `leaf`, a `Symbol` read as its string (D-276, D-511).
  The store selectors are `get_state`, `get_deriv` and `get_mode`.
- `get_mode` reads a mode through `get_state`'s store path (D-490).
  `_store_leaf` looks a store read's head up and resolves its steps for the
  three store selectors, and `StoreRead`'s first parameter is the store's letter, `:s` or `:m`, which
  `_stores` turns into the executor's store vector, as conditions.jl's
  `StoreWrite` does. The declared modes are `m_init`'s, read bare as conditions.jl
  reads them, so a component with no modes declares `nothing`: a headless
  address there is `:store_shape` with no names and a named one `:undeclared`
  with none. A refusal's `declares` names the family, `:state_field` or
  `:mode_field`, on the store selectors' `:store_selector` too.
- The mount step (§14.9, D-277). `Reads` carries its mount chain as
  `prefixes`, and `_mount` walks it from the root's level row, each prefix
  from the level the previous one reached (§13.3), to the mount path and the
  level there, reporting a failed chain once. `_rebase` then turns each selector
  into a `MountedRead`: the selector as authored, the mount, the
  root-authored selector and the head and steps of its leaf. A path
  selector's path is walked from the mount level and joined to the mount.
  `get_input_face` looks its head up among the input faces of the mount level
  and follows the export chain to its root input. `get_output_face` looks its
  head up among the output faces of the mount level and becomes `get_output`
  of the port behind it. The callers
  rebase and resolve one selector at a time, so the collected list keeps the
  authored order, and the resolvers read the rebased selector.
- The export chain's lookup, `_input_faces_at` and `_face_producer`, shared
  by `get_input_face`'s rebase and a condition's `u` entry in conditions.jl
  (D-277), over `terminal_producer` (D-315).
- The leaf address (D-276). `parse_leaf` splits it at resolution, a headless
  address, empty or beginning at a step, with no head, and every selector's
  `leaf` defaults to the empty address. `_supplied_head` gives a headless
  address the letter of a bare declaration, by its declared shape: a path
  selector's at the rebase step, through `_read_shape`, and a face
  selector's through `_parsed_face`, so every later step reads a name. A
  headless address against a named store is `:store_shape`, against a named
  contract or an assembly `:port_shape`, the names in hand (D-437, D-438). A
  face selector parses its address as a path selector does, every face being
  an identifier (D-511). `get_output_face` at a primitive level, the root
  included, reads its ports. `StoreRead`'s field is a bare store's letter, read
  whole. `resolve_leaf` checks each step against the declared type, an index
  step on an `SArray` the walk opens or on a tuple, one index within its
  length (D-510), and a `.name` step on any other isbits struct, a
  static array included, as descriptor.jl's kind marker reads it (§14.4,
  D-507), and returns the chain or a `LeafRefusal`, the six leaf reasons any kind wraps.
- The location (§14.4, D-510). `_leaves_before` gives the type a chain lands
  on and the leaf types the walk lays out before it. `_location` turns a
  cell's address and a chain into the part's own `CellAddr`, each offset the
  cell's plus the count of that leaf type before the part, or a flat offset
  into the part's type and offset. `_state_location` locates a state leaf in
  `xbuf`, and conditions.jl's state entries share it. `_leaves_before` and
  `_location` take their arguments unspecialized, since they run once per
  address.
- `walk_steps` runs a chain as `getfield` and `getindex` calls unrolled at
  generation, for a discrete store's read and a condition's tree position.
  A step is an `AccessStep`, and a condition's tree position is a tuple of
  the same steps, so the specialized `apply!` runs on the same walk.
- `reads` and `Reads`.
- The internal `_compile_reads`, which yields a `Reader{T}`. `StateRead`,
  `DerivRead` and `CellRead` hold a location and gather there, so a read of
  one scalar is one load. `StoreRead` keeps its chain as a type parameter,
  since a discrete store is held whole (D-510). The `CellRead` core reads a
  store bundle, so every gather over a table shares it. Its `source` argument is the source
  the reader runs over, and under `:table` the resolver refuses a store
  selector (§14.4, D-406). `_compile_reads`, `_resolve_reads` and `_mount`
  take the read set unspecialized, so a new label set compiles none of them
  (D-407).
- The violations, `ReadResolution` values built by `_reader_violation` and
  `_leaf_violation`, the same at trim, at linearization, at attach and at
  `series` (D-406, D-407).
- `gather_reads`, `apply!`'s twin over an executor. It reads its entries
  through the generated `_read_entries`, which the snapshot method in
  dataplane.jl shares.
- The output-port candidates, read off the `Outputs`. `get_output` on an input
  port is refused with its producer, through `_face_producer` (D-488).
- `_resolve_entries`, the one loop of mount, rebase, source rule and resolution
  that `_resolve_reads` and the evaluation by hand share, its sources
  `:executor`, `:table` and `:model`, the last refusing `get_deriv` (D-488).
- The evaluation by hand (§14.4, D-488): `gather_labeled`, `gather_selector` and
  `gather_read_set` over `_home_value`, the value at an entry's location or a
  store's value walked as data by `_walk_data`, so no `Reader` is compiled; `signal_addr`,
  `signal`'s name looked up whole among the layout's names at a path, or a bare
  output's `y` where it is left out, its refusals `ReadResolution` with no
  label.
- Activation identity on readers, checked as an internal invariant. The same
  check on plans sits in conditions.jl's `apply!`.

Spec: §11.2, §13.1, §13.3, §14.1, §14.4, §14.7, §14.9, §14.10, D-125, D-130, D-253,
D-276, D-277, D-315, D-406, D-407, D-437, D-438, D-488, D-490, D-507, D-510,
D-511.

### `src/roster.jl`

- Device/binding traits and conformance `check_binding` and `check_device`.
- The roster, whose entries work as follows (D-261):
  - each entry keeps the device, its stable id, its thunk, its abort policy
    `should_abort`, its account and its handle;
  - each entry reads its binding, writer and diagnostic cell through the
    handle by `_handle`'s typeassert.
- Both claim sources and the harness writer.
- §11.5's drain thunks, beside the claim sources and the harness
  writer (D-260, D-261):
  - `DataPlane(layout)` compiles none;
  - the plane's harness thunk is the `_no_drain` sentinel until a door or a
    roster change compiles it;
  - `reclaim!` takes the store and the run's trace from `attach!` and
    `detach!` rather than reading either off the plane, and runs under the
    roster's lock, dataplane.jl's `ClaimIndex` (D-498).
- `_install_writers!`, the file's last section, with `_writer_schemas`
  (§11.5, D-261): the trace's schema-list growth rule, and the one site a
  drain thunk is compiled at, against the executor's store and the run's
  trace that it takes as arguments, with the appended range as a local
  (D-260). `reclaim!` and sim.jl's `_open_run!` call it.
- The loop is a writer too, so the plane holds the loop's diagnostic cell
  and account, and §11.2's published holder with them (D-256).

Spec: §11.2, §11.3, §11.4, §11.5, §11.6, §11.8, §12.4, D-255, D-256, D-260,
D-261, D-498.

### `src/show.jl`

- Each artifact renders through `show`, with no accessor beside the
  rendering.
- `Structure`, `Outputs`, `Events`, `Schedule`, `Build` and `Deployment` each
  have the compact one-line form and the `MIME"text/plain"` tables. That makes
  twelve methods over one `_lines` per artifact.
- The `Outputs` and `Events` tables, with the `Build`'s `feedthrough:` line
  between them (D-261):
  - each table prints each row's path, the root's empty path as `root`
    through `_path_label`, and the `Events` table holds only the components
    that declare an event;
  - `_feedthrough` derives the line's edges from the structure's connections,
    the consumers' `feedthrough_faces` and the producers' stage-2 names
    (§8.2);
  - every `(path, name)` pair, a feedthrough end or a route's hop, renders
    through `_named` in slash form, a bare port by its face `u` or `y` (D-437).
- The `Structure`'s grid report after the anchor table: structure.jl's
  `_grid_report` over the anchors, with `_grid_block`'s lines set under
  `grid:`, and no block for a structure with no anchors (D-466).
- The `Structure`'s `input routes:` and `output routes:` blocks after the
  grid block, one line per route of a root face, its hops joined with ` → `
  (§13.7), derived through `face_routes` over the root's level row (D-315).
  A side with no root face prints no block. `_pin_marks` marks an input route
  ending at a pinning consumer, `pinned by tier` or `pinned by declaration`, in
  one column after the block's widest route (D-468).
- The `Schedule`'s hyperperiod chart, over `H = lcm D₀(i)` base ticks, with its
  binary guard at 100.
- The `Deployment`'s `schedule:` block, its own and not the `Schedule`'s
  lines (D-471):
  - `_schedule_lines` prints the heading alone where the schedule has no
    rows (D-496). Otherwise it prints the anchor table with each anchor's `Δt`,
    `τ`, `D₀` and `Φ₀`, then one row per discrete component and per rate
    scope with `Dₐ`, `Φₐ`, `D₀`, `Φ₀`, `Δt` and `τ`. It reads `(Dₐ, Φₐ)` from the
    structure, whose discrete components and scopes stand in the schedule's
    order, and derives the anchors' counts through structure.jl's
    `_anchor_counts`, as `bind_schedule` and the descriptor's writer do;
  - `_admissible_line` states `Δt_base` against the grid report's coarsest
    admissible value, structure.jl's `_grid_report` over the anchors, with
    the whole factor between them, dropped at 1, and no line where the
    structure has no anchors;
  - `_seconds_label` prints a count of base ticks as exact seconds, the
    product taken in `Int128`;
  - `_chart_lines` draws one column per unit of the `Lattice` over the joint
    period, `lcm(hyperperiod·base, frame)` units, with the frame tops' row
    first and the binary guard at 100 columns. A row's column is blank
    where no base tick falls;
  - `_schedule_counts` and `_chart_ruler` are shared with the `Schedule`'s
    own form.
- The `Deployment` prints no grid block (D-466). Its
  parameters line names `h_max` resolved and prints the three time
  quantities exact (D-454), `Δt_base` only where one is bound (D-484), `h_min` where one is set, and the long form
  adds `firing_budget`, `localization_tol`, `localization_budget` and
  `attempt_budget` (D-460). `_steps_line` states the steps of
  a frame no due instant falls inside, one `cld` over the bound's ratio to
  the unit, under a proposing method the range from it to
  `⌊Δt_frame / h_min⌋` (D-460), and names each schedule row whose ticks are
  not all frame tops, one divisibility check per row, the count then
  labelled per unsplit frame (D-449).
- The published `FrameworkStatus`'s two forms. The `MIME"text/plain"` form
  prints one block per writer and the pacer's line last. It prints each
  writer × kind in full up to `STATUS_MAXLOG` cumulative occurrences, and
  count-only past it.
- The two forms of four values beside the artifacts, under the same
  conventions:
  - the `Simulation`'s lifecycle and clock, its input mode on a line of its
    own, its deployment's compact form, the termination record, the
    retained log's count off `logged`, unread while running, the devices,
    the latest published status's compact form, none while built (D-497),
    and the warnings;
  - the `Series`' snapshot count and `t` span, and each column's label and
    element type, no values (§11.2);
  - the `TrimReport`'s verdict, the backend's status and counts on a line
    of their own, the decisions with any bound reached, the residuals
    beside their tolerances and the committed ones, the committed checks
    and the fired events;
  - the `Linearization`'s operating point per tap list and each matrix as a
    table under its labels, read by integer index so the plain and the
    labeled form print alike, an empty list and its matrices printing no
    block (§14.10);
  - `_number_column` aligns a column of numbers on the decimal point, in
    the `TrimReport`'s and the `Linearization`'s tables. Its header ends at
    the point where it fits and starts at the column's edge otherwise.
    `_column_table` builds `_table`'s rows from such columns.

Spec: §8.2, §9.2, §10.5, §11.2, §11.8, §12.6, §13.7, §14.8, §14.10, D-136, D-257, D-261, D-315, D-437,
D-449, D-454, D-460, D-466, D-468, D-471, D-476, D-478, D-484, D-496, D-497, D-500.

### `src/sim.jl`

- §13.5's block: the four termination sources `EndTimeReached`,
  `ModelRequestedStop`, `ControlRequestedStop` and `LoopError`, `StopPolicy`
  and `TerminationRecord` (D-203, D-255). `ModelRequestedStop` carries the
  requester's path, port and reason (D-316).
- `Run`, §12.6's run state with the frame and boundary counters, and
  `closed(run)` (D-255, D-260, D-317).
- The mutable `Simulation` of four fields, the model, the plane, the control
  and the run, its model a `Model{Float64}` by type (§12.6, D-256, D-317).
  `Model` and its materialization are model.jl's.
- `Simulation(model::Model{Float64})`, the one constructor every simulation
  goes through (D-317). It claims the model by compare-and-swap, and refuses
  one already claimed or not at `:built` as `ArgumentInvalid` (D-318).
- The doors' recording keywords, checked by `_check_recording`.
- The three sugar forms `Simulation(::Deployment)`, `Simulation(::Build)`
  and `Simulation(::AbstractComponent)`, each a composition through a
  `Float64` model (D-254, D-317).
- `warnings` on the simulation, forwarding to the model's (D-250).
- The two lifecycle gates `assert_stopped` and `assert_configurable`, one for
  the readers and one for the roster, beside the advances' gate
  `_assert_advanceable` (§11.3, D-232, D-317). The readers' gate also holds
  the simulation's `signal`, `state`, `gather` and `modes` (D-488).
- `init!`, `overlay!`, `restore!`, `run!`/`step!` and `replay!`, with the
  run body `_run_body!` and the door body `_enter_checkpoint!` (D-274). The
  simulation's `init!` and `overlay!` are the gate and the run's bookkeeping
  around the model's doors, `overlay!` taking its header after the settling
  (D-429), and `_enter_checkpoint!`, over a `Checkpoint`, opens the
  run before it calls the model's inner restore. All three are model.jl's
  (D-317).
- `checkpoint(sim)`, the wrap of `checkpoint(sim.model)` with the run's two
  counters over the rest gate `_assert_at_rest`, the lifecycle test, with the
  model's gate below it, which `overlay!` shares (D-429, D-441), and `restore!`'s two forms, of a `Checkpoint` and of a bare
  `ModelState{Float64}`, each checking through model.jl's
  `_check_checkpoint!` and `_check_grid!`, with the scalar fallback on a bare
  state (D-319).
- `trim!` and `linearize` on the simulation, each gated on the lifecycle over
  the model's `_solve_problem` or `_linearize`, `trim!` committing through
  the simulation's `init!`, with the misuse forms forwarding to the model's
  (§14.8, §14.10, D-319).
- `_reset_periphery!` and `_open_run!`.
- §12.4's run bracket, beside `_run_body!`, which runs it around devices.jl's
  spawn and wrapper:
  - the init bracket `_init_devices!`, with its interrupt arm. An
    `InterruptException` in `init!` sets the `:interrupt` stop in place of
    `DeviceCrash`. The bracket lists each entry in the run's own list before
    its `init!`, so an interrupt escaping the bracket leaves no initialized
    device unreleased;
  - `_finish!`, which sets the sticky status, clears the pause flag and wakes
    the waits;
  - the tail `_tail!` under `join_timeout`, which `Control` carries (D-256).
    An interrupt reaching the tail collapses the remaining joins into
    `DeviceJoinTimeout` by name (D-198, D-268);
  - the sweep `_sweep_tail!` after the tail, which builds the
    `ResidueRecord`s, dataplane.jl's (§13.5, D-203), and folds the model's
    diagnostic cell into the loop's account beside the loop's own cell
    (§11.8, D-317). `_present_residue` prints them, and the bookkeeping of
    `_run_body!` and `step!` calls it only once the termination record,
    where the run ended, and the running flag are written (§12.4);
  - `_discard_late_staging!`, a replaying advance's last take of the staging
    cells at its halt, ahead of the sweep and the mode's flip, which `step!`
    calls too (§12.7, D-451).
- `attach!`/`detach!`.
- The pause verbs `pause!`/`resume!`/`paused`, beside `stop!(sim)` (§12.1,
  D-268).
- The pacing verbs `pace!`/`margin!`, the readers `pace`/`margin`, and the
  `Pacer` each `_run_body!` creates (§10.7, §12.1, D-269).
- §12.2's thread-budget check `report_thread_budget!` (D-027).
- Staging, the drain with its replay substitution, and publication:
  `stage!`, `drain!`, `_replay_drain!` and `publish!`, with the run's copy of
  the roster (§11.3). `stage!` holds the roster's lock from reading the
  harness writer to merging its batch (D-498). Both drains fold the model's diagnostic cell into the
  loop's account beside the loop's own cell (§11.8, D-317). Both return
  whether a batch reached the table, the drain's report (§10.3, D-447).
- The loop's `LoopHooks`, one per advance, per `init!` and per restore: the
  frame index's advance and the drain at the top (D-441), and publication then the stop sample at every settled
  boundary (§11.2, §13.5, D-317). The top returns whether the drain applied
  a batch, so the discontinuity notice never depends on how a run is split
  into advances. `_advance!` calls frame.jl's `run_frame!` and tells it that
  every frame after the advance's first continues the last one, since a door
  or a stepping primitive may have written the model between advances
  (D-447, D-452). `FrameHooks` and `NoHooks` are model.jl's.
  The claim's gate has its `LoopHooks` method here, a no-op, so the
  simulation's doors pass (D-318).
- Publication's `task_state`, read off `run_tasks` by `_status` (§12.2,
  D-270).
- §12.6 and §12.7's input mode: `mode(sim)`, `to_time` and `live!` (D-260).
- `_bind_policy`, which builds each advance's `StopPolicy` and its ignore
  mask through `_ignored_requests`, and `_stop_hit`, the scan of the `StopFlag`
  buffer (D-316).
- `t_end` and `ignore_stop_requests`, the advances' keywords, and `run!`'s
  `UnboundedRun` advisory (D-255, D-260, D-261, D-316). The bounds `t_end`,
  `t_plus`, `frames` and replay's `to_time` are checked against model.jl's
  `_last_frame` through `_frames_fit`, or directly for `frames`, so an
  advance past the last frame the run may take is refused up front. An
  unbounded `run!` ends on `frame!`'s refusal of the frame after it, its
  record a `LoopError` (§12.6, D-445, D-450).
- The lifecycle, derived, and the termination record (D-317).
- The frame loop `_advance!`, whose catch disposes only and stores every
  throw as the frame's failure (§13.4, D-317, D-441). The
  one constructor `_wrap_step` and the species rule `_species` are model.jl's.
- §12.4's mask, its unmask points, and the interrupt arms of `run!` and
  `step!` (D-268). The invariants each arm keeps are
  stated in the comments at those sites.
- The accessors `lifecycle`, `mode`, `termination`, `latest`, `logged` and
  `trace`.
- `series` and `Series`, the post-run extraction from the log through the
  read resolver for a table source, with the `ReadSetMisuse` fallback for
  a bare NamedTuple or a whole tap set, through readers.jl's
  `_not_a_read_set`, and `_column`, the function barrier that gathers one
  entry over the log, specialized on its location, so a new chain to a type
  already read compiles none (§11.2, D-407, D-510). A `Series` forwards its columns as
  properties after its four fields, `_SERIES_FIELDS`, which `series`
  refuses as labels with `ReadSetMisuse` `:reserved_label` (D-474).
- A one-line forwarding method on the simulation for each of the model's
  `signal`, `state`, `gather`, `modes`, `phase_bodies`, `apply!`, `evaluate!`,
  `integrate!`, `boundary!`, `offtick_boundary!` and `boundary_zero!`, which
  are model.jl's (D-317). The first four pass `assert_stopped` first (D-488). `apply!` forwards to the ungated `_apply_plan!`
  (D-318).

Spec: §6.3, §10.2–§10.7, §11.1–§11.5, §11.8, §12.1–§12.7, §13.4–§13.6,
§14, §14.1, §14.5, §14.6, §14.8, §14.10, D-027, D-101, D-198, D-203, D-218,
D-219, D-223, D-232, D-233, D-250, D-253, D-254, D-255, D-256, D-260, D-261,
D-268, D-269, D-270, D-274, D-316, D-317, D-318, D-319, D-407, D-429, D-445,
D-447, D-450, D-451, D-452, D-474, D-492, D-494, D-498, D-510.

### `src/stepper.jl`

The seam's backend side (D-452): the abstract type `AbstractStepper` every
stepper subtypes, the protocol's generics `propose`, `attempt!`, which returns
the backend's verdict, `discontinuity!`, a no-op by default, the retained
`startpoint` and the generic `dense!`, the default and `dense!` both over
`AbstractStepper`, and the steppers `RK4Stepper` and `HeunStepper`, each
bound from its algorithm token by `bind_stepper` at `compile` (D-442), each
proposing `nothing` and accepting every attempt, which writes the step's end
into the executor's trial buffer `xnext`. `checkpoint_stepper` and `restore_stepper!` are the checkpoint pair,
and `reset_stepper!` puts the carried state back as bound, at `init!`. None
of the three nor `propose` has a default, and both steppers carry `nothing`
(D-274). `BS3Stepper`, the Bogacki–Shampine 3(2) pair under
proportional-integral control, its constants `BS3_*` and its tableau beside
it, carries its proposal and its controller's memory, clears the memory at a
notice, pays all four stages at every attempt, and bounds the proposal
after a rejected first attempt by `_starting_bound`, from that attempt's
first stage, the infinite proposal being its starting state (D-461). The
seam's framework side, `integrate_step!`, is model.jl's, and the tokens are
deployment.jl's.

Spec: §10.2, §10.4, §12.6, §14.10, D-017, D-274, D-442, D-452, D-461.

### `src/store.jl`

- Per-eltype cell stores `CellStore` and `CellAddr`. A handle type is its own
  eltype, as `leaf_types` in leaves.jl decides (D-237).
- The `StoreBundle`.
- `_unrolled`, the body of every generated tuple walk, and its twin
  `_unrolled_tuple`, which returns the elements as one tuple and serves the
  value-building walks of this file, readers.jl, bindings.jl and
  conditions.jl. They sit in the first file that walks, since a generator
  calls only functions defined before it.
- `capture_stores`, one boundary's fresh copy of a bundle, a fresh buffer per
  eltype store, unrolled over the stores (§9.8).
- Gather `gather_cell`/`gather_group` and the checked scatter
  `scatter_cell!`/`scatter_group!`. The scatter's check is §9.5's always-on
  check, decided at generation (D-235). A bare side is one cell: `gather_input`
  reads a group or one cell, and `scatter_group!`'s `CellAddr` method writes a
  bare port's value under the same check, its failure on the port `y` (D-437).
  `gather_input_barrier` is the same gather behind a `@noinline` call, for the
  executor's update and handler bundles.
- `_cell_key`, and `STOP_FLAG_KEY`, the `StopFlag` buffer's key (D-316).
- The `Clock` of `t` and `t₀`, the frame and boundary counters being the
  run's (D-260, D-317):
  - its `t` is in the model's scalar;
  - `activation_scalar`, the scalar an executor runs at, read off its clock
    (§9.4);
  - its origin `t₀` is a `Rational{Int}`, exact, beside `origin`, `unit` and
    `scale`, the origin and `Δt_unit` over one denominator in
    `Int128`, which `_set_origin!` writes where the origin is set and
    `_grid_integers` computes (D-457);
  - `_instant`, the float nearest an exact instant from its position, one
    integer multiply-add and one division over the three integers, its
    multiply and add plain in the loop and checked at the door (D-456,
    D-457); its `Clock` method forwards the clock's integers;
  - the division `_nearest`, one float division while both integers stay
    within `MAX_EXACT_INTEGER`, `2^53`, and past it `_rounded_quotient`, a
    long division in `UInt128` that rounds once (D-458);
  - `_set_origin!` writes boundary zero's clock through `_instant` at
    position 0, as every later clock is written (D-458);
  - `_origin_clock`, the float a reader of the origin takes: boundary zero's
    clock, from the exact origin by `_nearest`, never `Float64(t₀)`, which
    can sit an ulp off it past `2^53`. Its `Float64` method reads a clock as
    it stands (D-458).

Spec: §9.5, §9.7, §10.5, §13.5, D-162, D-235, D-237, D-260, D-316, D-317, D-437,
D-456, D-457, D-458.

### `src/structure.jl`

- Endpoint and face resolution, with the root's face invariants. The
  resolvers return routes, the hops `(path, face)` from an endpoint down to
  its terminal: one for a producer, one per consumer (§13.7).
- The flatten pass runs under one structure-step barrier (D-261):
  - `StructureDraft` accumulates the per-component columns the `Structure` is
    built from, among them the tiers, the rate chains and the fold's `Timing`s,
    and holds `scope_rates`, each rate scope's chain beside `scopes`, scratch
    the trial binding reads;
  - resolvers record into the step's list;
  - `Structure.root_types` holds the root-input types the wire pass fixes
    ahead of construction;
  - as the step's last act, the artifact is built complete as rows at the
    barrier, with one `ComponentEntry` per primitive in walk order and one
    `Anchor` per `Absolute` entry.
- `LevelEntry` and `Child`, one row per assembly in walk order with its
  children and its declared wires, the accessor `membership` on a `Child`, and
  `terminal_producer`/`face_routes` over them (D-315).
- The sample-time fold, `_child_scope`, in checked `Int`: a composed divisor
  or phase past `Int` is recorded as `RatesViolation` `:range`, once per
  entry, so a bare container key's elements share one refusal, and a rate
  its own check refused composes nothing (§9.1, D-459).
- The grid arithmetic the trial binding and deployment.jl's `bind_schedule`
  and `_lattice` share (§9.2, D-465): `_as_int`; `_anchor_counts`, one
  anchor's division pair at a base tick in `Int128`; `_timing_counts`, one
  timing's multiply-add in checked `Int`; `_max_frame`, the frame loop's
  margin. Beside them the grid attribution `_grid_report` (D-187), which no
  artifact holds and `bind_schedule` and show.jl's `Structure` each derive
  (D-466):
  - the constraint pool, with each entry's leave-one-out refinement factor;
  - the prime attribution of `gcd(pool)`'s denominator, by `_prime_powers`,
    a trial division stopping at `PRIME_DIVISOR_CAP`, and `_supplies`, the
    supplier test: a prime power divides the entry's denominator, and an
    unfactored cofactor shares a factor with it (D-459);
  - a driving offset's nearest non-refining neighbours, each a product under
    the shared catch, one whose arithmetic leaves `Int` not offered (D-459).
- The trial binding `_check_trial_binding`, on a fold with no
  `RatesViolation`: it binds at `Δt_frame = Δt_base = gcd(pool)`, `1//1` for
  an empty pool, and refuses a count past `Int` there as `RatesViolation`
  `:range`, once per entry. A gcd no `Rational{Int}` holds refuses every
  anchor's entry; an anchor count, its `Absolute` entry; a component's or a
  rate scope's divisor, the first `Relative` link its running count passes
  (`_composing_link`); a margin with no frame, each component at the largest
  divisor, at the link where its count reaches it. The rate scopes' divisors
  take no part in the margin, as in `_lattice` (§9.1, §9.2, D-465).
- The shadowing check ahead of `classify` in the walk (D-246).
- The component frame around the walk's two branches (D-248).
- `_check_wire_shape` refuses a wire declaration whose value is no collection
  of pairs as `IllegalWireEntry`. The walk checks a level's three
  declarations together, ahead of every other read of them, and throws at
  once. A tuple is read through `nfields` and `getfield`, so a new model
  compiles nothing there (§8.6, §13.1, D-477).
- `_check_face_names` refuses an assembly face that is no identifier as
  `IllegalName` on the side that declares it (D-511), and a face name repeated
  among its input and output faces as `FaceNameCollision` `:assembly`; the
  root check `_check_root_faces` collides the keyed names, so
  two bare contracts collide on nothing, and the root claims a bare `u_types`
  as the root input `u` (D-210, D-437). The walk runs assembly.jl's
  `check_store_names` beside `check_stores` (D-511).
- The service walk `resolve_authored` runs from the root's level row and
  follows the structure's children, refusing no traversal past a generically
  held child (D-414). It searches
  `Structure.levels`, each assembly's children as the walk derived them, so a
  service derives none again. A path with no row is a primitive. The walk
  sits in the file's last section, after the `Structure` it reads.
- The walk and the endpoint resolvers take components, assemblies and the
  root unspecialized, so a new component or root type compiles none of them
  again (§9.7, D-289). A function that takes a connection or its endpoint
  tuple, as `_fanout` does, still compiles once per connection type.
  `Structure`'s constructor finds each level's instance in a vector through
  a table of indices, since a `Dict` of instances compiles its `setindex!`
  once per component type.

Spec: §6.1, §6.3, §8.1, §8.2, §8.5–§8.7, §9.1, §9.2, §9.7, §10.5, §13.1, §13.3,
§13.7, Appendix C, D-130, D-187, D-208, D-210, D-211, D-229, D-236, D-246,
D-248, D-253, D-261, D-289, D-315, D-414, D-437, D-445, D-459, D-465, D-466,
D-478, D-511.

### `src/trace.jl`

- The input trace:
  - the mutable `Trace`, holding its header, two lists that grow in
    place, namely the writers' schemas and one sparse `TraceBatch` per drained
    batch, compared as a value, and the length a replay reads its bound off, which is also the
    ordinal each record carries and which the drain advances at its top
    (D-255, D-260);
  - the header is a `Checkpoint`, nominal by type (D-317, D-319),
    written once. `init!` writes it after boundary zero's first publication,
    and `restore!` and `replay!` open their run with the checkpoint they
    restore. It is `nothing` only between
    `init!`'s opening of the run and that publication (D-274).
- `_record!`, the conversion at the drain, called from dataplane.jl's `_drain!`
  (§11.5, D-176).
- `trace(sim)`, defined in sim.jl, which hands back a detached value, the
  checkpoint copied.
- Replay's up-front entry pass, run by `_compile_feed` in sim.jl. It validates
  the header, the schemas and the records. Both stages, `_check_checkpoint!`
  with `_check_schemas!` and then `_compile_records!`, collect (D-217).
  `_compile_records!` builds each writer's scatter through `_replay_writer` and
  `_apply_thunk` into `ReplayRecord`s. The
  pass builds the `ReplayFeed` the drain reads.

Spec: §11.5, §12.6, §12.7, §14.5, D-029, D-038, D-101, D-176, D-217, D-218,
D-254, D-255, D-260, D-261, D-274, D-317, D-319.

### `src/trim.jl`

- `TrimProblem`, with its `checks` and `check_tolerances` defaulting to
  empty (D-262).
- `at` on a `TrimProblem`, field by field: the condition post-composed, the
  read set mounted, the path-free fields and a `reads` that is no read set
  passed through (§14.9, D-277).
- The `solve` seam, with `LevenbergMarquardt`.
- `trim!` on a `Model{Float64}`, gated on the claim (D-318), refusing what
  `_check_origin` rejects before the search (§14.8), over D-213's
  two-half scratch world. Each half is a scratch `Model`, built by model.jl's
  `_scratch` (D-317, D-319).
- `_solve_problem`, the solve through the verdict's evaluation, with both
  halves' clocks set at `t0` through store.jl's `_set_origin!` (§14.8,
  D-458), and `_verdict!`, which takes the caller's
  commit, both shared with the simulation's method in sim.jl (D-319). The
  guess evaluation, each seeded evaluation and `_verdict!`'s committed-state
  evaluation are stretches hosted by model.jl's `_hosted` on the scratch that
  runs them, host `:trim`, pointer 0, phase `:evaluation`, the guess
  evaluation's round at round 1 (§13.4). The committed-state evaluation runs
  on the nominal scratch, which the solve's packing carries, after the
  commit's `checkpoint(model)` is restored onto it, so a throw there leaves the
  commit in place and the model `:consistent` (D-482).
- The misuse fallback on a `Model`, and `ArgumentInvalid`'s `:non_nominal` on
  a `Model` at another scalar (D-319).
- `TrimReport`, with its `committed_checks` (D-262).

Spec: §9.6, §13.1, §14.5–§14.9, D-070, D-158, D-213, D-224, D-253, D-262,
D-277, D-317, D-318, D-319, D-458, D-482.

### `test/files.jl`

`FILES`, the suite's file names, the costliest first: the order `runall`
runs them in and the driver's queue. Included by `RedstoneTests.jl` and by
`runtests.jl`, which loads nothing else of the suite.

### `test/fixtures.jl`

The suite's fixtures:

- The coverage component set.
- The named assemblies.
- The devices and bindings.
- The `condition` methods, the condition-method idiom over the framework's
  generic. The generic lives in `src/conditions.jl`.
- `Pendulum`.
- The bare-store fixtures `BareAccumulator`, `BareTicker`, `BareLatch` and
  `Negator`, with the assembly `bare_world()` (D-438).
- The bare-contract fixtures `BareScale`, `BareFlow`, `BareSpin`, `BareSummer`
  and `BareRamp`, with the assemblies `bare_loop()` and `bare_ports_world()`,
  bare ports two levels down, wired by their faces `u` and `y` (D-437).
- `pinned_fanout()`, a root input pinned by tier and by declaration beside a
  tolerant consumer, and one pinned by nothing (D-468).
- `KnobLag` and `knob_lag()`, a root input of a container type the synthesis
  chain values from its parts, with `read_knob`, its face and one leaf read
  back (§9.3, D-501).
- `unticked_scope()`, a `Relative` key on an assembly of continuous
  components and no anchor, which deploys with no base tick (D-484).
- `tick_alarmed`, the tick-detected stop request over `TickAlarm` (§6.3,
  §13.5, D-316).
- The `ForgottenImport` module and the forgotten-import fixtures `Inventory`,
  `Update`, `Events`, `Rates` and `Reason`, which import nothing, and
  `PassthroughOverForgotten`.

All of them are user material, and no name here is known to `src/`.
`test_build.jl`'s `Dual` sweep builds every fixture with a zero-argument
constructor at `ProbeDual` (§9.4, D-280), and `DUAL_PINNED` lists the four
pinned on purpose, which it must refuse.

### `test/imports.jl`

The suite's `import Redstone:` list, shared with `repl.jl` — the one place a
framework name the tests call or extend is admitted. A second line,
`import Redstone.Library:`, admits the library's components.

### `test/test_adaptive.jl`

The first adaptive backend (§9.2, §10.2, §10.4, §10.5, §12.6, §12.7, §14.10,
D-460–D-463): a recording replayed from a mid-run checkpoint bit for bit,
the method's order and the tolerance's proportionality under the integral
gain alone, allocation, the controller's two branches, the error estimate,
its scale and the rejection's shrink in literals, a `t*` ending a step,
the floor and the budget with their warning, a nonfinite estimate or trial,
the starting bound and its absence under a derivative that vanishes or is
not a number, a `Dual` run's steps, projection's silence, the checkpoint
pair and the reset, the shaping rule, every step within `h_max` under a
floor at half the bound, at the floor's count, at the bound's and after a
`t*`, the deployment's keywords and their mismatch names, the clock's
resolution of the floor, and `show`. Its fixtures are its own:

- `Watched(inner)`, an `AbstractAlgorithm` defined in the suite, and its
  `WatchedStepper`, which forwards every call to a `BS3Stepper`, keeps per
  attempt its start, length, verdict, memory before and after, and proposal
  after, and throws past 10 000 attempts, so a step loop that never ends
  fails its test.
- `ClockHooks`, the settled clocks as values at any scalar; `Cliff()`, a state
  whose derivative is not a number past zero, `Recharger()`, a nonlinear
  relaxation reset by a localized event, `Kepler()`, an orbit of
  eccentricity 0.8 from pericentre, and `Overflowing()`, a state whose trial
  overflows to `Inf` under a finite estimate, all four zero-argument and so
  in `test_build.jl`'s `Dual` sweep; `Expo(λ)`, the flow `ẋ = λx` from 1,
  argument-taking and so among the sweep's skipped; `adaptive_sim()`, the
  seam rig under `BS3`; and the controller's two formulas in literals,
  `elementary` and `proportional_integral`.

### `test/test_lattices.jl`

The frame on its lattices and the step bound (§2.1, §10.3–§10.5, §12.6,
D-444–D-447, D-449, D-450, D-455–D-458): the step counts against the exact
periods, the split, equal steps under `h_max`, harmonic or not, subcycling,
sub-step publication, freshness, localization across a frame's steps, a stop
at a step end, the `Int` bound and the clock's resolution at every door; a
step's length as the difference of its two clocks, a remainder from a `t*`
included, a typed time on a lattice as its boundary's clock from an exact
origin, a bound finer than the frame on the clocks of a frame at that bound, a
restored state on its own origin's clocks, a step typed on the frame grid
firing at its boundary, the clock's division against the exact quotient at
every magnitude, and a wall-clock origin's clocks, boundary zero's included.
Its fixtures are its own:

- `Recorder()`, an `AbstractAlgorithm` defined in the suite, and its
  `RecorderStepper`, forward Euler through the seam's protocol, proposing
  nothing and accepting every attempt, that keeps each step's length and the
  model's `fresh` flag (§10.2, D-452), and declares through `proposes` that
  it proposes nothing (D-460). No backend in `src/` records.
- `LatticeHooks`, hooks keeping each boundary's counters and reporting
  nothing written at the top (D-317, D-447). The stop test reuses
  `test_lifecycle.jl`'s `ramp_request`, and the clock tests
  `test_localization.jl`'s `RecordingHooks`.

### `test/test_stepper.jl`

The stepper seam (§10.2, §12.6, §13.4, D-442, D-449, D-452): the method as a
deployment binding, the step bound, each backend's order, localization under
either backend, allocation, and the seam's protocol. Its fixtures are its own:

- `Scheduled(h; rejected, every, factor, poison, record)`, an
  `AbstractAlgorithm` defined in the suite, and its `ScheduledStepper`,
  Heun's method through the protocol that proposes `h`, rejects attempts on
  a schedule, proposes `factor` times a rejected length, carries its proposal
  and its attempt count through the checkpoint pair, and keeps each
  attempt's start, each accepted length and each notice. It declares through
  `proposes` that it proposes, so each of its deployments sets `h_min`
  (D-460). Of the backends in `src/` only `BS3` rejects.
- `seam_rig()`, a closed loop beside a counter due off the frame tops, every
  period dyadic, `stamped()`, a model with localized events, and
  `same_snapshots`, two logs compared bitwise.

### `test/utils.jl`

The helpers shared across the test files, no model among them:

- `D8`, the `Dual` scalar the standalone-model fixtures build at (§9.4).
- `walked` and `gated`, a phase body's entries per variant and its gated
  count (§10.5).
- `frames!(model, n)`, a standalone model stepped `n` whole frames under
  `NoHooks` from the frame top its clock sits on (D-317).
- `single` and `fed`, one component under a wrapper assembly, the second
  with one input face, by default the face `u` of a bare input, handed up to a
  root input `in` (D-208, D-437).
- `poke!`, the drain's counterfactual write into a root input's cell, not
  framework API; `same_table`, two signal tables buffer by buffer.
- `paths`, a structure's component paths in walk order.
- `failure` and `carried`, the error a call raises and the diagnostic a
  passed `@test_throws` carried.
- `writer_status`, `accounted` and `crash_accounted`, one writer's record in
  a snapshot's status and a device-task diagnostic's single account (§11.8,
  §12.4).
- `allocated_bytes`, the bytes one call allocates, keywords included, read
  once by `@allocated` through `keep_result`, which keeps the call's result
  so that the compiler cannot delete the call. `bodies_allocate_nothing` and
  `quiet_boundaries_allocate_nothing`, the assertions an allocation testset
  makes of a simulation's or a model's four phase bodies and of a
  simulation's quiet boundaries (§9.8). The library's testsets read the
  bodies a second time, on a model of the simulation's deployment at
  `LinearizeDual` (§9.4).

### `test/repl.jl`

The REPL bootstrap: `julia --project=test -L test/repl.jl` loads the list and
the fixtures into `Main`.

### `test/RedstoneTests.jl`

The suite's one module: the includes, and the runners over the file
functions. `runall` and `runonly` run in the calling process, each file's
summary printed by `live`. `run_file(name, path)` is a worker's call from
`runtests.jl`: one file as a root testset, its output written to `path`.
`test_function` resolves a name for all three.

### `test/runtests.jl`

The driver, on `Distributed`, which never loads Redstone:

- `BUSY`, the process of each worker busy in a file, killed by an `atexit`
  hook, so that a driver ended by Ctrl-C leaves no worker running.
- `worker_flags`, the two gate flags `Base.julia_cmd()` drops, the thread
  layout and `--warn-overwrite`; `Distributed` forwards the rest, the load
  path and the project.
- `worker_count`, one worker per 3.5 GiB of memory and at most one per core.
- `start_workers`, which keeps the workers' BLAS threaded and loads
  `RedstoneTests.jl` in each.
- `main`, the queue, each file's output printed whole as it completes, and
  a dead worker replaced; `crashed`, its file as one error by name.
- `total`, the suite's assertion total and the five slowest files.
