# The build's time on a large model, 2026-12-03

The pending item gave two points, 9.1 ms for the examples' aircraft under
`flight_modes` and 626 ms for a fleet of ten under one root, with the cause
unknown. This report times each step of the build on fleets of one to forty
aircraft and on four shapes of the same fleet, names the cause, and measures
a prototype that removes it. It then does the same for the first build of
a session. The probes, the prototypes' patches and each run's summary are in
`probes/`. The raw compile traces are not kept, since each of their lines
spells the root's type.

The findings, in the order of their weight:

- **The count of components drives the growth, through the wiring's
  lookups.** `terminal_producer` finds a level and a parent by linear
  search, and the parent search joins a path string for every child of every
  level. One call costs 7.8 µs and allocates 15 kB on the fleet of ten, and
  its cost doubles with the count. A level's width does not matter. Section
  2.
- **The root inputs' count multiplies it in one pass.** `cell_layout` scans
  every input face of the model once per root input, and resolves each one.
  With root inputs, faces and the lookup's cost all following the count,
  that pass grows with the cube. It takes 83% of the build at ten aircraft
  and 98% at forty. Sections 1 and 3.
- **A prototype brings the build to near linear.** Tables for the lookups
  and one pass for each of two scans take the fleet of ten from 614 ms to
  104 ms and the fleet of forty from 32.5 s to 0.44 s. Its builds are
  identical to the snapshot's on twelve models. Section 4.
- **What remains is linear: the tree walk, where half the build is
  method-table questions.** A build asks `_declares` 67 times per component or assembly,
  at 1.8 µs a call. Section 5.
- **The first build of a session takes about 3.5 s at one aircraft, 14 to
  15 s at ten and 5 s at twelve.** The growth is LLVM's time on four
  methods that move the root by value, and it ends where the root passes
  32 kB and Julia stops storing it inline. Half is the fleet's own wire
  function. The other half is two sites of the framework, and a prototype
  removes both. Section 6.

Section 7 lists what a fix touches in the design and what was not measured.
Nothing in `src/`, `test/`, the spec or the log changed.

Every figure is from Julia 1.13.3 on an Apple M4 under macOS, with
`--startup-file=no -t 1`, on a snapshot of `5b01ad83` copied out of the
tree. Times are milliseconds, the best of five warm runs unless a table
says otherwise. Other sessions ran test gates on the machine throughout,
with a load average near 7 on ten cores. A build is
`build(root; activations = (Float64, ProbeDual))`, as in the item. The
item's two points came out again, 9.05 ms and 614 ms.

## 1. The steps on the wide fleet

The fleet is the one of the cursor report's `ab_aircraft.jl`. One root holds
`n` aircraft and passes every aircraft's five inputs through, so the root
has `5n` root inputs. One aircraft is 33 components over 9 assemblies with
66 input faces. `probes/scaling.jl` calls the build's passes in `build`'s
own order and times each. The steps' sum matches the whole build within 4%.

| step | 1 | 2 | 5 | 10 | 20 | 40 | order |
|---|---|---|---|---|---|---|---|
| components | 33 | 66 | 165 | 330 | 660 | 1320 | |
| the whole build | 9.05 | 22.2 | 115 | 614 | 4207 | 32497 | 2.95 |
| `flatten_tree!` | 5.73 | 12.1 | 31.6 | 66.2 | 135 | 312 | 1.21 |
| `_check_wires` | 0.54 | 1.10 | 3.51 | 9.45 | 29.3 | 105 | 1.85 |
| `_outputs` | 0.23 | 0.55 | 2.01 | 5.93 | 20.2 | 73.5 | 1.86 |
| `cell_layout`, nominal | 0.52 | 2.88 | 38.0 | 292 | 2277 | 18264 | 3.00 |
| `probe_stage2`, nominal | 0.68 | 1.44 | 4.59 | 12.0 | 36.7 | 135 | 1.88 |
| `cell_layout`, `ProbeDual` | 0.43 | 2.17 | 27.0 | 212 | 1678 | 13245 | 2.98 |
| `probe_stage2`, `ProbeDual` | 0.34 | 0.67 | 2.03 | 5.03 | 14.4 | 46.8 | 1.70 |
| every other step | 0.55 | 1.00 | 2.50 | 4.79 | 9.39 | 18.7 | 0.99 |

The order is the exponent between the last two sizes,
`log(t40 / t20) / log(2)`. Four passes grow faster than the count.
`cell_layout` grows with the cube, and `_check_wires`, `_outputs` and
`probe_stage2` with the square. Every other step is linear: the
declarations, the stores, the workspaces, the stage-1 probe, the event
probe, the trial binding and the `Structure`'s construction.

## 2. The cause

`probes/profile.jl` profiles the build of the fleet of ten. 78% of the
samples sit in one chain: `cell_layout`, `_root_input_cell`,
`terminal_producer`, `_parent_index`, `_join`.

`terminal_producer` resolves a face to its producer over the level rows'
wires (D-315). Each hop of the walk makes three searches.

- `_level_index` scans the level rows for a path.
- `_parent_index` scans every level's children and joins the level's path
  with each child's segment to compare it. On the fleet of ten that is up
  to 420 strings a call.
- `_wire_into` scans one level's wires.

So one call costs time in proportion to the model's components and
assemblies, times the hops of the route. On the fleet of ten it takes
7.8 µs and allocates 15 kB, averaged over the 660 input faces. `index_of`,
which finds a component's index by path, is a linear search too, at 0.37 µs.

The cubic pass is `_root_input_cell` in `src/build.jl`. `cell_layout` calls
it once per root input, and it scans every input face of the model and
calls `terminal_producer` on each, to collect the consumers of that one
root input. The figures agree with the profile. At ten aircraft it makes
50 × 660 calls per activation, 66,000 over the two, and 66,000 calls at
7.8 µs are 517 ms. The two `cell_layout` rows of section 1 sum to 504 ms.

The quadratic passes hold one lookup per face or per component.

- `_outputs` calls `terminal_producer` and `index_of` once per feedthrough
  face. Its Kahn loop also copies the set of unplaced components once per
  placed one.
- `probe_stage2` calls both once per input, through `_probe_input`.
- `_check_wires` calls the draft's `index_of` once per wire, and scans every
  connection once per root input.

D-315's rationale measured the resolution on a fixture of sixty primitives
over twenty-one levels: one resolution of every input face took a quarter of
a millisecond, and it counted about six such passes per build and
activation. Both figures hold at that size. At 330 components one pass costs
5 ms, and the layout runs one per root input, fifty of them.

## 3. Width, depth, root inputs and count

`probes/topologies.jl` builds four shapes of the same fleet.

- **wide**: one root over `n` aircraft, every input passed through.
- **shared**: the same root, with five root inputs fanned out to every
  aircraft.
- **deep**: a chain. Each level holds one aircraft and the rest of the
  chain, and passes both through.
- **tree**: a balanced binary tree of groups, every input passed through.

The widest level has 8 children in every shape but the wide and the shared
at sixteen, since the aircraft's own cascade has 8. Times are the best of
three.

| shape | n | components | root inputs | depth | build | `terminal_producer`, µs a call |
|---|---|---|---|---|---|---|
| wide | 4 | 132 | 20 | 4 | 77.7 | 3.1 |
| wide | 8 | 264 | 40 | 4 | 361 | 6.7 |
| wide | 16 | 528 | 80 | 4 | 2305 | 12.2 |
| shared | 4 | 132 | 5 | 4 | 45.1 | 3.1 |
| shared | 8 | 264 | 5 | 4 | 121 | 6.0 |
| shared | 16 | 528 | 5 | 4 | 316 | 12.3 |
| deep | 4 | 132 | 20 | 6 | 74.6 | 3.6 |
| deep | 8 | 264 | 40 | 10 | 445 | 7.8 |
| deep | 16 | 528 | 80 | 18 | 3649 | 19.6 |
| tree | 4 | 132 | 20 | 5 | 74.7 | 3.2 |
| tree | 8 | 264 | 40 | 6 | 406 | 7.1 |
| tree | 16 | 528 | 80 | 7 | 2811 | 15.1 |

Three readings follow.

- **The count sets the lookup's cost.** One call costs about 3, 6 and 12 µs
  at 132, 264 and 528 components in every shape. A level's width does not
  enter: the shared fleet and the tree pay the same per call as the wide
  one.
- **Depth adds hops.** At sixteen aircraft the chain pays 19.6 µs a call
  against the wide fleet's 12.2, and builds in 3.6 s against 2.3 s. The
  chain's wires also grow with the square of its depth, since each level
  passes every deeper input through again: 2659 wires at sixteen against
  1167 at eight.
- **The root inputs set the layout's multiplier.** With five root inputs
  the fleet of sixteen builds in 316 ms, against 2305 ms with eighty. The
  shared fleet's layout still grows with the square, from 5.6 ms to 79 ms
  per nominal activation between four and sixteen aircraft.

So the item's candidate, one wide level's wiring, is not the cause. The
passthrough matters only through the root inputs it creates.

## 4. A prototype

The prototype lives on copies of the snapshot, in two steps. Its patches
are `probes/prototype_a_lookups.patch` and `probes/prototype_b_scans.patch`.

- **A, the lookups.** `Structure` gains four tables built at construction:
  component path to index, level path to row, child path to its parent's
  row, and per level a consumer's wire to its producer. `_level_index`,
  `_parent_index`, `index_of` and the wire search of `terminal_producer`
  read them. Resolution stays a function over the rows.
- **B, the scans.** `cell_layout` groups every root input's consumer types
  in one pass over the faces. `_check_wires` does the same for the root
  types, and reads a producer's index off a local table.

| the whole build | 1 | 2 | 5 | 10 | 20 | 40 | order |
|---|---|---|---|---|---|---|---|
| the snapshot | 9.05 | 22.2 | 115 | 614 | 4207 | 32497 | 2.95 |
| B alone | 8.40 | 18.9 | 51.4 | 116 | 292 | 825 | 1.50 |
| A alone | 9.54 | 19.7 | 57.7 | 139 | 362 | 1123 | 1.63 |
| A and B | 9.41 | 18.0 | 44.6 | 104 | 191 | 436 | 1.19 |

Each step alone removes the cube and leaves a square. B alone leaves the
layout, `_outputs` and `probe_stage2` at the square, each one lookup per
face. A alone leaves the layout's scan per root input. Together they leave
no pass above an order of 1.2.

With both, `terminal_producer` costs 0.08 µs a call on the fleet of ten,
against 7.8 µs. The four shapes at sixteen aircraft build in 160, 157, 255
and 183 ms, best of seven, against 2305, 316, 3649 and 2811 ms.

The model's construction past the build gains from A too, since `compile`
reads each input's address through `terminal_producer`.
`Model(build; Δt_frame, Δt_base)` on the wide fleet takes 4.0, 10.0 and
28.3 ms at four, eight and sixteen aircraft on the snapshot, and 3.0, 6.2
and 12.2 ms on the prototype.

`probes/equiv.jl` digests everything a build produces: the root inputs and
their types, the outputs with the execution order, the events, and per
activation the layout, the products and the pinning consumers. The digests
of the snapshot and of the prototype are identical on the four shapes at
one, three and six aircraft. The suite passes on the prototype with both
steps, 11571 tests of 11571.

## 5. What remains

With both steps the steps of the fleet of forty are these.

| step | time | order |
|---|---|---|
| `flatten_tree!` | 326 | 1.16 |
| `probe_stage2`, both activations | 35.2 | 0.99 |
| `cell_layout`, both activations | 19.2 | 1.00 |
| `_check_wires` | 18.3 | 0.98 |
| `_outputs` | 10.9 | 1.21 |
| every other step | 19.6 | 1.0 |

`_outputs` keeps its Kahn loop, which is still a square with a small
constant.

`flatten_tree!` is now three quarters of the build, and it was already 63%
of one aircraft's build on the snapshot. Its profile is dominated by
`_declares`, the test of whether a component's type declares a function,
which asks the method table with `hasmethod` and `which`.
`probes/count_calls.jl` counts the calls on a copy that carries two
counters.

| model | components and assemblies | `classify` calls | `_declares` calls |
|---|---|---|---|
| one aircraft | 42 | 218 | 2765 |
| ten, wide | 421 | 2241 | 28138 |
| twenty, wide | 841 | 4481 | 56268 |
| sixteen, deep | 687 | 4208 | 50000 |

A build classifies each component or assembly 5.3 times and asks
`_declares` 67 times for it. One call costs 1.8 µs, so the fleet of ten
spends about 50 ms of its 104 ms there, and one aircraft about 4.9 ms of
its 9.4 ms. The fleet of ten holds 421 instances of 26 types, and the
answer depends on the type alone. This cost is linear in the count, so it
is no part of the growth the item asks about.

## 6. The first build of a session

A first build compiles, and the tables above are warm. `probes/first_build.jl`
and `probes/first_build_wires.jl` run one process per case under
`--trace-compile-timing`. Each loads the packages, trims and linearizes one
aircraft, builds one aircraft's tree and then the fleet's, and times the
first build and the second. Flushed marks split the trace by phase. Times
are seconds, and every row is a single run.

| aircraft | first build | compiling | in methods that name the root's type | second build |
|---|---|---|---|---|
| 1 | 3.5 to 4.8 | 3.6 | 0.15 | 0.015 |
| 5 | 10.2 | 10.0 | 5.8 | 0.14 |
| 10 | 14.0 to 15.7 | 13.8 | 9.95 | 0.67 |
| 12 | 5.06 | 4.07 | 0.23 | 1.10 |
| 14 | 5.61 | 4.01 | 0.20 | 1.62 |
| 16 | 6.58 | 4.28 | 0.27 | 2.39 |
| 18 | 7.28 | 3.88 | 0.19 | 3.42 |
| 20 | 8.11 | 3.84 | 0.19 | 4.39 |

The first tree of one aircraft also costs 4 to 5 s before any build, most
of it `ControlSystemsBase.lqr` at 3.3 to 3.6 s.

### The base

The first build of one aircraft compiles 468 methods in 3.6 s, none above
0.19 s. Two thirds of that time are Redstone's helpers typed by the model's
contracts, `_bundle_values`, `_check_ports` and `_embed_ports` first. That
part does not grow with the fleet, whose aircraft share their types.

### What grows, and why it stops

The growth to ten aircraft is in four methods specialized on the root's
type. A `Group`'s type spells its children, so the root's type spells the
tree. It prints as 5,273 characters at one aircraft and 52,875 at ten.

| method, at ten aircraft | time |
|---|---|
| the fleet's own `input_wires` function, as `Base.grow_to!` over its generator | 4.2 to 5.2 |
| `Redstone.input_wires(::Group)` | 2.8 to 3.3 |
| `Dict{String,AbstractComponent}(::Pair{String,<root>})` | 1.4 |
| `Pair(::String, ::<root>)` | 1.1 |

At twelve aircraft the same four compile in 0.23 s together. The turn is
the root's size in bytes. A `Group` is an immutable value that holds its
children inline, and one aircraft is 2992 bytes. Julia stores such a value
inline up to a limit that lies between 29,920 and 32,912 bytes, and behind
a pointer above it. `probes/stage_of_compile.jl` times each compiler stage
of `Pair(::String, ::<root>)` on trees with no wires.

| aircraft | root, bytes | stored inline | inference | LLVM, raw | LLVM, optimized | native | first call |
|---|---|---|---|---|---|---|---|
| 2 | 5,984 | yes | 0.000 | 0.005 | 0.113 | 0.150 | 0.162 |
| 5 | 14,960 | yes | 0.000 | 0.011 | 0.267 | 0.511 | 0.548 |
| 8 | 23,936 | yes | 0.000 | 0.020 | 0.462 | 0.998 | 1.025 |
| 10 | 29,920 | yes | 0.000 | 0.022 | 0.556 | 0.983 | 1.015 |
| 11 | 32,912 | no | 0.000 | 0.001 | 0.001 | 0.002 | 0.001 |
| 20 | 59,840 | no | 0.000 | 0.001 | 0.001 | 0.002 | 0.001 |

Inference costs nothing at any size. The time is LLVM's, on code that moves
the root by value, about 0.1 s per aircraft and per method. Past the limit
the same method handles a pointer and compiles in 2 ms. So the cost follows
the root's bytes, not the count, and a model whose components carry more
data reaches the limit with fewer of them.

### The wire function's spelling

The fleet's wires are a function of the group. Five spellings of the same
wires give these first builds at ten aircraft, on the snapshot.

| spelling | first build | in methods that name the root's type |
|---|---|---|
| a closure over a generator and `Iterators.flatten`, the fleet's | 14.4 | 9.95 |
| a closure with a plain loop | 8.5 | 4.23 |
| a closure with one `input_passthrough` call, the idiom of `Group`'s docstring | 8.6 | 3.76 |
| a callable that takes the group under `@nospecialize` | 7.7 | 3.24 |
| plain pairs, no function | 7.1 | 2.68 |

About half of the growth is the fleet's own spelling. Plain pairs still pay
2.7 s, all of it the framework's.

### The framework's two sites

Two sites of the framework compile for the root's type.

- **The table of instances in `Structure`'s constructor.**
  `Dict{String,AbstractComponent}("" => draft.root)` builds a `Pair` typed
  by the root, and each later insertion calls `setindex!` with an instance
  of unknown type, which Julia compiles for its concrete type. The first
  build of one aircraft holds 22 such `setindex!`, the `Dict` and the
  `Pair`, 0.32 s together. At ten aircraft the root's two cost 2.5 s.
- **`input_wires(g::Group)`** and its two siblings, which call the wire
  function with the group.

`test_build.jl`'s specialization test counts the specializations of a list
of the declaration layer's functions (D-289). Neither site is on it. A
`Base` method typed by a component is no function of the layer, and a
`Group`'s wire declarations dispatch on the group by design.

Three prototypes were tried on the first site and one on the second. Their
patches are in `probes/`.

- **An empty `Dict` and one `setindex!`** removes the `Pair` and leaves a
  `setindex!` typed by the root, at 1.28 s.
- **A helper that takes the instance under `@nospecialize`**
  (`prototype_hold.patch`) changes nothing. `setindex!` is not inlined, so
  the call dispatches at run time on the instance's type.
- **A `Vector{AbstractComponent}` with a table of indices**
  (`prototype_vector.patch`) works. `push!` is inlined into its caller, and
  the first build compiles 24 fewer methods.
- **The three wire accessors taking the group under `@nospecialize`**
  (`prototype_wires_unspecialized.patch`), on top of the vector.

| spelling, at ten aircraft | snapshot | the vector | the vector and the accessors |
|---|---|---|---|
| the fleet's closure | 14.4 | 12.4 | 10.9 |
| a closure with a plain loop | 8.5 | 5.8 | 5.8 |
| a closure with one `input_passthrough` call | 8.6 | | 3.9 |
| a callable under `@nospecialize` | 7.7 | 4.6 | 3.9 |
| plain pairs | 7.1 | 4.0 | 3.8 |

With both, no method of the framework names the root's type, and three of
the five spellings build in the time of one aircraft. The one-call closure
is inlined into its unspecialized caller, so it never compiles for the
root. The two larger closures still do, at 1.7 s and 6.9 s, and that part
is the user's function.

The builds of the last prototype are identical to the snapshot's on the
twelve models of section 4, and the suite passes on it, 11571 tests of
11571.

## 7. What a fix touches, and what was not measured

The prototype's two steps differ in what they touch.

- **B touches the builder alone.** It changes two loops of `src/build.jl`
  and no artifact. It gives most of the gain at the item's size, 116 ms
  against 614 ms at ten aircraft, and leaves three passes at the square.
- **A adds derived tables to `Structure`.** §9.1 says
  that `Structure` holds no resolved table and that every resolution is a
  function over the wires, computed where it is read, and D-315 rejects a
  compiled form stored beside its declared one. A's tables are indexes of
  the rows by path and by consumer, not resolved faces, and resolution
  stays a function. Whether they pass D-315's rule is a ruling. The comment
  above `_level_index` in `src/structure.jl` also says the rows are few and
  that nothing there runs in a loop, which no longer holds. The lookups
  serve every other reader of the wiring too: `compile`, the readers, the
  port views, the tracer and the linearizer's pinning check.
- **The Kahn loop of `_outputs`** is a third, independent step, local to
  that function.
- **The method-table questions** of section 5 are a separate matter,
  linear in the count.
- **The two sites of section 6** are local, eight lines of `Structure`'s
  constructor and five of `src/assembly.jl`. Whether D-289's test should
  also count the `Base` methods typed by a component, and a `Group`'s wire
  declarations, is a question for the test.
- **The wire function's spelling** is the user's. What the documentation
  says of a wire function on a large root is open.

Not measured:

- A fleet above forty aircraft, and any model whose components differ.
- The cost of the linear searches by component path outside the build, in
  `src/conditions.jl`, `src/readers.jl` and `src/model.jl`. `init!` on a
  fleet's condition may grow with the square through them.
- The exact size at which Julia stops storing a value inline, and whether
  it holds on other versions of Julia.
- The first build of `Model` past the build, where `compile` types the
  executor by the model.
- x86. This machine cannot run it.
