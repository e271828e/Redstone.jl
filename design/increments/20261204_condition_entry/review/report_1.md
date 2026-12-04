## Cold review of the condition-entry increment (81f69487 code, 3baf7938 docs)

### 1. Verdict

The code does what D-509 and §14.3 say for every value I tried. That is 284 cases across the four homes, two activations and both ways of applying a plan. Every case agrees `===` between the two paths, or fails with the same diagnostic. The gate is green at 11947 of 11947. The review is not empty: four mechanisms the record names are unpinned, and two of them hide a wrong result or a crash behind a green suite (F1, F2). There are also two misleading frame messages, a stale companion, a gap in the trim throw contract, and the citations. Nothing is handed on.

### 2. Findings

**F1. The order of the pinned refusal is unpinned, and under the mutant a decision's partials are silently dropped.**
- **Where:** `src/conditions.jl:631`, where `_seeded_into_pinned` runs before `convert`.
- **Evidence (mutant):** mutant G3a moves the check after the conversion, into the catch arm. It survives the routed tests (`mutants/logs/G3a_pinned_after.log`).
- **Evidence (stake):** the probe `p9b_g3a.log` uses a lossy `convert(::Type{Lossy}, ::SVector{2,<:Dual})` that keeps only `value`. On the clean tree the entry into an `m` field at D8 gives `ConditionResolution(:unconvertible)`. Under G3a it gives `Lossy(1.0, 2.0)`: the decision lands as a constant in a frozen field and no error is raised.
- **Severity:** missing test. The stake behind it is a wrong result.
- **Fix:** add a testset with a partial-dropping `convert` into an `m` and an `s` field at D8, asserting `:unconvertible` with `activation === D8`, on both paths. Section 7 notes that the record's stated reason for the order does not hold.

**F2. U2's assertion `::L` is unpinned on both paths, and without it the dynamic path crashes with a raw error.**
- **Where:** `src/conditions.jl:633` (resolution) and `:820` (`Authored`'s call).
- **Evidence (mutants):** G1a and G1b both survive.
- **Evidence (stake):** `p9_survivor_stakes.log` uses a `convert` that returns an `SVector{3}` for a `Liar` cell. Under G1a the dynamic walk raises `RAW MethodError: Cannot convert ... Tuple{Float64,Float64,Float64} to ... Float64` from inside the store's write, unframed. The clean tree frames it as `UserCodeFraming` with cause `TypeError` (`p4_framing.log`, every home, both activations).
- **Evidence (hot path):** a value-dependent liar (`Liar2` in `p4_framing.jl`) shows the hot path's assertion fires on a later value and is framed.
- **Severity:** missing test. The stake is a crash with an unframed error.
- **Fix:** add a pin with `Liar2`: framed with a `TypeError` cause at resolution, and on a later value in the specialized `apply!`.

**F3. The check that a `MethodError` falls on "the entry's own arguments" is unpinned.**
- **Where:** `src/conditions.jl:635`.
- **Evidence:** mutant R1 drops `err.args === (L, entry.value)` and survives. Under it, `(a = :x, b = 1.0)` into a `(a::Float64, b::Float64)` root input turns from `UserCodeFraming` (clean) into `:unconvertible` (`p9_survivor_stakes.log`). That contradicts D-509's bullet on `:unconvertible`. Base's manual `MethodError(convert, (NTuple{8}, NTuple{4}))` in the width case of F5 is another such cause.
- **Severity:** missing test.
- **Fix:** pin a `NamedTuple` with a `Symbol` field as framed, with cause `MethodError(convert, (Float64, :x))`.

**F4. The three exceptions `_passes_frame` passes are unpinned at the condition's entry.**
- **Where:** `src/conditions.jl:637` and `:822`.
- **Evidence (mutants):** R2 (resolution) and R3 (hot path) each drop the `rethrow` and survive. Under them an `InterruptException` raised inside a conversion arrives framed instead of raw (`p9_survivor_stakes.log`).
- **Evidence (clean tree):** `p4_framing.log` shows `InterruptException`, `InternalInvariant` and a `DiagnosticError` all pass raw on both paths, for u, m and s.
- **Severity:** missing test.
- **Fix:** add a conversion that throws `InterruptException()` on a negative `a`. Assert it arrives raw at resolution and from a later `apply!`.

**F5. The frame's clause says "tag or width", but a width mismatch of the activation's own tag gets no clause.**
- **Where:** `src/diagnostics.jl:1322-1327`.
- **Evidence:** `p6b_messages.log`. A `Dual{Nothing,Float64,4}` into a D8 root input or state leaf is framed with no clause. Its cause is Base's `MethodError(convert, (NTuple{8,Float64}, NTuple{4,Float64}))` from inside ForwardDiff's `Partials` conversion, and no `Dual` is among its arguments.
- **Where the clause does fire:** a foreign tag at any width, and a same-tag wrong-width `Dual` handed to a user constructor.
- **Severity:** misleading diagnostic, by omission. Low.
- **Fix:** add a `met` arm for a `MethodError` whose arguments are `NTuple`s inside a `Dual` conversion. Or record the limit in the code comment and keep the wording.

**F6. Clause B tells a `Vector{Union{Nothing,D8}}` that its type "does not declare its `Dual`s", but it does.**
- **Where:** `src/conditions.jl:576`, where the parameter arm keeps only `p isa DataType`; and the wording at `src/diagnostics.jl:1328`.
- **Evidence:** `p1_carries.log` gives `Vector{Union{Nothing,Dual}} -> (false, false)`. `p6_messages.log` shows the value takes step 2 and is framed with "A value whose type does not declare its `Dual`s, such as a `Vector{Any}`, converts as a constant". D-509's letter ("a type parameter at any depth carries one") arguably excludes a `Union`, so the code matches the letter and only the message misleads.
- **Severity:** misleading diagnostic for a rare value. Low.
- **Fix, two options:**
  - Recurse into `Base.uniontypes` in `_carries`. Step 3 would then convert the value at the cell's type, which is a rule change for D-509's bullet.
  - Or reword clause B to "whose type does not say it carries a `Dual`".

**F7. The `linearization_walkthrough.md` companion is stale since 81f69487.**
- **Where:** `design/companions/linearization_walkthrough.md:286-303`, §4.3 "the zero-partial embedding".
- **What it says:** it quotes the removed `@inline (::Authored{P,L})(tree) where {P,L} = convert(L, walk_steps(tree, Val(P)))`. It says every plan leaf's converter is the destination leaf's type at the activation, and that `Authored`'s docstring states the held-fixed limit. None of the three holds now.
- **Severity:** a doc that disagrees with the code. The spec wins, but the companion is a walkthrough people read. Notes §6 did not list it.
- **Fix:** rewrite §4.3 around the three steps, with step 1's write-lift as the zero-partial embedding.

**F8. The trim throw contract does not name the conversion's frame.**
- **Where:** spec §14.7 at `design/spec.md:14913-14929`, and `trim!`'s docstring at `src/trim.jl:555-575`.
- **What they list:** a throw of model code as a `StepError` with host `:trim`, and a throw from `condition`, `residuals` or `checks` propagating as it is.
- **Evidence:** `p8_trim.log`. A refused later iterate arrives as `DiagnosticError{UserCodeFraming}`, not as a `StepError`, and it names no evaluation. It leaves the simulation as a failed search does: lifecycle `built→built` and `initialized→initialized`, checkpoint `repr`-equal, root input unchanged. A stage throw in the same place arrives as `StepError ... evaluation 2 of trim!`. The behaviour is ruled (U8, U11); only the contract text misses it.
- **Severity:** a doc gap. Low.
- **Fix:** add one sentence to §14.7 and to the docstring: a conversion that a later iterate's condition value meets throws its frame from `apply!`, outside every stretch, and leaves the simulation as it was.

**F9. Citations: the known item, sized.**
- **Right as they stand:** every § citation the patch adds. §14.3 does rule the entry. §9.4 at `src/conditions.jl:547` is acceptable, since the section retypes only `u` and `x`. `(D-238)` at `:563` is right.
- **Wrong as they stand.** They cite D-507 for the entry's rule, which D-509 amended: D-507's Rationale on the condition's entry "falls".
  - `test/test_conditions.jl:757`, the section header `(§14.3, D-238, D-507)`.
  - `test/test_conditions.jl:859`, the testset `(§14.3, D-238, D-507)`.
  - `test/test_linearize.jl:498`, the testset `(§14.10, §14.3, D-507)`. Under D-507's letter the `about` constant was `:unconvertible`.
  - Each should cite D-509; D-238 and D-507 may stay as support.
- **Incomplete but not wrong:**
  - `src/conditions.jl:628` `(§13.2, D-507)`. D-507 is the analogy with the `zero` frame; add D-509, which rules this frame.
  - `src/linearize.jl:360` `(§7.1, §14.10, D-507)`. D-507 rules the lift; D-509 removed the `_embed`.
- **The code map** cites D-509 correctly.
- **Severity:** nit.

**F10. Nits.**
- `src/conditions.jl:711`: "§14.3's converter table" no longer exists; §14.3 now has a table of steps.
- `design/spec.md:13671-13673`: "A value that does not convert is `ConditionResolution` with reason `:unconvertible`" now reads as covering a throw inside a conversion, which is framed. The later paragraph refines it.
- `design/spec.md:16614`, Appendix C's `UserCodeFraming` row: the header still reads "Error · build · fail-fast", while its new sentence says a service raises the conversion frame.
- `design/spec.md:13689-13690`: "the dynamic walk's plan holds the converted values themselves". Under step 1 the value is the one authored.

**Suspicions I could not turn into findings:**
- `_carries` returns true for a type parameter that names the `Dual` type without holding a value, such as `Val{D8}` or a phantom `Ph{D8}` (`p1_carries.log`). That is unrealistic as a condition value.
- `leaf_types(d.inner)` in the frame's message could have thrown on a store field with abstract fields. It cannot: `s` and `m` values must be isbits or `Symbol` (`IllegalStoreField`, `p2_frame_message_types.log`), and ports and state are walkable.

### 3. The charter, bullet by bullet

- **Gate on the Julia floor:** `Project.toml` declares `julia = "1.13"`; it ran on 1.13.3. Green, see section 5.
- **The `convert` sweep in `src/` and `ext/`:** clean. `ext/` has none. All other sites are below.
  - `conditions.jl:633` and `:820` are the rule itself.
  - `conditions.jl:481` and `:866`, the whole-store `s`/`m` conversion, are out of scope by notes §8. Every field is already `P` there, so they are identities.
  - `dataplane.jl:478` is `stage!`, out of scope by §8.
  - `dataplane.jl:391`, `:392` and `:496`, and `trace.jl:246` and `:258`, are Writer and replay. Every `Writer(...)` caller (`sim.jl:2561`, `roster.jl:341` and `:404`, `trace.jl:179`) takes a Float64 simulation's layout, so no scalar crosses.
  - The implicit lifts are `setindex!` into a `Dual` buffer and `copyto!` of `x`. They are the store's write lift itself, which the rule names.
- **The three steps:** clean (`p3_steps.jl`/`.log`, 284 lines, all AGREE).
  - Cases: Tuple and NamedTuple mixing a decision and a constant, a reordered NamedTuple, a nested parametric struct, non-scalar type parameters (`Tagged{N,T}`, `Boxed{SVector}`, `Sym{:a,T}`), `Pinned` scalar and `SVector` root inputs, `SMatrix` from `SMatrix`/`Matrix{Int}`/`Matrix{Dual}`, an enum, Bool and Int leaves, Rational, Float32 and BigFloat literals, bare `x` and bare `s`, and entries under a nested `at`.
  - Each case ran at the four homes, at Float64 and at D8.
- **The `Dual` test:** `_carries` never throws (`p1_carries.log`). The 35 kinds include a `Dual` inside a Tuple, NamedTuple, Matrix, Dict, Ref, mutable struct, `Union` parameter, `Vector{Any}`, Complex and Pair. They also include a type, a UnionAll, a function, `nothing`, `missing`, a String, a Module and a Ptr authored as values. The `Union` case reads as a constant (F6).
- **The assertion:** a lying `convert` is framed with a `TypeError` cause at resolution and in a later `apply!`, for u, m and s at both activations (`p4_framing.log`). It is unpinned (F2).
- **The framing:** the three exceptions pass raw on both paths, and an ordinary throw is framed (`p4_framing.log`). This is unpinned (F4). A frame at resolution is thrown alone, beside an undeclared field and an `:unconvertible` entry (`p6_messages.log`). Inside `trim!`, the simulation and its lifecycle are left as a failed search leaves them (`p8_trim.log`), with the doc gap in F8.
- **Both paths agree:** for every case in `p3`, `p4` and `p6`, the two paths landed `===` values or `describe`-identical diagnostics.
- **Default operating point without `_embed`:** clean (`p5_operating_point.log`).
  - For each kind, `scatter_cell!` of the nominal value into the D8 cell `===` `_embed(P, v, D8)`, and the default `linearize` gives the right ẋ₀ and A.
  - Kinds: Float64, SVector, a strict FieldVector, a plain struct, Tuple, NamedTuple, SMatrix, a struct with Bool, enum and Int fields, Bool, and Int.
  - Each ran with a plain consumer, a `Pinned` one, and a continuous plus a discrete consumer.
  - An opaque handle cannot be a root input; the build refuses it.
- **The messages:**
  - The no-clause head reads correctly for u, x, m and s at resolution and at `apply!`. A bare store reads "`s.s` at `d`".
  - Clause A fires for a foreign tag into a root input, a scalar state and `GPair{D8}`.
  - Clause B fires for a foreign `Dual` into m and s, for the activation's `Dual` at Float64 (u, m, s), and for `Vector{Any}` at resolution and from a later `apply!` (`p6_messages.log`, `p6b_messages.log`).
  - `:unconvertible`'s message reads correctly at its two causes: a missing `convert` (SVector into a struct, a Symbol into the state) and the pinned refusal (D8 into m, D8 into a Bool root input).
  - The message is a pure function of the payload, and `p4` shows the payloads equal across raisers.
  - Problems: F5 and F6.
- **Docs against the code:** no sentence of §14.3, §14.10 or Appendix C still says that the entry converts every value or names two cases. `rg` for "two cases", "scalar instantiations", "converter is baked" and "converter rule" finds nothing stale there. The `Authored` and `Resolved` docstrings and the code map agree with the code. Problems: F7, F8 and the F10 nits.
- **Mutants:** 18, see section 4.
- **Latency:** see section 6.
- **Survivors I accept:** R7 and G2a, with reasons in section 4.

### 4. The mutants

Each was applied alone, its routed tests run under the gate's flags, then reverted, with `git diff --stat` empty after each. Scripts are in `condition_entry_review_probes/mutants/mutants.py` and `run_mutants.py`, logs in `mutants/logs/`, outcomes in `mutants/logs/summary.txt`.

| Mutant | What it changes | Outcome |
|---|---|---|
| G1a | drop `::L` at resolution | **survived**, missing test (F2) |
| G1b | drop `::L` in `Authored`'s call | **survived**, missing test (F2) |
| G2a | drop `_carries`' `V <: S` arm | **survived**, accepted: equivalent for every bits `Dual`, which the bits-leaf arm catches; only a non-bits `Dual` such as `Dual{T,BigFloat}` would differ |
| G2b | drop `_carries`' parameter arm | red: test_conditions :915, :961 |
| G2c | drop `_carries`' bits-leaf arm | **survived**, missing test (low): no test value holds a `Dual` only in a bits type's fields with no parameter naming it |
| G3a | pinned refusal after the conversion | **survived**, missing test (F1) |
| G3b | pinned refusal dropped | red: :621, :915, test_trim :785 |
| G4 | the frame collected with the violations | red: :934, :951, :979, :1015, :1021 |
| R1 | any `MethodError` of `convert` is `:unconvertible` | **survived**, missing test (F3) |
| R2 | no pass-through at resolution | **survived**, missing test (F4) |
| R3 | no pass-through on the hot path | **survived**, missing test (F4) |
| R4 | hot path rethrows raw | red: :961, :972, :1002, :1003, test_trim :1147 |
| R5 | step 3 only for the activation's `Dual` | red: :984 |
| R6 | `_seeded_into_pinned` back on `leaf_types(V)` | red: :915 |
| R7 | `_embed` restored at the operating point | **survived**, accepted under section 20: `p5` shows `scatter_cell!` lands `===` `_embed`'s value for every kind |
| R8 | clause fires on any `Dual` argument | red: test_diagnostics :1396 |
| B1 | the builder's M1, no step 1 | red: :524, :859, as the record says |
| B4 | the builder's M4, specialized bakes step 1 | red: :888, :915, :961, :1030, :1036, :1037, test_trim :1147, as the record says |

The four gaps of section 17 came first: U2's assertion (G1a, G1b), `_carries`' arms (G2a-c), the order of the pinned refusal (G3a, G3b) and the frame thrown rather than collected (G4). Two are pinned (G2b, G3b, G4). The assertion, the order, and the bits arm are not.

### 5. The gate

- **Command:** `JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl`, run in the review worktree at da4bd812 on Julia 1.13.3.
- **Result:** green, exit 0, `Redstone | 11947  11947  11m15.7s`, matching the record's 11947.
- **Log:** `/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_review_probes/gate.log`

### 6. The latency

- **Method:** `p7_latency.jl` builds a `Model` at `Dual{Nothing,Float64,2}` of a component with a FieldVector root input, a Float64 root input, `x` (SVector, scalar), `m` and `s`. It then times the first `compile_plan` of a 7-leaf tree and the first specialized `apply!` with `@elapsed`.
- **Runs:** each run is a fresh `julia --startup-file=no --project=test` process. Six runs per tree, interleaved, after one warm-up run per tree that precompiled.
- **Trees:** 81f69487 (the review worktree) and 3baf7938 (a scratch worktree, since removed).
- **`compile_plan`:** 0.471-0.480 s, median 0.476 s, against 0.394-0.403 s, median 0.398 s. That is +78 ms, +20%.
- **First specialized `apply!`:** 52.3-53.7 ms, median 52.8 ms, against 56.3-60.7 ms, median 56.9 ms. That is −4 ms.
- **Log:** `condition_entry_review_probes/p7_latency.log`.
- **Reading:** the cost is once per condition shape. It is noise against a model's first-sweep warmup, as §14.4 argues, but it is a real +20% on resolution-and-compile.

### 7. Record claims my probes contradict

- **U11 (notes §13) and D-509's ":unconvertible ... refused on the types before any conversion runs".**
  - **The claim:** U11 justifies the order by saying that otherwise "the conversion would throw inside StaticArrays and lose the hint".
  - **What the mutant shows:** with the check moved into the catch arm (G3a), the hint is kept. The suite's `:915` pin stays green with `activation === D8`.
  - **What the order actually guards:** a conversion that succeeds by dropping partials, as in F1.
  - The ruling stands; its stated reason is not the one that holds.
- **Section 17, "not pinned by a mutant ... `_carries`' three arms":** two of the three are effectively unpinned. G2a is equivalent and G2c survives; only the parameter arm is pinned.
- No figure or pin in sections 15-19 is contradicted. I checked 11947, M1 and M4's red sets, and the 0 B hot-path pin through the gate. I did not re-measure the ns figures of §16.

### Files

- **Probes and logs**, in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_review_probes/`:
  - `common.jl`, the shared header
  - `p1_carries`
  - `p2_frame_message_types`
  - `p3_steps`
  - `p4_framing`
  - `p5_operating_point`
  - `p6_messages`
  - `p6b_messages`
  - `p7_latency`
  - `p8_trim`
  - `p9_survivor_stakes`, plus `p9b_g3a.log`
  - `gate.log`
  - `mutants/`
- **Notes:** `/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_review_notes.md`
- **State left:** the worktree is clean at da4bd812 and the parent scratch worktree is removed. Nothing was committed, staged or stashed.
