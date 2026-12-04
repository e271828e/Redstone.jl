REPORT 3: the revision after the readings round

## The seam I stopped on: C at conditions.jl:522
The rule says a root input's authored value is converted to the declared type at `Float64`, then lifted by `_embed`. It cannot be built as stated at a condition's root-input entry. The reason is trim:
- Trim's seeded plan, `compile_plan(override(baseline, problem.condition(d_dual)), build, T)` at trim.jl:662, resolves the authored values at `T` through `_resolve_entries`.
- A decision written into a root input, such as `set(u = (in = d.u,))`, is a `Dual` there.
- Converting it to the declared `Float64` type fails.

**Probe.** I applied the literal rule, ran it, and reverted. The diff hash was f5957816… before and after. The package's own precompile workload (precompile.jl:56) failed with `ConditionResolution :unconvertible`: "root input `disturbance` takes Float64, and the authored value is Dual{TrimTag}(0.3,1.0)". Log: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_probes/seam_literal.log`.

**What I built.** The operating point's lift at linearize.jl:367, where the value is always the nominal cell's, of the declared type. conditions.jl:522 is as at 9681d307.

**The readings for the user:**
- **(i) A value already of the cell type at this activation passes as is.** That is a decision the author built at the scalar. Any other value is converted to the declared type at `Float64` and lifted by `_embed`. Hunk, in `_resolve_entries`' input branch:
  ```julia
  port_type = _port_type(addr)
  if typeof(entry.value) === port_type          # built by the author at this scalar
      push!(out, Resolved(entry, addr, port_type, entry.value)); continue
  end
  declared = _port_type(activation(build, Float64).layout.addr[("", entry.face)])
  (ok, v) = _convert(declared, entry.value)
  ok || (push!(diags, _unconvertible(entry, entry.value, declared, T)); continue)
  push!(out, Resolved(entry, addr, port_type, _embed(port_type, v, T)))
  ```
  Two limits:
  - A decision of another type, such as `in = SVector(d.a, d.b)` into a `FieldVector` root input, is then refused. Today the author's constructor builds it at the `Dual`.
  - Trim's own per-iteration lift is `Authored`'s `convert(L, walk_steps(tree, Val(P)))` at conditions.jl:766. It also needs the lift for a constant struct value. `_embed` allocates (an `Any[]` and an untyped `reconstruct`), and `apply!` is pinned at 0 B (test_conditions.jl:533-567). So that site needs an allocation-free lift, which does not exist yet.
- **(ii) The rule applies only to a value whose leaves carry no `Dual`.** A value carrying the scalar goes through `convert(port_type, value)` as today. It keeps the decision cases, but there the author's constructor still meets a `Dual`.

**Does trim lift through either site?**
- Trim's nominal plan resolves at `Float64` through :522, where conversion of a value of the declared type is the identity.
- Its seeded plan checks convertibility at `T` through :522, then lifts on every iteration through its own site, :766.
- At 9681d307 and on this tree, a constant plain-struct root input in a trim condition is `:unconvertible` at :522 at `T`. A constant `FieldVector` is built through its constructor at the `Dual` at :766, on every iteration.

**Store-field entry (conditions.jl:545).**
- The rule would change nothing there. An `x` leaf is a `Float64` or an `SArray`, whose conversion calls no author's code.
- An `s` or `m` field is not retyped at any activation (§8.2), so conversion at `Float64` and at `T` is the same call.

**Trace replay.** The rule does not apply: replay writes the recorded staged values, already of the declared type, into the nominal store, so nothing is lifted.

## A. The static-array clause of `_stored_mutable` goes
- `src/leaves.jl`: `_stored_mutable` and its comment are gone. `_unstorable_position` and `retype` call `ismutabletype`. The docstrings of `unstorable_position` and `retype` drop "a static array stored in one" and D-506.
- `src/build.jl`: `place!` picks `ismutabletype(refused_type) ? :mutable : :primitive`.
- `test/test_leaves.jl`:
  - The `SizedVector`-over-`Vector` position pin becomes `=== nothing`, plus `nleaves == 1`, one opaque leaf. `MVector` stays `:mutable`.
  - The two `retype` pins become `@test_throws TypeError retype(D8, SizedVector{2,Float64,Vector{Float64}})` and `_walked_type(Marker, …) === nothing`.
  - The `SVector{2,SizedPair}` retype pin retires.
- `test/test_build.jl`: the testset at :958 is replaced by "a static array over mutable storage is one opaque leaf whose parameters walk as a struct's do (§4.3, §8.2, D-237)". It pins:
  - `emitted_to(SizedPair)`: `:scalar_bound` at both `a/o` and `b/q`;
  - `emitted_to(Pinned{SizedPair})`: builds at `(Float64, ProbeDual)`, with the cell `SizedPair` at the `Dual`;
  - `fed(Probed{Pinned{SizedPair}}(), :q)`: `:handle_at_root`.
  
  The :969 pin and `emitted(::Type{SVector{2,SizedPair}})` retire, and the fixture's comment is rewritten.

## B. Every static array but an `SArray` is a struct
- `src/readers.jl`, `resolve_leaf`: the index step needs `in_hand <: SArray`. A `.name` step is refused on `Union{Real,Enum,SArray}`, so it resolves on any other isbits static array. The docstring says so.
- `src/descriptor.jl`, `_kind_marker`: the `vector` row tests `<: SArray`. A `FieldVector` reads `struct` with its fields. The comments of `_kind_marker` and `_static_shape` are updated.
- `src/diagnostics.jl`, `_vector_tap_remedy`: the remedy offering index steps tests `<: SArray`.

**Sweep of `src/` and `ext/` for `StaticArray` or `SArray` tests, outside `library.jl`:**

| Site | Verdict |
|---|---|
| readers.jl:506, :516; descriptor.jl:316; diagnostics.jl `_vector_tap_remedy` | Conformed. |
| descriptor.jl `_static_shape` | Stays. It walks up to the `StaticArray` supertype, which is still correct, and only an `SArray` reaches it now. |
| leaves.jl `_named_parts`, declare.jl `probe_value`, assembly.jl:675 `check_state_leaves` | Already `SArray`. |
| linearize.jl `_linear_index` and `_seed_site!`'s `Base.setindex`; diagnostics.jl `:index_arity` `ndims` | Run only after an index step resolves, so on an `SArray` alone. |
| `ext/` | No test. |

**Pins:**
- test_descriptor.jl:598: `Pose3` now reads `(kind = "struct", fields = ["x","y","z"])`. `Pose3`'s docstring in test/fixtures.jl is rewritten.
- test_readers.jl, new pins after the opaque-leaf pin: a `FieldVector` port reads `pose.z` (=== 3.0); `pose[3]` is `:not_indexable` with `declared === Pose3`; an `SVector`'s `.data` is `:no_such_field`.

**test_linearize.jl:518-523.** It can no longer pin a pinning consumer through a `FieldVector`. It now pins that `in.v` on `BoundedPair` is `TapResolution :unseedable`, with step `.v`, `declared === BoundedPair{Float64}` and no pinning. It also pins that `in[1]` is `ReadResolution :not_indexable`. The fixture's comment is updated.

**A reading on the `u` tap's `_walked_type`.**
- The seam: the `nothing` branch of `_walked_type(T, root_type)` in `_seeded_tap(::Val{:u})`.
- The reading: the branch is now unreachable. A seedable chain lands on a `Float64` root, or on an `SArray` of `Float64` through one index step, and neither can fail to retype. The call itself still runs and feeds the meet's invariant. I left it in place, as ruled.
- The alternative: remove it. I rejected that, since the walk refusals own it.
- The probe: the M11 and M12 runs, and the pins above.
- The hunks: none.

## C. The operating point's lift (the seam above stops the rest)
- `src/linearize.jl`: at the default operating point, each root input is written as `scatter_cell!(seeded_exec.store, addr, _embed(_port_type(addr), value, T))`. The `_convert` and the `:unconvertible` refusal with the checkpoint as origin are gone.
- `src/diagnostics.jl`: `CHECKPOINT_ORIGIN` and the "checkpoint's value is" branch of the message are gone, since nothing produces them now. `test/imports.jl` drops the name.
- `test/test_diagnostics.jl`: the roster entry and the rendering pin use origin `"set(u).p"`.
- `test/test_linearize.jl`: the testset at :456 becomes "the default operating point lifts a root input to the seeded cell leaf by leaf, calling no constructor (§14.10, §7.1)":
  - `LeafPose`, a plain parametric struct, linearizes about the current point: ẋ₀ ≈ [0.75], A ≈ [−1].
  - A new `CountedPair{T} <: FieldVector{2,T}`, which counts its constructor's calls at a `Dual`, fed to a new walking `Drifting{P}`. Linearizing calls the constructor 0 times at the `Dual`, with ẋ₀ ≈ [−1.5] and A ≈ [−2].
  - The `about` form still pins `:unconvertible`, which is the seam's present state.
- Not built: the `about` test, and "an authored value of another type is converted once, at Float64". Both live at :522.

## D. The fixtures
- test_build.jl: `PartialDefault`, `Banded` and `Vec3` are gone, with their uses. The miss loop is `(NoDefault{Float64}, WithDefault, Pose3)`, and its comment is rewritten. The three nested cases stay.
- The comment above `NoDefault` and the one above `WithDefault` are corrected.
- `probe_value(::Type{Frame{Float64}}) = Frame(SVector(1.0, 2.0, 3.0), 7)`: `FrameReader` is covered again.

## Totals
- **Gate: 11621/11621, exit 0, 12m05s.** Log: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_probes/gate3.log`.
- **Dual sweep: 158 covered, 63 skipped, 118 refused**, the counts at 9681d307.
- **Examples: 344/344.** Log: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_probes/examples2.log`.
- **Routed run while building: 4573/4573.** Log: `rev_routed1.log`.
- **Mutants: all 15 RED.** Log: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_probes/mutants2.out`. Script: `mutants2.py`. Each runs its routed files under the gate's flags.
  - M1-M9 as before; M4's target string follows `ismutabletype`.
  - M10, the clause restored at both readers: red in the SizedPair testset, the activation walk and the flat shape.
  - M11, the index step widened back to `StaticArray`: red in readers and linearize.
  - M12, `.name` refused on every static array: red in readers and linearize.
  - M13, the descriptor reads any static array as a vector: red in the descriptor.
  - M14, `_embed` replaced by `convert` at the operating point: red in the lift testset.
  - M15, the zero-argument arm restored: red in the miss testset, which holds `WithDefault`.
- **Diff hash before and after the mutants: f5957816… both.**
- **Diff: 15 files, 482 insertions, 649 deletions.** The predecessor's 9 files, plus src/descriptor.jl, src/linearize.jl, src/readers.jl, test/fixtures.jl, test/test_descriptor.jl and test/test_readers.jl.

## The docs' wordings these rulings change

**§4.3**, on master at spec.md:1019-1022, currently reads: "**A static array stored in a mutable type counts as a mutable type** (D-506). StaticArrays' `SizedVector` over a `Vector` is one. Its type is immutable, but its elements sit in storage that every read of the port would allocate again." Replace it with:
"**A static array is a struct to the walk** (D-5xx). An `MVector` is a mutable type. A `SizedVector` over a `Vector` is immutable and holds one, so it is an opaque leaf, stored whole by reference, as a struct holding a `Vector` is. Its storage's bound keeps its scalar from walking, so an entry of it is `Pinned` (§8.2)."

**D-506, first bullet**, currently: "A static array stored in a mutable type is a mutable type to the walk. Placement refuses it as `IllegalPortType` `:mutable`, and its parameters pin as D-263 pins a mutable type's." The annotation for D-5xx to carry: "Amended by D-5xx: a static array is a struct to the walk, so one over mutable storage is an opaque leaf, and its storage's bound is refused as `:scalar_bound` where its entry walks."
- §8.2's echo at spec.md:3382, "A static array stored in a mutable type pins the same way, and placement refuses it (§4.3, D-506)", is deleted.
- Appendix C's `:mutable`, at :16473, loses "which may be a static array stored in one".

**§14.4** (for B): "An index step needs an `SArray`. Any other static array, a `FieldVector` among them, is a struct: a `.name` step reaches its field, and the descriptor describes it as one (§13.9, D-5xx)."

**§14.10** (for C, the half built): "At the default operating point, each root input's checkpoint value is lifted to the seeded cell leaf by leaf, as the layout lifts a probe value, and nothing is refused there (D-5xx)." This retires D-428's checkpoint origin.

**`code_map.md`:**
- `src/leaves.jl`: the predecessor's entry, with "one `_stored_mutable` holds for (D-506)" replaced by "a mutable type (`ismutabletype`)". The `retype` bullet: "pins a mutable type's parameters (D-263); a static array's walk as any struct's do, and `_walked_type` is `nothing` where a bound refuses the scalar, a `SizedVector` over a `Vector` among them (D-506, D-5xx)."
- `src/readers.jl`: after "`resolve_leaf` checks each step against the declared type", add: "an index step on an `SArray` alone, a `.name` step on any other struct, a non-`SArray` static array included (§14.4, D-5xx)".
- `src/descriptor.jl`: "its `vector` row an `SArray` over `_static_shape`, any other static array falling to the `struct` row (D-433, D-5xx)".
- `src/linearize.jl`: replace the default-point bullet with: "At the default point each root input's checkpoint value enters the seeded half through build.jl's `_embed`, lifted leaf by leaf with no constructor (§14.10, D-5xx)." The Spec list drops D-428 if nothing else cites it.
- `src/diagnostics.jl`: the predecessor's entry, plus "`ConditionResolution`'s origin is always the condition tree's; `CHECKPOINT_ORIGIN` is gone (D-5xx)". Also "`_vector_tap_remedy` offers index steps on an `SArray`".
- `src/build.jl` and `src/declare.jl`: as in report 1.

**`amendment_draft.md`:**
- **Position.**
  - Bullet 2: "a static array" becomes "an `SArray`".
  - Add: "A static array is a struct to the walk, and every static array but an `SArray` is a struct to the selectors and the descriptor. A `SizedVector` over a `Vector` is an opaque leaf."
  - Add: "A function type is one opaque leaf, whatever it captures."
  - Add: "At linearization's default operating point, a root input is lifted to the seeded cell by the store, with no constructor."
  - Bullet 5 reads "… refused at placement as `IllegalPortType` `:primitive`, with its position."
  - "Amends D-501" becomes "Amends D-501 and D-506, and retires D-428's checkpoint origin."
- **Rationale.**
  - Paragraph 3 becomes the measured text from report 1: drift up to 2 ulps at every gather of a normalizing struct, and the seed's projection; no validating throw, since the stepper advances no struct.
  - Add: "D-506 refused a `SizedVector` over a `Vector` because the array arm rebuilt its storage at every gather, and because `retype` threw on it. With no array arm, the first is gone and `:scalar_bound` claims the second."
  - Add, for C's half: "The operating point converted each root input to the seeded cell through `convert`, which calls a `FieldVector`'s constructor at the `Dual` and has no method for a plain parametric struct. The store's lift does neither."
  - The `Number` sentence: "takes `zero`, its owner's word; where the owner defines none, Base's fallback `convert(T, 0)` calls the type's constructor, framed as the owner's code."
- **Rejected.**
  - Add: "*The static-array clause kept:* it refused, as mutable, an immutable type the walk stores whole by reference."
  - Add: "*A `FieldVector` addressed by index:* names, selectors and the descriptor would each spell one type two ways."
  - Add: "*The seed's write by leaf (R9):* left to the increment where an address resolves to a location in the table."

## Handed on
1. **The seam at conditions.jl:522:** a ruling on reading (i) or (ii). An allocation-free lift for trim's `Authored` site at :766 if (i) is ruled.
2. **The `about`-form pin in test_linearize.jl's lift testset** stays `:unconvertible` until :522 is settled. The test "an authored value of another type is converted once, at Float64" waits with it.
3. **Mutants still owed:** `_embed` replaced by `convert` at :522, and the `about` test.
4. **The rebase** onto the walk refusals' review fix, when its hash arrives.

Notes: section 7 of `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_notes.md`. I made no commit and no edit under `design/`.
