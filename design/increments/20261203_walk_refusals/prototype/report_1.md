REPORT — "Placement refuses what the leaf walk cannot rebuild", prototype in /Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals (detached at 8f757f2b, nothing committed, nothing under design/ touched)

The shape follows your ruling: change 1 is withdrawn, and changes 2 and 3 are built as S1 rules them.

Gate green at 11643 of 11643 (11602 at 8f757f2b). Examples 344 of 344. Dual sweep 158 covered, 63 skipped, 118 refused, the same as at the tip.

Files:
- Final patch: /Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_probes/walk_refusals.patch (440 lines, equal to `git diff` in the worktree).
- Saved before removing change 1: /Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_probes/with_change1.patch (662 lines).
- Notes, milestones 1 to 6: /Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_notes.md
- Probes: /Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_probes/ (each .jl beside its .out).

Does change 2 or 3 depend on change 1? No. They share no helper and no call with it. After the removal, the routed subset passed (4594 of 4594), then the gate.

================================================================
1. READINGS
================================================================

R1. Where change 3's "leave alone what the mutability test refuses" sits.
- Reading taken: in `retype`'s recursion. A new predicate `_stored_mutable(P)` (a mutable type, or a concrete static array with a mutable field) takes the place of `ismutabletype(P)`. `_mutable_position` reads the same predicate. So a `SizedVector` over a `Vector` pins its parameters the way a mutable type does (D-263), and placement then refuses it as `:mutable`.
- Alternatives rejected:
  - (A) The full `mutable_position` test at the entry, in `retype_entry`. It fixes the four `SizedVector` cases, but `retype` still throws for every other caller: `_root_input_cell`, `pinning_consumers`, linearize's `u` tap, `_accepts_wire`. Also, the structure walk's `:scalar_bound` test at the marker would then refuse the `SizedVector` as `:scalar_bound` before placement could say `:mutable`. That contradicts S1.3.
  - (C) The full `mutable_position` test at every node of the recursion. It throws a `MethodError` on `Tuple{2}`, the size parameter of every `SVector`. The notes guessed this from the code; the probe confirms it.
- Probe: w02_retype_site.jl/.out. It also shows `fieldtypes(StaticVector{3,Float64})` throws on an abstract static array, which is why the predicate has an `isconcretetype` guard.
- Hunks under (A): leaves.jl's `retype` keeps `ismutabletype`; `retype_entry` gains the test; assembly.jl's walk test needs a `mutable_position` exemption; the root-input sites still throw for `Pinned{SizedVector}`.

R2. Where change 3's refusal is raised and how it gets its path.
- Reading taken: in assembly.jl's per-entry check during the structure walk, beside `:nested_marker`. Path, site and name are already in hand there. It is collected and ends at the walk's barrier, before `_check_wires` retypes anything at the marker.
  - It applies on the continuous tier, to an entry whose top (after a `NoFeedthrough` is stripped) is not `Pinned`.
  - The test is `_walked_type(Marker, P) === nothing`.
  - Payload: `declared` is the entry as written, `NoFeedthrough` included, as `:nested_marker` does. Position is `nothing`.
- Alternatives rejected:
  - Raise it in `_check_wires`. There `contracts_at` maps whole declarations, so a per-entry name would need a private carrier exception.
  - Raise it at each activation's `declarations`. Too late: the wire pass at the marker throws first, even on a Float64-only build (w04: "TB, wired port, Float64 alone").
- Probe: w04_cases.jl, `.tip.out` against `.out`.
- Hunks under the `_check_wires` alternative: the assembly.jl branch moves into build.jl's `_check_wires`, wrapped around `contracts_at(…, Marker)`.

R3. What the sites that retype a root input's type do when no type walks to `T`.
- Probe w04 found raw `TypeError`s at the tip beyond the notes' table. `Angle{T<:AbstractFloat}` is an isbits type whose bound refuses every scalar but a float.
  - A `Pinned{Angle}` root input: raw throw at the Dual, in `_root_input_cell`.
  - A discrete consumer of an `Angle` root input: same.
  - `Pinned{Table}` feeding an abstract walking entry `AbstractTable{Float64}`: raw throw in `_accepts_wire`'s abstract arm, at the marker.
  - A failed build's carried structure: raw throw in `pinning_consumers`, which `show` and the descriptor read.
  - w08: linearize's `u` tap on such a root input: raw throw in `_seeded_tap`.
- Reading taken: one helper, `_walked_type(T, P)`. It returns `retype(T, P)`, or `nothing` on a `TypeError`. Each site handles `nothing` as follows:
  - `_root_input_cell` returns the declared type. The walk has already refused every walked consumer entry, so every remaining consumer pins.
  - `pinning_consumers` counts a concrete entry as pinning (Pinned, or discrete by tier) and an abstract co-consumer as not pinning. It now computes the walked type once per root input instead of once per consumer face.
  - linearize's `u` tap: the existing meet invariant holds unchanged.
  - `_accepts_wire`'s abstract arm refuses. That is D-236's definition: no leafwise embedding exists. The result is `WalkingFaceAtFrozenEntry`.
- Alternative rejected: make `retype` total by returning `P` unchanged where the rebuild fails, i.e. pin the coupled type by rule. This is the log's third rejected alternative. Reasoned from the code, not probed: a `Pinned` consumer's entry at `T` is then the declared type, which `_accepts_wire` accepts. So `pinning_consumers` would report no pinning consumer: show and the descriptor would print it unpinned, and linearize's meet would accept a seed into a Float64 cell.
- Hunks under that alternative: leaves.jl's `retype` gains the try; the four call-site hunks in build.jl and linearize.jl go.

R4. Testing at the marker for every activation.
- Reading taken: the marker is the witness. The wire pass is the first retype that can throw, and for realistic bounds a type that rebuilds at `Marker <: Real` also rebuilds at a Dual.
- Limit: a bound such as `T<:AbstractFloat` is refused even though a Float32 activation could rebuild it. That case was already a raw throw at the tip, so nothing regresses.
- Alternative rejected: a test at each activation's scalar. It cannot run before the marker pass.
- No dedicated probe; w04's Angle rows show the refusal.

R5. The name `:scalar_bound`.
- `:coupled_bound` was too narrow: `Angle{T<:AbstractFloat}` has no coupling. The message names `Pinned` as the cure. Pinning both ends, or pinning by tier, builds at both activations (w04 and the build tests).

R6. The comment on `_mutable_position` that names `BigInt`.
- `ismutabletype(BigInt)` is true on 1.13.3, so the comment holds and stays. BigFloat is S4's question.

R7. Change 1's seams are withdrawn. Its probes are kept for the later `Expr(:new)` increment:
- w01_arms (the four arms and their `hasmethod` witnesses; the Char field);
- w01b_fieldvector_child (a FieldVector with only `T()` reaches StaticArrays' catch-all method, which throws "The constructor for … is missing!");
- w03_vararg (Vec3 and Flat3 are true witnesses at both activations; Splat3 builds through a vararg method; Narrow3 overflows at the Dual while `hasmethod` says true);
- w05_closure (see section 7);
- w04_cases.with_change1.out and with_change1.patch.

================================================================
2. THE SHAPE BUILT, PER FILE
================================================================

src/leaves.jl:
- New `_stored_mutable(P)`: `ismutabletype(P) || P <: StaticArray && isconcretetype(P) && any(ismutabletype, fieldtypes(P))`.
- `_mutable_position` reads it, so a `SizedVector` over a `Vector` is `("", P)`. The docstring says so.
- `retype` reads it in place of `ismutabletype`. The docstring says a static array stored in a mutable type pins, and that a bound refusing `T` throws a `TypeError`, which `_walked_type` reads.
- New `_walked_type(T, P)`: `retype`, or `nothing` on a `TypeError`.
- `_accepts_wire` becomes a function. Its abstract arm reads `_walked_type` and refuses where that is `nothing`. The docstring adds "where that type exists".

src/assembly.jl:
- In the per-entry loop, `:nested_marker` becomes an `if`, followed by an `elseif` that raises `IllegalPortType :scalar_bound` (continuous tier, top not `Pinned`, `_walked_type(Marker, P) === nothing`). The loop's comment names the new refusal.

src/build.jl:
- `_root_input_cell` calls `_walked_type` and returns `P_F` on `nothing`.
- `pinning_consumers` computes `walked_types` once per root input and, on `nothing`, counts the concrete entries as pinning.
- `cell_layout`, `place!` and `_activate` are as at the tip.

src/linearize.jl:
- `_seeded_tap :u` calls `_walked_type` in place of `retype`.

src/diagnostics.jl:
- `IllegalPortType`'s docstring line and reason comment gain `:scalar_bound`.
- A new message arm: "`<path>`: <site> declares <type>, which the leaf walk cannot retype: a bound among its type parameters refuses the scalar a `Float64` parameter takes at another activation — mark the entry `Pinned`, which keeps the type as declared at every activation (§8.2, D-263)". Add the new D number here once it exists.

test/imports.jl: adds `_walked_type`, `_port_type`, `pinning_consumers`.

test/test_build.jl:
- New fixtures, all names grepped free in both directions across test/, src/ and examples/: `SizedPair`, `AbstractBoundTable`, `BoundTable{T,A<:AbstractVector{T}}`, `FloatBound{T<:AbstractFloat}`, `emitted`, `Emits{P}`, `DProbed{P}`, `emitted_to`.
- The components are UnionAlls, so the Dual sweep does not see them; its counts are unchanged.
- Two new testsets, listed in section 4.

test/test_leaves.jl: pins added to the shape, retype and wire-relation testsets.

test/test_linearize.jl:
- Fixtures `BoundedPair{T<:AbstractFloat} <: FieldVector{2,T}` and `Decaying{P}` (a UnionAll).
- One pin added to the pinned-root-input testset.

test/test_diagnostics.jl: one entry in the kind roster and one rendering assertion.

Existing fixtures the checks refuse: none. With change 1 gone, `ZeroArgOnly`, its R6 pin, test_descriptor's `kinds_model` closure, Q4, WR{T} and the Char struct are all as at 8f757f2b. The Tuple clause of `MissingProbeValue` keeps its raiser, `Tuple{ZeroArgOnly,Float64}`.

================================================================
3. MEASUREMENTS (changes 2 and 3; w06_cost.out, w06_w07.out)
================================================================

All at (Float64, ProbeDual). The record's tip figures come from its own session (p04).

| | flight_modes, 33 components | fleet of ten, 330 components |
|---|---|---|
| warm build, best of 5 | 9.4 ms (record's tip 9.9) | 648 ms (record's tip 624) |
| `mutable_position` as built, over placed cells | 9.3 μs over 158 (record's tip 10.7) | 94.5 μs over 1580 (record's tip 100) |
| the walk's `:scalar_bound` test | 6.7 μs over 46 continuous entries | 67.6 μs over 460, about 0.01% |

- `retype`'s predicate swap and the `_walked_type` try at the root-input sites are not timed alone. They are inside the warm-build figure, which is within run-to-run noise of the record.
- First build of a fresh process, through `build` with `--startup-file=no`, `Longitudinal()` at (Float64, ProbeDual), three runs each: prototype 1.128 / 1.129 / 1.131 s, tip 1.124 / 1.127 / 1.123 s. That is +4 ms, 0.4%.
- Run time: nothing is added. The gate's allocation testsets pass: test_continuous "gate 1: stepping does not allocate", test_localization "gate 3" and "the frame loop allocates its publications and nothing else", and test_conditions' two `apply!` sets.

================================================================
4. WHAT THE TESTS PIN (each mutant applied and seen red; mutants.py, mutants.out, M0 the unmutated run green)
================================================================

test_build, "a static array stored in a mutable type is refused as mutable, at every site and at nominal alone (§4.4, D-237, D-263)":
- Pins: `SizedPair` at a wired port, a root input and a `Pinned` root input, at nominal alone and at both activations; `:mutable` at position ""; `SVector{2,SizedPair}` at "[1]".
- Mutants red: M1 (the storage read dropped from `_stored_mutable`), M2 (`_mutable_position` reads `ismutabletype` again), M3 (`retype` reads `ismutabletype` again).

test_build, "a walked entry whose parameters cannot follow the scalar is refused at the walk, and `Pinned` keeps it (§8.2, D-263)":
- Pins:
  - `BoundTable` on both wire ends gives two `:scalar_bound` refusals with path, site, name and declared type; a `FloatBound` root input gives one at `c/q` (face).
  - `Pinned` on both ends builds, with the Dual cell as declared.
  - A `Pinned` root input and a discrete-consumer root input keep `FloatBound(0.0)` at the Dual, and each names its pinning consumer by tier.
  - A pinned producer into an abstract walking entry is `WalkingFaceAtFrozenEntry`.
  - A failed build's carried structure reads through `pinning_consumers`.
- Mutants red: M5 (`_walked_type` rethrows), M6 (`_accepts_wire` admits where no walked type exists), M7 (the walk branch removed), M8 (the `!_is_marker` test dropped), M9 (the tier test dropped), M10 (`_root_input_cell` calls `retype`), M11 (no consumer pins where no type walks), M12 (`pinning_consumers` calls `retype`).

test_leaves, "the flat shape of a value type (§7.1)":
- Pins: `mutable_position` of a `SizedVector` over a `Vector`, of an `MVector`, and of a `SizedVector` over an `SVector` (nothing).
- Mutants red: M1, M2.

test_leaves, "the activation walk (§7.2)":
- Pins:
  - `retype` pins a stored-mutable `SizedVector`, at the top and inside an `SVector`.
  - A `SizedVector` over an `SVector` walks; an abstract `StaticVector` walks.
  - `retype` throws on `Diagonal{Float64,Vector{Float64}}` at the marker, and `_walked_type` reads that as `nothing`.
- Mutants red: M3, M4 (the `isconcretetype` guard dropped), M5.

test_leaves, "the wire relation with its abstract arm (§8.2, D-236)":
- Pins: `Diagonal` is refused at `AbstractMatrix{D8}` and accepted at `AbstractMatrix{Float64}`.
- Mutant red: M6.

test_linearize, "the pinned root input is refused naming its consumer…":
- Pins: a `Pinned` `BoundedPair` root input as a `u` tap is `:unseedable`, naming `("c", :continuous, Pinned{BoundedPair{Float64}})`.
- Mutants red: M13 (the tap calls `retype`), M11, M12.

test_diagnostics, kind roster plus rendering:
- Pins: the `:scalar_bound` message names the site, "cannot retype: a bound among its type parameters refuses the scalar" and "mark the entry `Pinned`".
- Mutant red: M14 (the arm removed).

All 14 mutants went red. None survived.

================================================================
5. GATE AND TOTALS
================================================================

| Run | Result |
|---|---|
| Gate at 8f757f2b, in the worktree | 11602 of 11602, 15m03s |
| Gate on the prototype | 11643 of 11643, 11m46s (+41) |
| Examples on the prototype (instantiated in the worktree) | 344 of 344 |
| Dual sweep, both trees | 158 covered, 63 skipped, 118 refused at nominal |

Both gates used code_rules' sandbox command.

================================================================
6. PROPOSED DOCS WORDINGS (D-506 assumed as the next free number; renumber on landing)
================================================================

§4.3, "What a port may hold". After "**A mutable type the walk meets in a port value is refused, and so is an opaque leaf surfacing as a root input** (…)", add:
"A static array stored in a mutable type counts as one, as a `SizedVector` over a `Vector` does ([D-506][d-506]). It is immutable itself, but its gather would read the storage it shares."

§8.2, the bullet "A mutable type's parameters pin by rule (D-263)." Add after it:
"So do those of a static array stored in a mutable type, which placement refuses ([§4.3][s4-3])."

§8.2, after "A mutable type the walk meets in an entry of either contract is `IllegalPortType` too (…)", add:
"**A walked entry whose type parameters cannot follow the scalar is `IllegalPortType`** ([D-506][d-506]). A bound among the parameters can tie one that walks to one that is pinned. An illustrative field handle `Table{T, A<:AbstractVector{T}}` holding a `Vector{Float64}` has such a bound, and so does a struct whose parameter is bounded by `AbstractFloat`. No type then walks to the activation's scalar, and the build refuses the entry at the structure step, naming its component and its face or port. `Pinned` keeps such an entry as declared. A root input that every consumer pins keeps its declared type at every activation."

Appendix C, `IllegalPortType`, after "`:marker_without_type` (…)", add:
"`:scalar_bound` (a walked entry whose type parameters a bound keeps from following the scalar, cured by `Pinned`, [D-506][d-506])"
Also extend `:mutable`'s gloss: "(with the dotted position of the mutable type, a static array stored in one included)".

Log:

### D-506 — Refuse a walked entry no type walks from, and read a static array's storage for mutability

**Status.** ratified

**Position.** The leaf walk refuses at build what it can neither retype nor store. The bundled rulings:
- A static array stored in a mutable type is a mutable type to the walk. Placement refuses it as `IllegalPortType` `:mutable`, and its parameters pin as D-263 pins a mutable type's.
- A walked entry whose type parameters a bound keeps from following the scalar is `IllegalPortType` `:scalar_bound`. The structure walk raises it, testing the entry at the marker scalar, with the component, the site and the name. `Pinned` keeps such an entry as declared.
- A root input from whose type no type walks keeps its declared type at every activation. Its concrete consumers are its pinning consumers.
- A pinned producer with no walked type, feeding an abstract entry, is decided on its declaration alone.

Amends D-236 and D-263.

**Spec.** §4.3, §8.2, Appendix C

**Rationale.** `retype` rebuilds a parametric type with its `Float64` parameters replaced. Where a bound couples such a parameter to one the walk pins, the rebuild throws a raw `TypeError`. A `SizedVector` couples its storage parameter to its element type, and so does a field handle holding a `Vector`. The wire pass retypes every continuous contract at the marker, so even a Float64-only build threw. The `SizedVector` was also never read for its storage: it passed the mutability test, and its gather would rebuild a `Vector`. Reading the storage makes it a mutable type, refused like an `MVector`, and its pinned parameters never meet the bound. For any other type no type walks to the scalar. The entry is refused where it is declared, and `Pinned`, the existing door for a type that must not walk (D-263), cures it. A root input every consumer pins has no walked candidate in D-168's meet, so it keeps its declared type, and its consumers are named as pinning, as before. D-236's abstract arm admits a pinned producer through a lifted form of it; where none exists, no embedding exists, and the wire is refused. Measured on 2026-12-03: the checks add about 0.01% to a 330-component build and 0.4% to a fresh process's first build. The probes are in `increments/20261203_walk_refusals/`.

**Rejected.**
- *An `isbitstype` rule at a root input:* the design refuses a non-isbits root input already, as `:handle_at_root` (D-237, D-243). A struct holding a `Char` is isbits, so the rule is not sufficient, and it would rule on the heap reals as a side effect.
- *Pinning a type that cannot be rebuilt, by rule, in place of refusing it:* the declared type would then stand in for the walked one. A `Pinned` consumer's entry equals it, so the consumer would read as not pinning, and the root input would read as seedable while its cell stays at `Float64`.

code_map.md:

`src/leaves.jl`, the sub-bullet on `retype_entry`/`retype` becomes:
"`retype_entry` … sits over `retype`, which replaces each `Float64` position by the scalar and pins a mutable type's parameters, a static array stored in one included (D-263, D-506). `_walked_type` is `retype`, or `nothing` where a bound among the parameters refuses the scalar. The structure walk's `:scalar_bound`, `_root_input_cell`, `pinning_consumers`, linearize.jl's `u` tap and `_accepts_wire`'s abstract arm read it."
The first bullet adds: "`mutable_position` reads `_stored_mutable`, a mutable type or a static array stored in one (D-506)."
The line "The wire relation `_accepts_wire`, with its abstract arm (D-236)" becomes: "… with its abstract arm, which refuses a producer with no walked type (D-236, D-506)." Add D-506 to the Spec list.

`src/assembly.jl`, after "its arm for a marker without its type and its not-a-type arm": add "and `:scalar_bound`, a walked entry no type walks from, on the continuous tier, tested at the marker (D-506)".

`src/build.jl`, the `pinning_consumers` bullet adds: "A root input no type walks from keeps its declared type in `_root_input_cell`, and its concrete entries pin it (D-506)." Add D-506 to the Spec list.

`src/diagnostics.jl`: add "`IllegalPortType`'s `:scalar_bound` (D-506)" to the mark's-arms bullet or its own bullet, and D-506 to the Spec list.

`src/linearize.jl` needs no change: its entry names `pinning_consumers` already.

================================================================
7. OUT OF SCOPE, AND WHERE TO RECORD IT
================================================================

For the later `Expr(:new)` increment's notes:
- (a) An isbits-capturing closure port (`let k = 2.0; x -> k*x end`) builds at the tip and dies at the first gather (`StepError{MethodError}`) (w05_closure). With `:new` it would rebuild. test_descriptor's `kinds_model` comment calls it opaque, but the walk opens it, as D-433 says. Change 1 refused it, and that fixture would have had to change.
- (b) A FieldVector with no positional constructor fails at the gather with StaticArrays' "constructor … is missing" error. The static-array arm still calls `P(args...)`, so `:new` in the struct arm does not reach it (w01b).
- (c) A positional constructor at Float64 alone (`FloatCtor`), on a wired port at the Dual, gives a raw `MethodError` from the stage probes' unframed `_embed`. At stage 1 that comes before placement (w04_cases.out). `:new` removes the call.
- (d) Narrow3: the vararg forwarding method on the concrete type overflows at the Dual (w03). `:new` makes this moot for structs.

Not examined: `retype_value` over an `x_init` holding a stored-mutable or unwalkable type. The state vocabulary should refuse it first. Candidate for pending.md if wanted.

Not done: the rebase on master's coming build.jl commit, which regroups `cell_layout`'s root-input loop and changes `_root_input_cell`'s signature. My build.jl hunks touch `_root_input_cell`'s first lines (`_walked_type`, early return) and `pinning_consumers`.

