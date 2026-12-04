# Notes: the framework calls no constructor of a type it does not own

The record of this increment: the analysis, the rulings, the prototype
and what was built. The session `signal-types` drafted it on 2026-12-03
and committed it on `5d2a9a00`. Sections 1 to 14 are in the order the
work went, and sections 15 to 21 are the record of what lands. The
increment replaces change 1 of
`../20261203_walk_refusals/notes_walk_refusals.md` and supersedes D-503
and D-505, whose arc is `../20261202_probe_value/notes_probe_value.md`.

## 1. What the analysis found

The user asked whether a simpler design exists for the reconstruction,
retyping and probing of signal types, after a week of corner cases. The
analysis read `src/leaves.jl`, `src/declare.jl` and `src/build.jl` at
`3a8c40f2`.

The framework runs code of a type it does not own, or guesses at it, at
three sites:

| Site | Where | What it calls |
|---|---|---|
| the gather | `_reconstruct_expr`, `_mreconstruct_expr` | `P(fields...)`, on every read of a cell and of a state |
| the lift | `_embed`, through `reconstruct` | `P(fields...)` at the activation's scalar |
| the chain | `probe_value`'s struct arm | `P()`, the unparameterized name's `P()`, then `P(fields...)` on the fields' probe values, with a throw read as a refusal |

Each guess has failed on some type:

| Type | Guess that failed | Entry or item |
|---|---|---|
| `Q4`, with a zero-argument inner constructor alone | a positional constructor exists | walk refusals, change 1 |
| `WR{T}`, with its constructor on the name alone | the concrete type has the constructor | walk refusals, change 1 |
| a normalizing `RQuat` | a constructor that returns has kept its invariant | D-503 |
| a default written as `RQuat()` | the declared type owns its `P()` | D-503 |
| a partial `@kwdef` | a `P()` that exists returns | D-501 |
| `NamedTuple()` | a `P()` returns the declared type | D-503 |
| a promoting vararg constructor | a method that takes no argument is a default | D-505 |

`retype` is not such a site. It maps a type to a type by parameter
substitution and calls no method of the type. Its one assumption is that
a `Float64` parameter follows the scalar. The author writes that position
and opts out with a concrete field or with `Pinned`.

## 2. The two cuts

**Cut A. The store calls no constructor.** The struct arm of both
builders emits `Expr(:new, P, args...)` in place of `Expr(:call, P,
args...)`. A gather reads back a value its producer built. The `Tuple`
and `NamedTuple` arms keep Base's forms. With it go the lift's frame in
`cell_layout` and the lift branch of `_probe_value_frame`.

**Cut B. The chain guesses nothing about a struct.** The framework's
methods value a real, an enum, a static array, a `Tuple` and a
`NamedTuple`. A struct's owner states its value through a `probe_value`
method. The `P()` arm, `_construct` and `_refusing` go. A miss is a
struct with no method.

**The cuts are one increment.** `_construct` goes through `reconstruct`.
Under Cut A alone the chain's refusal test vanishes, and a clamped type
at a root input takes a zero in silence.

**Piracy.** A foreign type sits in one of three positions. In a plain
container or as a number, the framework's own methods value it. Inside a
struct the author owns, the author's method builds the whole value. At
the face itself, or directly under a plain container, nobody can write a
lawful method, and the remedy is a wrapper struct.

## 3. What is settled

The user's rulings, on 2026-12-03:

- **N1. The chain is strict.** Asked to weigh the strict chain against
  one that keeps a fallback to the fields, the user chose the strict one:
  "I value strictness, clarity and control over convenience. This is
  reflected in the framework's design philosophy."
- **N2. The two arcs in flight stop now.** Neither lands the superseded
  work to have it reverted. The walk refusals are rescoped to changes 2
  and 3. The probe value arc is parked with its delta check and the
  user's diff-verification of `8f757f2b` deferred. Both sessions were
  told on the user's go.

The coordinator's readings of N1, which the user ratified together the
same day:

- **N3.** Cut A lands with the strict chain.
- **N4.** `probe_value` is the one seam. The `P()` arm goes whole, the
  declared type's own included.
- **N5.** No second-argument seam. A foreign struct at the face takes a
  wrapper, and the message says so.
- **N6.** A `Char` field is refused at placement with its position, and
  is not stored as a leaf.
- **N7.** The checks deferred by N2 come due again if the prototype
  meets a blocker, since D-503 would then stand.

A later ruling of the user's, the same day:

- **N8. The `Real` arm widens to `Number`.** A `Number` takes `zero`,
  which its owner defined, so a `Complex` needs no method and the
  framework adopts no Base type by name. The walk's atom stays a `Real`.
- **N9. The amendment's draft is agreed**, as `amendment_draft.md`
  beside this file, with five calls the coordinator put to the user. One
  log entry covers both cuts. D-501 is amended and not superseded,
  though its headline, that the chain mirrors the leaf walk, falls.
  §9.3's bold headline becomes "the framework's methods value only what
  holds no invariant of its own". The Rationale's paragraph on a
  constructor acting at a read stays, and the prototype observes both
  effects before the entry lands. The array bullet says "a static array"
  until section 5's first reading is ruled. The amendment lands after
  the prototype's readings round and before the code commit.

## 4. What falls elsewhere

- Change 1 of the walk refusals' S1, the constructor check in `place!`,
  and S2, the walk's call of the concrete type's constructor. Changes 2
  and 3, S3 and S4 stand.
- D-503 and D-505, superseded. D-501 is amended: its last arm, its
  `:refused` reason and the lift's frame go.
- `8f757f2b` and `e84c4d29` stay in history. This increment's diff
  deletes their lines.

Both sessions acted on N2 the same day. `walk-refusals` saved its full
prototype as a patch and reduced it to changes 2 and 3. Its prototyper's
notes say neither leans on change 1. `root-input-probes` parked its
bullet as `0f0cc861`, with its running delta check left to finish and
no fixer. This increment's prototype is cut at the walk refusals' code
commit, ahead of their review.

## 5. What the prototype's readings will meet

None of these is ruled. On three of them the user agreed, on 2026-12-03,
to the reading the prototype tests, and each says so.

- The enum arm keeps the first instance. It is the one value the
  framework still picks, and every instance of an enum is valid.
- **The store takes no array arm**, the reading the user agreed to test.
  Under Cut A alone the array arm still calls `P(elements...)`, and for
  a `FieldVector` subtype that is the author's constructor. One with no
  positional constructor fails there today
  (`probes/p03_fieldvector_child`). An `SArray` is a struct of one tuple
  field. The struct arm finds the same leaves in the same order, and
  `new` rebuilds it as its own constructor does, with no allocation
  (`probes/p04_sarray_struct`). The array arms of `nleaves`,
  `leaf_types`, the two rebuild builders, the two flatten builders,
  `_leaf_values` and `_mutable_position` then go. `SArray` keeps an arm
  in `leaf_names`, for the index spelling of a leaf address, and a
  method in the chain, as a plain container with no invariant. A
  `FieldVector` subtype is then a struct like any other: rebuilt with
  `new`, named by its fields and valued by its owner. Left to read:
  - a malformed `SArray` type, whose length and stored tuple disagree,
    which the walk would lay out;
  - where the walk refusals' storage check sits once `_mutable_position`
    has no array arm, and what a `SizedVector` then is;
  - the allocation testsets on real models.
- **A function type is one opaque leaf, whatever it captures**, the
  reading the user agreed to test in place of a ban. Today a closure's
  treatment follows its captures. One that captures a `Float64` is
  walked, builds and fails at `init!`. One that captures a `String` is
  an opaque leaf and runs. One that captures nothing has no leaves
  (`probes/p05_closure_port`). `new` rebuilds the first at `Float64` and
  at a `Dual` (`probes/p06_closure_new`), so Cut A alone would admit it
  as a walked value, while §13.9 and D-433 mark a function type opaque
  in the descriptor. A ban on `P <: Function` was set aside. It would
  retire D-433's row, and it would refuse a named callable struct, which
  is a field handle by the glossary. Owed before a ruling: a probe of
  `retype` on a captured `Float64`, which is a type parameter, at a
  `Dual` activation.
- `new` does not convert. A leaf of another type throws a `TypeError`
  where `P(args...)` converted. `_embed`, `retype_value` and
  `_drop_partials` pass exact types by the code's reading.
- The `Char` refusal: its reason, how the position is spelled, and
  whether `Ptr` and a user's `primitive type` take it too.
- Whether a `zero` that throws is framed as a throw out of
  `probe_value`, or stays a miss.
- `MissingProbeValue`'s fields and its message, with the wrapper named
  for a type the reader does not own.
- The fixtures of `test_build.jl`'s probe value testset that flip from a
  value to a miss, and the pins that retire.
- Whether an example or a companion has a struct root input the chain
  values today with no method. `examples/src/longitudinal.jl` declares
  scalars alone.
- A value written leaf by leaf. The stepper advances the flat state
  buffer and linearization seeds single sites of it, so a struct read
  back after either was built by no constructor. By the code's reading a
  constructor acts on such a read today: a validating one throws and a
  normalizing one projects. Cut A ends both, and `x_projection` is where
  an invariant is restored. No probe has observed either effect. A port
  that is no root input is written whole from a stage's return, and is
  unaffected.

## 6. What the docs owe

`amendment_draft.md` holds the agreed text of the log entry and of
§9.3, and lists the rest as not drafted.

- §9.3's chain paragraphs, rewritten, and its didactic message.
- A sentence in §4.3 or §7.1 that the store rebuilds a value without
  its constructor, and what placement refuses for it.
- §13.2 and Appendix C, for the frames and reasons that go and the one
  that arrives.
- A log entry that amends D-501 and supersedes D-503 and D-505. Its
  rejected alternatives: the fallback to the fields built without a
  constructor, the declared type's own `P()` kept as an arm, the
  second-argument seam, and Base types adopted by name.
- The two bullets of `../../pending.md`'s work order.

## 7. The probes

All ran on Julia 1.13.3. None loads Redstone.

- `probes/p01_new_rebuild.jl`, `.out`: a rebuild through `Expr(:new)`
  of `Q4`, `WR{T}`, a normalizing struct and a nested struct, at
  `Float64` and at a `Dual`. All rebuild, the normalizing one with its
  leaves untouched, the nested one with zero allocations and an inferred
  type.
- `probes/p02_new_any.jl`, `.out`: the same rebuild from an `Any[]`
  buffer. A leaf of the wrong type throws `TypeError: in new`.
  `Expr(:new, Char)` returns uninitialized bits with no error, `'\0'`
  in the recorded run and `'\x10\x01\xe4\xb0'` in an earlier one.
- `probes/p03_fieldvector_child.jl`, `.out`: the walk's call on a
  `FieldVector` whose only constructor takes no argument. It is the walk
  refusals' prototyper's `w01b_fieldvector_child`, copied from its
  scratch.
- `probes/p04_sarray_struct.jl`, `.out`: an `SArray` walked as a struct,
  on StaticArrays 1.9.25. A vector, a matrix, a vector of vectors and a
  `Dual` vector keep their leaves and order, and a struct of two static
  arrays comes back `===` to the constructor's.
- `probes/p05_closure_port.jl`, `.out`, `.tip.out`: three closures as
  port values, at the tip and on the walk refusals' prototype with its
  change 1. It is that prototyper's `w05_closure`, copied from its
  scratch, and it ran against that worktree.
- `probes/p06_closure_new.jl`, `.out`: a closure that captures a
  `Float64`, rebuilt through `Expr(:new)` at `Float64` and at a `Dual`.

StructArrays rebuilds a concrete struct the same way, in
`bypass_constructor`.

## 8. Out of scope

- The second-argument seam, `probe_value(::Type{P}, context)`. With the
  root as context it fails for a `Group` root, and with the consuming
  primitive it fails for a generic library consumer. It waits for a
  model that needs it.
- `retype`, with a parameter that is `Float64` and types no field.
- The heap reals, as in the walk refusals' S4.

## 9. The shape the prototype starts from

A sketch from the analysis, read off the code at `3a8c40f2` and not
built. The prototyper checks it against the tip it is cut at.

- `src/leaves.jl`. The struct arm of `_reconstruct_expr` and of
  `_mreconstruct_expr` returns `Expr(:new, P, args...)`. The `Tuple` and
  `NamedTuple` arms stay. A position walk beside `mutable_position`
  finds a primitive type that is neither a `Real` nor an enum, for
  `place!`'s refusal under N6.
- `src/build.jl`. `cell_layout` drops the `try` around `_embed`, since
  the lift runs no user code, and its catch of the chain's miss drops
  `cause`.
- `src/declare.jl`. The chain becomes the methods below.
  `synthesize_probe_value` keeps its frame and its test of the value's
  type. `_construct`, `_refusing` and the `hasmethod` arm go, with
  D-503's and D-505's code.
- `src/diagnostics.jl`. `MissingProbeValue` drops `cause` and its
  message keeps two branches. `_probe_value_frame` loses its lift branch
  and its `P()` branch. `IllegalPortType` gains N6's reason.
- `test/`. Round-trip pins in `test_leaves.jl` for a struct with no
  positional constructor, one with its constructor on the name alone and
  a normalizing one, each `===` at `Float64` and rebuilt at the `Dual`.
  `test_build.jl`'s probe value testset flips its field-valued fixtures
  to a miss and retires the `:refused`, `T()`, D-503 and D-505 pins.
  `test_diagnostics.jl`'s renderings follow.

```julia
struct ProbeValueMiss <: Exception
    reason::Symbol      # :no_method | :wrong_type
    inner::Any
    observed::Any
end

probe_value(::Type{P}) where {P<:Number}      = zero(P)
probe_value(::Type{E}) where {E<:Enum}        = first(instances(E))
probe_value(::Type{P}) where {P<:StaticArray} =
    P(ntuple(_ -> synthesize_probe_value(eltype(P)), length(P)))
probe_value(::Type{P}) where {P<:Tuple}       = map(synthesize_probe_value, fieldtypes(P))
probe_value(::Type{P}) where {P<:NamedTuple}  = P(map(synthesize_probe_value, fieldtypes(P)))
probe_value(::Type{P}) where {P}              = throw(ProbeValueMiss(:no_method, P, nothing))
```

The array method reads `StaticArray` here. Under section 5's first
reading it narrows to `SArray`.

## 10. The handover, 2026-12-03

The session `signal-types` hands over to `signal-types-handover` before
the prototype's launch, so that the session that launches the prototyper
also holds it through the readings round. Its context stood near 300k
tokens.

The state at the tip:

- This increment has landed records alone: this file, its probes, the
  amendment's draft and the pending bullet. No source changed. No
  worktree exists and no agent was launched.
- The rulings are section 3's N1 to N9. The readings under test and the
  open seams are section 5's. The amendment's agreed text is
  `amendment_draft.md`, beside this file.
- Nothing is recorded outside this folder. The session's scratch
  directory holds nothing the record rests on.

What the successor waits for and does:

1. **The walk refusals' code commit.** The session `walk-refusals` sends
   its hash. The prototype is cut there, ahead of that increment's
   review. Its readings R1 to R6 are ratified, in section 9 of its
   notes. R1 makes the storage check one predicate, `_stored_mutable`,
   read by the mutability test and by `retype`. It does not depend on
   the walk's array arm, so under section 5's first reading a
   `SizedVector` can stay a `:mutable` refusal. Its docs commit takes
   D-506, so this increment's entry is D-507 or later.
2. **The launch**, modeled on section 7 of
   `../20261203_walk_refusals/notes_walk_refusals.md`. One high-tier
   agent prototypes the whole increment in a scratch worktree under
   `../Redstone.jl-worktrees/` and commits nothing. It hands the
   remaining docs wordings back as text. It tests section 5's two
   readings, with the probe of `retype` on a captured `Float64` at a
   `Dual` activation. It observes what a validating and a normalizing
   constructor do today at a read of a state the stepper advanced, which
   the amendment's Rationale states from the code alone.
3. **The readings round** with the user, then the amendment as the docs
   commit, then the patch, as `../../rules/increment_rules.md` orders
   them.

What this increment owes other sessions:

- `root-input-probes`: that session has ended. It asked for the log
  entry's number, which now goes on its parked bullet of
  `../../pending.md` when the entry exists. Its arc is parked by N2, and
  its delta check's six findings stay unfixed behind this increment
  (`f10df554`). They come due under N7.
- `walk-refusals`: nothing. It has section 5's two readings, which touch
  its changes 2 and 3.

The peers' scratch, by absolute path, none of it this increment's:
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals`, with
`walk_refusals_probes/` and `walk_refusals_notes.md` beside it.

## 11. The prototype's launch, 2026-12-04

The session `signal-types-handover` took the handover and launched the
prototype on the user's go, once the walk refusals' code had landed as
`9681d307`.

- **The worktree** is
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors`,
  detached at `9681d307`, with the root `Manifest.toml` copied in. The
  probes go to `no_constructors_probes/` beside it, the prototyper's
  notes to `no_constructors_notes.md`, and the launch prompt is
  `no_constructors_prompt.md`, all in the same folder.
- **One high-tier agent prototypes the whole increment**, as section 10
  lists. It edits `src/` and `test/`, and `examples/` only where their
  runner would otherwise go red. It commits nothing and hands the docs'
  wordings back as text.
- **The user kept three additions to section 10's list.** The first
  build of a fresh process is measured before and after, as for the walk
  refusals. A sweep of `examples/`, `docs/src/`, `README.md` and the
  companions reports every struct root input the chain values today with
  no method. If Cut A or the strict chain meets a blocker, the
  prototyper stops and reports, since N7 then applies.
- **The prototyper reads the walk refusals' record** for what it is cut
  on: sections 8 and 9, section 11's shape, section 12's baseline, the
  four findings section 15 leaves to this increment, and section 14's
  question on an opaque leaf's parameters, which the reading on a
  function type may settle.

The walk refusals' cold review runs on `9681d307` in a scratch worktree.
A fix commit may follow on `src/leaves.jl` and the files beside it, and
this increment takes it as a rebase of the patch.

The peers' scratch has grown since section 10, none of it this
increment's: `walk_refusals_rebased` and `walk_refusals_review` in the
same folder, with the review's notes and probes beside them.

## 12. The readings round, 2026-12-04

The prototyper stopped at its context limit with the shape built, and a
successor finished its checks. Their reports are
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_report_1.md`
and `_2.md`, beside the worktree until the record's commit copies what it
rests on into this folder. The first report numbers its readings R1 to
R9, and the rulings below cite those numbers. Each ruling is entered as
the user makes it.

- **The static-array clause of `_stored_mutable` goes.** The user ruled it
  on the question of whether the walk refusals' review fix should deepen
  the clause: "Tell it to drop it". A `SizedVector` over a `Vector` is
  concrete, immutable and not isbits, so with no array arm it is D-237's
  opaque leaf, as a struct holding a `Vector` is. D-506 refused it
  because the array arm rebuilt its storage at every gather, which no
  longer happens, and because `retype` threw on it, which D-506's own
  `:scalar_bound` now refuses. The successor measured it with the clause
  dropped (`s13_sized`, Q4 of the second report): an unpinned continuous
  entry is `:scalar_bound`, `Pinned` on both ends of a wire builds by
  reference at 0 B, a pinned root input is `:handle_at_root`. The
  predicate is then `ismutabletype` alone. Four of D-506's pins retire,
  and this increment's entry amends D-506 and §4.3's storage sentence.
  The ruling rests on R1, which the user ratified later the same day.
  The session `walk-refusals` was told the same hour: its fix
  leaves the clause as `9681d307` has it, and this increment removes it
  with the arm, since on master the removal alone would bring back the
  rebuild.

- **The strict chain's readings are ratified**, on the coordinator's
  recommendation, as the user's "I agree with all the strict chain's
  readings":
  - **R3. The enum keeps its first instance.**
  - **R6. A `zero` that throws is framed as `UserCodeFraming`** that
    names `zero`, and the message offers the `probe_value` method. A miss
    with a second cause was rejected. Where the owner defines no `zero`,
    Base's fallback is `convert(T, 0)`, which calls the type's
    constructor (`Above1`). N8 stands, and the amendment's sentence that
    a `Number` takes `zero` "because its owner defined it" is corrected
    to say so.
  - **R7. `MissingProbeValue` holds `face`, `declared`, `reason`, `inner`
    and `observed`.** `cause` goes, since nothing produces one.
  - **The chain's array method is `SArray` alone**, the chain's half of
    R1. A `FieldVector` root input is a struct with no method, and takes
    its owner's.

- **R8. Four of the fixtures that flip to a miss stay, and three
  retire.** The user agreed to the coordinator's proposal. All nine now
  take the chain's one fallback method. `NoDefault`, `Positive`, `Pose3`
  and `WithDefault` stay, with the three nested cases, since each pins a
  sentence of the amendment: no fallback to the fields, a constructor
  never called, the array method as `SArray` alone, and no zero-argument
  arm. `PartialDefault`, `Banded` and `Vec3` retire with D-501's last
  arm, D-503 and D-505, whose arms they were written for: they differ
  from `WithDefault` only in what a zero-argument call would do, and
  nothing makes that call. One mutant is added, the zero-argument arm
  restored, since the nine that ran include none and `WithDefault` is
  not shown able to fail. The fixture `Frame` takes a `probe_value`
  method, which puts `FrameReader` back in the `Dual` sweep's coverage
  of a struct root input lifted with `new`. The stale comment above
  `NoDefault` in `test/test_build.jl` is corrected.

- **The rest of the round is ratified**, on the coordinator's
  recommendations, as the user's "I'll take all your recommendations":
  - **R1. The store takes no array arm.** A static array is a struct to
    the walk, and an `SArray`'s leaves are its elements in index order. A
    static array of elements that are not isbits is then one opaque leaf,
    as any struct holding one is, so `SVector{2,Matrix{Float64}}` is a
    legal handle where D-506 pinned `:mutable` at `[1]`.
  - **R2. A function type is one opaque leaf, whatever it captures.** Its
    type parameters follow the scalar as a handle's do, which also
    settles the walk refusals' question on an opaque leaf's parameters.
  - **R5. The `Char` refusal is `:primitive`**, with one walk,
    `unstorable_position`, in place of `mutable_position`. A `Ptr` and a
    user's `primitive type` take it too.
  - **R4. `retype_value` is left.** It would throw on a struct with
    fields fixed at `Float64`, and no source caller reaches it. Out of
    scope.
  - **Every static array but an `SArray` is a struct.** The index step
    needs an `SArray`, as §14.4 says and `resolve_leaf` did not. A
    `.name` step resolves on any other static array, and the descriptor
    describes one as a struct. Names, selectors and descriptor then
    agree (Q2 of the second report, its way (a)).
  - **R9 falls.** The seed site keeps `Base.setindex`, which then meets
    an `SArray` alone. A `FieldVector` root input has no component taps
    until the second increment.
  - **A value enters at `Float64`, and the store lifts it.** At the
    operating point's lift in `src/linearize.jl` and at a condition's
    root-input entry in `src/conditions.jl`, a value of the declared type
    is lifted by `_embed`, and a value of another type is first converted
    to the declared type at `Float64` and then lifted. No constructor of
    an author's meets a `Dual`, and a plain parametric struct root input
    becomes linearizable, where it failed as `:unconvertible` on master
    and on the prototype (Q3 of the second report). `stage!`'s `convert`
    stays: it is the author's own conversion at the boundary.
  - **The amendment's Rationale is corrected** to the measured effects,
    the drift of up to 2 ulps at every gather of a normalizing struct and
    the seed's projection. N9 kept the paragraph on the prototype
    observing a validating throw and a projection on an advanced state,
    and neither exists: the stepper advances no struct.
  - **Two increments.** This one closes as ruled here. The second, in
    which an address resolves to a location in the table for reads and
    seeds alike, takes its own record and prototype.

## 13. The revision to the rulings, 2026-12-04

The successor agent revised the worktree to section 12 and reported. Its
report is
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_report_3.md`,
and section 7 of the prototyper's notes beside it has the same in short.

- **Built as ruled.** The static-array clause is gone and `SizedPair`'s
  pins say what the type now meets. `resolve_leaf`, the descriptor's
  marker and `_vector_tap_remedy` test `SArray`, so a `FieldVector` reads
  by field, `pose[3]` is `:not_indexable` and an `SVector`'s `.data` is
  `:no_such_field`. `PartialDefault`, `Banded` and `Vec3` are retired,
  and `Frame` has its method. The report lists every other test of a
  static array in `src/` and `ext/` with its verdict.
- **The totals**, on the worktree at `9681d307`. The gate reads 11621 of
  11621 (`gate3.log`), the examples 344 of 344 (`examples2.log`), and the
  `Dual` sweep 158 covered, 63 skipped and 118 refused, the baseline's
  counts. Fifteen mutants are red and none survives (`mutants2.out`), the
  diff's hash equal before and after them. The diff is 15 files, 482
  insertions and 649 deletions.
- **The lift is built at one of its two sites.** At linearization's
  default operating point each root input goes to the seeded cell through
  `_embed`. A plain parametric struct root input linearizes there, and a
  `FieldVector` whose constructor counts its calls is lifted with none at
  the `Dual`. Nothing can refuse at that site any more, so
  `CHECKPOINT_ORIGIN` and its message branch are gone, and D-428's
  checkpoint origin retires with them.
- **The seam at a condition's root-input entry**, `src/conditions.jl:522`.
  The ruling's premise, that a value enters at `Float64`, is false there.
  Trim resolves its seeded plan at the activation's scalar, and a
  decision written into a root input is a `Dual`. The rule as stated
  refused `disturbance = Dual(0.3, 1.0)` in the package's own precompile
  workload (`seam_literal.log`). The agent stopped, reverted, and left
  the site as `9681d307` has it. It gives two readings. Under the first,
  a value already of the cell's type passes and any other is converted at
  `Float64` and lifted. That refuses a decision of another type, such as
  an `SVector` of decisions into a `FieldVector` root input, and trim's
  own lift on every iteration, `Authored`'s `convert` at
  `src/conditions.jl:766`, then needs a lift that allocates nothing,
  which does not exist: `_embed` allocates, and `apply!` is pinned at
  0 B. Under the second, the rule holds for a value with no `Dual` leaf
  and `convert` stays for one that carries the scalar, so an author's
  constructor still meets a `Dual` there.
- **C1, the coordinator's ruling under the user's delegation, for the
  user's review. The condition's site stays as on master in this
  increment.** Either reading changes what trim accepts or what it
  allocates on its hot path, and the first needs a mechanism nobody has
  designed. Neither is needed for the store or the chain, and the user
  ruled on a premise the coordinator gave them wrongly. What stays as it
  was: under `about`, and in trim, a constant plain parametric struct
  root input is `:unconvertible` at the activation, and a constant
  `FieldVector` is built through its constructor at the `Dual`. The
  amendment claims the lift at the default operating point alone. The
  question goes to the second increment's readings, since a seed inside
  a struct under `about` needs it.
- **The `u` tap's `nothing` branch of `_walked_type` is unreachable** and
  stays in place. A seedable chain lands on a `Float64` or on an `SArray`
  of `Float64`, which always retypes. It is the walk refusals' code, and
  the second increment makes it reachable again. The test of
  `test/test_linearize.jl` on `BoundedPair` now pins that `in.v` is
  `:unseedable` with its step and that `in[1]` is `:not_indexable`.
- **The docs' wordings** for the amendment are in three places: section 8
  of the first report, the last section of the third, and
  `amendment_draft.md`. The third report gives the sentence that replaces
  §4.3's storage sentence, D-506's annotation, §8.2's echo to delete,
  §14.4's and §14.10's sentences, and the code map's entries.
- **The parked bullet retires with this increment's code commit**, which
  the user asked about and the coordinator confirmed. Section 15 of
  `../20261202_probe_value/notes_probe_value.md` says its six findings go
  with the zero-argument arm and the lift's frame. It stays until the
  patch is applied, since `8f757f2b` runs on master until then. The
  retiring commit cites this increment's entry. Its F6 is to be checked
  against the amendment: no sentence of §9.3, §13.2 or Appendix C may
  still say "constructor" of the lift.

## 14. The handover, 2026-12-04

The session `signal-types-handover` hands over to
`signal-types-handover2`, which the user left on standby. Its context
stood near 400k tokens, with the prototyper's revision reported.

**The user's delegation**, in their words, before they left for the
night. First: "please work autonomously. Record any further findings or
decisions you consider relevant, I'll review them later." Then, asked
where the work would stop: "I'd rather you continued working until my
diff-verify, ruling on anything that comes up. When I say you, I mean
your successor." So the pipeline runs through the delta check and stops
before the user's diff-verification. Nothing is pushed. Each ruling the
coordinator makes is entered here as its own, as C1 is.

**The state at the tip.** Master is at `466c2f4a`, the walk refusals'
record on top of their review fix `85d99e5c`. This increment has landed
records alone, last as `f65d87ae` and this commit. No source of it is on
master. The prototype is the worktree's uncommitted diff, cut at
`9681d307`, green as section 13 says.

**Where each ruling lives.** N1 to N9 are in section 3, the round's
rulings in section 12, and C1 in section 13. The second increment's
record is `../20261204_leaf_locations/notes_leaf_locations.md`.

**What is open.** The seam of C1, for the user. Whether the walk
refusals' delta check brings a further fix, which that session announces
first.

**What the successor does, in order.**

1. A fresh high-tier agent rebases the prototype on master's tip. The
   agent that revised it stands near 370k tokens and answers this session
   alone. The walk refusals' fix touches `src/build.jl` in `_check_wires`
   and `pinning_consumers`, `src/diagnostics.jl`, a docstring of
   `src/leaves.jl` and three test files. It left `_stored_mutable` as in
   `9681d307`, which this patch removes. The agent runs the gate, the
   examples and the mutants of `mutants2.py` again and writes the patch.
2. The amendment as the docs commit, under `../../rules/spec_rules.md`
   and `../../rules/log_rules.md`, with the first free entry after
   D-506. It amends D-501, D-506 and D-051, supersedes D-503 and D-505,
   and retires D-428's checkpoint origin.
3. The record, as `../../rules/increment_rules.md` step 3 lists it, with
   the reports, the probes and the patch copied into this folder.
4. The patch as the code commit, with the code map's entries and the
   parked bullet retired. `src/leaves.jl` is in the routing table's last
   row, so the gate and the examples run on the real tree. The peers are
   told before the tree is used.
5. The cold review, the adjudication, the fix commit and the delta
   check. Then the stop for the user.

**The scratch, by absolute path**, all under
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/`: the worktree
`no_constructors`; the probes and logs in `no_constructors_probes/`; the
prototyper's notes `no_constructors_notes.md`; the launch prompt
`no_constructors_prompt.md`; and the three reports,
`no_constructors_report_1.md` to `_3.md`. The folders `walk_refusals*`
there are the other increment's.

**The peers.** `walk-refusals` runs its delta check and sends its hashes
to both sessions. It knows of this handover.

## 15. The rebase, the amendment and the coordinator's rulings, 2026-12-04

The session `signal-types-handover2` took the handover of section 14 and
worked under the user's delegation quoted there. The user was away. Every
ruling below is the coordinator's own, for the user's review.

**The rebase.** A fresh high-tier agent moved the worktree to `ed4bb5ed`
with the prototype carried as its diff, by a three-way apply of the saved
patch. Its prompt is `prototype/rebase_prompt.md` and its reports are
`prototype/report_4.md` and `prototype/report_5.md`. It met no blocker and
no reading the record leaves open.

- Three files conflicted, `src/leaves.jl` in `retype`'s docstring and the
  two test files the fix touched. Each side kept its own hunks. The
  `SizedPair` testset is the patch's, since section 12 replaces it whole.
- Two overlaps the merge did not show. The patch had retired the fixture
  `PinnedProbed` and the fix's new testset uses it, so it is restored. The
  fix builds `FloatBoundPair{Float64}` as a root input, which is a struct
  with no method under the strict chain, so it takes a `probe_value`
  method as `FloatBound` did. No assertion of the fix changed.
- One new seam. The fix's `pinning_consumers` walks a consumer's own entry
  where no type walks from the root input. That walk is now this patch's,
  and a `SizedVector` over a `Vector` no longer walks there. The agent
  pinned the two cases in the `SizedPair` testset, a `Pinned` consumer and
  a discrete one, each named as pinning, and added the mutant M16
  (`prototype/probes/rb_seam_probe`).
- No sentence that `9a0a4290` wrote into the spec or the log is made
  false by the rebased code.

**The amendment** landed as `5b09bd80`, with the entry D-507, after the
rebased prototype passed the gate. `2c4017ea` added the annotation of
D-263, which the rebase's report found missing. `amendment_draft.md` stays
as the draft the user agreed to under N9. The landed text differs from it
by the round's rulings and by the rulings below. After the entry existed
the agent swept the patch's citations, since the prototype cited D-501
where D-507 now rules (`prototype/report_5.md`).

**The session `walk-refusals`** landed a further docs commit, `2409fe50`,
and builds a small code fix to `WalkingFaceAtFrozenEntry`'s message. The
two sessions agreed that the first code commit ready takes the main tree,
that each gates on the tip it lands on, and that the second rebases. This
patch does not touch that message or its tests.

The rulings:

- **C2. D-428 is superseded, and not amended.** Section 14 has "retires
  D-428's checkpoint origin". D-428's Position has two sentences, the
  conversion at the default operating point and the refusal with the
  checkpoint as origin, and the round's ruling that the store lifts the
  value there leaves neither standing. D-507 lists it as a superseded
  position, and §14.10 cites D-507 in its place. The row baseline of
  `tools/check_rows.jl` was regenerated, since the spec no longer cites
  D-428.
- **C3. D-094 is annotated, and §7.1's paragraph on the closed vocabulary
  is rewritten.** The paragraph said a view is built "through ordinary
  public construction" with "no constructor bypass", and D-094's Rationale
  says the same. Under Cut A every stored value is rebuilt with `new`, a
  view of the state included, so both sentences were false. The paragraph
  now says that a view is rebuilt from the buffer's leaves with no
  constructor called, and keeps "no `reinterpret`" and "no reliance on a
  struct's memory layout", which still hold. D-094's Position stands: the
  vocabulary stays closed. Its second rejected alternative turned on the
  layout coincidence, which `new` does not use. Whether the closed
  vocabulary should be reopened now that a rebuild is inert is a design
  question nobody raised, and nothing here touches it.
- **C4. §4.3 is the home of the rebuild's ruling.** The first report put
  the bold sentence in §7.1. A state holds no struct, and a port does, so
  §4.3's "What a port may hold" states that the framework rebuilds a
  struct without its constructor, and §7.1 and §9.3 point to it.
- **C5. Six more entries are annotated** beside D-501, D-506 and D-051,
  which section 14 lists: D-094 (C3), D-237 (a function type and a static
  array over mutable storage as opaque leaves), D-248 (the zero-argument
  frame goes and `zero`'s arrives), D-263 (a static array's parameters
  walk), D-433 (the `vector` row and the function type) and D-428 (C2).
  Each states something D-507 changes.
- **C6. The entry's Rejected list carries the round's alternatives**
  beside the draft's eight: the two superseded positions of D-428 and
  D-506, a `zero` that throws read as a miss, a static-array arm kept, a
  `FieldVector` addressed by index, a function type walked by its
  captures, one opaque with its parameters pinned, a ban on a function
  type at a port, and the seed written leaf by leaf. Each is a reading
  the reports rejected and the user ratified.
- **C7. Two sentences are left as they are.** §8.2 says, under D-079,
  that a type whose constructor cannot accept the activation's values
  "fails at the probe with its own name in the message". That holds where
  a stage builds the value. At a root input the lift now builds it with
  no constructor, so a type whose constructor exists at `Float64` alone
  is laid out at the `Dual` and fails nowhere, as the fixture `FloatOnly`
  shows. The sentence does not say which case it means. And
  `companions/migration_outline.md` asks for "constructor discipline that
  admits the walked scalar", which the first report called moot. It still
  holds where a stage builds the value. Both are for the user.
- **C8. The rebase's three additions are accepted**: the restored
  fixture, the method on `FloatBoundPair` and the seam's pin with M16.
  Each follows N1, N4 or section 12, and none changes an assertion of the
  walk refusals' fix.

What is open for the user: the seam of C1, with its limits as D-507's
Rationale states them; C3's question; and C7's two sentences.

## 16. The shape built

By file, on the rebased tree. Names are given for a grep, since the patch
is the reference.

- **`src/leaves.jl`.** Every arm for a static array goes: in `nleaves`,
  `leaf_types`, the two rebuild builders, the two flatten builders,
  `_leaf_values` and the position walk. `_rebuild_expr` serves
  `reconstruct` and `_mreconstruct_expr`. Its struct arm emits
  `Expr(:new, P, args...)`, and a `Tuple` and a `NamedTuple` keep Base's
  forms. `_named_parts` spells an `SArray`'s elements by index and any
  other struct's by field, for `leaf_names` and the position walk.
  `unstorable_position` replaces `mutable_position`, and finds the first
  mutable type or the first type `_unstored_primitive` holds for.
  `_stored_mutable` is gone, and the walk and `retype` read
  `ismutabletype`. `_opaque` holds for a concrete immutable function type.
- **`src/build.jl`.** `place!` refuses `:mutable` or `:primitive` off
  `unstorable_position`, and the two root-input checks read the same
  walk. `cell_layout` lifts the probe value with `_embed` and no `try`,
  and the miss carries no cause.
- **`src/declare.jl`.** The chain is six methods: a `Number` by `zero`,
  with a throw framed by name, an enum, an `SArray`, a `Tuple`, a
  `NamedTuple`, and the fallback that throws `ProbeValueMiss(:no_method,
  P, nothing)`. `_construct`, `_refusing`, `_states_default` and
  `_call_default` go. `ProbeValueMiss` holds `reason`, `inner` and
  `observed`.
- **`src/diagnostics.jl`.** `MissingProbeValue` holds `face`, `declared`,
  `reason`, `inner` and `observed`, and its message names the method and
  the wrapper. `IllegalPortType` gains `:primitive`. `_probe_value_frame`
  keeps two branches, `probe_value` and `zero`. `CHECKPOINT_ORIGIN` and
  its message branch go. `_vector_tap_remedy` offers index steps on an
  `SArray`.
- **`src/readers.jl`.** In `resolve_leaf` an index step needs an
  `SArray`, and a `.name` step resolves on any other isbits static array.
- **`src/descriptor.jl`.** `_kind_marker`'s `vector` row tests `SArray`.
- **`src/linearize.jl`.** At the default operating point each root input
  is written as `_embed` of its checkpoint value. The conversion and its
  refusal go.
- **`test/`.** `test_leaves.jl` gains the round trips through `new`, the
  `Dual` rebuild, the `TypeError` on a leaf of another type,
  `SHermitianCompact`'s six leaves, the primitive positions, the function
  type as one leaf and the names of an `SArray` of structs and of a
  `FieldVector`. `test_build.jl` replaces the probe value testsets and the
  `SizedPair` testset, and gains the primitive testset. `PartialDefault`,
  `Banded`, `Vec3` and the fixtures of the D-503, D-505 and lift-frame
  testsets retire. `RQuat`, `FloatBound`, `FloatBoundPair`, `FloatOnly`,
  `Frame` and `BoundedPair` take a `probe_value` method.
  `test_linearize.jl` gains `CountedPair` and `Drifting`, and
  `test_readers.jl` and `test_descriptor.jl` the pins on a `FieldVector`.

No source of `ext/` or `examples/` changes. No example or page declares
a struct root input (`prototype/report_1.md`, its sweep).

## 17. Measurements

On Julia 1.13.3. The first three were taken on the prototype at
`9681d307`, before the round's revision and the rebase, and not again.

- **A gather calls no constructor.** With a counting constructor,
  `init!`, ten frames of `step!` and `stage!` of the declared type call
  none. At `9681d307` the same steps called one per gather and one at the
  lift (`prototype/probes/s10_constructor_sites`).
- **The drift at a normalizing struct is gone.** Over 200 frames the
  consumer's read differed from the producer's value in 61 frames at
  `9681d307`, by up to 2 ulps, and in none on the prototype
  (`prototype/probes/s01_read_effects`).
- **Allocations.** All four phase bodies, in both arities, and
  `integrate!` read 0 B at `Float64` and at `LinearizeDual`, on a model
  whose ports carry a normalizing struct holding an `SVector`, a
  normalizing parametric `FieldVector` and a struct root input
  (`prototype/probes/s11_alloc`).
- **The first build of a fresh process** grew by 19 ms, from 1.080 s to
  1.099 s as the mean of six runs each, or 1.8%, on a loaded machine
  (`prototype/probes/s07_measure`). The cold review measures it again on
  the commit.
- **A `SizedVector` over a `Vector`**, with the clause dropped: section
  12 has the figures (`prototype/probes/s13_sized`).

The gate reads 11661 of 11661 on the rebased tree
(`prototype/probes/rb_gate.log`), against 11682 on master. The patch
accounts for -21: `leaves` +34, `build` -41, `readers` +3, `linearize` +1
and `diagnostics` -18. The examples read 344 of 344. The `Dual` sweep
reads 158 covered, 63 skipped and 118 refused, as on master.

## 18. What the tests pin, by property

Each mutant was applied to the rebased tree and seen red, with the diff's
hash equal before and after (`prototype/probes/rb_mutants.py`,
`rb_mutants.out`).

- **`test_leaves.jl`, the flat round trip** (§7.1). A struct with no
  positional constructor, one whose constructor refuses the stored value,
  one that normalizes and a `FieldVector` with a zero-argument
  constructor alone come back `===` at `Float64` and rebuild at the
  `Dual`. A leaf of another type is a `TypeError`. Red under M1, the
  struct arm calling the constructor.
- **`test_leaves.jl`, the flat shape** (§7.1). A function type is one
  leaf. A primitive type's position is found in a struct, a tuple and an
  `SArray`. A `SizedVector` over a `Vector` has no unstorable position
  and one leaf. Red under M2, a function type not opaque, M3, the walk
  skipping a primitive type, M7, the names losing the index spelling, and
  M10, the static-array clause restored.
- **`test_build.jl`, "a primitive type that is neither a real nor an
  enum is refused at placement with its position"** (§4.3). Red under M3
  and under M4, every refusal read as `:mutable`.
- **`test_build.jl`, "a root input of each kind the framework values is
  valued from its parts, then lifted to the activation"** (§9.3). Red
  under M1.
- **`test_build.jl`, "a struct with no method is a miss at any depth,
  whatever constructors it has"** (§9.3). `NoDefault`, `WithDefault` and
  `Pose3` miss, with the three nested cases. Red under M6, the fields'
  fallback restored, M8, the chain's array method widened to any static
  array, and M15, the zero-argument arm restored.
- **`test_build.jl`, "an author's method or a number's `zero` that throws
  inside the chain is framed, naming the face"** (§9.3, §13.2). Red under
  M5, `zero` not framed by name.
- **`test_build.jl`, "a static array over mutable storage is one opaque
  leaf whose parameters walk as a struct's do"** (§4.3, §8.2).
  `:scalar_bound` at both ends of an unpinned wire, a build at both
  activations under `Pinned`, `:handle_at_root` at a root input, and the
  pinning consumer named for a `Pinned` and for a discrete one. Red under
  M10 and under M16, the clause restored at `pinning_consumers`' walk
  alone.
- **`test_readers.jl` and `test_linearize.jl`, the steps on a static
  array** (§14.4, §14.10). A `FieldVector` port reads `pose.z`, `pose[3]`
  is `:not_indexable`, an `SVector`'s `.data` is `:no_such_field`, and
  `in.v` on `BoundedPair` is `:unseedable`. Red under M11, the index step
  widened to any static array, and M12, the `.name` step refused on every
  static array.
- **`test_descriptor.jl`, the kind marker** (§13.9). `Pose3` reads as a
  struct with its fields. Red under M13.
- **`test_linearize.jl`, "the default operating point lifts a root input
  to the seeded cell leaf by leaf, calling no constructor"** (§14.10). A
  plain parametric struct root input linearizes, and a `FieldVector`
  whose constructor counts its calls is lifted with none at the `Dual`.
  Red under M14, `convert` in `_embed`'s place.
- **`test_diagnostics.jl`, the roster and the rendering.** The miss names
  the method and the wrapper, in both branches. Red under M9, the wrapper
  dropped, and under M3.

## 19. Bookkeeping

- **Docs.** `5b09bd80` and `2c4017ea`, as section 15 says.
- **This folder** holds a copy of what the record rests on.
  `no_constructors.patch` is the worktree's diff against `ed4bb5ed`, with
  the SHA-1 `ad632406…`. `prototype/` holds the launch prompt, the
  rebase's prompt, the agents' notes and their five reports, and
  `prototype/probes/` their probes and logs. Sections 12 and 13 cite the
  first three reports and the probes by their paths in the scratch, where
  the reports are `no_constructors_report_1.md` to `_3.md` and the probes
  sit in `no_constructors_probes/`.
- **The code map.** The entries of `src/leaves.jl`, `src/build.jl`,
  `src/declare.jl`, `src/diagnostics.jl`, `src/linearize.jl`,
  `src/readers.jl` and `src/descriptor.jl` change, with their Spec lists.
  `prototype/report_4.md` gives each as the text at `ed4bb5ed` and its
  replacement. The code commit carries them.
- **`pending.md`.** The parked bullet "The root input's probe value"
  retires with the code commit, as section 13 says. This increment's
  bullet retires when the arc closes.
- **The walk refusals' question** on an opaque leaf's parameters is
  settled by R2 and needs no bullet of its own.

## 20. Out of scope, as the prototype met it

Beside section 8:

- **C1's seam**, a condition's root-input entry, and with it the `about`
  form's pin in `test_linearize.jl`, which stays `:unconvertible`.
- **The seed site.** `_seed_site!` keeps `Base.setindex`, which meets an
  `SArray` alone. A `FieldVector` root input has no component taps until
  the second increment.
- **`retype_value`** (R4). It throws on a struct with fields fixed at
  `Float64`, and no source caller reaches it.
- **The `u` tap's `nothing` branch of `_walked_type`**, unreachable until
  the second increment and left in place.
- **A malformed `SArray` type**, whose length and stored tuple disagree.
  The walk lays it out, and nothing can produce a value of it.
- **The other sites that reach an author's constructor**, which the
  second report lists under Q3: `stage!`'s `convert` at the boundary, the
  conversion of a store-field entry of a condition, the library's keyword
  constructors, and arithmetic on a port value in a stage. Each is the
  author's own call or a conversion the author asked for.

## 21. The cold review

One high-tier agent, independent of the builders, reviews the code commit
against D-507, the spec's §4.3, §7.1, §9.3, §13.2, §13.9, §14.4, §14.10
and Appendices C and D, and sections 12, 13 and 15 to 20 above. Its
stance is open, its probes sit outside the tree, and an empty review is
acceptable.

- **The gate** runs on the Julia floor `Project.toml` declares.
- **The sweep.** D-507 states a principle, that the framework calls no
  constructor of a struct it does not own. The reviewer greps every site
  in `src/` and `ext/` that can call one, starting from the three greps
  of the second report's Q3, and says of each why it cannot, or that
  section 20 records it, or shows that it does.
- **The rebuild.** It probes structs the tests do not hold, at `Float64`
  and at a `Dual`, for the value, the allocation and the inferred type:
  an inner constructor that takes fewer arguments than fields, a field of
  `Nothing` or `Missing`, a `Union` field, a struct with no field, a
  `Tuple` and a `NamedTuple` field, an `SMatrix`, an `SArray` of structs,
  an `SDiagonal`, a `FieldMatrix`, and a nested parametric struct.
- **The chain.** It probes each method at depth and at the root: a
  `Complex`, a `Rational`, a number with no `zero`, a `zero` that returns
  another type, an enum with no instance, an empty tuple, an empty
  `NamedTuple`, an `SVector` of length zero, and a `probe_value` method
  that returns another type or throws inside a container.
- **The primitive refusal.** `Char`, a `Ptr` and a user's `primitive
  type` at a port, a root input and each nesting, and that `Bool`,
  `UInt8` and an enum pass.
- **The function type.** A closure of each capture, a named callable
  struct that subtypes `Function` and one that does not, a function at a
  root input and inside a tuple, at both activations, and that the
  descriptor's marker agrees with the walk.
- **The static arrays.** A `SizedMatrix`, a `SizedVector` over an
  `MVector` and over an `SVector`, an `MVector` inside a struct, and a
  `FieldVector` in names, selectors, the descriptor and taps. Every leaf
  name a diagnostic prints must resolve as a selector.
- **The lift at the operating point.** Struct root inputs of each kind
  under `linearize` with no `about`, a pinned one and one with a discrete
  consumer among them.
- **The messages.** Every sentence of `MissingProbeValue`'s two branches,
  of the `zero` frame and of `:primitive` is checked at each raiser.
- **The docs against the code.** No sentence of §9.3, §13.2 or Appendix
  C may still say "constructor" of the lift, which is F6 of the probe
  value's delta check. The docstring of each exported name the patch
  touches follows `rules/docstring_rules.md`. No file cites D-428, D-503
  or D-505 as standing.
- **Mutants.** It reverts each change alone on a scratch copy and shows a
  test goes red. The sixteen of section 18 are a start, not the list.
- **The first build.** It measures the first build of a fresh process on
  the commit and on its parent, since section 17's figure predates the
  revision and the rebase.
- **Survivors it may accept**: a mutant of a message's wording outside
  the asserted fragments, and the items of section 20, each named with
  its reason.

## 22. The landing and the state at the tip, 2026-12-04

The coordinator applied `no_constructors.patch` to the main tree on top
of `2ed877b0`, with the code map's entries and the parked bullet's
retirement, ran the gate and the examples there, and committed the
seventeen files as `6d9f7c47`. The gate read 11661 of 11661
(`landing/gate.log`) and the examples 344 of 344
(`landing/examples.log`). The `Dual` sweep read 158 covered, 63 skipped
and 118 refused. The diff of `src/` and `test/` in the commit has the
patch's SHA-1. Nothing is pushed.

The user had delegated the pipeline up to their diff-verification, so
the record was committed and the code landed without a prior showing.

| What | Commit |
|---|---|
| the analysis and the bullet | `5d2a9a00` |
| the readings round | `f65d87ae` |
| the revision and the handover | `ed4bb5ed` |
| the docs, with D-507 | `5b09bd80` |
| the annotation of D-263 | `2c4017ea` |
| the record, the patch, the reports and the probes | `2ed877b0` |
| the code | `6d9f7c47` |

What is open:

- **The cold review** of `6d9f7c47`, by section 21's charter. One
  high-tier agent runs it in
  `../Redstone.jl-worktrees/no_constructors_review`, with a second
  worktree `no_constructors_review_parent` at `2ed877b0` for the first
  build's figure, its probes in `no_constructors_review_probes/` and its
  notes in `no_constructors_review_notes.md`, all in that folder. Its
  prompt is `prototype/review_prompt.md`. An agent answers only the
  session that launched it, so a successor coordinator launches a fresh
  reviewer from this record and the commit.
- **Then** the adjudication, the fix commit, the reviewer's delta check,
  the user's diff-verification, the push, and the clearing of the
  scratch.
- **The walk refusals' second fix**, to `WalkingFaceAtFrozenEntry`'s
  message, is being built by the session `walk-refusals` and lands on
  top of `6d9f7c47`. This increment's fixer rebases on it.
- **The scratch**, all under `../Redstone.jl-worktrees/`: the worktrees
  `no_constructors`, at `ed4bb5ed` with the patch as its diff,
  `no_constructors_docs`, at `ed4bb5ed` with the amendment as its diff,
  and the review's two; `no_constructors_probes/`,
  `no_constructors_notes.md`, the prompts `no_constructors_prompt.md`,
  `no_constructors_rebase_prompt.md` and
  `no_constructors_review_prompt.md`, the reports
  `no_constructors_report_1.md` to `_3.md`, and
  `no_constructors.patch`. This folder holds a copy of everything the
  record rests on, so all of it can go when the arc closes.
- **For the user**: C1's seam, C3's question and C7's two sentences, in
  sections 13 and 15.

## 23. The cold review and its rulings, 2026-12-04

The reviewer's report is `prototype/review_report_1.md`, its notes
`prototype/review_notes.md`, and its probes and logs are in `review/`. It
ran the gate on Julia 1.13.3, the floor, at 11661 of 11661, the examples
at 344 of 344, and measured the first build of a fresh process at
1.074 s against 1.067 s on the parent, or 0.6%, inside the spread of the
runs. The sixteen mutants of section 18 are red, and seven of its ten
additions. Meanwhile the session `walk-refusals` landed `8f16d269` and
`06c7b97d` on top of the code, so the fixer starts from the tip.

The coordinator's rulings on the findings, under the user's delegation:

- **F1 is fixed. A function type inside a container broke every build at
  a `Dual` activation.** `_opaque` takes an isbits function type as one
  leaf and `_leaf_values` still opened it, so the lift paired a captured
  `Float64` with the function's slot. A `Tuple` or a struct holding a
  callable beside a walked `Float64` built on the parent and threw on the
  commit. `_leaf_values` stops where `_opaque` holds, and the fixer
  sweeps every walk over a value or a type for the same agreement.
- **F2 is fixed.** `linearize`'s docstring loses the sentence on D-428's
  refusal.
- **F3 is fixed in the code, as C9. An `SArray` the walk does not open
  takes no index step and is `opaque` to the descriptor.** One of
  elements that are not isbits, as `SVector{2,Symbol}`, is one opaque
  leaf by R1, and the commit still let `h[1]` enter it and marked it
  `vector`. §14.4 says a step never enters an opaque leaf, and the round
  ruled that names, selectors and the descriptor agree. A `Tuple` of
  `Symbol`s and a struct of them already refuse the step. The
  alternative, an exception in the spec for an `SArray`, would be a
  design change and is the user's. The loss is real and the user should
  see it: on the parent each `Symbol` of such a vector was a leaf with a
  name and a column of its own, and `h[1]` read it. R1 made the vector
  one leaf, which the first report listed, and this ruling follows it to
  the selector.
- **F5 is fixed.** The conformance hint told the author of a closure
  built from literals to "remove its `Pinned`" at an entry that has none.
  The hint is older and was wrong for a handle too, and R2 now sends
  isbits closures to it. Where the declared leaf is opaque and the entry
  walks, the hint names the two cures §8.2 gives.
- **F8 and F9 are fixed**, a sentence of the code map and the
  `:primitive` message at the top of an entry.
- **The three survivors take tests**: M17, the vector tap's remedy on a
  `FieldVector`, M20, the `:wrong_type` source for a number that is no
  `Real`, and M21, a mutable callable refused as `:mutable`.
- **F4 goes to the API audit.** `probe_value` is in neither Appendix A,
  Appendix B nor the API page, and it has no docstring. The gap is older.
  D-507 makes the method the one an author must write for a struct root
  input, so the audit's extension surface takes it. It is on this
  increment's bullet until that roadmap carries it.
- **F6 stays, as an accepted limit.** An enum with no instance is framed
  as an author's method that threw. `@enum` always gives one instance.
- **F7 stays as built, for the user.** A singleton at depth, as the
  `Nothing` of `Tuple{Float64,Nothing}`, is a miss, and the message
  offers a method on `Nothing` or a wrapper. The parent valued it. N1
  rules it so. A singleton holds no invariant and `P.instance` values it
  with no constructor, so an arm for it is a small addition, and it is
  the user's to make.
- **Two findings older than the commit are handed on.** An unpinned
  `Ptr{Float64}` producer wired into a `Pinned` entry raises an
  `InternalInvariant` from `_walking_leaf`, since the wire pass runs
  ahead of placement's refusal. And a diagnostic spells a tuple's slot as
  `2` or `2.2`, which no selector takes. The second belongs to the
  increment in which an address resolves to a location, whose proposal
  gives a tuple an index step. The first takes a loose fix.

The fixer works in `../Redstone.jl-worktrees/no_constructors_fix`, with
its prompt `no_constructors_fix_prompt.md` beside it.

## 24. The fix commit, 2026-12-04

A fresh high-tier agent fixed the findings of section 23 in the worktree
`../Redstone.jl-worktrees/no_constructors_fix`, cut at `21f64677`. Its
report is `prototype/fix_report_1.md`, its notes
`prototype/fixer_notes.md`, its prompt `prototype/fix_prompt.md`, and its
probes and logs are in `fix/`. Nothing stopped it. The coordinator landed
the spec's wordings as `bec0aa3e` and the patch, `no_constructors_fix.patch`,
with four sentences of the code map, as `d042debe`.

- **F1.** `_leaf_values` stops where `_opaque` holds. The fixer's sweep
  lists every walk over a value or a type and finds the rest in
  agreement: the type walks stop at `_atom`, and `_embed`,
  `_drop_partials`, `retype_value` and `establish_defaults!` read
  `_leaf_values`. A new testset of `test_build.jl` builds a `Tuple` and a
  struct that hold a callable beside a walked `Float64` at both
  activations and linearizes them.
- **F2.** The sentence is gone from `linearize`'s docstring.
- **F3, C9.** `resolve_leaf` refuses an index step into an `SArray` the
  walk stores whole as `:opaque_leaf`, and `_kind_marker` marks one
  `opaque`. No library component, example or test stepped into such an
  array. §13.9's row now reads "`T <: SArray` the leaf walk opens", and
  §14.4 says the same of the index step.
- **F5.** `_pin_hint` gains an arm, taken where the wire relation would
  admit the arrival if the lift could enter opaque leaves. The hint then
  names the two cures of a handle, the value built at the activation's
  scalar or the port declared `Pinned`. The kind gained no field.
  Appendix C's `ConformanceFailure` says so.
- **F9.** At the top of an entry the `:primitive` message reads "which
  is a primitive type".
- **F8.** The code map's sentence reads "A static array's parameters walk
  as any struct's do".
- **The survivors.** M17, M20 and M21 are red under new assertions. M21
  dies on `!_opaque` of a mutable callable alone, since placement tests
  mutability first.

Each fix was reverted alone and seen red, with the diff's hash equal
before and after (`fix/fx_mutants.py`, `fx_mutants.out`). The gate reads
11697 of 11697 on the fixer's worktree (`fix/gate.log`), whose `src/` and
`test/` are the commit's: 11677 on master after the walk refusals' last
two commits, and 20 assertions added. The examples read 344 of 344, and
the `Dual` sweep 158 covered, 63 skipped and 118 refused.

The fixer notes two sites outside the leaf walk and changes neither: the
library's `Fields{V}` unbundles one level of a function type or a handle,
and the store-field check admits an isbits closure into `s` or `m`, where
the store holds it whole.

The reviewer's delta check of `d042debe` is in flight, resumed with its
context intact.

## 25. The delta check and the state at the tip, 2026-12-04

The reviewer, resumed with its context intact, checked `d042debe` and
`bec0aa3e`. Its report is `prototype/review_report_2.md`, and its probes'
outputs carry the suffix `.delta.out` in `review/`. It found every fix
sound: F1 with the fixer's sweep, F2, F3 with an `SMatrix` of `Symbol`s
refused and an `SVector` of an isbits struct still stepped into, F5 with
two cases where the new hint must fire and two where it must not, F8, F9
and the three survivors' tests. The routed subset read 3422 of 3422 on
the commit. The fixer had run the gate on the same code, so it was not
run again.

- **D1, the one new finding, stays open, as C10.** `_vector_tap_remedy`
  still tells a whole tap on an `SArray` the walk stores whole, as
  `SVector{2,Symbol}`, to write one tap per component with an index step,
  which C9 now refuses. The reviewer's smallest fix lets that array fall
  to the next branch, which offers `.name` steps, and those are refused
  on it too. The right remedy for a whole tap on an opaque leaf is a
  wording nobody has ruled, the case is a tap on a value that carries no
  derivative, and one more round would cost a fixer, a gate and a fresh
  reviewer for one sentence. It takes a loose fix, and it is on the
  bullet. The reviewer adds that the same remedy offers "an index step"
  alone on an `SArray` of structs, where a scalar needs `[k].x`. That
  wording is older.

The pipeline stops here, before the user's diff-verification, as the
user asked. Nothing is pushed.

| What | Commit |
|---|---|
| the docs, with D-507 | `5b09bd80` |
| the annotation of D-263 | `2c4017ea` |
| the record, the patch, the reports and the probes | `2ed877b0` |
| the code | `6d9f7c47` |
| the landing's record | `d1383ca0` |
| the review and its rulings | `21f64677` |
| the fixes' spec sentences | `bec0aa3e` |
| the fix commit | `d042debe` |
| the fix's record | `d47d9d57` |

The walk refusals' commits `8f16d269`, `079731e6`, `06c7b97d` and
`b73c07c7` sit among these, so a push of master carries both arcs.

**For the user's review**, each the coordinator's ruling under the
delegation or a question it left alone:

- C1, the condition's root-input entry left as on master (section 13).
- C2 to C8 (section 15). C3 changes §7.1's paragraph and annotates
  D-094, and C7 leaves two sentences that are now only partly true.
- C9, an `SArray` the walk stores whole takes no index step (section
  23). On the parent each `Symbol` of an `SVector` of them was a leaf
  with its own name and column.
- F7, a singleton at depth is a miss (section 23).
- C10, D1 left for a loose fix.

**Handed on**, each on the bullet until it has a home:

- `probe_value` in Appendices A and B, the API page and a docstring, to
  the API audit (F4).
- D1, and the `InternalInvariant` of an unpinned `Ptr` producer wired
  into a `Pinned` entry, as loose fixes.
- A tuple's slot spelled `2` in a diagnostic, which no selector takes,
  to the increment in which an address resolves to a location.

**What is left**: the user's diff-verification, the push, and the
clearing of the scratch. The scratch is section 22's list, with the
worktree `no_constructors_fix`, `no_constructors_fix_probes/`,
`no_constructors_fix_notes.md`, `no_constructors_fix_prompt.md` and
`no_constructors_fix.patch` added. This folder holds a copy of everything
the record rests on. No agent of this increment is running, and a
successor needs none of them.

## 26. The user's review, 2026-12-04

The user reviewed the rulings section 25 lists, in the session
`signal-types-review`, and closed the review the same day.

- **C1 is replaced by an increment of its own.** The premise of section
  12's ruling, that a value enters at `Float64`, holds at the default
  operating point alone. At a condition's root-input entry a trim
  decision is a `Dual`. The discussion found a rule for that entry: a
  value `_accepts` admits is written as it is and lifted by the store's
  write, any other goes through `convert`, at the declared type when it
  carries no `Dual` and at the cell's type when it does, and the result
  takes the same write. The user's reason for keeping `convert`: a
  `convert` method states what a conversion means, and how its owner
  implements it, a constructor included, is the owner's business. The
  record is `../20261204_condition_entry/notes_condition_entry.md`.
- **C7 moves to that increment.** The obligation to build at the
  activation's scalar now binds the code that builds a value there, a
  stage or a condition's conversion, and no longer every declared type.
  §8.2's sentence and D-079's position are amended there, with the
  migration companion's clause.
- **C3 and C9 stand as built.** C2, C4 to C6 and C8 stand as ruled, the
  user taking the review as done.
- **C10 and F7 went to the session `c10-f7-fix`.** C10 landed as
  `d3c8136b`. F7's docs landed as `d759575c`, with D-508, under which a
  singleton type is valued by its one instance, and its code follows.

**What is left**: F7's code commit, the push, and the clearing of the
scratch, which section 25 lists.

## 27. The push and the scratch, 2026-12-04

Master was pushed at `6444fab5`, F7's code commit, with the arc and the
records of this increment, the walk refusals and the condition-entry
increment. Before the worktrees went, each diff was compared with what
the record keeps: the prototype's worktree with `no_constructors.patch`,
the fixer's with `no_constructors_fix.patch`, and the docs worktree with
`5b09bd80`, each identical. The two review worktrees were clean. The
five worktrees, the probes, notes, prompts, reports and patches of
sections 22 and 25 are deleted, and `../Redstone.jl-worktrees/` is
empty.

The bullet retires. Its handed-on items have homes: `probe_value`'s
documentation in `../roadmap_api_audit.md`, the `Ptr` producer's
`InternalInvariant` in `pending.md`'s unordered list, and the tuple's
slot on the bullet of the increment in which an address resolves to a
location. The increment is closed.
