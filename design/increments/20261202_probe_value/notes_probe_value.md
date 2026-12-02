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
- **Not pinned**: `at_component`'s copy of `face` and `inner`. No build
  path frames a probe value under a component frame.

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
