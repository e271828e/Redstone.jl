# Prototype report: the root-input synthesis chain (`probe_value`), worktree `/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value` at `3c347ebb`

The prototype is built, the gate is green, and nothing is committed. The deliverable is the uncommitted `git diff` in the worktree. No settled shape needed changing at the keyboard.

## 1. The shape built, per file (line ranges are in the worktree)

**`src/declare.jl` 932–987**, the probe-values section:
- **The arms.** The section holds the four arms of the leaf walk:
  - A `Real` takes `zero(P)` through `_refusing`.
  - An enum takes `first(instances(E))`.
  - A `StaticArray` is built element by element: `_construct(P, Any[synthesize_probe_value(eltype(P)) for _ in 1:length(P)])`.
  - Every other type goes through `function probe_value(::Type{P}) where {P}`. It calls `P()` if `hasmethod(P, Tuple{})`, and a throw from it is framed as `UserCodeFraming(fn = String(nameof(P)), inner = P)`. Otherwise it builds the value from `fieldtypes(P)` through `_construct`.
- **`synthesize_probe_value(P)`** is the chain's one call of `probe_value`, at the root and at every part. A raw throw from it is framed as `UserCodeFraming(fn = "probe_value", inner = P)`. A result that is not `isa P` raises `MissingProbeValue(reason = :wrong_type, inner = P, observed = typeof(value))`.
- **`_construct(P, parts)`** is `reconstruct(P, <leaves of the parts>, 0)`. It reuses the walk's own constructor expressions: a tuple literal, `P(parts)` for a `NamedTuple`, and `P(parts...)` otherwise.
- **`_refusing(call, P)`** turns a throw from `zero` or from a constructor into `MissingProbeValue(reason = :refused, inner = P, cause = err)`.
- Every catch rethrows first whatever `_passes_frame` lets through.
- **Removed:** the `Bool` arm, since `zero(Bool) === false`, and `_framework_synthesis`.

**`src/declare.jl` ~1070.** `at_component`'s refill of a `UserCodeFraming` now also copies `face` and `inner`. Without it, the two new fields would be dropped. No test reaches this line, because `cell_layout` runs under no component frame.

**`src/diagnostics.jl` 818–853, `MissingProbeValue`:**
- Fields: `face::Union{Nothing,Symbol} = nothing`, `declared = nothing`, `reason` (`:refused` or `:wrong_type`), `inner`, `cause::Union{Nothing,Exception} = nothing`, `observed = nothing`.
- The message is chosen by the kind of `inner`:
  - a `Real`: "takes `zero`, and `zero` threw", remedy a `probe_value` method only;
  - a `StaticArray`: "refused its elements' probe values", remedy a method only;
  - anything else: "refused its fields' probe values", remedy a method or `X()`.
- `:wrong_type` gets its own sentence. The cause is printed on a second line, as `UserCodeFraming` does. Without a face (the chain raised outside a build), the head reads "no probe value for `X`".

**`src/diagnostics.jl` 1229–1250, `UserCodeFraming`:**
- Gains `face::Union{Nothing,Symbol} = nothing` and `inner = nothing`.
- A message arm for when `inner` is set: "root input `in`: `probe_value(::Type{X})` threw while the build synthesized a probe value (§9.3, §13.2)". For a throwing `P()` it reads "`X()` threw".

**`src/build.jl`:**
- 146–155: the `_embed` docstring now says it also lifts root-input probe values.
- 443–465, in `cell_layout`:
  - It synthesizes at `declared = structure.root_types[i]` and pushes `(face, _embed(cell_type, value, T))`.
  - A `DiagnosticError{MissingProbeValue}` is rebuilt with `face` and `declared` and collected.
  - A `DiagnosticError{UserCodeFraming}` with `inner` set is rebuilt with `face` and thrown at once.
  - Anything else is rethrown.

**`test/fixtures.jl` 1666–1689.** A new section holds `const Knob = @NamedTuple{z::ComplexF64, gear::Gear}`, `KnobLag` (ẋ = g·re(z) − x, with g = 2 in gear `down`), `knob_lag()`, and `read_knob(model::Model{T})`. `read_knob` reads the face and the leaf `in.z.re` at the model's scalar. `KnobLag` takes no arguments and joins the `Dual` sweep as covered.

**`test/test_build.jl`:**
- Fixtures, 683–787:
  - `NoDefault` is kept; it now builds from its fields.
  - New `Positive`, whose constructor refuses 0. `Unsynthesized` now reads it.
  - `Synthesized`, `Misprobed` and `BrokenProbe` are unchanged.
  - New `Probed{P}`, a `UnionAll` reader of any type that the sweep never sees.
  - New `Metres{T} <: Number`, the stand-in for a quantity with units.
  - New `WithDefault`, `Overridden`, `Ranged{T}` (an override at `Float64` alone) and `Clamped{T}` (`Clamped{Float64}()`).
  - New `Above1 <: Real`, whose constructor refuses 0, with a `P()`.
  - New `PartialDefault` (a partial `@kwdef`), `Wrapped` (an override that returns a `Float64`) and `InterruptingProbe`.
  - New helper `probed_values(P)`.
- Three testsets replace the old one, 861–940.
- `NOMINAL_PASSTHROUGH = (:InterruptInside,)` at ~2204, with its comment.

**`test/test_dataplane.jl` 91–102, `test/test_conditions.jl` 653–664, `test/test_trim.jl` 280–294:** one testset each on the container root input.

**`test/test_diagnostics.jl`:**
- The occurrence list holds five `MissingProbeValue` occurrences, one per message arm plus the faceless one, and two `UserCodeFraming` probe-arm occurrences.
- Rendering assertions sit at ~1245–1274 and ~1335–1343.

**`design/code_map.md`:** the `src/build.jl` entry (`cell_layout`, `_embed`), the `src/declare.jl` entry (`probe_value`, `synthesize_probe_value`, `_refusing`, `_construct`), and the `test/fixtures.jl` entry (`KnobLag`, `knob_lag()`, `read_knob`).

## 2. Measurements

**The gate**, with the exact command from `code_rules.md`:
- Baseline: `git archive 3c347ebb` copied to `probe_value_probes/baseline_3c347ebb`, plus the Manifest. **11242 pass**, 17 min. `Dual` sweep: 144 covered, 63 skipped, 111 refused.
- Prototype: **11311 pass, exit 0**. `Dual` sweep: 147 covered, 63 skipped, 110 refused.
- Assertion delta **+69**: build +36, diagnostics +26, dataplane +3, conditions +2, trim +2. Every other file is unchanged.
- Sweep moves, from p09:
  - `KnobLag` is new and covered.
  - Two existing fixtures now build alone as roots and moved from refused to covered: `BundleA` (root input `@NamedTuple{a::Float64}`) and `FrameReader` (`Frame{Float64}`).
  - `Misprobed` moved from passed-through to refused.
  - The pinned skipped count of 63 is unchanged, so no pin was touched.

**Unitful (S6).** Unitful v1.29.0 resolved offline in a temporary environment that develops the worktree. All three types build at `(Float64, ProbeDual)`, and each `Dual` value has exactly the walked type:
- `Quantity{Float64,𝐋,m}`, with value `0.0 m`;
- `SVector{2,` of that quantity`}`;
- `@NamedTuple{d::m, v::m/s}`, with value `(d = 0.0 m, v = 0.0 m s⁻¹)`.

**p05, every kind you measured, built at `(Float64, ProbeDual)`:**
- These build, each with a `Dual` value of the walked type: `Tuple`, `NamedTuple`, `ComplexF64`, `SVector` of `Gear`, of a `NamedTuple`, of `WithDefault` and of `Overridden`, `Tuple{Float64,Overridden}`, a `NamedTuple` holding `Plain`, `Plain`, `Pair`, `UnitRange{Int}` (`0:0`), `Some`, `CartesianIndex{2}` (its own `P()` gives `(1,1)`), `DateTime` (`0000-12-31T00:00:00`), `Millisecond`, `Ranged{Float64}`, `Clamped{Float64}`, `KwPar{Float64}` and `Unit01`.
- `PartialKw` and `BuggyDefault` are now framed.
- `Band` is now a `:refused` miss on `Band`.
- `Wrapped` and `Tuple{Float64,Wrapped}` are now `:wrong_type`.
- `BandStruct`, nested or not, is now a `:refused` miss naming `BandStruct` and its `ArgumentError`.
- `SizedVector` still throws a raw `TypeError` inside the walk. That is out of scope (section 7).

**p06, the four paths on a `@NamedTuple{z::ComplexF64, gear::Gear}` root input:**
- `stage!` applies at the next frame.
- `get_input_face` reads the face and the leaf `in.z.re`.
- `stage!` of a wrong shape is refused `:unconvertible`, with the declared type as `related`.
- Trim converges to re = 0.3, which is analytic.
- `linearize` refuses a tap at `in.z.re` as `TapResolution`: a struct slot is no seed. That is existing behavior, out of scope.

## 3. Readings on the seams

**S1. Which types consult `P()`.**
- Reading: a walked type that is neither a `Real` nor a static array. That covers a struct, a `Tuple` and a `NamedTuple` through one arm. A `Real` takes `zero` alone, and a static array goes element by element.
- Rejected: letting a `Real` or a static array consult `P()` first.
- Probe: p04. `hasmethod(SVector{2,Float64}, Tuple{})` is true, and `P()` throws `DimensionMismatch`. A static array that consulted `P()` would therefore be framed as the author's failure. For a `Real`, the walk treats it as an atom, and `Unit01` (with a `P()`) still takes `zero` and gets `Unit01(0.0)`.
- Hunks that change under the alternative:
  - `declare.jl`: the `Real` arm, and the arm order.
  - `diagnostics.jl`: the `Real` clause of the `MissingProbeValue` message would also name `X()`.
  - `test_build.jl`: the `Above1` assertion.

**S2. What counts as a miss.**
- Reading: `MissingProbeValue :refused` with a cause covers a throw from `zero(P)` for a real, a throw from a constructor on its fields' or elements' values, and a `MethodError` because no constructor takes them. `:wrong_type` covers a synthesized value that is not `isa P` (S4). The message names the face, the declared type, the inner type and the cause, plus the remedies the inner type's arm consults.
- Rejected: one generic remedy text; or a `reason` per kind instead of reading the kind off `inner`.
- Probe: p05.
- Hunks under the alternative: the `MissingProbeValue` fields and message, and the rendering assertions.
- Known limit. A value an override produced is rebuilt from its leaves by the parent's `reconstruct`. If that inner constructor refuses its own leaves, the miss is blamed on the outer type. The runtime gather would refuse the same value in the same way.

**S3. An author's method that throws.**
- Reading: reuse `UserCodeFraming` and add `face` and `inner`. Its `fn` is `"probe_value"` for an override, or the type's name for `P()`. The throw is fail-fast, and `cell_layout` fills the face as `at_component` fills a path. `_passes_frame` lets `DiagnosticError`, `InternalInvariant` and `InterruptException` through unwrapped; `InterruptingProbe` pins the interrupt.
- Rejected:
  - a new kind;
  - `MissingProbeValue` with reason `:threw`, which would contradict §13.2's "every user-authored method is framed";
  - letting the throw propagate raw, as at HEAD.
- Probe: p05 covers `PartialKw`, `BuggyDefault`, `Throwing` and `SVector{2,Throwing}`.
- Hunks under the alternative: the `UserCodeFraming` fields and message, `cell_layout`'s `elseif` arm, `at_component`'s copy, both framing throws in `declare.jl`, the framing testset, and `NOMINAL_PASSTHROUGH`.
- Consequence: `Misprobed` is now refused, not passed through. Appendix C's `UserCodeFraming` entry gains two payload fields.

**S4. An override that returns another type.**
- Reading: `synthesize_probe_value` checks `value isa P` at every depth, with no exemption for the framework's own arms. A `zero` or a `P()` that returns another type is refused too. A violation is `MissingProbeValue :wrong_type`, collected, and the `InternalInvariant` fence in `_probe_input` stays unreachable.
- Rejected: checking at the top only. M09 shows the top-only failure: `_embed` quietly rebuilt `Wrapped(0.5)` from a returned `0.5`. A nested wrong type would also reach the parent's constructor as a confusing `:refused`.
- Probe: p05 (`Wrapped`, `Tuple{Float64,Wrapped}`).
- Hunks under the alternative: the `isa` line, the `:wrong_type` message arm, and the two `Wrapped` assertions.

**S5. How the chain tells that a type has a `P()`.**
- Reading: `hasmethod(P, Tuple{})`, read in the current world. A partial `@kwdef` has the method and throws, which is framed under S3.
- Edge cases, from p04:
  - `Tuple{Float64,Float64}`, every `NamedTuple` (`@NamedTuple{}` included), `ComplexF64`, `Pair`, `DateTime`, `Millisecond`, `Some` and `UnitRange` have no such method, so they are built from their parts.
  - `Tuple{}` has one, but a type with no leaves is refused before synthesis.
  - `CartesianIndex{2}()` gives `(1,1)`.
  - A vararg constructor counts as one, and its throw would be framed.
- World age: `hasmethod` reads the latest world while the call dispatches in the task's world. The two differ only if a method is defined while a build is running. The precompile workload's root input `disturbance` is a `Float64` and takes the `Real` arm, so nothing there depends on this.
- Rejected: `which(...).module` sniffing. The ruling removes it.

**S6. The quantity.**
- Reading: `Metres{T} <: Number`, a parametric local stand-in, so it walks as a `Unitful.Quantity` does. There is no new test dependency.
- Figure: section 2.

**S7, a new seam: how `_construct` applies the walk's constructor expressions.**
- Reading: call `reconstruct(P, leaves of the parts, 0)`, which reuses `_reconstruct_expr` as is.
- Rejected: writing the three expressions out a second time as values: `Tuple(parts)`, `P(Tuple(parts))`, `P(parts...)`.
- Probe: p05 and the gate.
- Cost: inner parts are rebuilt from their leaves by their constructors, as the runtime gather does. The S2 limit above follows from that.
- Hunks under the alternative: `_construct`'s body only.

**S8, a new seam: the `Bool` arm.**
- Reading: dropped, since `zero(Bool) === false` through the `Real` arm.
- Rejected: keeping a fifth arm. The ruling says four.
- Hunk under the alternative: one line in `declare.jl`.
- §9.3 and the glossary still list `Bool` separately (see the draft in section 5).

## 4. What the tests pin, by property, with each mutant and its result

Mutants ran in one process by re-evaluating the one edited top-level definition (`p07_mutants.jl`). B = `build_port_type_refusals`, D = `diagnostics_kind_set`, and PATHS = `dataplane_exchange`, `conditions_specialized_apply` and `test_trim`. The control M00 is green over B, D and PATHS.

**Each walked kind is valued from its parts, then lifted to the walked type at `ProbeDual`.** The oracle is `retype_value`, an independent mechanism.

| Mutant | Edit | Result |
|---|---|---|
| M01 | `zero` replaced by `one` | RED (fail 14, error 1) |
| M02 | last enum instance | RED (4) |
| M03 | static arm back to `zero(P)` | RED (1, error 2) |
| M04 | static arm skips the element's override and `P()` | RED (4, error 1) |
| M12 | `_construct` as `P(parts...)` | RED (error 1) |
| M14 | no `_embed` lift | RED (9) |

**`P()` beats the fields' values; an override beats both.**

| Mutant | Edit | Result |
|---|---|---|
| M06 | always use the fields (`false ||`) | RED (4, error 1) |
| M05 | `P()` alone, the HEAD chain (`true ||`) | RED (error 2) |

**A default stated at `Float64` alone builds at the `Dual` activation.**

| Mutant | Edit | Result |
|---|---|---|
| M13 | synthesize at `cell_type` | RED (2) |

**A miss names the face, the declared type, the inner type and the cause, and misses are collected.**

| Mutant | Edit | Result |
|---|---|---|
| M11 | refusal thrown raw | RED (error 1) |
| M15 | `inner` not carried | RED (3) |
| M16 | `cause` not carried | RED (2) |
| M17 | `observed` not carried | RED (1) |

**An override that returns another type is a miss, at depth too.**

| Mutant | Edit | Result |
|---|---|---|
| M09 | no `isa` check | RED (error 1) |

**An author's throw is framed with the face and the method; an interrupt passes.**

| Mutant | Edit | Result |
|---|---|---|
| M07 | `P()` not framed | RED (1) |
| M08 | override not framed | RED (error 1) |
| M10 | interrupt framed | RED (1) |
| M18 | face not filled | RED (3) |
| M19 | `fn` not carried | RED (1) |
| M20 | `inner` not carried | RED (1) |

**The rendering of each arm.** These ran after the rendering fix, against a green control.

| Mutant | Edit | Result |
|---|---|---|
| M21 | real clause rendered as the struct clause | RED |
| M22 | static-array clause rendered as the struct clause | RED |
| M23 | no cause line | RED |
| M24 | faceless head | RED |
| M25 | `wrong_type` rendered as `refused` | RED |
| M26 | `P()` spelled as `probe_value` | RED |
| M27 | framing without the face | RED |

**The four paths on a container root input:**
- `stage!` and `get_input_face`, including the `:unconvertible` refusal with `related === Knob`;
- a condition applied at a D8 model (enum leaf pinned, complex leaves embedded) and at `Float64` through `init!`;
- trim deciding `re` inside the input, then read back.

| Mutant | Edit | Result |
|---|---|---|
| M28 | the HEAD chain (`true ||`) | RED on all three files (error 3) |
| M29 | no lift | GREEN on PATHS |

M29 is the only survivor. It is named, not missing: the same edit, M14, dies in test_build's pin on the `Dual` type, and the path tests write over the seeded cell.

**Not pinned:** `at_component`'s copy of `face` and `inner`, because no build path frames a probe value under a component frame.

**Two runs were redone:**
- The first M04 form, `invoke(probe_value, Tuple{Type}, …)`, crashed Julia 1.13.3 with a segfault and was replaced.
- The first M21–M29 run sat on two of my own test bugs, which were fixed and run again:
  - The `SVector` type printed as `StaticArraysCore.SVector` under `Main`, so the assertion now interpolates the type.
  - `read_knob` was compiled at `Float64` for the D8 model, which tripped `InternalInvariant`. It now compiles at the model's scalar.

## 5. Proposed replacement for §9.3, spec lines 5723–5761 at `3c347ebb`

`[D-NNN][d-nnn]` stands for the new log entry. The two paragraphs that follow the "Ranged" paragraph ("Synthesis never meets an abstract type…" and "Physically silly values…") are kept unchanged and are reproduced at the end. Please confirm with the battery that `#g-leaf-walk` and `#g-activation` are first uses in §9.3.

---

Exactly one kind of terminal has no producer, the
[root inputs](#g-root-input). **The build synthesizes their values via
`probe_value(::Type)`, at each root input's declared type** ([D-051][d-051],
[D-NNN][d-nnn]). The declared type is the root-input type the structure step
fixed ([§8.2][s8-2]). The framework's methods mirror the
[leaf walk](#g-leaf-walk) (the recursion that lays a port type out as
scalar leaves) and cover four kinds of type:

- `Real`, with `zero(T)`, which is `false` for a `Bool`;
- enums, with their first instance;
- `StaticArray`, built element by element from its element type's
  `probe_value`;
- every other walked type, with its zero-argument constructor `T()` where one
  exists, and otherwise built from its fields' `probe_value`s.

The last arm treats a struct, a `Tuple` and a `NamedTuple` alike. It builds the
value with the constructor the walk uses to rebuild one from its leaves. That
is a tuple literal for a `Tuple`, `T(fields)` for a `NamedTuple` and
`T(fields...)` otherwise. So a `Tuple`, a `NamedTuple`, a `Complex`, a quantity
with units and a struct with no invariant need no method of their own.

`T()` is where well-behaved constrained types already put their valid default.
For `RQuat`, an illustrative unit-quaternion type, `RQuat()` is the identity
rotation. The `@kwdef` convention supplies such a default broadly. A real and
a static array never consult `T()`. A real is one leaf, valued by `zero`. A
static array's own zero-argument constructor builds an empty array, which no
fixed-size type accepts.

`probe_value` is overridable. **An author's method wins at any depth**
([D-NNN][d-nnn]). The chain reaches every part through `probe_value`, so a
method on an element type also serves the arrays and structs that hold it. A
type whose valid default the chain cannot reach declares its own method. That
method is also the [seam](#g-seam) a [walked](#g-walked) type uses to state a
constrained default. It is written at the declared type, so a method for
`Ranged{Float64}` alone serves every [activation](#g-activation). The build
lifts the synthesized value to each activation's scalar leaf by leaf, as it
lifts a `Float64` product ([§9.4][s9-4]). Code in the chain never meets a
`Dual`.

**A type the chain cannot value is the collected build error
`MissingProbeValue`** ([D-NNN][d-nnn]). The chain fails on a constructor that
refuses its fields' probe values, on a real whose `zero` throws, and on a
static array whose constructor refuses its elements'. A `probe_value` method
that returns a value of another type fails the same way. The diagnostic is
didactic. It names the [face](#g-face), its declared type and the type the
chain failed on, which may sit inside the declared one. It names the remedies
that reach that type and carries the refusal's own error as its cause. Take
the root input `engine.mixture`, the fuel-to-air ratio a cockpit lever sets,
typed as the illustrative clamped scalar `Ranged{Float64, 0.06, 0.09}`. Its
constructor refuses the field value `0.0`, and the build reports "root input
`engine.mixture` declares `Ranged{Float64, 0.06, 0.09}`, and the build
synthesizes no probe value for it: the constructor of
`Ranged{Float64, 0.06, 0.09}` refused its fields' probe values — define
`probe_value(::Type{Ranged{Float64, 0.06, 0.09}})` or a zero-argument
constructor `Ranged{Float64, 0.06, 0.09}()`". For a real or a static array the
message names the method alone.

**A `probe_value` method or a `T()` that throws is framed as
`UserCodeFraming`** ([§13.2][s13-2], [D-NNN][d-nnn]). Either is user code, so
its throw is the author's bug, not a missing value. The frame names the face
and the method, and it is fail-fast. A partial `@kwdef`, whose `T()` exists
and throws for want of a keyword, reports here.

Synthesis never meets an abstract type. Root inputs are concrete by the
tight-bound rule, and the root-input type is the consuming entry evaluated at
`Float64` ([§8.2][s8-2]). [Abstract entries](#g-abstract-entry) occur only on
component-fed inputs, which the probe sources from upstream products, and on a
root input's abstract co-consumers ([D-236][d-236]). Those read the value
synthesized for the one concrete declaration.

Physically silly values are acceptable by construction. The probe checks
types, and return types that depend on input *values* are type instabilities,
banned by the [branch-shape rule](#g-branch-shape-rule) (a stage returns one `NamedTuple` shape on every
branch) ([§8.3][s8-3]). The [§4.3][s4-3] write-side granularity rule keeps root inputs
predominantly scalar, so the surface is small.

---

Notes on the draft:
- The quoted message is verbatim from the prototype, minus its " (§9.3)" tail and cause line, as the old quote also left them out.
- The old example, `Ranged{Float64,-1,1}` holding a `Float64`, would now build from its field `0.0`. It is replaced by a range that excludes zero.

## 6. Bookkeeping the coordinator still owes

- **Log.** A new entry amending D-051, whose Position still says "`zero(T)`/`false`/first enum instance/`T()` fallback chain … missing-method error names face + type". It should carry:
  - the mirror and the lift;
  - the explicit miss and its two reasons;
  - the framing of an author's throw (S3) and the type check (S4);
  - the rejected alternatives: the item's `Number`/`Tuple`/`NamedTuple` arms, `MethodError` sniffing, synthesis at the cell type, and `retype_value` as the lift.
- **Spec:**
  - §9.3, as drafted above;
  - Appendix C's `MissingProbeValue` entry (~line 16173): payload is now face, declared type, reason `:refused` or `:wrong_type`, the type it failed on, and the cause or the observed type;
  - Appendix C's `UserCodeFraming` entry (~16267): add the root input face and the type the method was called at, for a probe value's method;
  - the glossary entry `g-probe-value` (~17374–17380), which still says "`zero(T)` for a number or a static array, `false`, the first enum value or `T()`".
- **`docs/src/glossary.md`:** the same glossary line.
- **`pending.md`:** retire the bullet "`probe_value`'s chain misses types with no invariant of their own".
- **The `code_map.md` edits** are in the diff. Its `src/declare.jl` Spec line already lacked §13.2 before this change; I left it.

## 7. Left out of scope, and why

- `SizedVector{3,Float64,Vector{Float64}}` still throws a raw `TypeError` inside the walk's `retype` (p01). This is not the synthesis chain.
- A `linearize` tap inside a struct-typed root input is refused by design (D-276).
- `_probe_input`'s `InternalInvariant` fence is left in place, as a fence.
- `at_component`'s new copy of `face` and `inner` has no test, because it is unreachable today.

## 8. Files written

- Notes: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value_notes.md`
- Probes and outputs, all in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value_probes/`:
  - `p04_hasmethod.jl`, `p04_hasmethod.out`
  - `p05_prototype.jl`, `p05_prototype.out`
  - `p06_paths.jl`, `p06_paths.out`
  - `p07_mutants.jl` (the harness), with `p07_list.jl`, `p07b_list.jl`, `p07c_list.jl`, `p07d_list.jl`
  - `p07_mutants.log`, `p07b_mutants.log`, `p07c_mutants.log`, `p07d_mutants.log`
  - `p08_unitful.jl`, `p08_unitful.out`, and the environment `unitful_env/`
  - `p09_sweep_moves.jl`, `p09_sweep_moves.out`
- Run logs, in the same folder: `run_build1.log`, `run_routed1.log` (one failure, since fixed), `run_routed2.log`, `gate_baseline.log`, `gate_prototype.log`.
- Baseline copy: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value_probes/baseline_3c347ebb/`, a `git archive` export. It can be deleted.

Nothing was run, staged or edited in the real tree. No commit was made.

