# Notes: placement refuses what the leaf walk cannot rebuild

The record of the analysis that precedes this increment's prototype. The
item is the bullet "Placement refuses what the leaf walk cannot rebuild"
of `../../pending.md`'s work order. Its two questions came out of the
probe value increment's review as X2 and X3
(`../20261202_probe_value/notes_probe_value.md`, section 10). Drafted on
2026-12-03 at `5c7ae1ef`. The prototype was launched the same day, as
section 7 records.

## 1. What the analysis found

Measured on master on Julia 1.13.3, first at `e54cb23e` and again at
`5c7ae1ef`, with the same findings. `probes/` holds each script with the
second run's output.

Five kinds of port type pass the build's checks today and fail late, raw,
or with a message that misleads (`probes/p01_open_questions`,
`probes/p02_pinned`):

| Type | Site | What happens today |
|---|---|---|
| `Q4`, whose only constructor is `Q4() = new(…)` | wired port | builds at both activations, then `StepError{MethodError}` at `init!`, in the consumer's `y_feedthrough` |
| `Q4`, the same | root input | builds, with `Q4()` as its probe value |
| `WR{T}`, whose inner constructor is `WR(v::T) where {T}` | wired port | raw `MethodError` at build, with no path |
| `WR{T}`, the same | root input | `MissingProbeValue` that says the constructor refused its fields' probe values and names two remedies, neither of which can work |
| a struct with a `Char` field | root input | `MissingProbeValue` that asks for `probe_value(::Type{Char})`, which is type piracy |
| `SizedVector{2, Float64, Vector{Float64}}` | any | raw `TypeError` from `retype`, on a `Float64`-only build too |
| `Table{T, A<:AbstractVector{T}}`, a field handle | wired port | the same raw `TypeError` |

What lies under them:

- **The walk rebuilds a struct by calling its concrete type on its
  fields.** `_reconstruct_expr` emits `P(args...)` with `P` concrete. `Q4`
  has no such method. `WR{Float64}(v)` has none either, since the author
  wrote the constructor on `WR` alone, a common way to spell a validating
  constructor. `Char` is a type the walk takes for a struct of no fields
  and rebuilds as `Char()`. No check asks whether the call has a method.
  `hasmethod(P, Tuple{fieldtypes(P)...})` is `false` for `Q4` and
  `WR{Float64}`, and `true` for a normalizing `RQ{Float64}` and for
  `ComplexF64`.
- **The mutability test never reads a static array's storage.**
  `mutable_position(SizedVector{2, Float64, Vector{Float64}})` is
  `nothing`. The static-array arm of `_mutable_position` reads the element
  type alone, and `SizedArray` is an immutable struct around a `Vector`.
  `MVector` is refused only because the type itself is mutable. By the
  code's reading, and not observed since `retype` throws first, the walk
  would place a `SizedVector` as its elements' leaves and allocate a
  `Vector` at every gather.
- **`retype` throws where a bound couples a parameter that follows the
  scalar to one that is pinned.** It replaces `Float64` parameters and
  pins a mutable type's (D-263). `SizedArray` bounds its storage parameter
  by its element parameter, and so does `Table`. The structure step's wire
  pass retypes every contract at the marker scalar, which is why a
  `Float64`-only build throws too. `Pinned{Table{…}}` on both ends builds
  at `(Float64, ProbeDual)`. `Pinned{SizedVector{…}}` on a root input
  still throws at the `Dual` activation.

The root input's present test was compared with `isbitstype` over 22
types (`probes/p03_isbits`). They agree on every ordinary type and differ
on three kinds: the `SizedVector`, which passes and is not isbits; the
heap reals `BigFloat` and `Rational{BigInt}`, which pass as one real leaf
and are not isbits; and a struct with a `Char` or `Ptr` field, which is
isbits and passes placement. `BigFloat` is immutable on Julia 1.13, so
the `:mutable` arm no longer catches it, and the comment on
`_mutable_position` in `src/leaves.jl` still expects it to.

## 2. What is settled

The user settled these on 2026-12-03, on the coordinator's
recommendation. Section 8 withdraws change 1 of S1, and S2 with it, the
same day.

- **S1. Three changes, one increment.**
  1. A constructor check in `place!`. At every struct the walk rebuilds
     by a call, that call has a method, or the type is refused as
     `IllegalPortType` with a new reason and the position. It covers
     `Q4`, `WR{T}` and the `Char` field.
  2. A storage check in the mutability test. The static-array arm also
     reads what the array is stored in, so a `SizedVector` takes the
     `:mutable` refusal an `MVector` takes.
  3. No raw throw from `retype`. It leaves alone a type the mutability
     test will refuse, so the `SizedVector` reaches change 2. Where
     rebuilding the type still fails, as for the coupled handle, the
     build raises `IllegalPortType` with a second new reason, and the
     message names `Pinned` as the cure.
- **S2. The walk stays strict.** It calls the concrete type's
  constructor and does not fall back to the unparameterized name's. The
  call is generated code on the evaluation path, and a call on the
  concrete type returns that type. The probe value's chain does consult
  the unparameterized name's `T()` (D-503), which is one checked call at
  build. The asymmetry is meant.
- **S3. No `isbitstype` rule at a root input.** The user asked whether a
  non-isbits type should be allowed there at all. The design already
  refuses one, as `:handle_at_root` (D-237, D-243), and the `SizedVector`
  passes by the hole change 2 closes at every site. An `isbitstype` test
  would not be sufficient, since the `Char` struct is isbits, and it
  would rule on the heap reals as a side effect.
- **S4. The heap reals are out of scope.** Whether a real leaf must be
  isbits is its own question, over every port.

## 3. What the prototype's readings will meet

None of these is ruled.

- The names of the two new reasons, and each message with its remedy.
- Whether the constructor check also asks at a static-array node, where
  the walk calls `P` on its elements, and how a position is spelled
  there.
- Whether the `Char` field reports under the constructor reason or under
  `:no_leaves` with a position.
- Where the refusal of change 3 is raised and how it gets its path.
  `retype_entry` runs under `contract_at`, in the structure step, before
  placement.
- Where change 3's test sits. `retype` recurses into type parameters,
  and a parameter such as StaticArrays' `Tuple{3}` is no type the
  mutability test can walk, so the test likely belongs at the entry and
  not in the recursion. This is reasoned from the code and not probed.
- The check runs at each activation's cell types, since a constructor
  may exist at `Float64` and not at the `Dual`.
- The probe value increment's fixtures that the constructor check will
  refuse at placement, such as `Q4` inside a `Tuple`, and what is then
  left to raise the `Tuple` clause of `MissingProbeValue`'s message, of
  which R6's limit is one raiser.
- The comment on `_mutable_position` that names `BigInt`.

The docs owe a sentence on what the walk needs of a struct, the two
reasons in Appendix C's `IllegalPortType` entry, and a log entry. The
entry is earned by three rejected alternatives: an `isbitstype` rule at
the root (S3), a fallback to the unparameterized name's constructor in
the walk (S2), and pinning a coupled handle by rule in place of refusing
it. The last was set aside without a probe.

## 4. Measurements

The three checks were written in a probe and timed over what a real
build handles, at `(Float64, ProbeDual)` (`probes/p04_buildtime`). They
are not built into `place!`.

| | `flight_modes`, 33 components | ten of them under one root, 330 components |
|---|---|---|
| warm build today, best of five | 9.9 ms | 624 ms |
| change 1 over every placed cell | 9.0 μs | 87 μs |
| change 2 over every placed cell | 7.8 μs | 87 μs |
| change 3 over every `retype_entry` call | 42 μs | 388 μs |
| added in all | 58 μs, 0.6% | 0.56 ms, 0.09% |

- `mutable_position` as it runs today costs 10.7 μs and 100 μs over the
  same cells.
- The fleet places 1580 cells of 11 distinct types over the two
  activations, and one build makes 7750 `retype_entry` calls, 880 of them
  on a parametric type. No cache was used.
- One `hasmethod` call on a struct takes 0.6 to 0.7 μs
  (`probes/p05_hasmethod`). Were every cell of the fleet a struct of
  three nested structs, change 1 would cost about 3.3 ms, or 0.5%.
- The first build of a session, which compiles, is unmeasured.
- Nothing is added at run time.

The fleet's build takes 63 times as long for 10 times the components,
and 69 times in the first run, at 9.1 ms and 626 ms. That is no part of
this increment. Its cause and its fix are recorded in
`../../reports/20261203_build_time_large_model/report.md`.

## 5. Out of scope

- The heap reals (S4).
- The build's time on a large model.
- Whether an opaque leaf's parameters should follow the scalar at all.

## 6. The probes

Each ran against the real tree, read-only, under `--project=test`, but
`p04`, which ran under `--project=examples/test`, and `p05`, which loads
nothing.

- `probes/p01_open_questions.jl`, `.out`: the three open questions of the
  probe value's review, X1 among them, which D-503 ruled.
- `probes/p02_pinned.jl`, `.out`: `Pinned` on the coupled handle and on
  the `SizedVector`.
- `probes/p03_isbits.jl`, `.out`: the root input's test against
  `isbitstype`.
- `probes/p04_buildtime.jl`, `.out`: the checks' cost and the two builds.
- `probes/p05_hasmethod.jl`, `.out`: one `hasmethod` call.

## 7. The prototype's launch, 2026-12-03

A coordinating session launched the prototype once D-503's code had
landed as `8f757f2b`. The user was away and delegated the pipeline up to
the readings round, which waits for them.

- **The worktree** is `../Redstone.jl-worktrees/walk_refusals`, detached
  at `8f757f2b`, with the root `Manifest.toml` copied in. The probes go to
  `../Redstone.jl-worktrees/walk_refusals_probes/` and the prototyper's
  notes to `../Redstone.jl-worktrees/walk_refusals_notes.md`.
- **One high-tier agent prototypes the whole increment.** It edits `src/`
  and `test/` alone and commits nothing.
- **The prototyper hands the docs' wordings back as text.** They are the
  sentence on what the walk needs of a struct, Appendix C's two reasons,
  the log entry and the code map's entries. The coordinator lands them as
  the docs commit once the user has ratified the readings. The user
  agreed to this before leaving.
- **The first build of a fresh process is measured**, before and after,
  since section 4 leaves it unmeasured. The user agreed to this too.
- **The log entry is D-506 or later.** D-504 went to the named ports and
  D-505 to the vararg ruling on `probe_value`'s chain.

The coordinator added two seams to section 3's list, both read off the
code at `8f757f2b` and neither probed before the launch.

- **Which arms of `_reconstruct_expr` the constructor check asks at.**
  The function builds a value in four ways: a static array calls its type
  on its elements, a `Tuple` is a literal, a `NamedTuple` takes one
  tuple, and any other struct takes its fields positionally. Only the
  first and the last call a constructor a user may have replaced.
- **A vararg constructor.** D-505 found that
  `Vec3(xs::Real...) = Vec3(promote(xs...)...)` recurses without end on a
  call with no arguments. `hasmethod` is `true` for a vararg method, so
  the prototyper probes what the walk's positional call reaches for such
  a type, and whether `hasmethod` is a true witness there.

The master tip may still gain one small fix to `src/declare.jl`,
`src/diagnostics.jl` and the two test files, from the delta check of
D-503's build. The patch is rebased on it before it is applied.

## 8. The rescope, 2026-12-03

The user ruled in another session, `signal-types`, while the prototype
was in flight, and confirmed the ruling in the coordinator's session. It
is not in the spec or the log at this writing. That session writes the
docs amendment and builds it as an increment of its own, whose record,
with the rulings N1 to N8, is
`../20261203_no_constructors/notes_no_constructors.md`.

- **The store rebuilds a struct without calling its constructor.** The
  struct arm of `_reconstruct_expr` and of `_mreconstruct_expr` is to emit
  `Expr(:new, P, args...)` in place of `Expr(:call, P, args...)`. A gather
  reads back a value its producer built, so no constructor runs in the
  store or in the lift. `Q4` and `WR{T}` then rebuild.
- **`probe_value`'s chain values only what the framework owns**: a real,
  an enum, a static array, a `Tuple` and a `NamedTuple`. A struct's owner
  states its value through a `probe_value` method. D-503 and D-505 are to
  be superseded.
- **The reason.** D-051, D-501, D-503, D-505 and change 1 each patched a
  guess about a type the framework does not own. The user chose
  strictness over the convenience.

What it does to this increment:

- **Change 1 of S1 leaves.** No constructor check enters `place!`, and no
  reason is added for it. The first three types of section 1's table,
  `Q4`, `WR{T}` and the struct with a `Char` field, behave after this
  increment as the table has them, and take no pin from it.
- **S2 falls.** The walk no longer calls a constructor, so the question
  of which one has no object.
- **The `Char` field goes to the other increment.** `Expr(:new, Char)`
  returns garbage bits with no error on Julia 1.13.3, as that session
  reports, so its refusal must land with the change of the struct arm.
- **Changes 2 and 3 stand as S1 has them**, and so do S3 and S4.
- **Section 3 loses four seams**: the check at a static-array node, the
  `Char` field's reason, the check at each activation's cell types, and
  the probe value's fixtures the check would refuse. The two seams
  section 7 added go with them.
- **The log entry rejects two alternatives, not three**: the `isbitstype`
  rule at the root (S3), and pinning a coupled handle by rule. The docs
  owe no sentence on what the walk needs of a struct, and Appendix C
  gains one reason.
- **Section 4's row for change 1 no longer applies.**

What the coordinator did on the relay, before the user confirmed it:

- **The prototyper saved its whole diff before removing anything**, as
  `../Redstone.jl-worktrees/walk_refusals_probes/with_change1.patch`. It
  then removed the constructor check, its reason, the position it had
  given the `Char` node and their tests, and put back the fixtures it had
  altered for the check alone.
- **Three of its probes pass to the other increment**, which reads them
  in place: `w01_arms`, `w01b_fieldvector_child` and `w03_vararg`, in the
  same folder. Before the rescope the prototyper read the check as asked
  at the struct arm alone, with a primitive node that is no leaf, such as
  `Char`, reported under `:no_leaves` with its position.
- **This increment lands first.** The other session cuts its prototype
  from this increment's code commit, before the cold review, and takes a
  review fix that touches `place!` or `src/leaves.jl` as a rebase. The
  coordinator sends it the hash.

A loose fix landed on master as `78d5d742` while the prototype ran. It
regroups the root-input loop of `cell_layout` and changes the signature
of `_root_input_cell`, with no change of behavior. The prototype's diff
applies on it by a three-way check, and the patch is rebased on it and
its tests run again before it is applied.

## 9. The readings round, 2026-12-03

The prototyper built the reduced shape and reported its readings. Its
three reports are `prototype/report_1.md` to `report_3.md`. The user
ratified every reading on the
coordinator's recommendation, with two changes of wording.

- **R1. The storage check is one predicate, read by the mutability test
  and by `retype`.** `_stored_mutable(P)` holds for a mutable type and for
  a concrete static array with a mutable field. A `SizedVector` over a
  `Vector` is then `:mutable` at placement, and `retype` pins its
  parameters as it pins a mutable type's (D-263), so it never meets the
  bound. The full mutability test at the entry was rejected. It leaves
  `retype` throwing for its four other callers, and the new reason would
  claim the `SizedVector` before placement could say `:mutable`. The full
  test at every node of the recursion was rejected too, since it throws a
  `MethodError` on `Tuple{2}`, the size parameter of every `SVector`
  (`w02_retype_site`).
- **R2. The new refusal is raised in the structure walk's per-entry
  check**, beside `:nested_marker`, where the path, the site and the name
  are in hand. It tests an entry at the marker scalar, on the continuous
  tier, where the entry's top is not `Pinned`. The wire pass retypes at
  the marker first, so a refusal raised at an activation would come after
  the throw (`w04_cases`).
- **R3. Four more sites retype, and each handles a type no type walks
  from.** The probe found raw `TypeError`s beyond section 1's table, with
  a struct whose parameter is bounded by `AbstractFloat`. One helper,
  `_walked_type`, is `retype`, or `nothing` on a `TypeError`.
  - A root input's cell keeps its declared type. The walk has refused
    every walked consumer entry by then, so every consumer left pins.
  - `pinning_consumers`, which `show` and the descriptor read, counts the
    concrete entries as pinning.
  - Linearization's `u` tap refuses as `:unseedable` and names the
    consumer, as for any pinned root input (`w08_linearize`).
  - A pinned producer feeding an abstract entry that walks is refused,
    since no embedding exists (D-236). At the tip it threw raw.

  Making `retype` total, by returning the type unchanged where the
  rebuild fails, was rejected. It pins the type by rule, which is the
  log's second rejected alternative. A `Pinned` consumer's entry would
  then equal the walked candidate, so the consumer would read as not
  pinning. This was reasoned from the code and not probed.
- **R3's fourth site keeps its kind and takes a message arm.** The wire
  refusal is `WalkingFaceAtFrozenEntry`, whose message called the entry
  frozen and the producer walking, the reverse of this raiser. Four of
  its six clauses were false there, and no existing raiser has this
  direction (`w09_state_and_frozen`). The arm says the entry walks, the
  producer is pinned and no type walks from it, and names two cures:
  `Pinned` on the entry too, or an entry the pinned type satisfies at
  every activation. The kind's docstring line covers both directions.
  `WireTypeMismatch` was rejected, since it is defined as a mismatch at
  `Float64` and this wire matches there. No payload field is added, on
  the user's ground in A5 and V2 of the probe value's record: one rare
  raiser earns none. The kind's name still reads in one direction.
- **R4. The marker is the witness for every activation.** A type that
  rebuilds at the marker is taken to rebuild at any scalar. A struct
  bounded by `AbstractFloat` is therefore refused on a `Float64`-only
  build too. It threw raw there at the tip, so nothing regresses. A test
  at each activation's scalar cannot run before the marker pass.
- **R5. The reason is `:scalar_bound`, and its message names two cures.**
  `:coupled_bound` was too narrow, since the `AbstractFloat` bound
  couples nothing. S1 asks for `Pinned` as the cure. The user added the
  second: where the type is the author's own and the bound only narrows
  the parameter, widening it to any `Real` lets the entry walk, which
  keeps the derivative that `Pinned` drops. The prototyper checked every
  sentence against both raisers (`w10_messages`).
- **R6. The comment on `_mutable_position` that names `BigInt` stays.**
  `ismutabletype(BigInt)` is `true` on Julia 1.13.3.

Two more points were settled in the round.

- **Change 2 lands as S1 has it.** The other increment tests a reading
  under which the store has no array arm, and a `SizedVector` would then
  be an opaque leaf and no `:mutable` refusal. Without change 2 a
  `Pinned{SizedVector}` passes placement today and would allocate a
  `Vector` at every gather. That session keeps the storage check where
  R1 puts it, or removes it with the arm.
- **The state site needs nothing.** An `x_init` holding a `SizedVector`,
  the `AbstractFloat`-bounded struct or the coupled handle is
  `IllegalStateLeaf` `:wrapper` at the tip and on the prototype alike
  (`w09_state_and_frozen`). The state vocabulary refuses each before
  `retype_value` reaches it.

The prototype stood at 11643 of 11643 on the gate before the two
wordings, and at 4597 of 4597 on the routed subset after them, with
sixteen mutants red and none surviving. Both runs were at `8f757f2b`.
The prototyper stopped at 395k tokens, short of its limit, and handed the
rebase to a successor.

## 10. The rebase, 2026-12-03

Master took two loose fixes that the patch meets while the prototype
ran, `78d5d742` in `src/build.jl` and `f627fd31` in `src/assembly.jl` and
`test/test_build.jl`, and then this increment's docs. A second high-tier
agent rebased the patch in a fresh worktree,
`../Redstone.jl-worktrees/walk_refusals_rebased`, cut at `cba55e42`. Its
report is `prototype/report_4.md`.

- **One conflict**, at the head of `_root_input_cell`. Master's signature
  stands, with the consumer types passed in, and the prototype's three
  lines go ahead of its unchanged test.
- **D-506 is cited** in the `:scalar_bound` message and on the docstring
  lines of `IllegalPortType` and `WalkingFaceAtFrozenEntry`. The new
  message arm of the second cites no decision, as its existing arm does
  not. Both are the coordinator's choices.
- **The patch carries the code map's entries.** It is
  `walk_refusals.patch`, 598 lines over eleven files, and it applies on
  `cba55e42`. The patch before the rebase is
  `prototype/walk_refusals_8f757f2b.patch`, and the one that still held
  change 1 is `prototype/with_change1.patch`.

## 11. The shape built

Line numbers are the rebased tree's, which the code commit's are.

- **`src/leaves.jl`.** `_stored_mutable` (93) holds for a mutable type and
  for a concrete static array with a mutable field. `_mutable_position`
  (105) and `retype` (306) read it where they read `ismutabletype`.
  `_walked_type` (316) is `retype`, or `nothing` on a `TypeError`.
  `_accepts_wire` (418) becomes a function, and its abstract arm refuses
  a producer with no walked type.
- **`src/assembly.jl`.** The per-entry check of the structure walk gains
  an arm after `:nested_marker` (817). It raises `IllegalPortType`
  `:scalar_bound` on the continuous tier, for an entry whose top is not
  `Pinned` and whose type has no walked form at the marker. The payload's
  `declared` is the entry as written.
- **`src/build.jl`.** `_root_input_cell` (530) returns the declared type
  where no type walks. `pinning_consumers` (549) computes the walked type
  once per root input and counts the concrete entries as pinning where
  there is none. `cell_layout` and `place!` are untouched.
- **`src/linearize.jl`.** The `u` tap calls `_walked_type` (565).
- **`src/diagnostics.jl`.** `IllegalPortType` gains the reason and its
  message arm (981). `WalkingFaceAtFrozenEntry` gains a message arm (479),
  chosen where the entry is abstract and no type walks from the producer.
  Neither kind gains a field.
- **`test/`.** `test_build.jl` gains two testsets (1024, 1037) and the
  fixtures `SizedPair`, `AbstractBoundTable`, `BoundTable`, `FloatBound`,
  `Emits`, `DProbed`, `emitted` and `emitted_to`. `test_linearize.jl`
  gains `BoundedPair` and `Decaying`. Every component among them is
  parametric, so the `Dual` sweep does not see it. `test_leaves.jl` and
  `test_diagnostics.jl` gain assertions, and `imports.jl` three names.

No existing fixture is refused by the two changes.

## 12. Measurements

At `(Float64, ProbeDual)` on Julia 1.13.3, on the rebased tree
(`probes/r_w06_cost`). The best of five for the builds.

| | `flight_modes`, 33 components | ten of them, 330 components |
|---|---|---|
| warm build | 8.5 ms | 117.1 ms |
| the walk's `:scalar_bound` test | 5.9 μs over 46 entries, 0.07% | 59.5 μs over 460 entries, 0.05% |
| `mutable_position` as built | 9.8 μs over 158 cells, 0.12% | 97.9 μs over 1580 cells, 0.08% |

- `mutable_position` cost 10.7 μs and 100 μs at the tip (section 4), so
  the storage read adds nothing measurable.
- The fleet's warm build was 648 ms before `78d5d742`, which is why
  section 4's percentages no longer hold.
- The first build of a fresh process grew by 4 ms, from 1.125 s to
  1.129 s as the mean of three runs each, or 0.4% (`probes/w06_w07`,
  `probes/w07_firstbuild`). That was measured at `8f757f2b` and not
  again after the rebase.
- Nothing is added at run time. The gate's allocation testsets pass.

The gate reads 11645 of 11645 on the rebased tree, against 11602 at
`f627fd31`, in `probes/r_gate.log`. The examples read 344 of 344. The
`Dual` sweep reads 158 covered, 63 skipped and 118 refused, as at the
tip.

## 13. What the tests pin, by property

Each mutant was applied to the rebased tree and seen red, with the
unmutated run green (`probes/r_mutants.py`, `probes/r_mutants.out`). M15
and M16 were first seen red before the rebase (`probes/mutants2.out`).

- **`test_build.jl`, "a static array stored in a mutable type is refused
  as mutable, at every site and at nominal alone"** (§4.3, D-506). A
  `SizedVector` over a `Vector` is `:mutable` at position `""` at a wired
  port, a root input and a `Pinned` root input, at nominal alone and at
  both activations, and at `"[1]"` inside an `SVector`. Red under M1, the
  storage read dropped from `_stored_mutable`, under M2,
  `_mutable_position` reading `ismutabletype`, and under M3, `retype`
  reading it.
- **`test_build.jl`, "a walked entry whose parameters cannot follow the
  scalar is refused at the walk, and `Pinned` keeps it"** (§8.2, D-506).
  The coupled handle on both ends of a wire gives two `:scalar_bound`
  refusals with path, site, name and declared type, and the
  `AbstractFloat`-bounded struct at a root input gives one at its
  consumer's face. `Pinned` on both ends builds, with the `Dual` cell as
  declared. A `Pinned` root input and one with a discrete consumer keep
  their value at the `Dual` and name the pinning consumer. A pinned
  producer into an abstract entry that walks is
  `WalkingFaceAtFrozenEntry`. A failed build's structure reads through
  `pinning_consumers`. Red under M5, `_walked_type` rethrowing, M6,
  `_accepts_wire` admitting where no walked type exists, M7, the walk's
  arm removed, M8, its test for a marker dropped, M9, its tier test
  dropped, M10, `_root_input_cell` calling `retype`, M11, no consumer
  pinning where no type walks, and M12, `pinning_consumers` calling
  `retype`.
- **`test_leaves.jl`, the flat shape** (§7.1). `mutable_position` of a
  `SizedVector` over a `Vector`, of an `MVector`, and of a `SizedVector`
  over an `SVector`, which is `nothing`. Red under M1 and M2.
- **`test_leaves.jl`, the activation walk** (§7.2). `retype` pins a
  `SizedVector` over a `Vector`, at the top and inside an `SVector`. One
  over an `SVector` walks, and so does an abstract `StaticVector`.
  `retype` throws on `Diagonal{Float64, Vector{Float64}}` at the marker
  and `_walked_type` reads `nothing`. Red under M3, M4, the
  `isconcretetype` guard dropped, and M5.
- **`test_leaves.jl`, the wire relation's abstract arm** (§8.2, D-236).
  That `Diagonal` is refused at `AbstractMatrix` of the marker and
  accepted at `AbstractMatrix{Float64}`. Red under M6.
- **`test_linearize.jl`, the pinned root input** (§14.10). A `Pinned`
  root input of a bounded type as a `u` tap is `:unseedable` and names
  its consumer. Red under M13, the tap calling `retype`, M11 and M12.
- **`test_diagnostics.jl`, the roster and the rendering.** The
  `:scalar_bound` message names the site, the bound and both cures. Red
  under M14, the arm removed, and M16, the widening clause removed. The
  new arm of `WalkingFaceAtFrozenEntry` says which side walks, and the
  existing arm is pinned for an abstract entry fed by a walking producer.
  Red under M15, the new arm removed.

## 14. Bookkeeping

- **Docs.** The spec's §4.3, §8.2 and Appendix C and the log's D-506
  landed as `2f089bea`, with annotations on D-236 and D-263. The record's
  commit corrects D-506's cost figure, which the docs commit took from
  the prototype before `78d5d742` made the build five times as fast.
- **The code map.** The entries of `src/assembly.jl`, `src/build.jl`,
  `src/diagnostics.jl` and `src/leaves.jl` change, and D-506 joins their
  Spec lists. The patch carries them.
- **`pending.md`.** The bullet retires when the arc closes. The heap
  reals (S4) then take an unordered bullet. The question of an opaque
  leaf's parameters takes one too, unless the other increment's readings
  on a function type still carry it.
- **The other increment** cuts its prototype from this one's code commit.
  Its session, `signal-types-handover`, gets the hash.

## 15. Out of scope, as the prototype met it

Beside section 5:

- Four findings belong to the other increment, and its record has the
  probes it wanted: a closure port that builds and fails at the first
  gather (`probes/w05_closure`), a `FieldVector` with no positional
  constructor (`probes/w01b_fieldvector_child`), a constructor that
  exists at `Float64` alone, and a vararg forwarding method that
  overflows at the `Dual` (`probes/w03_vararg`).
- R4's limit. A type that rebuilds at the marker and not at some other
  scalar is not refused at the walk. None is known.

## 16. The cold review

One high-tier agent, independent of both builders, reviews the code
commit against D-506, the spec's §4.3, §8.2 and Appendix C, and sections
8 to 13 above. Its stance is open, its probes sit outside the tree, and
an empty review is acceptable.

- **The gate** runs on the Julia floor `Project.toml` declares.
- **The sweep.** D-506 states a principle, that no site that retypes
  throws. The reviewer greps every call of `retype`, `retype_entry`,
  `retype_value` and `_walked_type` in `src/` and `ext/` and says of each
  why it cannot throw, or shows that it does. The read cursor in
  `src/linearize.jl` and `_accepts`' own arm in `src/leaves.jl` are two
  the prototype did not change.
- **The storage check.** It probes static arrays the tests do not hold:
  a `SizedMatrix`, a `SizedVector` over an `MVector`, a mutable
  `FieldVector`, and each inside a struct field, a `Tuple` and a
  `NamedTuple`.
- **The bound.** It probes a bound on a parameter that is no scalar, a
  bound two levels down, an entry under `NoFeedthrough`, a discrete
  consumer, and an output port, at nominal alone and at both
  activations.
- **The messages.** Every sentence of the two new arms is checked at
  each raiser, the root input among them.
- **Mutants.** It reverts each change alone on a scratch copy and shows a
  test goes red. The sixteen of section 13 are a start, not the list.
- **The first build.** It measures the first build of a fresh process on
  the commit and on its parent, since section 12's figure predates the
  rebase.
- **Survivors it may accept**: a mutant of a message's wording outside
  the asserted fragments, and R4's limit, each named with its reason.

## 17. The landing and the state at the tip, 2026-12-04

The coordinator applied `walk_refusals.patch` to the main tree on top of
`251bc963`, ran the gate and the examples there, and committed the
eleven files as `9681d307`. The gate read 11645 of 11645 and the
examples 344 of 344. Nothing is pushed.

The user had delegated the pipeline short of design decisions, so the
record was committed and the code landed without a prior showing. The
user's diff-verification of the arc comes before the push.

| What | Commit |
|---|---|
| the analysis and the bullet | `5b01ad83` |
| the launch | `81c846c4` |
| the rescope | `5d2a9a00` |
| the readings round | `5bbadc01` |
| the docs, with D-506 | `2f089bea` |
| the record, the patch, the reports and the probes | `251bc963` |
| the code | `9681d307` |

What is open:

- **The cold review** of `9681d307`, by section 16's charter. One
  high-tier agent runs it in
  `../Redstone.jl-worktrees/walk_refusals_review`, with its probes in
  `../Redstone.jl-worktrees/walk_refusals_review_probes/` and its notes
  in `../Redstone.jl-worktrees/walk_refusals_review_notes.md`. It may add
  a worktree `walk_refusals_review_parent` at `251bc963` for the first
  build's figure. An agent answers only the session that launched it, so
  a successor coordinator launches a fresh reviewer from this record and
  the commit.
- **Then** the adjudication, the fix commit, the reviewer's delta check,
  the user's diff-verification, the push, and the clearing of the
  scratch.
- **The scratch** is the worktrees `walk_refusals`, at `8f757f2b`,
  `walk_refusals_rebased`, at `cba55e42`, and the review's, all under
  `../Redstone.jl-worktrees/`, with `walk_refusals_probes/`,
  `walk_refusals_notes.md` and `walk_refusals_report_1.md` to `_4.md`
  beside them. This folder holds a copy of everything the record rests
  on, so all of it can go when the arc closes.
- **The other increment**, in the session `signal-types-handover`, cuts
  its prototype from `9681d307` and has the hash. A review fix that
  touches `src/leaves.jl` is announced to it before it lands.

## 18. The cold review and its rulings, 2026-12-04

One high-tier agent reviewed `9681d307` cold, by section 16's charter. Its
report is `prototype/review_report_1.md`, with its probes and mutants in
`review/`. The gate read 11645 of 11645 and the examples 344 of 344. The
sixteen mutants of section 13 were red. Of its own ten, four were red and
six survived. The first build of a fresh process did not move beyond the
spread of its runs, 1.140 s against 1.135 s as the mean of three.

The user ruled F1 and F2 on 2026-12-04, on the coordinator's
recommendation, after a fixer had probed both.

- **F1. A root input's abstract co-consumer that walks is refused as on a
  wire.** A root input whose type cannot follow the scalar, a consumer
  that pins it, and a continuous co-consumer with an abstract entry that
  walks built at nominal and threw a raw `InternalInvariant` at the `Dual`,
  in the stage probes. At the parent the same model threw a raw
  `TypeError` from `retype`, so the throw had moved and not gone. The wire
  of the same shape was refused at nominal by R3. The structure step's
  root-input pass now runs the walk clause on such a co-consumer and raises
  `WalkingFaceAtFrozenEntry`, with an empty producer path. The fixer ran
  the check as a throwaway edit over the routed subset and the examples,
  and it fired on no existing model. The message takes a branch for a root
  input, which declares nothing and takes its type from the consumers that
  pin it. Spec §8.2 and D-506's third bullet said every entry that would
  walk such a root input was refused, which was false for an abstract one,
  and both are amended.
- **F1's second half. A consumer pins a root input by one test, whether
  the root input's type follows the scalar or not.** At a root input that
  follows the scalar, `show` and the descriptor listed a `Pinned` or
  discrete abstract co-consumer as pinning, and at one that does not they
  listed only the concrete entries. R3 had read the second case alone.
- **F2. The storage check is to read a static array's storage at any
  depth, and is held.**
  `_stored_mutable` read the array's own fields, so a `SizedVector` over a
  view of a `Vector` passed. It built, reached its consumer as another
  type, and allocated 80 B more per frame. A `SizedVector` over a
  `SizedVector` over a `Vector` was refused as `:scalar_bound`, whose cure,
  `Pinned`, then failed as `ConformanceFailure`. The fixer tabulated
  predicates over fifteen static arrays and more (`fix/f2_storage`,
  `fix/f2b_predicate`). The coordinator's own, isbits elements in an array
  that is not isbits, admitted a static array of non-isbits elements over a
  view. The fixer's holds the array stored-mutable when it is mutable, or
  when it is not isbits and some field holds anything but its elements,
  recursively. A `FieldVector` with untyped fields is admitted as before.
  Its fields are its elements, untyped, and it stores no mutable type, so
  a `:mutable` refusal would mislead. Its boxed fields allocate, which is
  the next section's question.
  After the ruling, the session of the other increment,
  `signal-types-handover`, reported that its readings round weighs
  removing the static-array clause of `_stored_mutable` altogether, so
  that a `SizedVector` over a `Vector` becomes an opaque leaf (D-237) and
  four of this increment's pins go red. That is a recommendation to the
  user and not a ruling. The coordinator held F2's docs and code, put the
  order to the user, and went on with the rest. D-506 keeps its one-level
  wording until then, and its claim that `Pinned` cures every case stays
  false for a `SizedVector` over a `SizedVector`.

The coordinator adjudicated the rest.

- **F3 and F4, missing tests.** One pins `pinning_consumers`' arm for an
  abstract co-consumer, on a model F1 leaves building. One pins that the
  `:scalar_bound` payload carries the entry as written, with a
  `NoFeedthrough` entry. The reviewer's mutants R19 and R22 turn them red.
- **F5.** A fixture block in `test_linearize.jl` sat between another
  fixture and its comment, and moves above the comment.
- **F6, small docs errors.** The code map overstated the wire relation's
  abstract arm, which decides a producer with no walked type on its
  declaration alone. The `retype` docstring was not reflowed. The D-263
  annotation omitted that the refusal is the continuous tier's. The two
  new testsets cite D-506, and §4.3 in place of §4.4.
- **The wire refusal's new message drops "too"** from "mark the entry
  `Pinned` too", which misread a producer pinned by its tier, and cites
  D-506. The coordinator had kept it without a decision, and reversed
  that.
- **F7 is no change.** The `:scalar_bound` message is true as hedged.
- **Four mutants survive by reason.** R21 catches every exception in
  `_walked_type`, and no failure of `retype` but a `TypeError` is known.
  R23 drops a guard on the message arm that no raiser reaches unguarded.
  R26 takes the `Dual` as the walk's witness, which is R4's limit. R32
  reads `all` for `any` over a static array's fields, and every such array
  has one storage field.

An `SVector{2, Real}` port builds and runs with boxed elements, about
128 B more per frame than its `Float64` form, and so does a `FieldVector`
with untyped fields. That is an abstract element type, not a storage
question. It joins the heap reals on the unordered bullet when this one
retires.

## 19. How a consumer pins a root input no type walks from, 2026-12-04

The fixer built F1's refusal and its message branch, and stopped on F1's
second half. "One test in both cases" cannot be met exactly. At a root
input that walks, a consumer pins when its entry refuses the walked type,
and at one that cannot walk there is no walked type. The fixer set three
candidates against a reference over 17 entries: the same entries at a
twin root input with the bound removed, where the walked type exists
(`fix/f3b_one_test`).

- The arm as landed, where the concrete entries pin, missed a `Pinned` or
  discrete abstract co-consumer.
- **R, a consumer pins when its own entry refuses to walk with the
  scalar**, matched the reference on every entry but one: an abstract
  entry whose bound excludes the scalar, such as
  `AbstractVector{<:AbstractFloat}`. It pins a root input that walks, and
  R does not name it here.
- The nearest supertype of the root type that walks, standing in for the
  walked type, matched that entry, but named the entries spelled with the
  root type itself, which admit it at any scalar.

The user ruled R on 2026-12-04, on the coordinator's recommendation, with
the one entry recorded in D-506 as a limit. Only the consumers that
`show`, the descriptor and linearization's refusal name differ, and the
root input stays pinned either way. §8.2's sentence that said "the same
test" is amended, and so is D-506's third bullet.

The user took two of the coordinator's decisions with it, both recorded in
D-506's Rationale.

- **The new check tests neither the tier nor `Pinned`.** A discrete or
  `Pinned` entry reads at the marker as at `Float64`, where the bound
  clause has just admitted it, so the tests could never fire and their
  mutants could never go red.
- **One limit is recorded.** Fired at a root input whose type does follow
  the scalar, the check would render the message in the wire's direction.
  That takes D-236's mixed case, of which no instance is known.

F2 closed on the other increment's ruling, reported by
`signal-types-handover`: the static-array clause of `_stored_mutable` is
dropped there, with the walk's array arm, and its log entry amends D-506
and §4.3. The fix commit leaves `_stored_mutable` as `9681d307` has it.
The nested static array of the review closes with that removal.

## 20. The fix commit, 2026-12-04

The fixer built the review's fixes in three legs in
`../Redstone.jl-worktrees/walk_refusals_fix`, the docs amendments
`da0b68cb` and `9a0a4290` landing between them. Its reports are
`prototype/fix_report_1.md` to `_3.md`, its notes
`prototype/fixer_notes.md`, its probes and mutants `fix/`, and its patch
`walk_refusals_fix.patch`, 357 lines over seven files. The coordinator
applied the patch on `9a0a4290`, ran the routed subset on the main tree,
4634 of 4634, and committed it as the review's fix.

- **`src/build.jl`.** `_check_wires`' root-input loop refuses an unpinned
  continuous abstract co-consumer that the root input's declared type
  fails at the marker, as `WalkingFaceAtFrozenEntry` with an empty
  producer path. The loop carries each consumer's entry at the marker.
  `pinning_consumers` tests a consumer against the root input's walked
  type, or, where none exists, against its own entry's walk.
- **`src/diagnostics.jl`.** The new arm of `WalkingFaceAtFrozenEntry`
  drops "too", cites D-506, and branches for a root input.
- **`src/leaves.jl`.** The `retype` docstring is reflowed.
  `_stored_mutable` is as `9681d307` has it.
- **`test/`.** The payload's written entry is pinned (F4). A testset pins
  the four refused shapes at nominal and at both activations, the three
  cures, and the consumers named as pinning, directly and through the
  descriptor's `pinned_by` (F1, F3). The diagnostics render the root
  branch. A fixture block in `test_linearize.jl` moves (F5), and the two
  testsets of `9681d307` cite D-506 (F6).

The gate read 11682 of 11682 in the fixer's worktree on the same tree,
and the examples 344 of 344. The `Dual` sweep is unchanged, at 158
covered, 63 skipped and 118 refused. Seven mutants are red: R22, the
payload's entry stripped; T1 and T2, "too" restored and D-506 dropped;
C1, the root-input check removed; C2, its message branch removed; P1,
every consumer pinning where no type walks; and P2, the concrete-only arm
restored. The check takes no test of tier or `Pinned`, by section 19.

What is left: the reviewer's delta check, the user's diff-verification,
the push, and the clearing of the scratch. The scratch adds the worktree
`walk_refusals_fix` and the review's `walk_refusals_review_parent`, with
the fixer's probes, notes and reports beside them.

## 21. The delta check, 2026-12-04

The reviewer verified `85d99e5c` and the two docs amendments at
`466c2f4a`. Its report is `prototype/review_report_2.md`, with its
probes and mutants in `review/`. F1 and F3 to F6 are fixed. The gate read
11682 of 11682 and the examples 344 of 344. The fixer's seven mutants
are red, and seven of the reviewer's eight. N2 survives as equivalent: it
reads the entry at the activation's scalar before its own walk, where a
`Pinned` or discrete entry reads the same and an unpinned abstract one
retypes to itself.

- **D1. The message chose its direction by the producer, and is wrong
  for a type with no scalar parameter.** A root input of a `FieldVector`
  with fixed `Float64` fields, under an abstract co-consumer that walks,
  is now refused at nominal. It built there before and threw at the
  `Dual`, and the wire of the same shape was already refused, so the
  refusal stands, under F1's ruling. The type has a walked form, itself,
  so the message took the wire's arm, every clause of which is false
  there. That arm was false for the wire of the same shape before this
  increment. D-506's Rationale called the case unknown. The coordinator
  ruled the fix: the message chooses its direction by whether the entry
  walks, and its wording holds for a producer that does not follow the
  scalar for either reason.
- **D2. Which consumer pins, as the code tests it.** The code names a
  consumer when its entry refuses its own declaration retyped to the
  scalar. The docs said "refuses to walk, by `Pinned` or by its tier",
  which a `Pinned{Any}` or discrete `Union` entry does not bear out. A
  `Union` entry, which `retype` does not enter, parts from the reference
  as the bounded abstract entry does. The coordinator rewords the spec,
  D-506 and the code map to the code's test, and adds the `Union` to the
  limit the user ruled in section 19, on the same ground: only the names
  differ, and the root input stays pinned.
- **D3.** A test pins the check at a root input of a type with no scalar
  parameter, with D1's fix.

`signal-types-handover2` now coordinates the other increment. D-507
landed as `5b09bd80`, superseding D-506's first bullet. Its code removes
`_stored_mutable` and retires this increment's pins on it, and reshapes
the tap test in `test_linearize.jl`. After it, the `nothing` branch of
`_walked_type` in linearization's input tap is unreachable until a later
increment makes a struct's leaf seedable
(`../20261204_leaf_locations/`).

## 22. The last delta, 2026-12-04

The other increment's code landed as `6d9f7c47`, under D-507, and the
fix of section 21 was rebased on it and landed as `8f16d269`. Its gate,
on the same code as the tip, read 11675 of 11675 and the examples 344 of
344. `Pose3` left the cures that build, since under D-507 it has no
probe value. It stays among the refused shapes. The fixer's reports are
`prototype/fix_report_4.md` and `_5.md`.

The reviewer verified `8f16d269` (`prototype/review_report_3.md`,
`review/p09_last`, `review/mutants5`). D1 to D3 are fixed, and
`_entry_walks` misjudges no entry that reaches it. The gate read 11675 of
11675 and the examples 344 of 344. The coordinator adjudicated the rest.

- **L1, a limit recorded.** A type that walks while its supertype fixes
  the scalar, `struct Q{T} <: AbstractVector{Float64}`, is refused rightly
  and the message calls it a type that does not follow the scalar. It is
  contrived, and D-506's Rationale records it.
- **L2 and L3, two missing tests.** No test read `_entry_walks` on a
  `Vararg` or on a marker two levels down, so its mutants E1 and E4
  survived. Direct assertions pin both, in a last small fix.
- **L4.** A comment above `pinning_consumers` is reflowed.
- **E5 survives as equivalent.** It drops the test for an abstract entry,
  and a concrete entry's payload holds a leaf type with no marker.
- **Out of scope, before this increment.** An unpinned `Union` or
  `UnionAll` entry fed by a walking producer takes the frozen direction,
  whose cure is to remove the entry's `Pinned`, which it does not carry.
  The direction is right and the cure's wording is not. It goes beside
  the other items of section 15.

## 23. The state at the tip, 2026-12-04

The last fix landed as `06c7b97d`: direct assertions on `_entry_walks`
turn E1 and E4 red, and a comment is reflowed. `diagnostics build` read
1743 of 1743 on the same code. The patch is `walk_refusals_fix3.patch`.
Nothing is pushed.

The arc's commits on master, in order, interleaved with other sessions'
work: `81c846c4` the launch, `5d2a9a00` the rescope, `5bbadc01` the
readings round, `2f089bea` the docs, `251bc963` the record, `9681d307`
the code, `79085b37` the landing, `da0b68cb` the review's rulings,
`9a0a4290` the pinning ruling, `85d99e5c` the fix, `466c2f4a` its record,
`2409fe50` the delta's docs, `8f16d269` the delta's fix, `079731e6` the
last delta's record, `06c7b97d` the last fix, and the commit of this
section. The other increment's D-507 (`5b09bd80`) and code (`6d9f7c47`)
sit among them, unpushed too.

What is left: the user's diff-verification of the arc, the push, and the
clearing of the scratch. The pending bullet retires with the push. The
heap reals and the abstract element types took an unordered bullet,
"A real leaf that is not isbits". An opaque leaf's parameters, section
5's third item, is settled by D-507 and takes none.

The scratch, all under `../Redstone.jl-worktrees/`:

- worktrees `walk_refusals` (at `8f757f2b`), `walk_refusals_rebased`,
  `walk_refusals_review`, `walk_refusals_review_parent` and
  `walk_refusals_fix`;
- `walk_refusals_probes/`, `walk_refusals_review_probes/` and
  `walk_refusals_fix_probes/`;
- `walk_refusals_notes.md`, `walk_refusals_review_notes.md`,
  `walk_refusals_fix_notes.md`, `walk_refusals_report_1.md` to `_4.md`,
  `walk_refusals_review_report_1.md` and `_2.md`, and
  `walk_refusals_fix_report_1.md` to `_5.md`.

This folder holds a copy of every report, probe, mutant script and patch
the record cites, so all of the scratch can go. The agents of this arc
were launched by the coordinating session `walk-refusals` and answer it
alone.
