Leg 2 is part done. Items 1, 2 and 5 are built and tested, and their code map sentences are in. I stopped at item 3, as ruled: one pinning test cannot serve both kinds of root input without a new rule (evidence below). Item 4 waits on item 3. The gate, the examples' runner and the final patch are held until item 3 is ruled.

The worktree is at da0b68cb with leg 1's diff reapplied (leg1.patch). Nothing is committed. An interim diff is at /Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_fix_probes/walk_refusals_fix_interim.patch: 288 lines over seven files, not the final patch. Notes are in /Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_fix_notes.md.

**Item 1, the refusal (`src/build.jl`, `_check_wires`)**
- **Where:** in the root-input loop, as an `elseif` after the bound clause on abstract co-consumers, as the throwaway had it. I found no better place. The grouping now carries each consumer's entry at the marker (`marker_types`), so the loop reads no index back into `draft`.
- **Payload, as ruled:** `producer_path = ""`, `producer_port` the root face's name, `leaf = nothing`, `declared` the entry at the marker, `observed` the root input's type.
- **No tier test and no `Pinned` test, on purpose.** `contract_at` reads a discrete entry as written and a `Pinned` entry as its declaration. Either way the marker entry equals the `Float64` entry, which the bound clause has just admitted, so the marker check cannot fail for them. Both tests would be dead code, and their two mutants are equivalent: they cannot go red. A comment at the site says so. The cures test pins that a discrete or `Pinned` abstract co-consumer builds.
- **The function's header comment** now names "both clauses on its abstract co-consumers", reflowed to the file's width.

**Item 2, the message (`src/diagnostics.jl`)**
- A branch on `isempty(d.producer_path)` inside the new arm, in your wording. It renders "`d/q` is declared AbstractVector{T}, which walks with the activation, but root input `in` takes BP{Float64} from its concrete consumers, which pin it, and no type walks from it — mark the entry `Pinned`, or declare it so that the pinned type satisfies it at every activation (§6.1, §8.2, D-506)".
- **Each sentence holds at both raisers**, a root input pinned by a `Pinned` consumer and one pinned by a discrete consumer. The wire pass runs only on a clean walk (`isempty(diags) || throw` ahead of `_check_wires`). So any unpinned continuous concrete consumer has already been refused as `:scalar_bound`, and every concrete consumer left pins, by `Pinned` or by tier. The cures build in both cases.
- The comment above `message` names the root case.

**Item 5, tests**
- **`test/test_build.jl`** gains the fixtures `FloatBoundPair{T<:AbstractFloat} <: FieldVector{2,T}` and `cofed(c, d)`, one root input fed to two consumers. Neither is an `AbstractComponent`, so the `Dual` sweep is unchanged.
- **New testset:** "an abstract co-consumer that walks a root input no type walks from is refused as on a wire (§8.2, D-506)".
  - It covers the four shapes at nominal and at both activations, with kind, path, face, producer path, port, leaf, declared and observed.
  - The shapes: `Pinned` pair + `AbstractVector{Float64}`; discrete pair + `AbstractVector{Float64}`; `Pinned` `BoundTable` + `AbstractBoundTable{Float64}`; `Pinned` pair + `StaticVector{2,Float64}`.
  - The three cures build at both activations: `Pinned{AbstractVector{Float64}}`, a discrete `AbstractVector{Float64}`, and `AbstractVector{<:Real}`.
- **`test/test_diagnostics.jl`** renders the root branch. The assertions avoid the type's printed form, which depends on the printing module (a trap in `code_rules.md`).

**Code map sentences (`design/code_map.md`)**
- `src/build.jl`, wire-pass bullet: "An unpinned continuous abstract co-consumer of a root input takes the walk clause against its declared type, refused as `WalkingFaceAtFrozenEntry` with an empty producer path (D-506)."
- `src/diagnostics.jl`: the `WalkingFaceAtFrozenEntry` clause now ends "read off the payload, with a branch for a root input, which takes its type from the consumers that pin it (D-506)."
- `pinning_consumers`' sentence is untouched pending item 3.

**Totals and mutants**
- **Routed subset** under the sandbox flags: 4626 of 4626 (subset2.log), with build at 607. The `Dual` sweep is unchanged at 158 covered, 63 skipped, 118 refused.
- **Mutants:**
  - R22: red (606 of 607).
  - T1, "too" restored: red, two failures.
  - T2, D-506 dropped: red.
  - C1, root-input check removed: red, one errored.
  - C2, root branch of the message removed: red (mutants2b.py; the first pattern also matched `WireTypeMismatch`).
  - The tier-test and `Pinned`-test mutants were not run: those tests do not exist, for the reason under item 1.

**Item 3: why I stopped**
At a root input that walks, a consumer pins when its entry at T refuses the walked type W (`!_accepts_wire(E_T, W, T)`). At a root input with no walked type, W does not exist, so every formulation needs a stand-in. I took the walking test on unbounded twins of each root type (same shape, so W exists) as the reference. I set it against three candidates at the bounded root over 17 entries (f3b_one_test.jl/.out):
- **The present arm** (concrete pins, abstract does not): wrong for a `Pinned` or discrete `AbstractVector{Float64}`. The reference lists them; the present arm does not.
- **R, "the entry refuses its own walk to T":**
  - It matches every case your ruling names: the `Pinned` and discrete abstract co-consumers listed, `AbstractVector{<:Real}` with any marker or tier not listed.
  - It is wrong for an abstract entry whose bound excludes the scalar, `AbstractVector{<:AbstractFloat}`, with or without `Pinned`. The reference lists it; R does not.
  - R cannot replace the walking test at a root input that walks either. There, under D-168, `_root_input_cell` pins the cell for an `AbstractVector{<:AbstractFloat}` consumer, so R would leave `pinning_consumers` empty and the descriptor would print `pinned` false on a pinned cell.
- **S, "the nearest supertype of the root type that walks stands in for W":** it matches the bounded-scalar rows. It wrongly lists entries naming the root type's own constructor (the UnionAll `BP`, `Pinned{BP}`, `FloatBound`, its discrete form), which admit the declared type at any scalar. For a struct whose supertype is `Any`, every abstract co-consumer but `Any` would pin.

So two tests are needed: the walking test where W exists, and a rule of our choosing where it does not. R is the closest such rule. It differs from the reference only on entries whose bound excludes the scalar.

The new §8.2 paragraph is itself split on that entry. "The entries left either pin the root input, by `Pinned` or by their tier, or admit its declared type at any scalar" leaves an unpinned `AbstractVector{<:AbstractFloat}` unlisted. "A consumer pins it by the same test as at a root input that follows the scalar" lists it.

**What the rulings leave open**
1. **Item 3:** take R as the rule at a root input with no walked type, with the bounded-scalar entry as a recorded limit, or keep the present arm, or rule otherwise. The spec sentence needs to match whichever is chosen. Item 4's test, and R19 or its successor, follow from that choice.
2. **The tier and `Pinned` tests in item 1:** I left them out as dead code. If you want them for symmetry with the wire loop, their mutants will survive.
3. **A walkable root input:** if the new check ever fires there, which would take D-236's mixed case, the message would take the existing "frozen" arm, which is wrong for a root input. Neither the suite nor the examples fired it in leg 1's throwaway run.
4. **Still to run once item 3 is ruled:** the gate, the examples and the final patch.
