Cold review of the probe-value increment (1b0341e0 docs, bd093a1a record, 0c21ac35 code). Worktree at 8ae278ee, left clean. No commits.

## 1. Gate and battery

- **Gate:** the exact `code_rules.md` command on Julia 1.13.3, which is the floor in `Project.toml`.
  - Result: **11355 of 11355 pass, exit 0**, 1265 s wall clock. The `Redstone` testset reports 16m22s.
  - The Dual sweep prints 152 covered, 63 skipped, 114 refused.
  - Log: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value_review_probes/gate.log`
- **Battery**, run from `design/`, all OK:
  - `linkify.jl` is a no-op (`git status` clean afterwards).
  - `check_refs`, `check_rows`, `check_glossary --strict` and `check_bold` all pass.

## 2. Findings, most severe first

**F1. Defect, a judgment call on severity. A parametric constrained type whose default is a `T()` on the UnionAll now gets a silent NaN probe value. The spec's own `RQuat` example names that default.**
- Where: `src/declare.jl`, the struct arm. It asks `hasmethod(P, Tuple{})` on the concrete `P` only.
- Input: `struct RQ{T}`, four fields, a normalizing inner constructor (`q / norm(q)`), and `RQ() = RQ(1.0, 0.0, 0.0, 0.0)`. Root input declared `RQ{Float64}`.
- Result: `RQ{Float64}()` has no method, so `RQ()` is never consulted. The chain builds from four zeros, and the normalizing constructor admits them as `RQ{Float64}(NaN, NaN, NaN, NaN)`. The NaN is lifted to `Dual(NaN)` at `ProbeDual`, with no diagnostic. Under the old chain this was a `MissingProbeValue` asking for a method.
- Why it matters:
  - §9.3 says "`T()` is where well-behaved constrained types already put their valid default. For `RQuat` … `RQuat()` is the identity rotation".
  - `companions/migration_outline.md` parametrizes the quaternion family over `T`, where Julia's idiom puts `RQuat()` on the UnionAll.
  - D-501's rationale says a constructor with an invariant "refuses the parts' values". A normalizing constructor enforces it by projecting instead, so the miss never fires.
  - §9.3's "Physically silly values are acceptable" covers the value. It does not cover silently skipping the author's stated default.
- Smallest fix, either of:
  - In the struct arm, when `P` is parametric and `hasmethod(P.name.wrapper, Tuple{})`, call it and keep the result if it `isa P`. The throw is framed as today.
  - Or say in §9.3 that `T()` means the concrete type (`RQuat{Float64}()`), and change the `RQuat` example to match.

**F2. Defect. The `:wrong_type` sentence is false at two of its three raisers.**
- Where: `src/diagnostics.jl` `message(::MissingProbeValue)`. Spec §9.3 and Appendix C say the same thing.
- The message, the Appendix C entry ("the type of the value a `probe_value` method returned") and §9.3 all attribute `:wrong_type` to "a `probe_value` method". But `synthesize_probe_value` checks the value of every arm, which is R4's own statement.
- Input 1: `struct Fixed <: Real; v::Float64; end` with `Base.zero(::Type{Fixed}) = 0.0`. The message reads: "the value synthesized for `Fixed` is a `Float64` — a `probe_value` method returns a value of the type it is called at". No such method exists.
- Input 2: `OtherP{Float64}() = OtherP{Int}(1)`. The message is the same, but the culprit is `P()`.
- Fix: phrase the sentence by the arm. Either add a field naming the source (`zero`, `T()`, or the method), or write neutral text such as "the synthesis of `X` returned a `Y`; `zero`, `X()` or a `probe_value` method must return an `X`". Update Appendix C and §9.3 to match.

**F3. Defect. The lift's constructor throw at a `Dual` escapes raw, with no face and no frame.**
- Where: `src/build.jl` cell_layout, `push!(root_inputs, (face, _embed(cell_type, value, T)))`.
- Input: `struct FloatOnly{T}` whose inner constructor throws unless `T === Float64`, as a root input at `(Float64, ProbeDual)`. The build throws a bare `ArgumentError` from `reconstruct` inside `_embed`, with no face, type or path.
- The old chain reported this case as `MissingProbeValue`, so the new code is worse here.
- Why it matters:
  - §13.2 frames "every user-authored method the build invokes", and the walked type's constructor is one.
  - §9.3 says "neither ever meets a `Dual`", which holds for `T()` and the method but not for the positional constructor the lift calls.
  - The `Dual` sweep frames the same refusal elsewhere, through `dual_refusal(::UserCodeFraming)`.
  - The lift now reconstructs on every walked root input at every `Dual` activation, so this path is common.
  - Stage products' `_embed_ports` is also outside a frame. That is pre-existing, but there it rarely reconstructs.
- Fix: wrap the lift in the same frame, `UserCodeFraming(fn = nameof(cell_type), face, inner = cell_type, cause)`, or report it as a miss on `cell_type`. Add a test.

**F4. Defect, minor. A probe frame reached through `at_component` drops the path and names the wrong code. The record says no such path exists.**
- Input: a declaration calls the chain, `x_init(::CallsChain) = (x = probe_value(BadDefault).a,)`, where `BadDefault() = error(...)`. The component sits at `inner/c`.
- Result: `UserCodeFraming` with `path = "inner/c"`, `face = nothing`, `inner = BadDefault`.
- The message reads "`BadDefault()` threw while the build synthesized a probe value (§9.3, §13.2)". The path is missing because the `inner !== nothing` head ignores `d.path`. The sentence is false: `x_init` called the chain, not the root-input synthesis.
- Cause: the struct arm's framed `DiagnosticError` passes `invoke_declaration` unframed. C2 kept `_passes_frame` so that a *miss* is framed there, but a frame from the chain is not.
- The record's §5 says "No build path frames a probe value under a component frame". That is false, and my mutant MC (dropping the copy of `face` and `inner`) survives.
- Fix, either of:
  - In the message, when `d.path` is non-empty and `d.face === nothing`, prefix `_at_path(d.path)` and say "while `fn` called the probe-value chain".
  - Or reframe in `invoke_declaration`.
- Add a test either way.

**F5. Missing test. R4's "the framework's own arms included" is unpinned.**
- Mutant MB exempts `P <: Real` from the type check, and it survives build and diagnostics.
- Under MB, `Fixed` gets a silent `Fixed(0.0)` rebuilt by `_embed` from the `Float64`, which is exactly what R4 says the check prevents.
- Add a `Fixed`-style fixture asserting `:wrong_type` once F2's wording is settled.

**F6. Judgment call. R6 confirmed, and for a `Tuple` the remedy it names is piracy.**
- Input: `struct Q4` with only `Q4() = new(1,0,0,0)` and `probe_value(::Type{Q4}) = Q4()`.
  - `Q4` alone builds.
  - `HoldsQ4`, `Tuple{Q4,Float64}` and `SVector{2,Q4}` each give a miss with `inner` set to the outer type. The cause is `MethodError: no method matching Q4(::Float64, ::Float64, ::Float64, ::Float64)`.
- For the Tuple, the message says "define `probe_value(::Type{Tuple{Q4, Float64}})` or a zero-argument constructor `Tuple{Q4, Float64}()`". That is the piracy D-501 set out to remove.
- In practice the Tuple/NamedTuple clause is reachable only through R6, because their own construction cannot refuse.
- It does mislead in the sentence, though the cause line names the real culprit.
- Such a type cannot be rebuilt from its leaves, so the runtime gather would fail on it too. The real remedy is a positional constructor on `Q4`, which no clause names.
- Fix, either of:
  - When a nested refusal's cause is a `MethodError` whose function is a part's type, name that part.
  - Or, for a `Tuple`/`NamedTuple` inner, replace the remedy with "a part of it cannot be rebuilt from its leaves".

**F7. Nit. A stale enumeration of the old chain in §14.6.**
- `design/spec.md` line 14171: "The `probe_value` synthesis (zero, false, the first enum value or `T()`)".
- It omits "or else its fields' values", which Appendix D now carries. Align it.

**F8. Nit. The vararg constructor (R5) is framed with no remedy.**
- `VA(xs::Float64...) = VA(sum(xs), 1.0)` gives "root input `in`: `VA()` threw while the build synthesized a probe value", with an `ArgumentError` about empty reduction.
- The author never wrote a zero-argument default, and no frame message points to `probe_value`.
- A trailing "— or define `probe_value(::Type{VA})`" on the `T()`-frame arm would help. This matches R5's own known edge.

**F9. Nits in comments and docs.**
- `declare.jl`: "a static array's own `P()` is the empty array, and throws" is muddled. It throws for every size but zero.
- `code_map.md`: "`_construct` builds a value from its parts' with leaves.jl's `reconstruct`" is garbled.
- `test_trim.jl`: "the baseline's gear `up` would give 0.6" is unclear about what would be 0.6.

## 3. What held

- **Static arrays:**
  - Nested `SVector{2,SVector{2,NoDef}}` and `SMatrix{2,2,WD,4}` (each element's `P()` honored).
  - `FieldVector`, both plain and parametric. The parametric one lifts to `PtP{Dual}`.
  - A `FieldVector` with an invariant: its `P()` is ignored and the miss names `probe_value` alone, as §9.3 rules.
  - `MVector` is refused as `:mutable`.
  - `SizedVector` gives a raw `TypeError` from `retype`. That is pre-existing and listed in the record's §7.
- **Enums:** an enum with one instance, alone and inside an `SVector`.
- **Reals:**
  - A `Real` with no `zero` method gets Base's `convert(T, 0)` and builds.
  - A `Real` whose `zero` throws a `DomainError`, at the top and inside a Tuple, gives a miss on that type with the Real clause.
  - `Bool`, `Rational{Int}` and `Complex{Int}`.
- **Containers:** a tuple of tuples with mixed leaves (`Float64`, `Int`, enum, `Float32`), lifted only where the walk retypes, and a NamedTuple holding a tuple.
- **Parametric types:**
  - `PZ{Float64}` with `PZ{Float32}()` only: a miss naming `PZ{Float64}()`, which is accurate.
  - `PZ{Float32}` uses its `P()`.
- **Overrides:**
  - An override on an abstract supertype, both a struct and an abstract `Real`, at the top and inside an `SVector`.
  - An override at depth inside a NamedTuple, lifted correctly.
  - An override on `AbstractVector{Gear}` loses silently to the StaticArray arm. That is ordinary Julia specificity and not a defect.
- **Pinning and tiers:**
  - A `Pinned{Ranged2}` root input keeps the `Float64` cell at `LinearizeDual` and `ProbeDual`.
  - A walked `Ranged2` with an override built at `Float64` lifts at `LinearizeDual`.
  - One continuous plus one discrete consumer: the cell is pinned to the declared type. Two continuous consumers: lifted.
  - A continuous `NoFeedthrough` root input: `root_types` holds `Float64`.
  - A discrete `Pinned` entry is refused upstream as `DeclarationOnWrongTier`.
- **Other kinds:**
  - A constructor that mutates a global and allocates: called three times (synthesis per activation plus one lift), no harm.
  - A struct with an abstract `Real` field is refused as `:handle_at_root`.
  - A transforming constructor (`Deg`) has its value remapped silently. The gather does the same, and the type is already broken for the framework.
- **Sweep:**
  - No `_framework_synthesis`, no `MethodError` sniffing, no `Bool` arm and no two-field `MissingProbeValue` remain in `src`, `test`, `examples`, `docs`, `README` or the live design docs.
  - The tutorial and companions give no guidance that is now wrong. Only F7 is stale.
- **Rebase:**
  - The pre- and post-rebase patches differ only in context lines and the `code_map` neighbour `D-500`.
  - The commit equals the post-rebase patch.
  - `git diff bde15d9b 0c21ac35 -- src/declare.jl design/code_map.md` equals the commit's own diff.
  - `bundle_read_reason`, `withheld_faces`, `feedthrough_faces` and `invoke_probed`'s withheld catch are intact. Nothing was lost.
- **Cursor commits** (`8056fec4`, `be9acc18`): they touch only `compile`'s half of `build.jl` and the executor. I found no interaction, and the gate is green over all of them.
- **Spec and code agreement:**
  - D-501's bullets match the code, except the overreach in F2 and the lift in F3.
  - Appendix C's fields match the structs: `MissingProbeValue` has face, declared, reason, inner, cause and observed; `UserCodeFraming` has face and inner.
  - The quoted spec message matches the rendered text, apart from the trailing "(§9.3)" and the cause line.

## 4. Mutants

Each ran in a scratch copy of the tree outside the worktree, under the gate's flags, through `test/runtests.jl <files>`.

| Mutant | Edit | Runner files | Result |
|---|---|---|---|
| control | none | build diagnostics | green, 1639 |
| M31 | struct arm's `P()` catch uses `_passes_frame` | build diagnostics | red (1 fail, 1 error) |
| M32 | `_refusing` uses `_passes_frame` | build diagnostics | red (1 fail) |
| M31 without `HoldsPositive` | as M31, fixture dropped | build diagnostics | green |
| M32 without `HoldsPositive` | as M32, fixture dropped | build diagnostics | red |
| M31 without `Shifted` | as M31, fixture dropped | build diagnostics | red |
| M32 without `Shifted` | as M32, fixture dropped | build diagnostics | green |
| MA | `_passes_chain` keeps only `ProbeValueMiss` | build diagnostics | red (4) |
| MB | type check skipped for `P <: Real` | build diagnostics | **green**, missing test F5 |
| MC | `at_component` drops `face`/`inner` | build diagnostics | **green**, missing test F4 |
| MD | lift is `retype_value(T, value)` | build diagnostics dataplane conditions trim | red (build 4, conditions 1, trim 1) |
| ME | face fill without the `inner !== nothing` guard | build diagnostics | green, acceptable equivalent (only chain frames reach that catch) |
| MF | `P()` never consulted for `Tuple`/`NamedTuple` | build diagnostics | green, acceptable equivalent (`hasmethod` is false for every Tuple/NamedTuple type short of piracy) |
| MG | static arm synthesizes once and repeats | build diagnostics | green, acceptable equivalent (synthesis is pure) |
| MH | `declared = err.inner` | build diagnostics | red (5) |
| MI | miss fail-fast instead of collected | build diagnostics | red (2) |
| MJ | Real arm consults `P()` first | build diagnostics | red (1, and the totals shrink) |
| MK, the record's M29 | no lift | dataplane conditions trim | green |
| MK | no lift | build | red (11) |

- The two fixtures each kill exactly their own mutant, as C1 claims.
- I agree M29 is acceptable. The four path tests overwrite the seeded cell before reading, and `test_build.jl` pins the lift.

## 5. Where my reading disagrees with the record

- §5, "Not pinned: `at_component`'s copy of `face` and `inner`. No build path frames a probe value under a component frame." The first sentence is true. The second is false: a declaration that calls `probe_value` reaches it (probe2, `CallsChain`), and the message there drops the path (F4).
- R4, "The chain checks every value, the framework's own arms included." True of the code, but no test pins it (MB survives), and the message, §9.3 and Appendix C describe only the method case (F2).
- R2, "only the remedies that reach the inner type's kind." Under R6 with a `Tuple`/`NamedTuple` inner, the remedies named are piracy and do not reach the actual refusal (F6).
- R6, "the gather would refuse the same value at run time." I agree. The miss still misdirects, worst for a Tuple.
- §1, "A value the constructor admits is type-valid" and D-501's "A constructor that enforces an invariant refuses the parts' values." A normalizing constructor admits zeros as NaN, and the author's UnionAll `T()` is skipped (F1).
- §9.3, "neither ever meets a `Dual`." True of the method and `T()`. The positional constructor meets the `Dual` at the lift, and its throw is unframed (F3).

## 6. What I did not run or check

- I did not run the examples package (`Pkg.test` on `examples/`). The record reports 337 of 337.
- I did not run the full routed set (`declare assembly build diagnostics leaves show descriptor`) per mutant, only the files that own the tests. The gate covered the unmutated tree.
- I did not rerun the record's other mutants M01 to M30. I ran my own and the C1 pairs.
- I did not test with real third-party types (Rotations.jl `QuatRotation`, Unitful). F1 is shown with a stand-in normalizing type.
- I did not check precompile-workload or specialization effects of the new chain.

## 7. Files I wrote

All under `/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value_review_probes/`:
- Notes: `notes.md`
- Gate log: `gate.log`
- Battery log: `battery.log`. Its `check_glossary` line shows a quoting error in my loop; the correct rerun printed OK.
- Probes: `probe1.jl` (`probe1.log`), `probe2.jl` (`probe2.log`), `probe3.jl` (`probe3.log`), `probe4.jl` (`probe4.log`)
- Patch comparison: `patch_pre.patch`, `patch_post.patch`
- Mutant harness: `mutants.py`, `run_mutants.sh`
- Mutant results: `mutants_A.txt`, `mutants_B.txt`, `mutants_C.txt`, and per-mutant logs in `mutlogs/`
- Scratch tree copies used for mutants: `copyA/` and `copyB/`. They are full copies of the tree, restored to pristine, and can be deleted.
