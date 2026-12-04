REPORT: the successor's checks and questions for "the framework calls no constructor of a type it does not own"

## Blocker
None. Every check is green or answered. All mutants turn red. I changed nothing in `src/` or `test/`. The worktree's diff has the same hash before and after my runs (shasum 3f4f5c35…, 9 files, 382+/557-). Notes: from section 6 of `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_notes.md`. Probes: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_probes/`.

## The checks

1. **Gate, whole, once: GREEN, 11630/11630, exit 0, 12m01s.** Log: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_probes/gate2.log`. The baseline at 9681d307 is 11645; the drop is the retired testsets. The gate's sweep line reads 157 covered, 63 skipped, 119 refused.

2. **Examples: GREEN, 344/344**, run after one `Pkg.instantiate()` in `examples/test`. Log: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_probes/examples1.log`.

3. **The fixture the `Dual` sweep moved: `FrameReader`** (`test/test_build.jl:471`). It went from covered to `MissingProbeValue :no_method`. Built alone, its root input `f` is `Pinned{Frame{Float64}}`, and `Frame` (test_build.jl:461) has no `probe_value` method. At 9681d307 the chain valued `Frame` from its fields. The strict chain intends this: a struct with no owner's method is a miss (N1). The test suite uses `FrameReader` only wired to `FrameSource` (test_build.jl:593), so the sweep has lost one fixture's `Dual` coverage. A `probe_value(::Type{Frame{Float64}})` method in the test file would restore it, if wanted. `Unsynthesized` stays refused, its reason going from `:refused` to `:no_method`.
   - Probe: `s12_sweep_diff.jl`, with `.out` (prototype) and `.before.out` (9681d307).
   - The probe counts non-diagnostic throws (`InterruptInside`) with the refused, so it reads 120/119 where the sweep reads 119/118.

4. **Mutants: all 9 RED.** Log: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_probes/mutants.out`.

| Mutant | Testsets that went red |
|---|---|
| M1, constructor in the struct arm | root input of each kind valued then lifted; the flat round trip |
| M2, function type not opaque | flat shape of a value type |
| M3, no primitive check | the primitive refusal at placement; diagnostic kinds; rendering; flat shape |
| M4, every refusal `:mutable` | the primitive refusal at placement |
| M5, `zero` not framed | the framing testset |
| M6, fallback to the fields | the miss at any depth |
| M7, no `SArray` index spelling | the bare state's names; dotted spelling; flat shape; the walk clause |
| M8, `StaticArray` method in the chain | the miss at any depth |
| M9, wrapper dropped from the message | rendering |

   No survivors. After the run the diff hash matched the hash taken before it (`diff_before_mutants.sha`).

5. **`s01_read_effects.jl` on the prototype.** Output: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_probes/s01_read_effects.after.out`. Against `.before.out`:
   - The gather's drift is gone. The consumer's read differs from the producer's value in 0 of 200 frames, against 61 frames and up to 2 ulps before.
   - The normalizing `FieldVector` seed still projects: D = [0.4096 −0.48; −0.3072 0.36; 0 0]. Only the last digits moved, because the read no longer projects again.
   - The struct state and `FieldVector` state are still `IllegalStateLeaf :wrapper`. The validating `FieldVector` and the `SVector` still give the identity.
   - The probe's "dirty: false" line is a bug in the probe: it asks git about `test/src`. The drift result shows that it ran the prototype.

6. **Allocations: 0 B everywhere.** All four phase bodies, in both arities, read 0 B, and so does `integrate!`, at Float64 and at LinearizeDual. The model's ports carry a normalizing struct holding an `SVector`, a normalizing parametric `FieldVector` and an `SVector`, and a struct root input. The build under `(Float64, LinearizeDual)` lays the root input out as `Att{Dual}`. 9681d307 reads the same. Probe: `s11_alloc.jl`, `.out`, `.before.out`.

7. **First build of a fresh process: +19 ms (+1.8%).** No other julia process was live, but the machine was loaded: load average about 4 on 10 cores, from other sessions' work. Outputs: `s07_measure.out` and `s07_measure.run2.out`.

| Run | Prototype, mean of 3 | 9681d307, mean of 3 |
|---|---|---|
| 1 | 1.103 s | 1.074 s |
| 2 | 1.095 s | 1.085 s |
| All six | 1.099 s | 1.080 s |

## Q1. The flip of `Tuple{ZeroArgOnly,Float64}`
At 9681d307 the generic arm valued a tuple by rebuilding it through `reconstruct`. Its struct arm called `ZeroArgOnly(1.0, 0.0)`, a positional constructor the type lacks, so the `MethodError` became `:refused`. On the prototype the `Tuple` method maps `synthesize_probe_value` over the parts. It takes `ZeroArgOnly()` from the owner's method and `0.0` from `zero`, and the lift rebuilds with `new`, so no constructor is called and the result is a value at both activations. This is what the strict chain intends: a plain container is valued from its parts' values, and a struct's value is its owner's. Probe: `s09_names.out` and `.before.out`, section Q1.

## Q2. How a `FieldVector`'s leaf is addressed
Probe: `s09_names.jl`, with `.out` (prototype) and `.before.out` (9681d307). The cases are `FV{T} <: FieldVector{3,T}` with fields x, y, z, an `SVector{3}`, and structs holding each as `pose`.

| | `SVector` (both trees) | `FieldVector` at 9681d307 | `FieldVector` on the prototype |
|---|---|---|---|
| `leaf_names` | `[1] [2] [3]`, `pose[1]…` | `[1]…`, `pose[1]…` | `x y z`, `pose.x…` |
| `resolve_leaf` | `[k]` resolves; `.x` is `:no_such_field` | same | same, unchanged |
| descriptor `_kind_marker` | `vector`, shape [3] | `vector`, shape [3] | `vector`, shape [3], unchanged |
| `WalkingFaceAtFrozenEntry.leaf` and its message | `[1]`, `pose[1]` | `[1]`, `pose[1]` | `x`, `pose.x` |
| `IllegalPortType :primitive` position | `c[1]` | builds silently, no refusal | `c.a` |
| linearization taps | `in[1]` seeds; `in.x` is `ReadResolution :no_such_field` | same | same |
| linearization labels | the tap set's keys | same | same |

`show.jl` prints no leaf names. `NonfiniteState` names state leaves, and a state cannot hold a `FieldVector` (§7.1).

**Where a printed name no longer resolves as a selector, on the prototype:**
- `WalkingFaceAtFrozenEntry`'s `leaf` and message, through `_walking_leaf` (build.jl:965), for a `FieldVector` at any depth.
- `IllegalPortType :primitive`'s position and message, through `unstorable_position`, for a primitive type inside a `FieldVector`. This one is new.
- Also `:mutable` inside a `FieldVector`, but that case never arises. A `FieldVector` of a mutable eltype is refused whole at `""`, and one holding non-isbits data is opaque.

**The three ways to make them agree:**

(c) **The names keep the index.** Edit `src/leaves.jl`. The `zip` reads each field's own type, so a `FieldArray` with mixed field types is still named exactly.
```diff
 _named_parts(::Type{P}) where {P} =
     P <: SArray ?
         ((string("[", join(Tuple(i), ","), "]"), eltype(P)) for i in CartesianIndices(size(P))) :
+    P <: FieldArray ?
+        ((string("[", join(Tuple(i), ","), "]"), field_type)
+         for (i, field_type) in zip(CartesianIndices(size(P)), fieldtypes(P))) :
         ((string(name), field_type) for (name, field_type) in zip(fieldnames(P), fieldtypes(P)))
```
   - Also change the comment above it, the `leaf_names` docstring ("a static array's elements"), and the pin at test_leaves.jl:256-259 to `leaf_names(UnitFV) == ["[1]", "[2]", "[3]"]`.
   - A `FieldArray` stores its fields in linear index order (StaticArrays defines `getindex(a::FieldArray, i) = getfield(a, i)`), so names and leaves line up.
   - Selector, descriptor and seeding stay as they are. This is the smallest of the three.

(b) **The selector takes both.** Edit `resolve_leaf` in `src/readers.jl`:
```diff
-            if in_hand <: Union{Real,Enum,StaticArray} || !(in_hand isa DataType) ||
+            if in_hand <: Union{Real,Enum} || in_hand <: StaticArray && !(in_hand <: FieldArray) ||
+               !(in_hand isa DataType) ||
                isabstracttype(in_hand)
```
   - Also change the docstring: "a `.name` step needs an isbits struct with that field, a `FieldArray` included".
   - The names stay by field. `walk_steps` already reads a `.x` step with `getfield`, and a `y` tap accepts it.
   - The asymmetry: `_check_seedable` refuses any Symbol step as `:unseedable`, so `in.x` is refused where `in[1]` seeds. Seeding by field needs R9's rewrite of `_seed_site!` and a field case in `_site_key`.

(a) **The selector takes the field only.** Make the edit of (b), and also:
```diff
-            in_hand <: StaticArray ||
+            in_hand <: StaticArray && !(in_hand <: FieldArray) ||
                 return LeafRefusal(:not_indexable, _step_string(step), in_hand)
```
   - In `src/descriptor.jl` `_kind_marker`, `if face_type <: StaticArray` becomes `if face_type <: StaticArray && !(face_type <: FieldArray)`, so a `FieldVector` reads `struct` with fields.
   - Pins that flip: test_descriptor.jl:598 (`Pose3` marker) and test_linearize.jl:518-523. The latter's `in[1]` on `BoundedPair` becomes `:not_indexable`, and `in.v` would be `:unseedable` with no pinning list.
   - A `FieldVector` root input can then be seeded only once R9 writes by field through the walk.

## Q3. Every other site that reaches a constructor the framework does not own

**How I swept `src/` and `ext/`.** Every pattern below is `rg -n --pcre2` with comment lines dropped.
- **G1, a type variable called as a constructor.** I collected every name bound in a `where` clause or `::Type{X}`, then grepped calls of those names: `(?<![\w.:"`])(T|P|V|S|E|L|O|NT|XT|FT|U|Y|N|K|M|A|B|C|F|G|H|I|R|W)(\{[^}]*\})?\((?!\))`. 14 lines; 4 are docstring text in library.jl. Longer type-variable names had no calls.
- **G2, a call of a computed type.** `typeof(...)(`, `eltype(...)(`, `fieldtype(...)(`, `similar_type(...)(` and `x[i](`. 5 lines: readers.jl:858, library.jl:2460, executor.jl:626-627 (chunk closures), conditions.jl:813 (`Authored` callables).
- **G3, Base and StaticArrays builders.** `setindex|convert|similar|zero|one|oftype|fill|zeros|ones|reinterpret|deepcopy|float|setfield|Tuple|NamedTuple|map` called directly, plus `zero.( one.( float.( oftype.( convert.( Int8.( Float64.(`. 206 lines: 112 in library.jl, 94 elsewhere, list in my scratch. I classified each non-library line. Those not in the table below build only framework types, Base tuples and NamedTuples, `Vector`s, or the activation scalar.
- `ext/` has no hit that builds a user's type.
- Every `reconstruct` caller and both `_mreconstruct_expr` builders go through `_rebuild_expr`, so through `new`.

**Probe.** `s10_constructor_sites.jl`, `.out` and `.before.out`, with a counting constructor and the caller recorded. On the prototype, init!, 10 frames of step!, and stage! of the declared type call no constructor. At 9681d307 the same steps called one per gather (store.jl:55) plus the lift (leaves.jl:233).

| Site | Call | Can a user's type reach it? | What it does there |
|---|---|---|---|
| linearize.jl:612-613 `_seed_site!` | `Base.setindex(cell, seed, k)` | A parametric `FieldVector` root input seeded at `[k]`: yes. A plain struct: no, since a `.name` step is unseedable. | Calls the author's constructor at the `Dual` (StaticArrays → `FA(x...)`). Observed in s10 and s01. This is R9. |
| conditions.jl:598-600 `_convert`, called from conditions.jl:522 | `convert(port_type, value)` for a root-input entry of a condition, at the condition's activation | `FieldVector`: yes, when the value is of another type: an `SVector` at `init!`, or `FV{Float64}` against `FV{Dual}` in linearize/trim about a condition. Observed. | Calls the author's constructor. A plain struct of another type, `P{Float64}` against `P{Dual}` included, is a `MethodError` read as `ConditionResolution :unconvertible`. |
| conditions.jl:600, called from conditions.jl:545 | `convert(leaf_type, value)` for a store-field entry | An `s`/`m` store field may be any isbits value (assembly.jl:713), so a user's struct or `FieldVector` can sit there. By reading only, not probed. | The same as the row above. |
| conditions.jl:600, called from linearize.jl:367 | each root input's nominal value converted to the seeded cell's type, about the current point | `FieldVector`: yes, `FV{Float64}` → `FV{Dual}`. Observed. | Calls the author's constructor. **A plain parametric struct root input whose cell walks cannot be linearized at all:** `:unconvertible` on both paths, on both trees (s10, `CP`). This predates the increment. `_embed` is the walk's own form of this conversion. |
| dataplane.jl:478 (`stage!`, a device's entry) | `convert(declared, value)` | `FieldVector` staged as an `SVector`, tuple or array: yes. Observed. | Calls the author's constructor. A plain struct of another type is refused as `ArgumentInvalid :unconvertible` or `EntryTypeMismatch`. |
| trace.jl:246 (replay) | `convert(writer.types[k], value)` | Only when a recorded value is not of the face's type. By reading. | A recorded value is the staged one, already converted, so this is the identity, or the row above if the model changed. |
| dataplane.jl:391, 392, 496; trace.jl:258 | `convert` of the probe value, or of a tuple of values already of the declared types | No | The identity. |
| conditions.jl:481, 806, 766 | `convert(typeof(base) or S, merge(...))`, and `Authored`'s `convert(L, walk_steps(...))` | No | The identity: the values were converted at :522 or :545. |
| declare.jl:1025 | `zero(P)` for `P <: Number` | A user's `Number`: yes | The owner's `zero`, or Base's fallback `convert(P, 0)`, which calls the constructor. N8 accepts this; `Above1` pins it. |
| declare.jl:1033 | `P(ntuple(...))` for `P <: SArray` | No. A `FieldVector` has no method there and misses. | StaticArrays' own constructor. |
| declare.jl:1035 | `P(map(...))` for a `NamedTuple` | No | Base's. |
| build.jl:109, 158, 1379; leaves.jl:336; store.jl:204; linearize.jl:419 | `T(x)` or `zero(T)` | No | `T` is the activation scalar, `Float64` or a `Dual`. |
| store.jl:164 `NT(...)`; readers.jl:858 `typeof(authored)(...)` | | No | A framework `NamedTuple` of `CellStore`s, and a selector type. |
| library.jl:524, 530 (`shape_zero`, `broadcast_keywords`), 2460 (`types[name](…)`), the `zero(lower)` and `one.(lower)` keyword defaults (707, 1882, 2052, 2181), and `zero(V)` (2615, 2751) | `zero` and broadcasts | A `FieldVector` that an author passes as a library parameter: yes. StaticArrays keeps a `FieldArray` whose eltype and size are unchanged (FieldArray.jl:27). | Calls its constructor, in the library's keyword constructors at authoring time. A state that ends up as a `FieldVector` is then refused at build (`IllegalStateLeaf`). The `Int8.(…)` broadcasts (1888, 2058, 2187, 2291) change the eltype, so they build an `SArray`. |
| library.jl:599, 1940-2114 (`Base.setindex`) | | No | A ring tuple or `SVector`, a state `SArray` and the library's own `Int8` mode store. |
| library.jl:902, 1779 | `V(ntuple(...))` with `V <: SArray`; `similar_type(V, T)` | No | The first is `SArray` only. The second returns a type, an `SArray` for a `FieldVector` whose eltype changes. |
| library stage bodies | arithmetic and broadcasts on port values | A `FieldVector` port value: yes | StaticArrays rebuilds it through the author's constructor, as in a user's own stage. This is computing on a value, not rebuilding a stored one. |

## Q4. `SizedVector{2,Float64,Vector{Float64}}` with `_stored_mutable(P) = ismutabletype(P)` alone
I applied the one-line change after the mutants, with no other run live. I probed and ran the routed tests, then reverted. The diff hash matches the one before. Probe: `s13_sized.jl`, `.baseline.out` (as is: `:mutable` at every site) and `.dropped.out`. The type is immutable, concrete and not isbits, so `_opaque` holds in both cases.

Results with the clause dropped, at `(Float64, ProbeDual)`:

| Case | Result |
|---|---|
| `retype(Marker, SP)` and `retype(ProbeDual, SP)` | Throws `TypeError`: `TData<:AbstractVector{T}` refuses `Vector{Float64}`. `_walked_type` returns `nothing`. |
| `retype(Marker, SVector{2,SP})` | Throws too. |
| Continuous wire, unpinned, producer from literals or at the activation's scalar | `IllegalPortType :scalar_bound` twice, on the producer's port `a/o` and the consumer's face `b/v`. D-506's `:scalar_bound` claims the type. |
| Continuous wire, `Pinned` entry | `:scalar_bound` on the producer's port. |
| Continuous wire, producer's port also declared `Pinned{SP}` | Builds and runs. |
| Root input, unpinned | `:scalar_bound` at the consumer's face. |
| Root input, `Pinned` | `IllegalPortType :handle_at_root`. |
| Discrete producer → continuous `Pinned` entry | Builds and runs. |
| Discrete producer → continuous unpinned entry | `:scalar_bound` at the face. |
| Discrete wire | Builds and runs. |
| Aliasing, where it builds | The consumer's `u.v.data === ` the producer's own `Vector`, and so does the gathered cell's. |
| Allocation, where it builds | `gather_cell` 0 B. All phase bodies 0 B, with consumers that keep no reference; a consumer that stores `u.v` into a `Ref{Any}` boxes 16 B itself. |

**Tests that go red under the change** (log: `q4_routed.log`, routed files under the gate flags):
- `test/test_leaves.jl:226`: fails. `unstorable_position(SizedPair)` reads `nothing`.
- `test/test_leaves.jl:418` and `:420`: errors, from `retype`'s `TypeError`. Both are in the testset "the activation walk (§7.2)".
- `test/test_build.jl:958`, the testset "a static array stored in a mutable type is refused as mutable, at every site and at nominal alone": errors at :962, because `only` meets two `:scalar_bound` diagnostics.
- `test_build.jl:969`, `build(emitted_to(SVector{2,SizedPair}))`, was not reached. By the `retype` result it would go red too.

**What distinguishes it from a struct with one `Vector{Float64}` field.** Once the walk has no array arm, both are one opaque leaf, stored whole by reference with the same aliasing and 0 B, and both are `:handle_at_root` at a pinned root input. The probe compares against `VecBox` at every site. The one difference is the type parameters. `SizedArray` couples its scalar parameter to its storage's, so no type walks to the scalar, and every unpinned continuous port or entry is `:scalar_bound`, exactly as for the suite's `BoundTable{Float64,Vector{Float64}}`. `VecBox` has no parameters and runs at every wire.

## Changes in the worktree
- None in `src/` or `test/`. Q4's one-line change was applied and reverted, confirmed by diff hash.
- I added the 9681d307 `test/` folder to `no_constructors_probes/base/` by `git archive`, so the before-runs can load the suite. `s07_measure.sh` does not read it.
- New probes, each with `.out` and, where run, `.before.out`: `s09_names`, `s10_constructor_sites`, `s11_alloc`, `s12_sweep_diff`, `s13_sized`. Also `s01_read_effects.after.out`, `gate2.log`, `examples1.log`, `mutants.out`, `mutants.run.log`, `q4_routed.log`, `s07_measure.out`, `s07_measure.run2.out` and `diff_before_mutants.sha`.

## Handed on
- R9, the seed site (linearize.jl:612), is still not built. Q3 adds two sites of the same kind:
  - the `_convert` at linearize.jl:367 and conditions.jl:522, which calls a `FieldVector`'s constructor across activations;
  - the same conversion refuses a walking plain-struct root input as `:unconvertible`, which predates this increment. `_embed` could serve all three sites.
- The ruling on Q2's three ways.
- Whether `Frame` gets a `probe_value` method in the tests, to put `FrameReader` back in the sweep's coverage.
- The `retype_value` reading from R4 is unchanged.
