# probe_value prototype notes

## 2026-12-02 milestone 1: the chain built

- declare.jl: four arms (Real -> zero via `_refusing`; Enum -> first instance;
  StaticArray -> element-wise through `_construct`; any other -> `P()` framed when
  `hasmethod(P, Tuple{})`, else fields through `_construct`). `_construct` calls
  `reconstruct(P, leaves of parts, 0)`, the walk's own constructor expressions.
  `synthesize_probe_value(P)` is the one call of `probe_value` (root and parts):
  raw throw -> UserCodeFraming(fn = "probe_value", inner = P); value not isa P ->
  MissingProbeValue(:wrong_type). `_refusing` turns a throw of zero/constructor
  into MissingProbeValue(:refused, inner, cause). Bool arm dropped (zero(Bool)).
  `_framework_synthesis` gone.
- diagnostics.jl: MissingProbeValue gains face (nothing until filled), declared,
  reason, inner, cause, observed; message per inner kind. UserCodeFraming gains
  face and inner, with a message arm.
- build.jl cell_layout: synthesize at structure.root_types[i], fill face, collect
  the miss, rethrow the framing fail-fast with face; lift with `_embed`.
- p04 (hasmethod): Tuple{} and SVector have a P() (SVector's throws
  DimensionMismatch), so static arrays must not consult P(); NamedTuple, Tuple of
  width >0, Complex, Pair, DateTime have none; CartesianIndex{2}() = (1,1).
- p05: every p01/p02 kind builds at (Float64, ProbeDual) with the Dual type the
  walked one; misses and framings render as designed.

## milestone 2: tests written, build file green

- test_build.jl: fixtures replaced (NoDefault now builds, Unsynthesized reads
  Positive, whose constructor refuses 0.0); Probed{P} parametric reader; three
  testsets (kinds + lift, misses, framings). NOMINAL_PASSTHROUGH = (:InterruptInside,).
- fixtures.jl: KnobLag, Knob, knob_lag(), read_knob. Path tests in test_dataplane
  (stage!/get_input_face), test_conditions (D8 apply! and Float64 init!), test_trim.
- test_diagnostics.jl: occurrences and rendering for MissingProbeValue's arms and
  UserCodeFraming's probe arm.
- `build` alone: 478 pass; Dual sweep 146 covered, 63 skipped, 110 refused.
- p08: Unitful v1.29.0 Quantity in m, SVector of it, NamedTuple of two quantities
  all build at (Float64, ProbeDual), Dual value typed as the walked type.
- Baseline gate copy: probe_value_probes/baseline_3c347ebb (git archive), log
  gate_baseline.log. Mutant harness p07_mutants.jl + p07_list.jl.

## milestone 3: mutants

- p07 (M01-M03), p07b (M04-M29), p07c (control + message + path mutants after the
  SVector printing and D8 reader fixes), p07d (M28 redone). M04's first form,
  `invoke(probe_value, Tuple{Type}, ...)`, segfaulted Julia 1.13.3; replaced.
- Labels: M05 (`true ||`) is the HEAD chain (P() alone); M06 (`false ||`) ignores P().
- M29 (no lift) survives the path tests; M14, the same edit, dies in test_build's
  kinds loop (Dual typeof pin). Survivor named, not a missing test.
- Fixes found by the routed run: `read_knob` compiles at the model's scalar;
  the static-array rendering assertion interpolates the type (StaticArraysCore.
  prefix under Main printing).

## milestone 4: review fixes, gate launched, §9.3 draft in the report

- build.jl `_embed` docstring rewrapped; declare.jl `at_component` carries the
  framing's `face` and `inner` when it refills a path (no test reaches it:
  cell_layout runs under no component frame).
- Spec places the coordinator owes beyond §9.3: Appendix C entries for
  MissingProbeValue (line 16173) and UserCodeFraming (16267), the glossary entry
  g-probe-value (17374-17380) and docs/src/glossary.md, D-051's Position, a new
  log entry. §8.2's opaque-leaf paragraph (3155-3160) stays true.
- Gate on the prototype launched: probe_value_probes/gate_prototype.log.

## milestone 5: gates

- Baseline gate (git archive of 3c347ebb, probe_value_probes/gate_baseline.log):
  11242 pass, Dual sweep 144 covered / 63 skipped / 111 refused.
- Prototype gate (gate_prototype.log): 11311 pass, exit 0; +69 (build +36,
  dataplane +3, conditions +2, trim +2, diagnostics +26). Dual sweep 147 / 63 / 110.
- p09: the sweep's moves are KnobLag (new) and two existing fixtures that now
  build alone as roots, BundleA (@NamedTuple{a::Float64}) and FrameReader
  (Frame{Float64}); Misprobed moved from passed-through to refused.
- Report handed back; nothing open beyond the bookkeeping it lists.

## R8 revision (coordinator ruling): the miss as a private carrier

- declare.jl: `ProbeValueMiss <: Exception` (reason, inner, cause, observed) and
  `_passes_chain(err) = err isa ProbeValueMiss || _passes_frame(err)`, used by the
  chain's three catches. Local rather than in `_passes_frame`, so a carrier
  escaping an author's declaration is still framed by `invoke_declaration`.
- build.jl: `cell_layout` catches `ProbeValueMiss` and builds `MissingProbeValue`.
- diagnostics.jl: `face::Symbol`, `declared::Any`, no defaults; faceless arm gone.
- test_diagnostics.jl: faceless occurrence and assertion removed.
- code_map.md: build.jl and declare.jl entries name the carrier.
- Running: p07e mutants, run_routed3.log; gate after.
- R8 results: p07e: M00 green; M09, M11, M15, M16, M17, M30 red; M31 (P() catch
  frames the carrier) green, a named survivor. M24 retired with the faceless arm.
  Routed 3411 pass. Gate (gate_r8.log) 11307 pass, exit 0, -4 vs 11311, all in
  diagnostics (1141 -> 1137). Dual sweep 147/63/110.
