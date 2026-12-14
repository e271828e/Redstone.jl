# Retiring signals that are not bits types

The user ruled on 2026-12-14 that a signal is a bits type. This report
records the ruling, the discussion behind it, and what an implementer needs
to start: the rulings still open, the inventory of what the change touches,
the machinery it simplifies, and the measurements. It was written by the
session that held the discussion, at `dae56a98`. Code is cited as
`file:line` at that tip.

The ruling is not yet in the spec or the log. The first item of
`../../pending.md`'s work order lands it. The patterns that replace a
reference signal are in `../../companions/bits_only_signals.md`.

## 1. The ruling

Every leaf of a port value is a bits type. A port type is refused when
`isbitstype` is false for it. Four kinds of value go.

- **A bulk-data handle**, an immutable struct with a reference to data
  frozen at build (§4.4, D-237). The data moves to the component instance.
- **A `Symbol`** (D-243). An enum replaces it.
- **A `Real` that is not a bits type**, such as `BigFloat` or
  `Rational{BigInt}` (D-513).
- **A static array over mutable storage, or with elements that are not
  bits types** (D-507).

Two rulings came with it.

- **A port type that subtypes `Function` is refused**, a bits closure
  included. A callable struct that does not subtype `Function` is an
  ordinary struct to the walk. Rejected: letting the walk open a function
  type as any struct. A closure's type has no name to declare, and a
  reassigned capture turns silently into a `Core.Box`.
- **The opaque leaf goes as a leaf kind.** The walk keeps two atoms, a bits
  `Real` and an enum. The stop flag is an enum and stays as it is.

What stays legal, because it is a bits type:

- A parametric field handle, such as a standard atmosphere set by five
  numbers. §4.4's function-valued signals survive for these. The walk opens
  such a handle as an ordinary struct, so its numbers follow the scalar.
- An abstract entry, such as `terrain = AbstractTerrainField`, which then
  admits any concrete bits handle (§8.2, D-078).

## 2. Why

The user's three reasons:

1. A signal carries information between components. A constant reference
   does not. Logged, it is one reference repeated at every boundary.
2. A varying entity can stay inside its component and answer queries
   through ports, so no reference travels.
3. A reference signal forces a second storage shape on the log.

What the discussion added:

- **The spec already draws this line for stores.** §7.3 requires an `s` or
  `m` store to hold bits types or a `Symbol`, places bulk data on the
  component instance, and says "the frozen-reference latitude stays with
  signals" (D-231). Signals are the one place where a reference is allowed.
- **A handle splits without loss.** §4.4 defines a bulk handle as bits
  parameters plus a frozen reference. The parameters stay a signal and the
  reference becomes instance data. The consumer still holds something it
  can query at any point it likes.
- **A table of bits types is plain bytes.** The log is mapped whole and a
  row's size is a sum of `sizeof`. Every signal can be a root input, be
  traced and be checkpointed by value. A snapshot can cross a process
  boundary as bytes, which the bridge and the process split would need.
- **The record gets shorter.** Section 5 lists the entries that go.

D-008 rejected resource injection as "a second composition mechanism,
invisible". The ruling adopts it for frozen data. It is a backdoor only if
the shared data is mutable, so the frozen rule moves from the signal to the
instance (section 4, ruling 3).

## 3. What is lost

| Removed | Replacement | What the replacement lacks |
|---|---|---|
| A bulk handle as a signal | Frozen instance data, shared by construction | One source by rule, and the dependency shown in the face graph |
| A handle with a varying number | A bits signal beside instance data | The pairing in one value |
| `Symbol` | An enum | An undeclared label |
| `BigFloat`, `Rational{BigInt}` | None | Nothing in use |
| A function type | A callable bits struct | An anonymous closure |
| A struct with an optional field | A flag beside the value, or `NaN` | The `Union{Nothing,T}` spelling |
| A large payload that changes | None | The door |

No row but the last loses expressive power. The last was legal only as a
new array per update, which allocates at every update.

Rejected middle grounds:

- **A log that skips reference cells, the contract untouched.** `series`
  would refuse a declared port, a `Symbol` mode would go unlogged, and all
  of the classification machinery stays.
- **Handles refused, `Symbol` kept.** `Mmap` refuses a `Symbol` too, so the
  heap blocks and the opaque leaf survive for one client.
- **Constant ports.** The build evaluates a reference-typed port once and
  delivers it from outside the table. It keeps the single source and the
  visibility. It is a new port class with its own evaluation tier, which is
  D-008's resource injection done by the framework.
- **Query by wire as the pattern.** A primitive that takes a position and
  returns the data. Its interface depends on the number of consumers, and a
  consumer cannot query inside its own computation. It stays available as
  ordinary modeling, and it is the last resort for a field whose bulk state
  evolves.

The case with no good answer is a field whose bulk state evolves and which
a consumer must query repeatedly inside one stage. Today's contract serves
it only through a new array per update, since D-344 already requires the
data behind a handle to be frozen. The companion's last section gives what
remains.

## 4. Rulings the increment still needs

1. **`Symbol` in the `s` and `m` stores.** D-231 admits it as the idiomatic
   mode label, and §11.2's remedy for seeing a mode in the log is to return
   it from `y_state`. A `Symbol` mode could then not be published.
   Recommended: remove it from the stores too, so that stores and signals
   follow one rule. The library's selector already takes an enum
   (`src/library/junctions.jl:348`). The user stated that a `Symbol` is the
   worse choice beside an enum, and has not ruled on the stores.
2. **A struct with a `Union{Nothing,T}` field.** It holds no pointer and is
   not a bits type, so the rule refuses it. Today it is an opaque leaf.
   Recommended: refuse it, with the flag or `NaN` as the remedy in the
   message.
3. **Shared instance data is frozen.** The rule that lets several
   components hold one grid is that nobody writes it during a run. §7.3
   says bulk data does not change between ticks and lives on the instance.
   I found no sentence that forbids writing it. D-344's rule on mutable
   caches moves here.
4. **The evolving bulk store.** Whether the spec records a large store that
   one component owns and publishes by double buffer as a guarded addition.
   Recommended: yes, one sentence, so that the closed door has a named way
   back.
5. **The refusal's reasons.** `IllegalPortType` has `:mutable`,
   `:primitive` and `:handle_at_root` (`src/diagnostics.jl:976`). The last
   goes. A type that is not a bits type and a function type each need a
   reason, or `:mutable` widens. The messages name the remedies.
6. **An enum block's first content.** A block of reals starts at zero and
   an enum has no zero. Recommended: the enum's first instance, which is
   the probe value's own choice (D-507), so that no block starts
   uninitialized.
7. **`Constant{V}`.** The library's constant source holds its value as
   instance data and is D-364's way to bring a bulk handle into a rig
   (`src/library/sources.jl:28`). Its `V` becomes a bits type by the port
   rule. D-364 then has nothing to govern.
8. **The descriptor's rows.** The rows for an opaque `Real`, an opaque
   `SArray`, a function type and `symbol` go (`src/descriptor.jl:317` to
   `:328`). The `opaque` marker stays for an abstract declaration and for
   an `SArray` whose size is left free. A writer that stops emitting a row
   breaks no reader, so I expect no bump of the format. To confirm against
   `RedstoneInspector.jl/design/descriptor_design.md`, whose table carries
   the rows, and its `constant-opaque` icon.
9. **The log's entry.** One new entry carries the ruling. Section 5 lists
   what it supersedes and amends.

## 5. Inventory

Counts are from greps at `dae56a98` and are a starting point. The brief
rules ask for a recount before any number enters a brief.

### The spec

Lines that mention a field handle, an opaque leaf, a `Symbol` value, bulk
data, a function-valued signal or the value-level constructor, by section:

| Section | Lines | What changes |
|---|---|---|
| §3.2 and §4's opening | 2 | |
| §4.1, immutable value semantics | 2 | "isbits is the common case, not the rule" becomes the rule |
| §4.3, what a port may hold | 9 | the opaque-leaf paragraph goes |
| §4.4, function-valued signals | 9 | the bulk clause goes, the bits handle stays |
| §6.1, connections and hierarchy | 2 | the routing sketch's `trn` is a bits handle |
| §7.3, stores | 8 | the latitude sentence, and `Symbol` under ruling 1 |
| §8.2, input contracts | 6 | abstract entries keep bits handles as their client |
| §8.2, root inputs | 3 | the handle refusal goes |
| §8.2, output contracts | 3 | |
| §8.2, the value-level constructor | 6 | the bulk clause goes (D-139, D-363) |
| §9.1, the structure step | 1 | |
| §9.5, exact match and embed-accept | 2 | one relation at a store and at a wire |
| §9.7, cell storage | 1 | |
| §9.8, allocation policy | 1 | the field-handle paragraph |
| §11.2, the log | 1 | "byte accounting is fuzzy" loses its handle argument |
| §11.2, output-device bindings | 1 | the logger's skip-or-summarize rule goes |
| §13.7, the library | 1 | the constant source and the test stub |
| §13.9, the descriptor | 3 | ruling 8 |
| §14.1, §14.4, §14.7, §14.9, §14.10 | 16 | conditions, selectors, residuals, mounting, the tap |
| Appendix A | 4 | "no mutable cache in a field handle" moves to instance data |
| Appendix B | 1 | |
| Appendix C | 4 | `IllegalPortType`, `IllegalStoreField`, the leaf refusal |
| Appendix D | 19 | the entries for the opaque leaf, the field handle and the signal rule |

### The log

Superseded in whole or in their main ruling:

- D-237, the opaque leaf.
- D-243, `Symbol` as an opaque leaf.
- D-364, the constant source for a bulk rig environment.
- D-513 and D-514, the `Real` that is not a bits type and its tap.

Amended:

- D-008. The handle pattern stays for bits handles. Resource injection is
  adopted for frozen data.
- D-139 and D-363, the value-level constructor's clause for bulk
  components.
- D-231, under ruling 1.
- D-263, whose pin of a mutable type's parameters loses its main client.
- D-264, the frozen opaque arrival at a wire.
- D-344. The signal requirement becomes bits types, and the cache rule
  moves to instance data.
- D-433, the descriptor's rows.
- D-507, the function type as an opaque leaf and the `SizedVector`.

To read before the entry is written: D-276, D-487, D-488, D-506, D-511 and
D-517 mention the terms in passing. D-137 and D-368 argue from a
snapshot's shared references.

### The source

| Site | What it does |
|---|---|
| `src/leaves.jl:22` | `_opaque`, the predicate |
| `src/leaves.jl:28` | `_atom`, which includes it |
| `src/leaves.jl:114` | `_unstorable_position`, with the `Symbol` carve-out |
| `src/leaves.jl:135` | `opaque_position` |
| `src/leaves.jl:386` to `:389` | `_leaf_values`, the `isbits` tests |
| `src/leaves.jl:415` | `_accepts`, the `at_wire` flag |
| `src/leaves.jl:430` | `_pin_hint`, the opaque message |
| `src/build.jl:456` to `:469` | the handle refusal at a root input |
| `src/build.jl:992` | `_walking_leaf`, the opaque case in its comment |
| `src/build.jl:1500` to `:1504` | the blocks' first content |
| `src/build.jl:1528` to `:1534` | the seed's second job |
| `src/readers.jl:461`, `:467`, `:475` | the `:opaque_leaf` refusal |
| `src/descriptor.jl:317` to `:328` | the kind rows |
| `src/linearize.jl:600` | D-514's tap |
| `src/diagnostics.jl:976`, `:1023`, `:2274`, `:2290` | reasons and messages |
| `src/assembly.jl:766` | the store check, `isbits(value) \|\| value isa Symbol` |
| `src/declare.jl:100`, `:128` | docstrings that state the store rule |
| `src/library/sources.jl:28` | `Constant{V}` |

`src/table.jl`, `src/checkpoint.jl`, `src/trace.jl`, `src/conditions.jl`
and `src/trim.jl` do not branch on a reference.

### The tests

About 160 lines mention an opaque leaf or the handle fixtures, most in
`test/test_build.jl`, `test/test_leaves.jl` and `test/test_readers.jl`.

- The field-handle coverage set, `test/fixtures.jl:1402` to about `:1500`.
- The `Symbol` fixtures, `test/fixtures.jl:1637` to `:1662`, and some 20
  `Symbol` declarations across eight test files.
- The function-typed fixtures, `test/test_build.jl:843`, and the
  `SizedVector` and bound-table fixtures at `:873` and `:878`.

Each refusal that replaces a feature needs its own test. The handle
fixtures can become the fixtures of the instance-data pattern.

### The rest

- **Companions.** `trim_environment_walkthrough.md` and
  `handle_walk_walkthrough.md` are built on bulk handles.
  `flight_case_studies.md`, `library_inventory.md` and
  `limited_integrator_variants.md` mention them.
- **The tutorial.** `docs/src/tutorial/tracker.md:431` converts a logged
  mode with `Symbol(…)`, which works on an enum. No page, example or
  docstring declares a `Symbol` mode or a handle.
- **`pending.md`.** The unordered item on log and trace persistence holds a
  sub-bullet on field-handle summarization, which goes.
- **The inspector.** Its source names no opaque or symbol kind. Its design
  files do (ruling 8).

## 6. Machinery that gets simpler

Beyond the deletions, four pieces have a shape that references forced.

1. **The acceptance relation has two modes.** `_accepts` takes `at_wire`
   because an opaque leaf is accepted by identity at a store and may be
   lifted at a wire (D-237, D-264). One line reads the flag
   (`src/leaves.jl:418`). Without opaque leaves there is one relation.
   Behaviour improves too. A handle built from literals under a `Dual`
   activation is refused today. A bits struct is lifted as any value is.
2. **The two walks must agree on where to stop.** A struct that holds a
   reference is itself the leaf, so the value walk tests `isbits` at each
   level. With bits types both walks recurse to a real or an enum.
3. **Storability is three predicates and depends on the site.** A handle is
   legal in a port and refused at a root input. One predicate then answers
   at every site, and under ruling 1 the store check shares it.
4. **The build's seed has a second job.** It is "also what leaves no handle
   cell unassigned" (`src/build.jl:1530`), which ties the seed to the
   refusal at a root input. That invariant goes.

Smaller: `retype`'s pin of a mutable type's parameters has almost nothing
left to govern, every leaf address resolves to a number or an enum, and a
copy between two tables is a plain memory move.

Unaffected: the per-type blocks and the generated gather and scatter
(D-162), `retype` by parameter substitution, `_walked_type`'s catch of a
bound that refuses the scalar, and the rebuild with `new` (D-507).

## 7. Measurements

All on the machine of the publication-garbage report, an Apple M4 under
Julia 1.13.5 with `-t auto`. The probes are in `probes/`.

**The fixture's table** (`terrain_table.jl`). The suite's terrain fixture
has one `Float64` cell and one handle cell. The wire adds none. The handle's
element is 16 bytes, stored inline. Every logged element shares the
component's grid. `Base.summarysize` of the blocks follows the reference
and returns the grid's 1.28 MB.

**A log's reference pages** (`reference_pages_gc.jl`). A heap block of
reference cells over 65 538 boundaries, timed after each boundary's write:

| Cells | Value | Rows per page | Young pause, median | Full pause, median |
|---|---|---|---|---|
| none | | | 0.08 ms | 7.4 ms |
| 10 | frozen | 65 538 | 0.08 ms | 7.8 ms |
| 100 | frozen | 65 538 | 0.09 ms | 8.5 ms |
| 1000 | frozen | 65 538 | 0.09 ms | 40.1 ms |
| 10 | rebuilt at each boundary | 65 538 | 1.37 ms | 12.2 ms |
| 100 | rebuilt at each boundary | 65 538 | 12.8 ms | 52.7 ms |
| 10 | rebuilt at each boundary | 512 | 0.11 ms | 11.9 ms |
| 100 | rebuilt at each boundary | 512 | 0.34 ms | 34.9 ms |

A frozen handle costs little. A value rebuilt at each boundary makes the
collector rescan the whole block at every young collection, which small
pages limit. These figures are what the retirement saves the log from
handling.

**A byte table against the blocks** (`byte_table.jl`). Each cell copied to
its neighbour, through the real `gather_cell` and `scatter_cell!` and
through one load and one store on a byte buffer:

| Cell type | Leaves | Blocks | Per cell, blocks | Per cell, bytes | First call, blocks | First call, bytes |
|---|---|---|---|---|---|---|
| `Float64` | 1 | 1 | 0.2 ns | 1.3 ns | 11 ms | 8 ms |
| `SVector{3,Float64}` | 3 | 1 | 1.9 ns | 1.6 ns | 60 ms | 4 ms |
| mixed struct | 6 | 3 | 1.2 ns | 2.0 ns | 67 ms | 4 ms |
| wide struct | 80 | 3 | 8.9 ns | 9.1 ns | 146 ms | 4 ms |

The first-call figures include the sweep's own compilation.

## 8. A door the ruling opens: the table as one byte buffer

With every cell a bits type, the table could be one byte buffer, each cell
loaded whole at its offset. It is not part of the retirement.

For it:

- Compile time per port type, by the table above. `src/table.jl` records a
  200-wide gather that compiled in 40 s and needed a function barrier.
- One table type for every model. The executor's chunks, the snapshot, the
  log and a device's handle would stop carrying the model's leaf types.
- An address is one offset, and `_cell_key` goes.
- Publication is one copy, a log row one byte range, and the mapped log one
  matrix whose type depends on nothing.

Against it:

- Unsafe loads. Today's gather already skips bounds checks. A typed block
  can only return its own type, and a wrong byte offset returns garbage of
  the expected type.
- Padding makes two equal tables differ in bytes, and each cell needs an
  aligned offset.
- It rewrites the table's core, whose layout D-162 chose by benchmark.

Run time is the same in both forms. Only two sites outside the table read
a block directly: the checkpoint's restore (`src/checkpoint.jl:121`) and
the scan of the stop flags (`src/sim.jl:589`).

## 9. Not verified

- Most of the spec's passages in section 5 were counted and not read.
- Whether a route through several assembly faces adds a cell. The fixture's
  local wire adds none.
- What the inspector shows of a component's instance data, which decides
  how much visibility the terrain dependency loses.
- Whether a closure's type name changes the layout's fingerprint between
  two sessions. It was one of the reasons to refuse function types.
- The compile cost of the byte table on a real model.

## 10. A shape for the increment

A suggestion, for the pipeline of `../../rules/increment_rules.md` to
confirm.

1. The rulings of section 4, put to the user in one round.
2. The docs commit: the spec's sections of section 5 and one log entry.
3. A prototype of the whole change in a scratch worktree, the gate run
   there. It is mostly deletion, so the prototype is likely the
   implementation.
4. The fixtures: the handle set rewritten on instance data, the `Symbol`
   modes on enums, and a test per new refusal.
5. The companions of section 5 and the inspector's design files.

The publication-garbage roadmap waits for it. Its step 1 then builds on a
table of bits types alone, and its notes say what that removes.
