# Notes: the root input's probe value

The record of the increment that makes `probe_value`'s chain mirror the
leaf walk. The item is the bullet "`probe_value`'s chain mirrors the leaf
walk" of `../../pending.md`'s work order. The prototype is the
implementation, so there is no brief. The docs commit is `1b0341e0`, with
D-501. Drafted on 2026-12-02 at `f3bf90fd`.

One high-tier agent prototyped in the scratch worktree
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value`, cut at
`3c347ebb`. Its patch is `probe_value_tip.patch` in this folder: 10 files,
426 lines added and 75 removed. The patch is the rebased one, taken
against `e2302de4`, the tip after the input mark's code commit `bde15d9b`.
The rebase met two conflicts, in `src/declare.jl` and
`design/code_map.md`, each side adding lines beside the other's, and the
coordinator resolved both by keeping both sides. The agent's two reports
are `prototype/report_1.md` and `prototype/report_2.md`, and its notes
`prototype/agents_notes.md`. It was stopped by accident before its third
report, with its last revision built and its mutants run. The coordinator
read that revision off the diff and the logs and reran the routed runners.
`probes/` holds the probe scripts, the mutants' harness and logs, and the
tails of the gate runs.

## 1. What is settled

The analysis measured the chain at `56eabf62` (`probes/p01_gaps`,
`p02_cures`, `p03_embed`). The user settled three things before the
prototype.

- **The mirror, not the item's arms.** The item proposed one arm per
  kind, for a `Number`, a static array, a `Tuple` and a `NamedTuple`, with
  a user's struct left at `P()`. The chain mirrors the leaf walk instead,
  and a walked type with no `P()` is built from its fields' probe values.
  Arms per kind cannot close the class of structs the model's author does
  not own, such as `Pair`, a range or `DateTime`, whose only remedy was
  type piracy. The mirror also removes the asymmetry between a
  `NamedTuple` and a struct with the same fields. A value the constructor
  admits is type-valid, and stage code is total over type-valid inputs
  (D-142).
- **Synthesis at the declared type, lifted by `_embed`.** An override or
  a `P()` written at `Float64` alone failed at the first `Dual`
  activation, with a `Dual` type in the message. `retype_value` cannot be
  the lift, since it fails on a pinned `Float64` leaf.
- **An explicit miss.** The `MethodError` sniffing and
  `_framework_synthesis` go. The ownership test read the top type alone,
  so a nested author's `MethodError` would read as a missing synthesis
  once the arms recurse.

D-501 carries all three with their rejected alternatives.

## 2. The readings round

The coordinator put the prototype's readings to the user on 2026-12-02.
The user ratified R1 to R7 as the prototype took them and ruled R8 as the
coordinator recommended.

- **R1. A struct, a `Tuple` and a `NamedTuple` consult `P()`, through the
  one fallback arm. A `Real` and a static array never do.** A `Real` is
  one leaf and takes `zero`. `hasmethod(SVector{2,Float64}, Tuple{})` is
  true and the call throws, so a static array that consulted `P()` would
  be blamed on its author (`probes/p04_hasmethod`).
- **R2. A miss is `MissingProbeValue` with reason `:refused` and a
  cause.** It covers a constructor that refuses its parts' values, a
  `Real` whose `zero` throws, and a static array that refuses its
  elements. The message names the face, the declared type, the inner
  type and the cause, and only the remedies that reach the inner type's
  kind.
- **R3. An author's `probe_value` method or `P()` that throws is framed
  as `UserCodeFraming`, naming the face and the method.** §13.2 frames
  every user-authored method the framework invokes. This reverses the
  pin on `Misprobed`, whose throw propagated raw. `UserCodeFraming`
  gains the payload fields `face` and `inner`. An interrupt passes
  unframed.
- **R4. A value of another type is a miss at any depth, reason
  `:wrong_type`.** The chain checks every value, the framework's own
  arms included. Without the check `_embed` rebuilt `Wrapped(0.5)` from a
  returned `0.5`, and the `InternalInvariant` fence of `_probe_input`
  took a user's mistake.
- **R5. `hasmethod(P, Tuple{})` decides that a type has a `P()`.** Known
  edge: a vararg outer constructor counts as one, and its throw is
  framed as the author's.
- **R6. The parts are assembled through `reconstruct`.** The probe value
  is then what a gather yields. Known limit: where an inner type's
  constructor refuses the leaves of its own override's value, the miss
  names the outer type. The gather would refuse the same value at run
  time.
- **R7. The `Bool` arm goes**, since `zero(Bool)` is `false`. **Mutant
  M29 is an accepted survivor**: removing the lift survives the four path
  tests, which write over the seeded cell, and dies in `test_build.jl`'s
  pin on the `Dual` type as M14.
- **R8. The miss leaves the chain as a private carrier, not as a
  faceless diagnostic.** The prototype threw a `MissingProbeValue` with
  no face and `cell_layout` rebuilt it. That cost two nullable fields, a
  faceless message arm and a test, for a state that never leaves
  `cell_layout`. The chain throws `ProbeValueMiss` and `cell_layout`
  builds the diagnostic with its face present.

Decided by the coordinator, and confirmed by the user with this record on
2026-12-02:

- **C1. Mutant M31 is killed, not named.** After R8 nothing tested an
  author's `P()` that itself calls `probe_value` on a type that misses,
  as in `Outer() = Outer(probe_value(Inner))`. Two fixtures pin it,
  through the `P()` catch and through a constructor's.
- **C2. The catch is local.** `_passes_chain` lets the carrier through
  the chain's three catches. `_passes_frame` is left alone, so a carrier
  escaping an author's declaration is still framed by
  `invoke_declaration`.
- **C3. The spec's example for the miss** is `engine.mixture`, typed
  `Ranged{Float64, 0.06, 0.09}`. The old example, `Ranged{Float64, -1, 1}`
  on `pilot.elevator_axis`, now builds from its field's zero.

## 3. The shape built

Line ranges are the patched tree's.

- `src/declare.jl` 932 to 999, the probe-values section.
  - `ProbeValueMiss <: Exception` (941), the private carrier, with
    `reason`, `inner`, `cause` and `observed`. `_passes_chain` (951).
  - The arms: `Real` by `zero` under `_refusing` (954), enum (955),
    static array element by element (957), and the fallback (961), which
    calls `P()` where `hasmethod(P, Tuple{})` and frames its throw, else
    builds from `fieldtypes(P)`.
  - `synthesize_probe_value` (975), the chain's one call of
    `probe_value`, at the root and at every part. It frames a raw throw
    and checks `value isa P`.
  - `_construct` (988), which is `reconstruct` over the parts' leaves,
    and `_refusing` (992), which turns a throw of `zero` or of a
    constructor into the carrier.
  - Gone: the `Bool` arm and `_framework_synthesis`.
  - `at_component`'s refill of a `UserCodeFraming` copies `face` and
    `inner` too.
- `src/build.jl`. `_embed`'s docstring (146 to 155). `cell_layout` (443
  to 465) synthesizes at `structure.root_types[i]`, turns a
  `ProbeValueMiss` into a collected `MissingProbeValue`, fills the face
  of a `UserCodeFraming` and throws it, and pushes
  `_embed(cell_type, value, T)`.
- `src/diagnostics.jl`. `MissingProbeValue` (824) carries `face`,
  `declared`, `reason`, `inner`, `cause` and `observed`, and its message
  (837) picks the clause and the remedies by the kind of `inner`.
  `UserCodeFraming` (1226) gains `face` and `inner` and a message arm for
  a probe value's method (1240).
- `test/fixtures.jl` 1666 to 1689: `Knob`, `KnobLag`, `knob_lag()` and
  `read_knob`, a root input typed `@NamedTuple{z::ComplexF64, gear::Gear}`.
- `test/test_build.jl`: the fixtures at 683 to 800 and three testsets at
  872 to 964, in place of the old one. `NOMINAL_PASSTHROUGH` loses
  `Misprobed`.
- `test/test_dataplane.jl` 91, `test/test_conditions.jl` 654,
  `test/test_trim.jl` 280: one testset each on the container root input.
- `test/test_diagnostics.jl`: four `MissingProbeValue` occurrences and
  two `UserCodeFraming` ones in the kinds list, and the rendering
  assertions.
- `design/code_map.md`: the entries of `build.jl`, `declare.jl` and
  `fixtures.jl`.

## 4. Measurements

- **The gate**, by `code_rules.md`'s command. Baseline, a `git archive`
  copy of `3c347ebb`: 11242 pass. The prototype after R8: 11307 pass,
  exit 0 (`probes/gate_r8.log`). The delta is +65: build +36,
  diagnostics +22, dataplane +3, conditions +2, trim +2.
- **After C1**, the routed runners alone, run by the coordinator
  (`probes/run_routed5.log`): 3417 pass, exit 0, with build at 484, six
  more than the gate's 478, and diagnostics at 1137.
- **After the rebase** onto `e2302de4`, in the scratch worktree: the gate
  at 11345 of 11345, exit 0 (`probes/gate_rebased.log`), which is the
  input mark's 11274 plus this increment's 71. The examples at 337 of 337
  (`probes/examples_rebased_tail.txt`).
- **The `Dual` sweep**, before the rebase: 147 covered, 63 skipped, 110 refused, against
  144, 63 and 111. `KnobLag` is new and covered. `BundleA` and
  `FrameReader` now build alone as roots and moved from refused to
  covered. `Misprobed` moved from passed-through to refused. The pinned
  skipped count is unchanged.
- **Unitful**, v1.29.0 in a temporary environment (`probes/p08_unitful`):
  a `Quantity`, an `SVector` of two and a `NamedTuple` of two build at
  `(Float64, ProbeDual)`, each `Dual` value of the walked type.
- **Every kind of the analysis**, at `(Float64, ProbeDual)`
  (`probes/p05_prototype`): all build but the ones that should not.
  `PartialKw` and `BuggyDefault` are framed, `Band` and `BandStruct` are
  `:refused`, `Wrapped` is `:wrong_type`.
- **The four paths** on the container root input (`probes/p06_paths`):
  `stage!` applies at the next frame, `get_input_face` reads the face
  and the leaf `in.z.re`, a wrong shape is refused `:unconvertible`, and
  trim converges to the analytic `re = 0.3`.

## 5. What the tests pin, by property

Mutants ran in one process, each by re-evaluating one edited definition
(`probes/p07_mutants.jl` and its lists). Every one below is red unless
said.

- **Each walked kind is valued from its parts and lifted to the walked
  type at `ProbeDual`** (§9.3). M01 `zero` to `one`, M02 last enum
  instance, M03 static arm back to `zero(P)`, M04 static arm skips the
  element's override, M12 `_construct` as `P(parts...)`, M14 no lift.
- **`P()` beats the fields' values, and an override beats both.** M06
  always the fields, M05 `P()` alone.
- **A default stated at `Float64` builds at the `Dual` activation.** M13
  synthesis at the cell type.
- **A miss names the face, the declared type, the inner type and the
  cause, and misses are collected.** M11 refusal thrown raw, M15 `inner`
  dropped, M16 `cause` dropped, M17 `observed` dropped.
- **A value of another type is a miss, at depth too.** M09 no type check.
- **An author's throw is framed with the face and the method, and an
  interrupt passes.** M07 `P()` unframed, M08 override unframed, M10
  interrupt framed, M18 face not filled, M19 `fn` dropped, M20 `inner`
  dropped.
- **The carrier passes every catch of the chain.** M30 the outer
  `synthesize_probe_value` frames it, M31 the `P()` catch frames it, M32
  `_refusing` rewraps it.
- **The rendering of each message arm** (`test_diagnostics.jl`). M21
  real clause, M22 static-array clause, M23 no cause line, M25
  `:wrong_type` as `:refused`, M26 `P()` spelled as `probe_value`, M27
  framing without the face. M24 is retired with the faceless arm.
- **The four paths on a container root input.** M28 the old chain is red
  on all three files. M29 no lift is green there, the accepted survivor
  of R7.
- **Not pinned** at the code commit: `at_component`'s copy of `face` and
  `inner`. The sentence that stood here, that no build path frames a
  probe value under a component frame, was false: a declaration that
  calls `probe_value` reaches it. The review's F4 pins it.

## 6. Bookkeeping

- The docs are landed: §9.3, §13.2, Appendix C's `MissingProbeValue` and
  `UserCodeFraming`, Appendix D's probe-value entry, D-501, and the
  annotations on D-051 and D-248.
- The patch carries the `code_map.md` entries.
- The code commit retires the `pending.md` bullet.
- `docs/src/glossary.md` is generated from Appendix D and is not tracked.

## 7. Out of scope

- A `SizedVector` port type throws a raw `TypeError` from the walk's
  `retype`. It is no port type, since it wraps a mutable array. Refusing
  it as `IllegalPortType` is a loose fix, not recorded in `pending.md`
  so far.
- A `linearize` tap inside a struct-typed root input is refused by
  design (D-276).
- `_probe_input`'s `InternalInvariant` fence stays, as a fence.

## 8. The cold review

- Run the gate on the Julia floor `Project.toml` declares, on the landed
  commit.
- Probe the chain with types the tests do not hold: a vararg
  constructor, a parametric struct whose `P()` exists at one parameter
  alone, a nested static array of structs, an enum with one instance.
- Check R6's limit by building the case, and say whether the miss it
  names misleads.
- Check every sentence of the two changed messages against each raiser.
- Revert each of C1's fixtures alone and show M31 and M32 go green.
- Sweep for a remaining reader of the old shape: a `MethodError` catch
  near a `probe_value` call, a citation of the `T()` fallback as the
  chain's end, `MissingProbeValue` built with two fields.
- Acceptable survivors: M29, for the reason of R7.

## 9. The review's record

One independent high-tier agent reviewed the increment cold on 2026-12-03,
in the scratch worktree `../Redstone.jl-worktrees/probe_value_review` at
`8ae278ee`. Its report is `review/report_1.md`. Its probes, mutant harness
and logs are in `../Redstone.jl-worktrees/probe_value_review_probes/`
until the scratch is cleared.

- **The gate**: 11355 of 11355, exit 0, on Julia 1.13.3, the floor. The
  battery is clean.
- **The rebase** lost nothing from either side.
- **The mutants**: the reviewer's own eighteen. M31 and M32 die, and each
  of C1's two fixtures kills exactly its own. Three survive as
  equivalents the reviewer accepts. M29 is accepted as R7 has it. Two
  survive as missing tests, F4 and F5 below.

The findings, with the coordinator's adjudication. The user was away and
had delegated, so each adjudication is the coordinator's and waits for
the user's review. Section 10 lists them as decisions.

- **F1, open.** A parametric type whose default is a `T()` on the
  `UnionAll` is not consulted: the fallback asks
  `hasmethod(P, Tuple{})` on the concrete type alone. For
  `struct RQ{T}` with `RQ() = RQ(1.0, 0.0, 0.0, 0.0)` and a normalizing
  constructor, the chain builds from four zeros and gets
  `RQ{Float64}(NaN, NaN, NaN, NaN)`, with no diagnostic. The old chain
  refused it. §9.3's own `RQuat` example names that default. Not fixed:
  it is a design call, see X1.
- **F2, fixed.** The `:wrong_type` message, §9.3 and Appendix C blamed a
  `probe_value` method, and the check also catches a `zero` or a `T()`
  that returns another type.
- **F3, fixed.** The lift calls the type's constructor at the `Dual`
  scalar, and a throw there left the build raw, with no face. The old
  chain reported that case as a miss.
- **F4, fixed.** A declaration that calls `probe_value` on a type whose
  `T()` throws gets a frame through `at_component`, whose message dropped
  the path and spoke of a root input. Section 5's sentence "No build path
  frames a probe value under a component frame" was false.
- **F5, fixed.** No test pinned R4 for the framework's own arms.
- **F6, fixed in the wording.** Under R6's limit, a miss on a `Tuple` or
  a `NamedTuple` named a `probe_value` method on it as the remedy, which
  is the piracy D-501 removed. What lies under it is open, see X2.
- **F7, fixed.** §14.6 still listed the old chain.
- **F8, fixed.** The frame of a throwing `T()` named no remedy, which a
  vararg constructor's author needs (R5's edge).
- **F9, fixed.** Three unclear comments.

## 10. Decisions taken in the user's absence, 2026-12-03

For the user's review. None is pushed.

- **A1. The docs corrections land before the fixes**, as their own
  commit: §9.3 names `zero` and `T()` beside the method for a value of
  another type, and says the lift's constructor is framed. Appendix C's
  `MissingProbeValue` entry and §14.6 follow, and two bullets of D-501
  are corrected in place. D-501 was a day old and unpushed, and both
  bullets misstated what the ratified R3 and R4 already rule.
- **A2. F3 is read as R3's own rule at a site the prototype missed**, not
  as a new ruling: the type's constructor is user code the build
  invokes, so its throw at the lift is `UserCodeFraming` with the face.
  The alternative, a miss on the cell type, was rejected because the
  remedies a miss names, a method or a `T()`, do not reach a constructor
  that refuses a `Dual`.
- **A3. F6 is fixed in the message alone.** A `Tuple` or a `NamedTuple`
  cannot refuse on its own, so its miss says that a part of it could not
  be rebuilt from its leaves and names no method on it.
- **A4. F8 adds a remedy to the frame of a throwing `T()`**: define
  `probe_value(::Type{X})`.

Left open, for the user to rule:

- **X1. F1, a `T()` defined on the `UnionAll`.** The coordinator
  recommends that the fallback also consult the wrapper's zero-argument
  method where the concrete type has none, and keep its value where it
  is of the declared type. `RQuat()` is how Julia authors spell that
  default, and §9.3 cites it. The other course is to say in §9.3 that
  `T()` means the concrete type's, which leaves the silent NaN for the
  idiom. Either changes D-501's first bullet or its reading, so neither
  was applied.
- **X2. A port type that cannot be rebuilt from its leaves is found
  late.** A struct with no positional constructor, such as one whose only
  constructor is `Q4() = new(1, 0, 0, 0)`, passes placement. It fails at
  the first gather, or now at the synthesis of a type that holds it. The
  walk's requirement of a positional constructor has no check of its
  own. This predates the increment and is wider than root inputs. It is
  not recorded in `pending.md` yet.
- **X3. A `SizedVector` port type**, as section 7 has it.

## 11. The fixes and the delta check, 2026-12-03

One fresh high-tier agent fixed F2 to F6, F8 and F9 in the scratch
worktree `../Redstone.jl-worktrees/probe_value`, at `42165be4`. Its report
is `review/fix_report_1.md`. The reviewer, resumed with its context,
verified the delta, and its report is `review/report_2.md`.

- **The fixer's gate**: 11387 of 11387, exit 0, which is 11355 plus 32,
  ten in `test_build.jl` and twenty-two in `test_diagnostics.jl`. The
  examples at 337 of 337. Its seven mutants, one per fix and a second
  for F4's wording, are red.
- **The delta check**: F2 to F9 closed. The reviewer's mutants on the
  fixed tree, MB and MC of its first report among them, are red.
- **F5's mutant behaves otherwise than the review said.** With the type
  check skipped for a `Real`, the build does not pass in silence. It
  stops at the `InternalInvariant` fence of `_probe_input`. The test
  pins the proper diagnostic either way.

Three new points from the delta check, adjudicated by the coordinator in
the user's absence:

- **N1, fixed.** The fixer told the lift's frame from a throwing `T()`'s
  by a non-empty `inputs` field, which carries the lifted value's
  spelling. A type whose `show` prints nothing then read as a `T()`
  frame, with a remedy that cannot work. Decision A5: the spelling a
  lift frame carries is never empty, and a fixture with an empty `show`
  pins it. The discriminator stays implicit, in the `inputs` field. A
  field of its own on `UserCodeFraming` was the alternative, rejected
  for one raiser's sake.
- **N2, accepted as it is.** Decision A6: where a constructor nested in
  the root input's type throws at the lift, the frame names the whole
  cell type and the descriptor's `function` reads its name, `SArray`
  for a static array. The cause line names the part.
- **N3, fixed in the docs.** Decision A7: §13.2 and Appendix C's
  `UserCodeFraming` entry name the lift's frame and the frame at a
  component's path with no face.

The landing of the fixes:

- N1's fix is the fixer's second report, `review/fix_report_2.md`. A value
  whose `show` prints nothing is spelled `<shows nothing>`. Its routed
  runs read build 512 and diagnostics 1163, and its mutant is red.
- The fix patch is `probe_value_fix.patch`, taken against `30d737e7`:
  8 files. It was rebased from `42165be4` over the input mark's fix
  commit `7d3dbbf0` with no conflict.
- On the rebased tree, in the scratch worktree: the gate at 11564 of
  11564, exit 0 (`probes/fix/gate_rebased.log`), and the examples at 337
  of 337.
- `probes/review/` holds the reviewer's probes and mutant results, and
  `probes/fix/` the fixer's mutant diffs.

What is left: the user's review of sections 9 to 11, the rulings on X1
to X3, the push, and the clearing of the scratch. The scratch is the
worktrees `probe_value` and `probe_value_review` under
`../Redstone.jl-worktrees/`, with `probe_value_probes/`,
`probe_value_review_probes/`, `probe_value_fix_probes/`,
`probe_value_notes.md`, `probe_value_record.md` and the two
`probe_value_report_*.md` beside them.

## 12. The user's reading and rulings, 2026-12-03

A second coordinator read the record, both review reports and the code
cold, probed the three open questions on master at `e54cb23e`, and put
its reading to the user. The commits through `bcc71b70` were on origin by
then.

- **A1 to A7 are ratified.** Two wordings go in with them, both in the
  lift's frame, which `_probe_value_frame` renders.
  - **On A6.** The sentence says the constructor of the cell type threw,
    which is false where a part's constructor threw. It says that
    rebuilding the type at the activation's scalar threw, which is true at
    every raiser.
  - **On A2.** The frame names no remedy. It names two: a constructor that
    takes any scalar, and `Pinned` on the entry.
- **X1 is ruled as the coordinator of section 10 recommended**, and D-503
  carries it. Where the declared type has no zero-argument method, the
  chain calls its unparameterized name's and keeps the value where it is
  of the declared type. Three facts of the probe shaped the rule
  (`../20261203_walk_refusals/probes/p01_open_questions`):
  - `@kwdef` on a parametric type defines the concrete type's method too,
    so the gap is the hand-written `RQuat() = …` alone;
  - `NamedTuple()` exists and returns the empty one, so a value of
    another type must fall through to the fields and be no miss;
  - a normalizing type with no default at all still takes a NaN, which
    the rule does not touch. The user accepted that. No check of the
    value's leaves is added, since a probe value never reaches a run, and
    §9.3 and D-503 now say what a projecting constructor does.
- **X2 and X3 leave this increment.** The probe found them wider than
  section 10 has them, and one gap: placement does not refuse every type
  the leaf walk cannot rebuild. The user settled a shape of three changes,
  which is its own increment, `../20261203_walk_refusals/`, with its
  record `notes_walk_refusals.md`. Its constructor check will refuse some
  of this increment's fixtures at placement, such as `Q4` inside a
  `Tuple`, so its prototype is cut after D-503's code lands.

What is left: D-503's code with the two wordings, built in the fresh
scratch worktree `../Redstone.jl-worktrees/probe_value_x1`, its delta
check, the user's diff-verification, the push, and the clearing of the
scratch, which that worktree and its probes join.

## 13. D-503's build and its readings, 2026-12-03

One high-tier agent built D-503 and the two wordings in the scratch
worktree `../Redstone.jl-worktrees/probe_value_x1`, cut at `5c7ae1ef`,
with its probes in `../Redstone.jl-worktrees/probe_value_x1_probes/`. Its
first revision passed the gate at 11599 of 11599 and the examples at 337
of 337, with twelve mutants red. It reported three readings, and the user
ruled each on the coordinator's recommendation.

- **V1. A vararg method is no `T()` to the chain, on both branches.** This
  amends R5, whose known edge counted a vararg outer constructor and
  framed its throw, and D-505 carries it. The builder had kept R5's rule
  for the unparameterized name and found that the promoting constructor
  `Vec3(xs::Real...) = Vec3(promote(xs...)...)` then recurses without
  end. `Vec3{Float64}` had built from its fields before D-503. The
  coordinator confirmed that a `try` inside a function does not catch the
  `StackOverflowError` on Julia 1.13.3, in three runs of three, and that
  one at top level does. The builder saw one process die on an illegal
  instruction. Master had the same overflow for a type that is not
  parametric, through the type's own branch. The chain now calls a
  zero-argument constructor only where the method the call reaches is
  not vararg. A method with keyword or optional arguments still counts.
- **V2. The frame of a throwing method on the unparameterized name takes
  no payload field.** The builder had added `called` to
  `UserCodeFraming`, so that the message could tell `RQuat()` from
  `RQuat{Float64}()`. One sentence true at both raisers replaces it. The
  ground is A5's: a field for one raiser is not worth it. The chain calls
  at most one of the two methods, the type's own first, and V1 makes the
  frame rare.
- **V3. The `:refused` miss stays as it is** where the unparameterized
  name's method returned another parameterization and the fields were
  then refused. Its remedies are correct, and a word on the method passed
  over needs a new payload.

D-503 reached origin before V1 was ruled, so D-505 is a new entry and
D-503 takes an annotation.

The builder revised under V1 and V2, and then moved the vararg rule's
citations to D-505. Its three reports are `d503/report_1.md` to
`report_3.md`, and `d503/probes/` holds its probes, its mutants' harness
and results, its notes and the tails of its runs.

- **The shape.** `src/declare.jl` gains `_states_default(callee)`, which
  is `hasmethod(callee, Tuple{})` and the method that call reaches not
  vararg, and `_call_default(callee, P)`, which frames a throw at `P`.
  The fallback arm calls the type's own method, else its unparameterized
  name's and keeps the value where it is a `P`, else builds from the
  fields. `src/diagnostics.jl` changes `_probe_value_frame` alone: the
  frame of a throwing zero-argument method names it by the name the two
  methods share, and the lift's frame says that rebuilding the type at
  the activation's scalar threw and names the two remedies.
  `src/build.jl` is untouched.
- **The patch** is `probe_value_d503.patch`, taken against `5c7ae1ef`: 5
  files, 215 lines added and 36 removed. It applied at `48bc1e42` with no
  conflict and landed as `8f757f2b`.
- **In the scratch worktree**, on the base `5c7ae1ef`: the gate at 11598
  of 11598, exit 0, the examples at 337 of 337, build at 555 from 528,
  and diagnostics at 1164 as before. The Dual sweep reads 156 covered, 63 skipped, 118 refused,
  from 155, 63 and 118: `Attitude` is new and covered.
- **On the real tree at the landed commit**, run by the coordinator: the
  full suite at 11602 of 11602, exit 0, the examples at 344 of 344, and
  the sweep at 158 covered, 63 skipped, 118 refused. The base had moved
  under the patch by other sessions' commits. `48bc1e42` adds two swept
  fixtures, and `e3008fe9` changed the examples' tests.
- **The mutants**, each over `test_build` and `test_diagnostics` whole,
  the control green (`d503/probes/mutants_results.txt`). Red: X01 the
  name's branch removed, X02 the name consulted first, X03 the name's
  value kept whatever its type, X04 the name's other type as a
  `:wrong_type` miss, X05 the name's throw falling to the fields, X07 the
  name's catch framing the carrier, Y3 the filter refusing keyword
  methods, Y4 the frame spelling `P()` again, Y5 the frame naming no
  remedy. Y1 and Y2 drop the filter on the name's branch and on the
  type's own, each in a process of its own, and each is red by the stack
  overflow, which a `@testset` does catch.
- **A round voided.** The builder's first pass under the rulings had a
  red control. Its fixture `Vec3{T}` left `T` unbounded, so the vararg
  method was more specific than the default constructor and the test's
  own `Vec3(0.0, 0.0, 0.0)` recursed. The fixture is `Vec3{T<:Real}`, and
  every figure above is from the pass after it.
- **Not built.** No word in the `:refused` miss on a method passed over
  (V3). The remedy "a zero-argument constructor `X()`" in
  `MissingProbeValue`'s message stays, though a vararg `X(xs...)` no
  longer serves as one.

What is left: the delta check by an independent agent, the user's
diff-verification, the push, and the clearing of the scratch, which is
section 11's list with the worktree `probe_value_x1` and
`probe_value_x1_probes/` added.

## 14. Parked, 2026-12-03

The session `signal-types` reported that the user had ruled a strict
probe chain there the same day, and asked that this arc stop where it
stood. The user confirmed the parking in this session. The ruling is that
session's to record, and at the parking it was in neither the spec nor
the log. As reported:

- the chain values a real, an enum, a static array, a `Tuple` and a
  `NamedTuple` itself, and a struct's owner states its value through a
  `probe_value` method;
- the `T()` arm goes whole, with the unparameterized name's method
  (D-503), the vararg rule (D-505) and the fallback to the fields' probe
  values;
- the store rebuilds a struct without calling its constructor, so the
  lift runs no user code, and its frame goes with the two wordings of
  section 12.

What the parking settles for this increment:

- **Nothing is reverted.** `8f757f2b` and the docs commits stay on
  master. The strict chain's increment deletes their lines in its own
  diff, and its log entry supersedes D-503 and D-505.
- **The delta check runs to its end.** It was already running when the
  message came. Its findings are recorded here, and no fixer is launched.
  A finding that is a hazard on master as it stands goes to the user.
- **The fixes and the user's diff-verification are deferred**, not
  cancelled, until the strict chain's prototype passes the gate. If that
  prototype meets a blocker, D-503 stays the standing design and both
  come due.
- **The scratch is cleared**, on the user's word, but for the delta
  check's worktree `../Redstone.jl-worktrees/probe_value_x1_review` and
  `probe_value_x1_review_probes/`, which go once its findings and probes
  are committed. Removed: the worktrees `probe_value`,
  `probe_value_review` and `probe_value_x1`, the folders
  `probe_value_probes/`, `probe_value_review_probes/`,
  `probe_value_fix_probes/` and `probe_value_x1_probes/`, and the files
  `probe_value_notes.md`, `probe_value_record.md` and the two
  `probe_value_report_*.md`. The uncommitted diffs of the two worktrees
  that had one were first compared with `probe_value_fix.patch` and
  `probe_value_d503.patch` and found equal. What was in the scratch alone
  was the runs' whole logs, the mutants' logs and copies of the tree.

The next increment, placement's refusals
(`../20261203_walk_refusals/`), was cut from `8f757f2b` before the
parking. Its session was told of the ruling by `signal-types` and
dropped its constructor check, which a store that calls no constructor
does not need.

## 15. The delta check, recorded and not acted on, 2026-12-03

One independent high-tier agent reviewed the four commits cold, in the
scratch worktree `../Redstone.jl-worktrees/probe_value_x1_review` at
`bdf17032`. It was running when the item was parked, so it ran to its
end. Its report is `d503/review/report_1.md`, and
`d503/review/probes/` holds its probes, its mutants' harness and
results, and its notes. Nothing below is fixed, by section 14.

The strict chain's record is
`../20261203_no_constructors/notes_no_constructors.md`. Its rulings N2
and N7 are the ones that stop this arc and say when its checks come due.

- **No defect against D-503 and D-505.** The fallback arm does what they
  rule in every branch and order the reviewer probed. Its routed run
  reads 3522 of 3522. Of its seventeen mutants the control is green,
  twelve are red, one is an equivalent it accepts, and two survive as F3
  and F4.
- **F1, a judgment call.** A default stated on a partial application of
  the name, as `UnitPair{N}()` for `UnitPair{N, T}`, is not consulted,
  and a normalizing constructor yields a NaN in silence. An alias's
  default is not consulted either. D-503 says "unparameterized name", so
  the code conforms, and neither §9.3 nor D-503 says that a partial
  application does not count. This is X1's class of failure, and the
  type took the same NaN before D-503.
- **F2, a judgment call, and the one finding that master is worse for.**
  A keyword splat on the name, `KVP(; kw...) = KVP(values(kw)...)`, is
  not vararg, so the chain calls `KVP()`, which recurses without end. The
  build stops with a frame that names `probe_value(::Type{KVP{Float64}})`,
  a method the author never wrote, in three runs of three. Before D-503
  that type built from its fields. A type that is not parametric already
  behaved so through its own branch. The idiom is rare. The coordinator
  read the reviewer's probe and its output, `r06_kwsplat`, and did not
  rerun it. It went to the user with the report.
- **F3 and F4, missing tests.** Nothing pins that the rule reads the
  method the call reaches, with a vararg method beside a plain `T()`.
  Nothing pins that a vararg method on the type itself goes on to the
  name's method. The mutants are B4 and B5.
- **F5 and F6, nits.** The lift frame's first remedy does not cure a
  constructor that takes any scalar and refuses the value. §9.3, §13.2,
  Appendix C and the code map still say "constructor" where the message
  now says "rebuilding".

Under the strict chain the `T()` arm and the lift's frame go, and F1 to
F6 go with them. If D-503 comes due by N7, F1 and F2 each need a ruling,
F3 and F4 a fixture each, and F6 the docs' wording.

