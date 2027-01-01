# Code rules

The rules `src/` and `test/` are written to, read whole before editing
either: what holds across every file, the traps the code does not warn
about, the comment rules, the naming rules, how the suite runs, and how
performance is held. What the code still owes the design document is
`pending.md`.

## Every file

- **Nothing deviates silently.** Every construct a reader could mistake for
  the design's is in `pending.md`: in its two work lists, or in its
  deviation list, naming the shape in the design document it replaces. No tool
  can see a deviation nobody wrote down, so the diff review is what holds the
  rule.
- **`test/` does not mirror `src/`**, and the remainder is not to be
  "finished": `src/` is cut by layering, `test/` by property. `sim.jl` gets
  no `test_sim.jl`; `log`, `lifecycle`, `failures`, `localization` and the
  loop halves of `discrete` and `events` assert emergent properties of the
  layers cooperating, which no source file owns. `test_leaves.jl` and the
  library's files are the ones kept for a source file rather than a
  property: the leaf walk has no single consumer to own it, and the library
  is user material inside the package, with no property of its own to own
  it. Each file under `src/library/` has its `test_library_<group>.jl`, its
  components' allocation checks included, and `test_library.jl` keeps the
  library-wide sweeps.
- **Correctness is checked against analytically integrated references with
  a tolerance, never `==`**, and so are any two floats that separately
  compiled code computed (D-163). A test compares bitwise only where that is
  the claim: a clock's value, by the caveat under "Tests", or two runs of the
  same compiled code, such as a replay and its recording.
- **Every testset name states its property and cites the section it answers
  to.** Why a test asserts what it does is carried by the suite itself.
- **A docstring of an exported name follows `docstring_rules.md`**, whether
  new or edited.

## Authoring caveats

Traps the code does not warn about, each hit more than once while building.

### Declarations and shapes

- **declarations in a local scope never reach the framework.** Inside a
  `let`, a function body or a `@testset`, `y_state(::MyComp, (; x)) = …`
  binds a new local function, and the build sees a component that declares
  nothing. The periphery's traits, the device contract's four functions and
  the mapping conventions hit it identically, and a local `loop` crashes the
  device by name. Fixtures live at top level for this reason. Nothing names
  the trap. The build refuses the component as having no class to read
  (§8.5), and `DeadStage` does not reach it (§5.2, §9.3);
- **extending a declaration without importing it creates a local generic**,
  and Julia raises nothing. `DeclarationShadowed` catches it at the build
  (D-246), off a foreign binding of a D-220 name in the component's module.
  The local-scope case above is the one it cannot reach. A declaration new
  to the package says whether it joins that §8.1 family;
- **bareness is read off a `Keyed`'s field `bare`**, never off its names or
  a name list of length one. A bare `y_types` and a named
  `(y = T,)` have the same names and values, so a test of `length(names) == 1`
  reads a one-field named store as bare. A `Keyed` holds what a declaration
  returned, its names and values in vectors, and everything that reads by name
  takes it. `Declared` and `Decls` hold a contract so and a store as its author
  wrote it, which `_keyed` turns into one. The
  headless sugar follows the declared shape. A one-field named store and a
  primitive with one named output refuse a headless address, and a bare
  payload, as `:store_shape` or `:port_shape`;
- **a store is present iff it is not `nothing`** (§5.2). `isempty` is no
  presence test, since an empty `SVector` is a declared store;
- **`SMatrix{N, M, T}` is abstract**, since the length is a fourth parameter.
  A field typed so boxes in every stage body, while the model still builds and
  linearizes. A static `hvcat`, `[A B; C D]`, allocates about 1 KB per call.
  `vcat(hcat(…), hcat(…))`, `exp` and `SOneTo`/`SUnitRange` slices allocate
  nothing.
- **`Simulation{M}` is abstract**, since the table's type is a second
  parameter (D-537), and so are `DeviceHandle{B, G}`, `DataPlane` and
  `Published` without theirs. A field or a container typed so boxes, and a
  snapshot read through it comes back untyped. Take the whole type as a
  parameter, as `LoopHooks{S<:Simulation}` does.

### Source

- **a callee that needs one more value takes it as an argument.** Never add
  a field to a container the callee already holds so the value can be
  reached without one: that is how the plane came to hold the executor's
  table and the cursor the loop's stop hit (§12.6, D-261). A struct holds
  what it owns or must retain across calls. One exception stands. A writer's
  `InputPort`s hold the table blocks their faces lie in, since the drain's
  dynamic call would box a `SignalTable` argument (§11.4, D-558);
- **an artifact holds declared facts; compile at the consumer, once.** A
  compiled form stored beside its declared one (the schedule's vectors
  beside its rows, an ignore mask stored on the policy beside its paths) is
  a second home with no enforcer but the constructor. `Layout` is the one
  home for address facts (§9.2, D-261);
- **a walk over a tuple whose width a model sets is a generated unroll**
  where it runs in the loop or in a service, through `_unrolled` or
  `_unrolled_tuple` in `table.jl`. A walk that runs once per build or per
  attach is exempt. Two Julia thresholds make a walk that is not a generated
  unroll allocate. A `Base.tail` recursion allocates at every call once the
  tuple passes 32 elements. `map` over a tuple of 32 or more falls back to a
  `Vector{Any}`, dispatches per element and returns a type that is not
  concrete. A splat of a tuple past 32 can allocate too, so a value is built
  from the tuple, never from its splat. §9.7 rules this for the executor's
  walks alone, and D-289 records why the rule stops there;
- **code that runs once per build takes a component, an assembly or the root
  unspecialized**: `@nospecialize` on the argument, and
  `Base.@nospecializeinfer` on the walk's entry points `build`, `flatten_tree` and
  `_walk!`. A closure created per component never captures a local that
  holds the instance, because a closure is a type per type of the locals it
  captures. It captures the `@nospecialize` argument itself, which it stores
  untyped, or reads the instance from an entry's field.
  Code the executor runs stays specialized (§9.7, D-289);
- **a generator whose statements read a type parameter builds them in a
  `for` loop.** A comprehension or a `map` that captures the type is compiled
  again for every type. A helper that a generator calls on a type takes it
  with `@nospecialize`, not through `where {P}`, and walks its fields by
  index, since a loop over `fieldtypes` compiles per length
  (`design/reports/20261221_generator_compile/report.md`);
- assert a store's type on the `Ref` — `(v[ci]::Base.RefValue{S})[]` — never
  after `[]`, which boxes 16 bytes;
- **a type's printed form depends on the printing module**, so never
  interpolate one into a name a test or a trace compares (`string(typeof(x))`
  reads `Pad` from `Main` and `Main.RedstoneTests.Pad` from the test module).
  Every payload field and writer label naming a *user* type goes through
  `_typename` (`diagnostics.jl`), which is `nameof` and so module-independent.
  Three kinds of site print a type in full, parameters included. They are a
  refused argument's type in `trim.jl` and `linearize.jl`, the `Model{T}` of
  their `:non_nominal` refusals, and a column's leaf type in `show.jl`'s
  `Series` table. `Symbol(::Type)` has the same dependence, so key blocks
  with `_cell_key`;
- **an empty comprehension can be a `Vector{Union{}}`**, as over the `pairs`
  of an empty `NamedTuple`, and JSON.jl encodes one as `{}`, not `[]`. A
  vector the descriptor writes is typed where it can be empty (§13.9);
- the services' keyword is `t0` (the design document's signatures, D-110), while
  the concept and `Clock`'s field stay `t₀`. Don't unify them;
- **the interrupt mask's traps are written at its sites.** The comment above
  `_advance!` in `sim.jl` says how a `try` exit treats the sigatomic count
  and how a mask is verified. Those above `interrupt_self`
  (`test/fixtures.jl`) and `interrupt_parked` (`test/test_devices.jl`) say
  where a real SIGINT lands and what an injected one cannot prove. Read them
  before moving a mask or writing an interrupt test. They are the long trap
  comments the comment rules admit;
- **what the build's probe checks of a return, the run checks too.** A return
  can change its type or its keys with the state, and the probe sees one. The
  check is on the type, so it folds away in a step (`_check_handler_keys`,
  and a guard's in `_commit!`);
- **compiled code never calls a function that others extend on a value of
  unknown type.** A method that a user or a package adds to it throws the code
  away, with all its callers. This covers declarations, device methods and Base
  functions. Assert the value's type, as in `String(nameof(fn))::String`. Where
  it cannot be known, call through `invokelatest`, assert the result and point
  to `_as_type`'s comment, but never in a step, since the call is slow and can
  box. The package adds no method to a Base function on a type of types either.
  Do not reshape an expression to avoid a small loss. Some package will always
  get through, and a loss costs compile time once a session, never a result.
  `test_precompile.jl` guards the large ones;
- **a dynamic call slows down where one call site meets many types.** The walk
  over the chunks therefore spreads its calls over several sites. A change
  there is timed up to 300 distinct component types, since 64 show nothing;
- **"every call site" takes two greps**, the direct call and the function
  passed as an argument, and a field's readers likewise (`\.id\b`). `\b` does
  not close after `!`, so grep `run!\(`. `set` is an English word in half
  the docstrings, so grep `set\(` and `\bset,` for the condition leaf.

### Tests

- **a test never passes by timing.** It parks on a condition and asserts
  against that, never after a `sleep`. A claim that no deterministic park
  exists is checked by listing every lock wait on the path, `_shutdown!`'s
  catch arm included. A user `shutdown!` waiting on a condition, then the
  `_request_stop!` it calls, parks twice on demand;
- **a device-ended run has no set length.** Under `run_to_device_stop!` the
  loop free-runs until the device task acts, and a slow start has taken it
  past 65,536 boundaries on a CI runner. A test over such a run asserts
  nothing that depends on its step count. One that reads a delta off the
  log passes `log_max = Inf` to its `init!`, since a thinned log keeps
  `totals` and drops the one boundary whose status carries `recent` (§11.8);
- a test that blocks on a read (a socket, a channel) waits through a
  spawned task under the bounded wait; otherwise the mutant that drops
  the close hangs the gate past its timeout instead of failing it;
- **a mechanism that depends on the thread layout is never pinned by
  `Int(Threads.nthreads() < n)`.** At `-t auto` that is `== 0`, and the
  mechanism can vanish unnoticed. Make the run tight on every layout by
  rostering `Threads.nthreads()` claimless probes and calling it through
  `Threads.@spawn`, which puts the loop in the pool counted, and assert the
  exact count and payload. A test of something else may count the layout's own
  `ThreadBudget` warning, off `threads_for_run()` (`test/utils.jl`), so that it
  passes under `-t 1` too;
- **an allocation check on a long run measures past 1000 steps.** A dynamic
  read of an `Int` field, off a `@nospecialize`d or `Any` value, returns a
  boxed `Int`. Julia caches those boxes only in -512..511, so the read
  allocates 16 B from 512 on;
- **an allocation check reads through `allocated_bytes`** (`test/utils.jl`),
  never through a bare `@allocated`. The bare macro drops the call's
  result, and the compiler then deletes a call that does nothing but
  allocate it, so the check reads 0 and proves nothing. The function reads
  one call and passes its keywords on. The test therefore warms the call
  up first and sets up the state it means to read. A type as the callee or
  as an argument reads the boxes of a dynamic call, so such a call is
  wrapped in a function.
  `test_executor.jl`'s first testset pins the function on a call that only
  allocates its result, on the same behind a keyword, and on a clean one
  that returns a value;
- **a test's clock value is the float nearest its exact instant**, bitwise:
  `Float64(t₀ + n * Δt_base)` in exact arithmetic for a due instant, and the
  span's exact start plus `i` exact steps for a fixed step's end inside a span
  (D-445, D-449, D-456). With nothing discrete a fixed step's end is
  `Float64(t₀ + k * h_max)`. From an exact origin a typed decimal at such an
  instant is that float; `k * Float64(h_max)` is not, and can sit an ulp off.
  An adaptive method's other ends have no exact instant, since each is a clock
  plus a length. A `land_at` instant or a `t_end` that cuts a step is met as
  given, and one within 4 ulps of a step's end leaves that end its own clock
  (D-579). A substep integrates by the difference of its two clocks where its
  end is known beforehand, and by the length chosen where an adaptive method
  stops short of the span's end (D-455). A
  derived index takes the helper its sibling door uses;
- **a test that stages a root input reads it back with `get_input("", …)`** and
  pins the snapshot where it changes: `stage!` refuses at its caller a
  misspelled face and a pair that does not name its root input's type, but
  discards a write of that type to a face a rostered device claims into the
  harness writer's diagnostic cell, never to the caller, and a write staged
  after `step!` to a boundary misses that boundary's tick, which has run. The
  next step's start applies it, and the component's next tick is the first to
  read it;
- **a run continued from where a step was cut can part from the whole run**,
  though a checkpoint is legal wherever a run rests. After a stop at a `t*` a
  fixed-step method keeps its later step ends, and an adaptive one can take
  other substeps (D-581). After a `t_end` inside a step neither matches the
  whole run to the bit (D-579). A test that compares the two bitwise halts by
  `steps`, `t_plus` or `t_until`, or declares the instant in `land_at` for both;
- **a mutant survives a test whose parameter is an identity for the
  operation**, such as `Tt = 1` for `/ Tt` or a pole at `0.5` for `I - A`, or
  whose oracle shares the mutated code, such as a vector draw checked through
  the vector helper. Pick values that separate the expressions, and assert
  against the scalar form or probed literals. Sample times sit on step
  ends, since `t_until` halts at the first one at or past its instant;
- **a mutant dies only if it changes a result.** A pin on a rate-limited or
  filtered signal may be unable to fail, so pin upstream of the limiter. Ask of
  every new pin which mutant turns it red;
- **a "tracks" or "bumpless" claim is probed in the transient**, not only at
  steady state, and stated with numbers. A window that opens inside a
  transient pins the noise, not the claim. Sweep the step over a few tick
  alignments and open the window where every alignment reads the same;
- **a handler is pinned from a state where no other event repairs its work.** A
  reset onto a limit, pinned from a free start, lets the hit event clamp it,
  and the handler's own mutants survive. A component that gains a form, such as
  a policy or a reset, runs every existing policy of that form, the
  non-localized arm included;
- **a new port is probed by building its component alone as a root** (D-210);
- **whatever a device calls at every boundary takes an allocation check too**,
  since garbage made on its task pauses the loop as the loop's own does;
- **a warmed-up measurement hides first-time costs.** A claim about compiling
  or lateness is checked in single steps of a fresh run, the first firing of
  an event among them;
- **a stand-in keeps the defaults of what it stands for.** A test logger
  without `catch_exceptions` hid that Julia's logging catches a Ctrl-C;
- **a specialization pin uses `test_build.jl`'s `specialization_counts`
  and pins deltas across calls**, never absolute counts; a keyword
  method's specializations sit on its body function, out of its reach;
- **a new zero-argument fixture joins `test_build.jl`'s `Dual` sweep**, so
  it must build at `ProbeDual`. A concrete one that cannot takes an
  argument and raises the sweep's pinned skipped count. A parametric fixture
  is a `UnionAll`, which the sweep never sees, so it changes no count;
- **a type name new to `test/` is grepped there first.** The suite is one
  module, so a second type of the same name silently rebinds the first;
- **a library component's allocation test reads its model at both scalars**:
  `bodies_allocate_nothing` on the simulation, then on
  `Model(sim.model.deployment, ServiceDual)`. A `Dual` model freezes the
  discrete tier and compiles events out, so the second read covers the
  continuous stages alone;
- a store counter reads `N + 1` after `N` ticks past `t₀`, since the `t₀` boundary
  runs the first tick.
- **a device's snapshot is its handle's own**, rewritten at the handle's next
  `latest` or `wait_next_snapshot`, and `latest(sim)` returns a copy (D-540).
  A test compares two publications by `counter`, never by `===` across the
  two reads, and keeps a boundary past a take with `copy`.

## Comments

Rules for comments and for the docstrings of unexported names, applied to
new and touched code and checked by the cold review. The reader has the code
open. The design document carries the design and the log its reasons.

- **a comment says what the code cannot.** It restates neither the code
  under it, the design document, the log nor another comment. It carries no
  history: what the code did before, which increment changed it, who ruled it. A
  design reason is cited, never retold;
- **a citation tag is `# Design:` and a list**, the sections and entries a
  definition implements and the companions that explain it, above its
  docstring or its first line. It holds no prose. A one-line comment in a
  body may end in a citation of its own;
- **a trap is what an editor of the code would likely get wrong**, such as a
  shape chosen for a cost the code does not show, an order that matters or
  an invariant another file holds. It states the hazard in three lines at
  most and has one home, and a second site points there, as
  ``(see `_walk!`)``. A trap that spans files is an authoring caveat above.
  A longer one stands only where this file names it, as the interrupt
  mask's;
- **a label takes one line**, whether a section banner, a phase label in a
  long body or a trailing note on a field. A file's header takes six at
  most, for what the file holds and where its neighbours begin;
- **an unexported name takes a docstring only where a call site needs it**,
  for a return shape the signature hides, whether a check collects or
  throws, or an argument whose name does not say what it holds. A type
  usually needs one. The docstring is one sentence with no citation, and
  what concerns the body is a trap comment. A diagnostic kind's docstring
  keeps its sentences, whatever their number, until the exported-name audit
  rules on the kinds, and only its citations leave it;
- **an edit that makes a comment false corrects or removes it** in the same
  commit. `design/tools/comment_check.jl` prints every comment and
  docstring over these limits.

## Naming

Rules for locals, parameters, fields and package functions, applied to new
and touched code and checked by the cold review. The
rulings behind them are `design/reports/20260923_naming_inventory/README.md`.

- **a local names what it holds**, with the noun the design document uses for
  the concept (`entry`, `structure`, `deployment`, `tier`, `policy`). Two values
  of one type coexisting are named by role, not type: `producer`/`consumer`,
  `child_path`/`parent_path`;
- **single letters are reserved** for five uses: loop and comprehension
  indices (`i`, `j`, `k`, and `ci` for the component index); type parameters,
  and a binding that plays one's part
  (`P = typeof(addr).parameters[1]`, the `P` of a `CellAddr{P,K}`);
  the design document's symbols and their derivatives — a symbol followed by a
  digit, a plural `s`, or a suffix or word (`x_offs`, `xbuf`, `mstores`,
  `y1`, `σs`, `h_r`, `Δtb`, `n_x`, `t_seg`, `h′`), never a bare letter that
  spells no symbol (`n_ok`); a binding whose whole life fits in one glance
  (a lambda parameter, a comprehension variable, a destructuring consumed on
  the next line, any local or parameter of a method under about five lines,
  unless the letter breaks one-meaning in its file); and a family letter: a
  parameter holding a per-kind method family's dispatch value, fixed once
  per family across every file extending it (`d` for a diagnostic kind, `b`
  for a binding);
- **abbreviations are a roster**: `sim`, `comp`, `decl`/`decls`,
  `diags`, `conns`, `addr`/`addrs`, `ci`, `act` (activation), `fn` (a
  declaration, stage, guard or handler passed by value), `io`, `err` (a
  caught exception, always `catch err`), `dev` (a device; `device` is its
  id string), `trc` (a trace; `trace` is the API's keyword flag), `cp` (a checkpoint;
  `checkpoint` is the API's function), `op` (a
  lifecycle payload's operation), `rng`, `kw`, `scc`/`sccs`, `deriv`
  (a derivative, as in `x_deriv` and `get_deriv`), and
  `ins`/`outs` for a `Decls` row's declared faces and ports only. A frequent
  name earns a place by being added here, never by being coined in place.
  `diag` in the singular never joins: it shadows `LinearAlgebra.diag`, live
  in `trim.jl`;
- **one name, one meaning per file**: `t` is time, never a tier; `T` is the
  numeric type, and a `Type`-valued parameter that is not it takes a noun
  (`binding_type`); `d` is a diagnostic in the diagnostic families and the
  decision vector in `trim.jl`, nothing else;
- **every method of a function names alike the positions that hold the same
  thing**; a method dispatching on a different type names its parameter by
  what it holds (`warnings(build)`, `warnings(deployment)`, `warnings(sim)`),
  and a deliberate contrast (`other` in a misuse method) stands. Operator
  operands stay `a`, `b`; a Base overload takes Base's `x`, `y`, `z`; a hash
  seed is `seed`;
- **fields follow the same rules**: a field names what it holds, in full or
  by the roster, one meaning per file; a field the design document names or the
  API reads keeps the design document's spelling; a constructor parameter
  mirrors its field;
- **a package function spells its words in full**, joined by underscores,
  the roster's abbreviations admitted (`_condition_violation`, never
  `_cviol`); a generic has one meaning across its methods; a private helper
  never shares an API function's name, and where the design document's verb is
  the right verb the helper appends its target (`gather_cell`, `gather_reads`,
  `capture_table`, `run_entry!`); an underscore does not lift the rule: a
  prefixed twin appends its target like any helper (`report_cell!`, never
  `_report!` beside `report!`), the one exception being a keyword-to-positional
  shim (`reads`/`_reads`), one function in two calling conventions;
- **no local shares a name with a package function** its module sees, defined
  there or imported, or with a Base function that the same file calls
  (`pairs`, `count`, `max`, `values`, `only`). A Base name that only other
  files call is free. A package function is
  free likewise in a module that never imports it: `Redstone.Library.held`
  binds no name in `Redstone`, as a user's component file would not. Where
  the natural noun is taken, the local takes a qualifier or a role name. Two
  exceptions, `path` and `build`: a noun of the design document whose function
  produces the thing the local holds, where no scope holding one calls the
  function;
- **out of the rules' reach**: a parameter of a public signature keeps the
  design document's spelling (`trace`, `log`, `condition`, `reads`, `sep`,
  `maxiter`, the selectors' `leaf`); a name the code generators emit and read
  back (`buffer`, `offset`, `offsets`, `statements`, `make_bundle`'s `entry`)
  changes only with its builder; a parameter mirroring a struct field keeps the
  field's spelling;
- **words join with underscores** (`port_name`, `claimed_by`, `child_path`);
  two words never fuse in a local. A symbol of the design document fuses with
  the word for what holds it and takes an underscore for a subscript, counts
  included: `xbuf`, `mstores`, `xnext`; `t_seg`, `h_r`, `y_x`, `n_leaves`,
  `n_x`, `Δt_base`. Locals never take camelCase;
- the suite follows the same rules; the API's keyword names inside calls are
  not locals.

## Running the suite

From the repository root:

    julia --project=test test/runtests.jl                        # all of it
    julia --project=test test/runtests.jl roster devices trace   # named files

`runtests.jl` is a driver on `Distributed` and never loads Redstone. It
starts worker processes, one per 3.5 GiB of memory and at most one per core,
never more than the files named and never fewer than one;
`REDSTONE_TEST_WORKERS` replaces the first two bounds.
Each worker loads the suite's definitions once and takes the next file off the
queue as it frees up: the named files in the order given, or all of `FILES`
(`test/files.jl`), the costliest first. Each file's summary prints whole as
the file completes, then the suite's total and the five slowest files. The
run exits nonzero if a file failed or errored. A file whose worker died
counts as one error, by name, and a fresh worker takes the rest of the queue.
The driver prints the dead process's exit status. Section 2 of
`design/reports/20261217_windows_throw_crash/report.md` says how to read one
from Windows.

The suite is the one `RedstoneTests` module in `test/RedstoneTests.jl`: the
includes, the `import Redstone:` list (`imports.jl`), the file list
(`files.jl`), `run_file(name, path)`, the workers' call, and `runall()` and
`runonly(names...)`, which run in the calling process.
`RedstoneTests.runonly("trace")` is the tightest loop in a live session; `julia
--project=test -L test/repl.jl` opens one with the list and the fixtures in
`Main`. Each file's tests are one function, `test_trace` for `trace`. A
function that holds a `@testset` loads only when its file runs, so another
file's tests never call it. A new test file is included in `RedstoneTests.jl`
and named in `FILES` at its cost's place, since a file `FILES` omits never
runs. The tests are a workspace member (`[workspace]` in `Project.toml`), so
one root `Manifest.toml`, never committed, resolves both.

The full run takes minutes, so run it only where the rules below call for it.
Each worker loads the suite once, and a change in `src/` adds one compile of the
package, most of it the workload in `src/precompile.jl`. A named set no larger
than the worker count takes that and its costliest file, so name a generous set
rather than a minimal one. The costliest file sets the floor of the full run.
Which files a change reaches is read off this table, the last row being the
override:

| touched in `src/` | run |
| --- | --- |
| `declare`, `assembly`, `structure`, `build`, or a new kind in `diagnostics.jl` | `declare assembly build diagnostics leaves show descriptor`; a change in `build.jl`'s `compile` half adds the next row |
| `executor`, `stepper`, `step` | `executor stepper adaptive rosenbrock jacobian lattices continuous discrete events localization failures` |
| `jacobian`, `rosenbrock` | `rosenbrock jacobian diagnostics` |
| `dataplane`, `roster`, `bindings`, `control`, `devices`, `trace` | `dataplane roster bindings devices trace lifecycle log` |
| `checkpoint` | the row above, plus `stepper adaptive lattices discrete events linearize` |
| `readers`, `conditions`, `trim`, `linearize` | `readers conditions trim linearize` |
| the extension under `ext/` | `linearize show`, since `test_linearize.jl` loads ComponentArrays at its head and `test_show.jl`'s `Linearization` testset calls `labeled` |
| a new `AbstractComponent` fixture in any test file | add `build`, since `test_build.jl`'s Dual-activation sweep pins the skipped count |
| `library`, or a file under `library/` | all of it, since tests of every layer build their models from the library's components |
| `show` | `show` |
| `descriptor`, or `src/descriptor.json` | `descriptor` |
| `precompile` | `precompile` |
| `sim`, `model`, `deployment`, `table`, `leaves`, `Redstone`, or `diagnostics.jl` beyond a new kind | all of it |

To check a refactor for test loss, compare the suite's own assertion total,
the driver's `Redstone:` line; `grep -c '@test '` misses the loops that
multiply them.

**Mutants run through `design/tools/mutants`**, inside an increment or outside
one, and never through a script of their own. Its README says how to write a
set and read the verdicts. A new pin is checked on the mutant that should turn
it red, and the test that the verdict names must be that pin.

A test is removed as redundant only on a mutant: with the test gone,
another test still goes red on the fault it caught. The removal is its own
commit, and the commit states the drop in the assertion total. No sweep
for redundant tests is planned (`design/increments/roadmap_test_suite.md`,
R2 and R30).

A diagnostic's message text is asserted only in `test_diagnostics.jl`'s
rendering testset, and the build tests assert kind and payload. Where two
raisers share a diagnostic, every sentence is checked against each. A new
warning-severity kind joins that file's `warning_kinds`.

**The gate** is the full suite, run three times. The first run takes Julia's default
flags, under which users run the package:

    JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl

The second adds `--check-bounds=yes`, which checks every index that an
`@inbounds` leaves unchecked, in the tree and in its dependencies. The flag
changes the compiled code, so neither run stands for the other.

The third is the first one under Julia 1.14, with `julia +1.14`. It reads a manifest of
its own, `Manifest-v1.14.toml`, which Julia picks by its name. A checkout or a worktree
without one takes, from its root:

    cp Manifest.toml Manifest-v1.14.toml
    julia +1.14 --project=test -e 'using Pkg; Pkg.instantiate(update_on_mismatch = true)'

A failure under 1.14 alone is explained before the push. Until 1.14.0 is final it blocks
the push only where the cause is ours. A fault of Julia's is reported upstream and gets a
bullet in `pending.md`. From the final release on, every failure blocks. The first run and
the third can go side by side, each with half the workers (`REDSTONE_TEST_WORKERS`).

Every worker runs under the driver's flags. `Base.julia_cmd()` carries all but the
thread layout and `--warn-overwrite`, which the driver adds from its own,
and `Distributed` passes on the load path and the project. The driver keeps
the workers' BLAS threaded, which `Distributed` would pin to one thread.

Every commit runs its routed subset under the default flags and no more, inside
an increment or outside one. A row that reads all of it is the full suite under
those flags. An increment runs the gate twice, in the cold review and on its
final tip (`increment_rules.md`), and the routed subset elsewhere. The gate
also runs before every push, on the tip to be pushed, unless that tip has
already passed it. The suite is green at every push, but for a fault of Julia's in the
third run.

Split a test function by subject before it passes 5000 basic blocks, half the
size above which Julia 1.13 can miscompile it (llvm/llvm-project#138208).
`design/tools/count_blocks.jl` counts them.

CI (`.github/workflows/CI.yml`) runs the suite under both versions and both
sets of flags, each a job, on Linux and Windows for every push to master and
every pull request, and skips changes that touch only `docs/`, `design/` and
Markdown files. Until 1.14.0 is final, a job under 1.14 that fails leaves the
workflow green, so its result is read by hand. `Coverage.yml`
beside it runs the suite under instrumentation, and its comments say how.

A one-liner that returns a constant can run and still read as a miss in the
coverage report. Such a line carries a trailing `# COV_EXCL_LINE`, but only
once a test is shown to run it, since a marked line that stops running shows
nothing. `src/precompile.jl` is excluded whole, because its workload runs in
the precompile process. The markers match as text, so no comment quotes one.

The examples are a second package, `examples/`, a member of the root
workspace that reaches `Redstone` by a `[sources]` path
(`companions/examples_inventory.md`, which also lists them). Their
tests run from the repository root with

    julia --project=examples -e 'using Pkg; Pkg.test()'

or, for one example's file, `julia --project=examples/test
examples/test/runtests.jl longitudinal`: the tests are one `test_<example>.jl`
per example over the helpers of `examples/test/utils.jl`, and `runtests.jl`
is the driver. CI runs them as a third workflow (`.github/workflows/Examples.yml`), on
Linux, on the same triggers. The gate never loads the examples'
dependencies, which is why the package is separate. A change under
`examples/` runs that runner; so does a commit in the table's last row, and
any change to a name the examples import.

The load path `@` and `--startup-file=no` keep `startup.jl`, the default
environment and the stdlib directory from standing in for a dependency that
the suite never declared. Run `julia --project=. -e 'using Pkg; Pkg.test()'`
only after a change to `Project.toml`, `test/Project.toml` or the workspace
stanza. It proves that the conventional entry point still resolves, and
nothing else that the gate does not.

`-t auto` makes the gate run multi-threaded whatever `JULIA_NUM_THREADS`
says, in every worker, since each takes the driver's thread layout whole.
The suite does not depend on the thread setup, and it passes under `-t 1` as
well. There every rostered run carries §12.2's `ThreadBudget` in
the loop writer's first-step delta and totals, or in the tail's residue when
no step ran, so an assertion on that writer names its field. A loop yields
every 1 ms of wall time with devices attached, and every 10 ms without (§12.2).
A test that spawns an advance and waits on it from its own task gets its turn
either way, on any thread layout. One that must act early rosters a device
first, `TailProbe` under `NoClaim()`. One that must act within a few steps
paces the run too, since 1 ms is thousands of steps of a small model.

## Performance

**Four figures do not get worse without the user's ruling**: what a step
allocates, the time from `build` to the end of a first `run!`, the time of a
step, and the lateness of a paced run. A cause that can be counted is a test.
A time never is: it is compared between the old tree and the new with
`design/tools/bench`, once per increment, before its review, on a quiet
machine. A difference counts when the tool marks it and a repeat on fresh
installs marks it again, in the same direction. Delete the comparison's cache
folder before the repeat, since one compiled copy can be slow by itself
(`design/reports/20261227_install_scatter/report.md`).

| touched | compare |
| --- | --- |
| the build, declarations, precompile, a type parameter above the entries | first run |
| executor, stepper, step, table | first run and step time |
| loop, publication, staging, log, trace, devices, interrupts | those two and lateness |

Before a release, all three are compared against the previous release too, since
small losses that no increment shows add up.

Before a release, `design/tools/count_discards.jl` also counts the compiled
functions that other packages discard. A package it marks is looked into first.

**A change that adds something a user calls in a first session is timed with
`design/tools/bench/first_session.jl`**, on a row it adds there. The script times
each call on two models. What the first compiles and the second does not is code
the package image could hold. Where that passes 100 ms, the call joins the
workload of `src/precompile.jl`, or the notes or the commit message say why not.
The cold review checks it. Every addition makes loading the package slower for
all users, so a cheaper call stays out.
