# Notes: signals are bits types, the code half

The record of the increment that conforms the code to D-518. Drafted at
`4a7e0a23`. The prototype is the scratch worktree
`../Redstone.jl-worktrees/bits_only_signals/wt`, its probes, briefs and the
prototypers' notes beside it in `probes/`.

## Coordination

On 2026-12-14 the user first ruled that the session sweeping `src/`
comments (brief at `design/reports/20261214_comment_cleanup/brief.md`)
sweeps all of `src/` first, and later that day reversed it. This patch
lands first, and the sweep starts from the tip that holds it and its
review. The only swept file on master is `src/assembly.jl` (`b16026ac`), so
the patch's hunk there is rebased onto that version, and every other file
applies at its base. The comments the patch adds or touches meet the
"Comments" section of `design/rules/code_rules.md` (`c6b30486`). The patch
sweeps no comment it does not touch, since the sweep proves each file
against this code afterwards.

The `src/assembly.jl` hunk resolves by three rules. A comment the patch
deletes goes. A comment the patch rewrites keeps the patch's text. A
comment the patch leaves alone keeps the sweep's text. The resolved file,
comments and docstrings stripped, must parse to the same syntax tree as the
prototype's. A grep of `src/` for the retired names (`_opaque`,
`opaque_position`, `:handle_at_root`, `:opaque_leaf`, D-237, D-243, D-264,
D-344, D-513, D-514) finds no stale comment.

## Rulings

D-519 carries the three below in the log. This file keeps when each was
ruled and what decided it.

- **R5, `u_types` entries (2026-12-14).** Placement tests every `u_types`
  entry, wired or a root input. A concrete entry answers to every cause, and
  an abstract one, a bound under D-078, is refused only when it subtypes
  `Function`. Reason: §8.2 already said a type that is not isbits, met in an
  entry of either contract, is `IllegalPortType`. The code tested an input
  entry only at a root input, so a wired entry was refused at the wrong
  site. The structure step was rejected, since the failure descriptor would
  lose its faces. The user asked for the cost first, and the probe
  (`r5_cost.jl`, to be kept with the record) read under 1 µs warm per tree
  against a warm build of 1.3 to 1.8 ms. A first call pays 7 to 23 ms of
  compile for a type the process never walked, and nothing for an entry
  wired to a port of its own type.
- **R6, the store rule (2026-12-14).** The store check shares the port
  predicate: an `s` or `m` store field is refused by the same causes as a
  port type, and `IllegalStoreField` reports the cause. Reason: §7.3 says
  stores and signals follow one rule, so that a mode returned from
  `y_state` publishes. An isbits closure or a `Char` in a store, which
  `isbits` alone admits, would be refused at the port.
- **R8, a self-referential immutable struct (2026-12-14).** The walk guards
  its path and refuses a type that recurs on it by a seventh cause,
  `:recursive`. Reason: before D-518 such a type was one opaque leaf; now
  the walk recurses without end and the build dies on a stack overflow
  with no location. Folding it into `:mutable` gives the wrong remedy.

D-520 carries R12 and the bound check's order. The user ratified the rest
on 2026-12-14, with each recommendation as taken.

- **R1 to R4, R7, R9 and R10, as the prototype took them.** The six
  causes are tested in order at each type before the walk descends.
  `:big_real` is reserved for a concrete `Real`, so an abstract `Real`
  field is `:not_concrete`. A mutable `Real` is `:big_real` and a mutable
  callable `:function`, as the order gives. An abstract or `Union`
  `y_types` entry is `:not_concrete` at position `""`. The enum block's
  start is factored into `initial_blocks` so a test can see it, since the
  seed overwrites every cell inside `compile`. The docstrings of `y_types`
  and `Constant` state the refusal. `_walking_leaf`'s second arm is live
  (`p02_walking_leaf.jl`) and takes a pin.
- **R11, a crash in the walk clause.** Since the opaque leaf went, a
  struct with a `Union` field walked into a `Pinned` entry made
  `leaf_types` throw inside the structure step. `_walking_leaf` returns
  `nothing` on a type the causes refuse, and placement names the cause. A
  fix, not a ruling, so no entry.
- **R12, a refused root input reported once (D-520).** It is reported at
  each consumer's entry, site `:face`, and not again at `:root_input`.
  Reason: its type is its consumers' declaration, so a second report names
  the same fault twice.
- **The bound check defers to the causes (D-520).** An unpinned
  `SizedVector` over a `Vector` was refused as `:scalar_bound`, whose
  message offers `Pinned`, and the pinned entry then met `:mutable`. Now
  the cause is reported at the structure step. The prototype has not
  implemented this yet.
- **§8.2's `Table` example.** It walked and built (`p02`), so it no longer
  showed a bound refusing. The docs commit drops it and keeps the
  `AbstractFloat` case. Editorial, no entry.

## The shape built

The patch is `bits_only_signals.patch` beside this file, the worktree's
`git diff` against `4a7e0a23`: 25 files, +922 −800, 11 under `src/` and 14
under `test/`. It is the prototype, and the implementation as it lands.
Two high-tier agents built it, the first stopping at its context ceiling
with the tests written and unrun, the second running, fixing and
extending them. Their running notes are `probes/notes.txt`.

- `src/leaves.jl`. `_opaque`, `opaque_position` and `unstorable_position`
  go. `_atom` is an isbits `Real` or an enum, and `nleaves`, `leaf_types`
  and `_leaf_values` lose their `isbits` tests. `_refusal_cause(P)` tests
  `:function`, `:symbol`, `:big_real`, `:mutable`, `:primitive` and
  `:not_concrete` in order at each type the walk meets.
  `refused_position(P)` returns `(cause, position, type)`, and its walk
  carries the enclosing types to refuse `:recursive`. `_entry_refusal(site,
  P)` is the one rule for an entry: an abstract `:face` entry is refused
  only as a function type, anything else through `refused_position`.
  `_accepts` loses `at_wire`, so a store and a wire accept by one relation.
- `src/build.jl`. `cell_layout`'s `place!` reports the cause, and its pass
  over the input entries tests each through `_entry_refusal`. The
  `:handle_at_root` block goes, and the root-input loop skips a refused
  type (D-520). `initial_blocks(sizes)` starts a real's block at zero and
  an enum's at its first instance. `_walking_leaf` returns `nothing` on a
  refused type (R11).
- `src/assembly.jl`. `check_stores` refuses a store field through
  `refused_position`, and `check_store_names` skips a refused value. The
  bound check reports a cause before `:scalar_bound` (D-520).
- `src/diagnostics.jl`. `PORT_TYPE_CAUSES` and `_port_type_cause` give each
  of the seven causes its text and remedy, and `_cause_clause` is shared by
  `IllegalPortType` and `IllegalStoreField`, which gains the required
  fields `reason` and `position`. `:handle_at_root` and `:opaque_leaf` go.
- `src/readers.jl`. `resolve_leaf` loses its three opaque arms.
- `src/descriptor.jl` and `src/descriptor.json`. The kind rows follow §13.9,
  `refused` ahead of the numeric rows, `abstract`, a trailing `refused`, no
  `symbol` or `opaque`. The format is 5.0.
- `src/linearize.jl`. D-514's tap comment goes.
- Docstrings. `s_init`, `m_init`, `u_types` and `y_types` in
  `src/declare.jl`, `Constant` in `src/library/sources.jl`, `UnitDelay` in
  `src/library/discrete.jl`, and `get_mode` in `src/readers.jl` follow the
  new rules.
- Tests. The handle fixtures are rewritten on instance data: `HeightField`
  is the bulk data, `Query(grid)` holds it, and `grid_model` shares one grid
  between two consumers. `OffsetField{T}` and `FlatTerrain{T}` are isbits
  fields. The `Symbol` modes become `@enum ModePhase` and
  `@enum TriggerState` across seven files, and the `Phase*` fixtures stay as
  `:symbol` refusal fixtures. D-514's testset goes from `test_linearize`.

Every comment the patch adds or rewrites meets the comment rules of
`c6b30486`. The rest of each file's comments are as at `4a7e0a23`.

## Measurements

- The gate at `4a7e0a23`: 13404 assertions. The gate on the D-518 and
  D-519 shape: 13430 assertions, all passed, 37 files, 279.9 s. D-520's
  routed subset (`declare assembly build diagnostics leaves show
  descriptor`) then passed 3783 of 3783, its two changed assertions
  rewritten in place.
- By file, against the baseline: `build` 627 to 651, `descriptor` 936 to
  942, `diagnostics` 1233 to 1251, `leaves` 222 to 212, `linearize` 234 to
  230, `readers` 520 to 518, `table` 121 to 115, the rest unchanged. The
  drops are the opaque round trips, D-514's testset, the `:opaque_leaf`
  reads and the heap-real loop.
- The examples: `Longitudinal` 344 of 344.
- Allocations (`probes/p03_alloc.jl`): `grid_model` and a model with an
  enum port, mode, discrete store and root input, built at `(Float64,
  LinearizeDual)`. Every phase body, `boundary!`, `offtick_boundary!` and
  `evaluate!` read 0 B at both scalars.
- R5's cost (`probes/r5_cost.jl`): under 1 µs warm per component tree, 7
  to 23 ms on a first call for a type never walked.

## What the tests pin

Each pin names the mutant that turns it red. The scripts are
`probes/mutant.py`, `mutant_defs.py` and `mutant_defs_519.py`, and every
mutant listed went red.

- `test_leaves`, the refusal testset (§4.3, D-518, D-519). Every cause, its
  position, and the order: `mutable_before_big_real`, `no_function_cause`,
  `function_after_mutable`, `no_symbol_cause`, `big_real_abstract`,
  `no_not_concrete`, `r8_no_guard`, `r8_as_mutable`, `r8_direct_only`.
- `test_leaves`, the wire relation (D-518). One relation at a store and a
  wire: `struct_identity`.
- `test_build`, the port-type and input-entry testsets (§4.3, §8.2, D-518
  to D-520): `reason_collapsed`, `root_struct_refused`,
  `walking_leaf_no_guard`, `r5_no_face_test`, `r5_root_double`,
  `r5_abstract_all_causes`, `r5_abstract_none`, `d520_no_deferral`.
- `test_build`, the walk clause (§8.2): `walking_leaf_first_arm`, R10's pin.
- `test_build`, the literal lift and the callable struct (D-518):
  `struct_identity`.
- `test_build`, the store and the `Symbol` label (§7.3, D-519):
  `store_symbol`, `r6_store_isbits`.
- `test_table`, the blocks' start (§9.7): `enum_block_undef`,
  `enum_block_last`, `real_block_undef`.
- `test_descriptor`, the failure descriptor's `refused` faces (§9.1,
  §13.9): `kind_refused_late`, `kind_no_function_row`,
  `kind_trailing_abstract`, and `refusal_before_structure`, which moves the
  refusal ahead of placement. The kinds testset: `kind_trailing_refused`.
  The format: `format_4`.
- `test_diagnostics`, the rendering testset: `message_remedy_swap`,
  `r6_message_fixed`.

Equivalent mutants, not run: `:primitive` swapped with `:not_concrete`,
since a primitive type is concrete, and any two of `:symbol`, `:function`
and `:big_real` swapped, since no type is two of them. Three pins guard
deleted code and no mutant reaches them: the `terrain.h0` gather in
`test_readers`, the bulk-data testset in `test_table`, and `stub` reading
`struct` in the descriptor's kinds testset.

## Bookkeeping

- At the landing, `design/pending.md`'s bullet "Signals are bits types"
  retires, and "Publication's garbage" no longer waits on it. The
  inspector's pin bump to format 5.0 stays in its own `pending.md`.
- The comment sweep's session gets one line with the tip hash once the
  patch and its review have landed.
- No new test file, so `test/files.jl` and `test/RedstoneTests.jl` are
  unchanged. The `Dual` sweep's skipped count is unchanged at 64.
- The scratch goes at the close, `probes/mut/` first. The probes the record
  cites are kept in this folder's `probes/`.

## Out of scope

- The inspector's pin bump and its release, in
  `RedstoneInspector.jl/design/pending.md`.
- The lint findings on comments the patch does not touch, which the
  comment sweep owns.
- The Documenter build, which the landing runs.

## The cold review

An independent high-tier agent reviews the landing commit, with an
open mind, probes outside the tree, and "empty is acceptable". It runs the
gate on Julia 1.13, the floor `Project.toml` declares, and the examples.
It reverts each fix alone on a scratch copy to show a test goes red.

- Grep `src/`, `test/`, `examples/` and `docs/src/` for the retired names
  and entries, and for any comment or docstring that still describes a
  reference signal or a `Symbol` store.
- Probe every site that walks a declared type for one the causes refuse
  and the walk cannot enter, as R11 found in `_walking_leaf`: the
  descriptor's kind marker on a failure descriptor, `show`, the readers,
  `retype` and the probe.
- Check each of the seven causes' messages against Appendix C, at a port,
  an input entry and a store field, and the order on a type that matches
  two.
- Check `src/assembly.jl`'s rebased hunk: its code against the
  prototype's, comments and docstrings stripped.
- Acceptable survivors: the equivalent mutants and the three unreachable
  pins above, each for the reason given there.

## The cold review's findings

A high-tier agent reviewed the landing commit `e0975711` on 2026-12-14.
On Julia 1.13.5 its gate passed 13430 of 13430 assertions in 37 files, and
`Longitudinal` passed 344 of 344. The probes this section cites are in
`probes/review/`. The reviewer's mutant harness, logs and notes stayed in
the scratch and were not kept.

- **F1, a type that recurs at a growing parameter. Ruled by the user on
  2026-12-14, D-521, in its second form.** A port declared
  `G{Float64}`, with `struct G{T}; x::Float64; g::G{Tuple{T}}; end`, does
  not build. R8's guard in `_refused_position` compares types by `===`,
  and no two types on the path `G{Float64}`, `G{Tuple{Float64}}`, … are
  equal. The walk is specialized on each type and on a path tuple that
  grows by one level per call. Its inference overflows the stack, and the
  process dies on signal 4 or hangs and ignores SIGTERM
  (`probes/review/p04_growing_recursion.jl`, its log beside it). Before
  D-518 the type was one opaque leaf and built, so this is a defect of the
  increment. Two guards fail on probes. A guard on the type's name alone
  refuses the isbits `Wrap{Wrap{Float64}}`. A guard on the name of a type
  that is not isbits reports `Wrap{Wrap{Vector{Float64}}}` as `:recursive`
  at `inner`, where the cause is `:mutable` at `inner.inner`. D-521's
  first form refused a name that recurs at a type no smaller than an
  earlier occurrence. The fixer found it refuses isbits types whose name
  recurs through another struct, such as `Wrap{X}` with `X` holding
  `Wrap{SVector{3,Float64}}`, by a probe not kept.
  The user then ruled the second form, and D-521 was rewritten in place,
  since it was never pushed. The exact repeat stays, and a name that occurs
  on the path more than 32 times is `:recursive` too. The walk takes the
  type and the path unspecialized, so a miss overflows at run time and
  fails a test, not hangs the gate. That is implementation, by
  `code_rules.md`'s rule on code that runs once per build, so it has no
  entry. The fixes other than F1 landed in `6b1a4bcc`, the gate at 13437
  assertions.
- **Four missing tests.** Each is a surviving mutant, and the fixer adds a
  pin for each from the probe named.
  - `d520_declared_written`. No test sends an entry marked `NoFeedthrough`
    through D-520's deferral. Under the mutant, `declared` carries the
    marked entry, and rendering the message throws a `MethodError`
    (`p07_nofeedthrough_sized.jl`).
  - `entry_site_blind`. `_entry_refusal` treats a `:port` like a `:face`.
    An abstract output entry `AT{Float64}`, with `AT{T<:AbstractFloat}`,
    must stay `:not_concrete`, and the mutant gives `:scalar_bound`
    (`p08_abstract_port_bound.jl`).
  - `kind_sarray_free_refused`. The kind marker's branch for an `SArray`
    whose size is free is untested, since the suite's `FreeSizeIn`
    declares `StaticVector` (`p09_sarray_free.jl`).
  - `store_names_isbits`. No test has an isbits store value that a cause
    refuses and that opens a misnamed field. Appendix C gives one
    `IllegalStoreField` alone, and the mutant adds an `IllegalName`
    (`p05_store_names.jl`).
- **N1, the comment rules. Ruled by the user on 2026-12-14.** Comments and
  docstrings the patch added or rewrote break the comment rules, against
  this file's claim that they meet them. The fixer cuts each to the rules:
  - the trap above `_walking_leaf` in `src/build.jl`, nine lines;
  - `src/leaves.jl`'s header, ten lines;
  - the seed comment in `src/build.jl`, four lines;
  - the field note on `ReadResolution`'s reasons in `src/diagnostics.jl`,
    ten lines;
  - the docstrings of `nleaves`, `leaf_types`, `_accepts`,
    `_accepts_wire` and `resolve_leaf`, each over one sentence;
  - the history in `test/test_build.jl` ("where D-237's identity rule
    refused it at the probe").
  The comment in `src/build.jl` on a refused root input reported once
  cites D-519, and the ruling is D-520. That one is a wrong citation, not
  a matter of length.
- **N2, the docstrings. Ruled by the user on 2026-12-14.** The docstrings
  of `Constant`, `UnitDelay`, `u_types` and `y_types` give isbits as the
  whole rule, so `Constant('a')` reads as admitted, though a cause refuses
  it. Each is reworded as `s_init` and `m_init` read: isbits and admitted
  where a port value is.
- **The mutants.** 51 ran, and 44 went red. `r8_no_guard` went red by a
  hang and `r8_direct_only` by exhausting memory. Three survivors are
  accepted. `r8_before_causes` is equivalent, since a type met again
  passed the causes at its first meeting. `walking_leaf_guard_P_only` is
  equivalent, since the bound clause at `Float64` admits only an entry
  whose scalar matches the producer's, and no cause depends on the scalar.
  `compile_undef_blocks` is unobservable, since `compile` seeds every cell,
  which is why `initial_blocks` is factored out. The other four are the
  missing tests above.
- **Checked and clean.** Each of the seven causes, with its message, at
  every site; the order on a type that matches two causes; 60 failure
  descriptors against the schema; `src/assembly.jl`'s rebase against the
  prototype; and the retired names in `src/`, `test/`, `examples/`,
  `docs/src/` and `ext/`.

## The fixes and the delta check

Two commits land the fixes, both on 2026-12-14.

- **`6b1a4bcc`, everything but F1.** The four missing tests, N1 and N2.
  Each new pin turned red under its mutant. The gate passed 13437
  assertions: `build` 651 to 657, `descriptor` 942 to 943.
- **`38a94741`, F1 under D-521.** `_refused_position` keeps the exact
  repeat first, refuses the 33rd occurrence of a `Base.typename` among the
  ancestors, pops the path on every way out, and runs unspecialized with
  the path in a `Vector{Any}`. The cap is pinned with a finite nest:
  `Wrap` nested 33 deep is refused at 32 `inner` steps, and 32 deep is
  admitted. A type like `G{Float64}` cannot sit in the suite, since
  defining it overflows Julia's own stack in the layout computation, which
  killed every single-process load of the suite, by a probe not kept. Its
  mutants went red by assertion, none by hang: `d521_no_cap`,
  `d521_cap_off_by_one` and `d521_no_pop`. The gate passed 13445
  assertions: `leaves` 212 to 219, `build` 658 to 659.
- **The delta check.** The reviewer, resumed, found every fix sound. It
  probed the cap at a port, a wired entry, a root input, an `s_init`
  field, a bare store and an `m_init` field, and two modules' structs
  of one printed name, which count apart. A port declared `G{Float64}`
  now refuses as `:recursive` in 0.8 s, after Julia's own warnings. The
  routed `leaves build descriptor diagnostics` passed 3071 of 3071.
- **N3, the cap's wording. Ruled by the user on 2026-12-14.** The cap
  counts `Tuple`, `NamedTuple` and `SArray` names too, since each shares
  one `typename`. A port of 33 nested one-tuples, which is isbits, is
  refused as `:recursive`, while §4.3 and Appendix C worded the cap for a
  struct. No model nests tuples so deep, so the fix is wording: §4.3,
  Appendix C and D-521 now say the cap counts these names as a struct's.
  The user then had the message reworded too, in `bfd6d218`: "a type that
  holds a field of its own type, or nests its own name more than 32 deep".
  The gate on it passed 13445 assertions, and the arc was pushed.

## Handover

The coordinating session handed over after this record's commit, at about
350k tokens, since the landing would take it past its stopping point. The
state at the handover:

- The docs half is in: `fbe2f3d7` (D-519) and `7e3707de` (D-520), on top
  of D-518. Every reading is ruled. Nothing of this increment is pushed.
- The prototype is the worktree
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/bits_only_signals/wt`,
  detached at `4a7e0a23`, its `git diff` equal to `bits_only_signals.patch`.
  Its `design/` is checked out at `7e3707de` and staged, so it is out of the
  diff. The scratch probes, logs and mutant copies are in
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/bits_only_signals/probes/`.
  No agent is running.
- The landing can start. The comment sweep's session, named "Verbose
  comments in source files", holds its sweep until this patch and its
  review are on master, and commits nothing to `src/` or
  `design/pending.md` meanwhile. Once they are, it gets one line with the
  tip hash.
- Next, in order: the patch applied, its `src/assembly.jl` hunk rebased
  by the rules under "Coordination", the
  routed runners (all of it, since `library` and `leaves` are touched), the
  examples and the Documenter build, the landing commit, the cold review
  under "The cold review", the fixes, and the user's diff check before the
  push. Then the bookkeeping above, the line to the sweep's session, and
  the clearing of the scratch.

## Close

The arc was pushed on 2026-12-14 at `29ff1589`, and the item retired from
`pending.md`. The scratch was cleared the same day: the worktrees, the
probes and logs beside them, and the reviewer's and fixer's folders. The
paths above that point into `../Redstone.jl-worktrees/` no longer exist.
By the user's choice, only the probes in this folder's `probes/` were
kept, and the build benchmark of the close is not recorded.
