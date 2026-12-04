# Cold review notes: no constructors (6d9f7c47)

## M1, 2026-12-04: reading done (AGENTS, code_rules, increment/brief rules, D-507 + 8 annotations, spec passages, record 3/12/13/15-21)
- Gate launched in background on review worktree, julia 1.13.3 (floor 1.13), output no_constructors_review_probes/gate.out.
- Spec claims to test: "A probe_value method or a zero that returns a value of another type is the same error" (MissingProbeValue :wrong_type).
- Appendix C MissingProbeValue: face, declared, inner, reason (:no_method | :wrong_type), observed.

## M2: code map read; src diff of leaves/build/declare read
- FINDING candidate F1 (code): `_leaf_values` (src/leaves.jl:335-340) still opens any isbits value, while `_opaque` now makes an isbits function type one leaf. `_embed` (build.jl:156) zips leaf_types(P) with _leaf_values(v): at a Dual activation a port holding an isbits callable/closure beside a walked Float64 (tuple, NamedTuple, struct) breaks the build. Probe r01_function_in_container: Tuple{Gain,Float64} -> InternalInvariant at ProbeDual/LinearizeDual and at linearize(sim); Holder{Gain,Float64} -> raw TypeError "in new, expected Gain, got Float64"; NamedTuple -> MethodError convert. Parent builds all and linearizes (A = -1). Regression of this commit. Fix: `_leaf_values(value) = _opaque(typeof(value)) || !isbits(value) ? (value,) : ...` (or test `value isa Function`). Missing test.
- FINDING candidate F2 (code/docs, low): an `SArray` of non-isbits elements is one opaque leaf now (R1), but `resolve_leaf` (readers.jl:517) lets an index step enter it and `_kind_marker` (descriptor.jl:317) marks it `vector`. Probe r02: SVector{2,Symbol} port, leaf_types [SVector{2,Symbol}] (parent: [Symbol,Symbol]), `h[1]` -> :a, marker vector/symbol; Tuple{Symbol,Symbol} (also opaque) -> `h[1]` :not_indexable, marker opaque. §14.4 "A step never enters an opaque leaf". SVector{2,Matrix} (newly legal) same. Fix: index step and vector row need `!_opaque(in_hand)`; or spec states the exception.

## M3: probes r03-r08 done
- r03 chain: Complex, Rational, SVector{Complex}, Q2<:Number (Base zero->constructor), Bool, Complex{Bool} valued; NoZero framed "zero" at root and depth; ZeroElse :wrong_type with source "probe_value or zero"; Elem :wrong_type at depth; Boom framed probe_value at depth; empty Tuple/NamedTuple/SVector{0} -> :no_leaves before the chain; Tuple{Float64,Tuple{}} ok.
  - minor: an enum with no instance (hand-built primitive <: Enum with instances() = ()) is framed as "`probe_value(::Type{Empty})` threw" though no author method exists (framework's enum arm threw on `first(())`). Very low.
  - question: Tuple{Float64,Nothing} root input -> :no_method on `Nothing`, message says wrap `Nothing` in a struct of your own. Parent valued it (`Nothing()`). Singleton types have one value; could take `P.instance` with no constructor. Question for user, low.
- r04 rebuild: all ten structs read back ===, 0 B, inferred, at Float64 and LinearizeDual; build at 3 activations. Sound.
- r05 primitive: Char/B24/Ptr at top, in struct, tuple, NamedTuple, SVector, SVector of structs, nested tuple, Pinned: :primitive with right positions at port, pinned port and root; Bool/UInt8/enum/tuple pass; opaque Hidden holding a Char builds (handle at root). Char in s store runs (no leaf walk). Sound. Message "declares Char, which holds `Char`" at position "" slightly redundant.
- r06: Ptr{Float64} unpinned producer -> Pinned consumer: InternalInvariant from _walking_leaf (no leaves), pre-existing on parent. Not this commit. Hand on.
- r07 function types: closure of Float64/String/nothing, GainF<:Function, sin: opaque, marker opaque, build at 3 activations pinned; closure{Float64} unpinned at Dual -> ConformanceFailure with `_pin_hint` " — if this leaf participates in differentiation, remove its `Pinned`" though the entry is unpinned (pre-existing hint for handles; newly reached by isbits closures). GainS (not Function) walked as struct, marker struct. Root: handle_at_root. 
- r08 static arrays: SizedVector over SVector walked, names data[1] resolve; over MVector / SizedMatrix over Matrix opaque, :scalar_bound unpinned, pinned builds; HoldsMV opaque; FV3 names a,b,c resolve, marker struct; SVector/SMatrix of structs names [1].x / [1,1].x resolve; u tap in.a :unseedable, whole :vector_tap message right; walk clause names `a` and `[1].x`. Sound.

## M4 (context ~304k at coordinator's reading): r09, sweep, messages, docs
- r09 lift at default operating point: plain parametric struct, FieldVector, SArray of structs, tuple holding a struct, pinned plain, and discrete+continuous consumers (plain, FieldVector): all linearize with correct ẋ₀, A = -2, 0 Dual constructions. Parent: plain/SArray/tuple :unconvertible [checkpoint], FieldVector 3 Dual constructions. Sound.
- Sweep (src, ext): convert sites trace.jl:246/258 and dataplane.jl:391/392 are identity converts (same type) except a tampered trace (CheckpointMismatch); dataplane.jl:478 stage!, conditions.jl:481/522/545/766/806 are section 20 / C1; declare.jl:1033/1035 SArray/NamedTuple constructors are the framework's ruled methods; library.jl:902 V(ntuple) is library code (section 20); readers.jl:859 the framework's own selector type; linearize.jl:606 setindex on SArray only; zero(P) in Number arm is R6. No unrecorded site.
- Messages: MissingProbeValue both branches, zero frame (root and component), :primitive at port/pinned port/root: sentences match spec §9.3 example and Appendix C. Nits: ":primitive" at position "" reads "declares Char, which holds `Char`".
- FINDING F3 (docs): `linearize` docstring (exported, API page) src/linearize.jl:255-256 still says "A root input whose value does not convert to the seeded scalar is refused as `ConditionResolution`" for the default form: D-428's superseded refusal; code no longer refuses (r09). Fix: delete the sentence.
- FINDING F4 (docs/question): `probe_value` is in neither Appendix A (taught contracts) nor Appendix B nor docs/src/api.md, so it has no docstring under docstring_rules, while D-507 makes it the one method an author must write for every struct root input. Pre-existing gap made load-bearing by D-507. Question for user.
- Code map nit: leaves.jl entry "A static array's walk as any struct's do (D-507)" is missing a noun ("parameters").
- No file outside log/increments/reports cites D-428/D-503/D-505 as standing (pending.md bullet says "supersedes"). §9.3/§13.2/App C: no "constructor" of the lift.
- Remaining: gate verdict (running), examples, mutants, first build.

## M5: totals
- Gate (julia 1.13.3, gate flags, review worktree at 6d9f7c47): 11661 of 11661, 16m25s wall (gate.out). Dual sweep: 158 covered, 63 skipped, 118 refused.
- Examples: 344 of 344 (examples.out).
- F1 fix candidate verified: `_leaf_values(value) = isbits(value) && !_opaque(typeof(value)) ? ...` makes r01 build at 3 activations and linearize (r01_function_in_container.fixed.out); worktree restored.
- First build (r10_firstbuild.out), six alternating runs: commit mean 1.074 s, parent 1.067 s, +7 ms (+0.6%), within run spread (1.056-1.095).
- Mutants: rv_mutants.py (16 of section 18 + M17-M26 reviewer's), running in background, out rv_mutants.out. Plan: survivors of the CORE subset re-run on the full routed set (leaves -> all).

## M6: mutants (rv_mutants.out), diff hash equal before and after (empty diff)
- M1-M16 RED on routed subsets, as section 18 says.
- Reviewer's: M18, M19, M22, M23, M24, M25, M26 RED.
- SURVIVED on the subset: M17 (tap remedy reads any static array as SArray: a FieldVector whole u/y tap would advise index steps, which a FieldVector refuses), M20 (wrong_type source tests Real: a Complex `zero` returning another type would be told only "a probe_value method returned it"), M21 (a mutable callable <: Function made opaque instead of refused :mutable). Rerunning the three on the full suite (rv_mutants_full.out).
- Full suite (rv_mutants_full.out; label keeps the subset names, the run is the whole suite): M17, M20, M21 SURVIVE. Worktree diff empty after.

## M7: report sent. Findings F1 (code, _leaf_values vs opaque function type), F2 (linearize docstring), F3 (opaque SArray index step/marker), F4 (probe_value not in App A/B/api.md), F5 (_pin_hint on unpinned closure), F6 (empty enum framed as author method), F7 (singleton at depth), F8 (code map fragment), F9 (:primitive at "" wording). Handed on: Ptr InternalInvariant (pre-existing), tuple-slot positions not selectors (pre-existing).

## M8: delta check of d042debe (docs bec0aa3e), worktree detached at d042debe
- F1 sound: r01 delta builds at 3 activations, linearizes A=-1 (r01_function_in_container.delta.out). Sweep: the one value walk is `_leaf_values` (read by _embed, _drop_partials, retype_value; establish_defaults! state only); every type walk reads _atom/_opaque; _kind_marker's Function row precedes _struct_fields. Nothing missed. Fixer's X1 red.
- F2 sound: sentence deleted; r09 delta unchanged (lift sound).
- F3 sound: SVector{2,Symbol}, SVector{2,Matrix}, SMatrix{2,2,Symbol} -> :opaque_leaf on every index step, marker opaque; SVector{2,Pt} still indexes ([1], [2].y) and marker vector. X3a/X3b red.
- D1 (message, low): `_vector_tap_remedy` (src/diagnostics.jl ~2287, `d.declared <: SArray ?`) still tells a whole tap on an opaque SArray "write one tap per component, each with an index step", which C9 now refuses as :opaque_leaf (r02 delta y tap lines). Fix: `d.declared <: SArray && !_opaque(d.declared)`, falling to the struct/opaque branch.
- F5 sound: r11 delta: closure{Float64} and handle Field{Float64} at walking ports -> handle cures; Pinned{Float64} and Pinned NamedTuple receiving a Dual -> "remove its Pinned". X5 red.
- F8, F9 sound: code map sentence; Char at top "which is a primitive type" (r11). X9 red.
- M17/M20/M21 tests red under fixer's mutants.
- Routed subset (leaves build diagnostics readers descriptor linearize) on d042debe: see delta_routed.out tail; worktree diff empty.
