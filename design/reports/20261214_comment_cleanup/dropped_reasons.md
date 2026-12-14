# Dropped reasons

Sentences the sweep deleted that gave a reason for a design choice and had
no citation in their comment block. Each is quoted as it stood, under the
definition it sat on. The user triages them: into the log where the reason
is recorded nowhere else, and nowhere otherwise. The full text of every
deleted comment is in the commit before the file's sweep commit.

## `src/assembly.jl`

Swept in `b16026ac`. The full comments are in `970615cb`.

No citation in the block:

- `_children`, the shadowable list: "because the grammar a key shadows is
  the one that currently reaches something."
- `_children`, the shadowable list: "Legality is then per-instantiation,
  which is the framework's norm: every wire is validated against the
  instance too."
- `_children`, the shadowable list: "reserving every empty field's name
  would refuse a bare key over inert data, a false positive where no shadow
  exists." The rule that an empty field reserves no name survives as a
  trap.
- `_check_child_names`: "a child name is a path segment, and a path segment
  addresses one component."
- `_passthrough_faces`, in the body: "A selector that kept nothing is almost
  always a typo the unknown-names check cannot see."
- `_passthrough_faces`, in the body: "a bare call over a faceless child
  asked for nothing and is silent."
- `_walked_faces`: "A miss inside a walk has no reader today (children are
  walked before any parent reads them); the fallback is correctness, not a
  path."

The block had a tag, and the reason may not be in what the tag cites:

- `input_faces`: "The list keeps declaration order, so printouts are
  deterministic and diagnostics stable."
- `_declared`: "`g` is untyped so that no function of the package but the
  five declarations dispatches on a `Group`."
- `Group`: "What a `Group` gives up against a named type is dispatch on the
  assembly."

## `src/library/continuous.jl`

Swept in `8502f88b`. The full comments are in `a5592339`.

- `FirstOrderLag`: "Under a `Dual` activation a hand-written lag whose
  scratch is kept at `Float64` fails, where this component linearizes."
- `Integrator`: "The reset event's guard is `reset` itself, a `Bool`
  predicate, which is why it is non-localized."
- `Integrator`: "Boundary zero sets every prior to not-holding, so a `reset`
  already holding at `t₀` fires there."
- `LimitedIntegrator`, `LimitedDoubleIntegrator`: "The policy is the type
  parameter `L` rather than a field because the build reads it off the
  guard's return type."
- `LimitedIntegrator`, `LimitedDoubleIntegrator`: "Boundary zero sets every
  prior to not-holding, which is why an out-of-limits `x0` is clamped
  there."
- `LimitedIntegrator`: "A localized departure pays about 22 trial sweeps and
  a boundary."
- `LimitedIntegrator`, the leave guards: "The gate `u < 0` reads a wired
  signal, so §10.4's argument that gates stay fixed through a localization
  does not cover it: σ jumps from `-1` to a small positive value at the
  input's zero crossing. The bracket still converges on that crossing, since
  only the sign drives it, but ITP falls back to about bisection's count,
  some 15 extra interior sweeps per leave."
- `first_nonzero`: "A hit guard reads the leading term of the motion
  against the limit: the first nonzero of `q - limit`, then its time
  derivatives."
- `LimitedDoubleIntegrator`, the guards: "The hit handlers zero `v`: the
  stop is inelastic."

## `src/library/controllers.jl`

Swept in `065e9905`. The full comments are in `8502f88b`.

- `gated_error`: "The gate tests the sign, not `saturation != 0`:
  integration resumes once the error points back into the range, while the
  path still reports saturation."
- `correction_reference`: "Tracking is what to converge to while the path
  cannot follow or another controller flies the plant; on a free path it
  would only couple the integrator to the transients downstream."
- `check_tracking`: "Tracking follows `v` at rate `1/Tt`, so a `Tt` given
  infinite in any channel would follow nothing; a scheduled `Tt` is the
  model's to keep finite."
- `check_output_limits`: "A limit given as `AsPort()` is the model's to keep
  ordered. Equal limits fix the output, which `clamp` computes without
  trouble."
- `PID`: "The limits live inside the component: the variant without
  tracking needs them, and the integral-law inputs are `NoFeedthrough`, so a
  clamp of `u` wired to `v` closes no cycle."
- `DiscretePID`: "`PID` publishes no code, since a continuous one would need
  a mode and events."
- `LQRTracker`: "The component publishes no saturation code because a
  continuous one would need a mode and events per channel for a consumer
  that does not exist."
- `axis_ports`: "Only the integral law reads them, so each is
  `NoFeedthrough`."
- `AbstractLQRTracker`: "Only the integral law reads `z`, so it is
  `NoFeedthrough`."

## `src/library/discontinuities.jl`

Swept in `5f3be018`. The full comments are in `065e9905`.

- `Relay`: "Both guards are sign forms gated by the mode, which makes both
  events localized."
- `Relay`: "`y` depends on the mode and the instance alone, which is why it
  carries zero partials."
- `Relay`: "Boundary zero sets every prior to not-holding, which is why an
  input already at or above `upper` at `t₀` turns the relay on there."
- `Relay`: "The component is the library's reference mode-switching
  primitive."
- `Comparator`: the sentence on `L` as a type parameter, and the one on
  boundary zero, as under `continuous.jl`.

## `src/library/discrete.jl`

Swept in `f0770eb0`. The full comments are in `5f3be018`.

- `Delay`: "`Taps` is the `taps` keyword as a type parameter, so the output
  side stays bare without it."
- `DiscreteIntegrator`: "A same-tick reset would read the flag in an output
  stage, which makes every input a feedthrough edge and costs the loop
  break, so it is not offered."
- `DiscreteLimitedIntegrator`: "This one `clamp` does the work of the mode
  and four events of the continuous `LimitedIntegrator`, with no mode store
  and no localization."
- `RateLimiter`: "A form publishing the stored value from stage 1 would
  break that loop, but it lags its input by one tick at every rate. That
  form is this component followed by a `UnitDelay`, a modelling decision
  the model makes by placing the delay."
- `Backlash`: "The continuous backlash needs the sign of the input's rate,
  which no stage sees, so the component lives on the discrete tier alone."

## `src/library/junctions.jl`

Swept in `0661decc`. The full comments are in `f0770eb0`.

- `Pack`: "The alias carries the vector's length `N` after the inputs' count
  or names `P`, since an alias cannot compute the length of the names."
- `Fields`: "`fieldnames(V)` folds to a constant tuple in the body, so no
  generated helper is needed where `Unpack` needs `resolve_names`."
- `Select`: "The selector is an enum, held under every `Dual` activation, so
  a linearization has no column for it."
- `Fn`: "A pinned `Y` is the hand-spelled `Freeze` for a struct (§13.7): `f`
  must strip, and an `f` that does not is refused at the build's `Dual`
  probe."

## `src/library/linear.jl`

Swept in `a9df978b`. The full comments are in `0661decc`.

- `TransferFunction`: "There is no `x0` because a realization's state means
  nothing to a user who knows only `G(s)`."
- `DiscretizedTransferFunction`: "Tustin's method would give every component
  feedthrough."

## `src/library/sources.jl`

Swept in `c8b921fc`. The full comments are in `a9df978b`.

- `Constant`: "A constant is never seeded, which is why it carries zero
  partials."
- `Source`: "The output depends on neither state nor an input that follows
  the scalar, which is why it carries zero partials."
- `Step`, `Sequence`: the sentence on `L` as a type parameter, and the one
  on boundary zero, as under `continuous.jl`.
- `GaussianWhiteNoise`: "The stage draws with no generator and no
  workspace. `seed` is held as instance data."

## `src/show.jl`

Swept in `72c5004d`. The full comments are in `4d8bc482`.

No citation in the block:

- `_steps_line`, in the body: "Where a row splits frames, the count is
  labelled as the unsplit frame's, which holds even when every frame is
  split."
- `_writer_lines`: "and `stale(record)` stays the GUI's question."
- `_value_label`: "A number in a table cell, as a REPL prints it inside a
  container: six significant digits."
- `_number_column`: "aligned on the decimal point as a REPL aligns a
  matrix."

The block had a citation, and the reason may not be in what it cites:

- The header: "The grid block itself stays in `diagnostics.jl`, since the
  messages use it."
- `_activations_label`: "since the dictionary has no order of its own".
- `_steps_line`: "No frame is walked, so the line costs one check per row."
- `_lines(structure)`: "The level rows and their wires are fields, printed
  by no method here."
- `_lines(deployment)`: "the build in its compact form (a reader wanting it
  evaluates `deployment.build`)".

## `src/library.jl`

Swept in `1e839e1d`. The full comments are in `ecd33cf7`.

- `check_limits`: "A limited integrator needs a range to move in, so equal
  limits are refused."
- `check_time_constant`: "A zero `τ`, `τd` or `Tt` divides the continuous
  law by zero at the first step, and a negative one diverges silently."
- `check_time_constant`: "One given as `AsPort()` is the model's to keep
  so."
- The header, with a citation: "so every library component here is an
  ordinary one the framework knows nothing of".

## `src/precompile.jl`

Swept in `cb338f49`. The full comments are in `1e839e1d`.

The block had a citation, and the reason may not be in what it cites:

- The header: "runs through the generic machinery a cold process pays, so
  the package image carries it".
- The header: "The workload sees those components alone, so a user's
  component types still pay their own stage methods, the chunks they fill
  and their `Dual` activation."

## `src/build.jl`

Swept in `20558f01`. The full comments are in `d12425db`.

- The banner above `_homes`: "All that is left of the port
  classification's store side: `DeclaredNotProduced` names the declared
  port no stage returns, and the store fields are the context that points
  at the remedy."
- `_root_input_cell`, in the body: "No type walks to `T`: the structure walk
  refused every walked entry, so every consumer pins the root input."

## `src/conditions.jl`

Swept in `06c91959`. The full comments are in `b3531707`.

- `Prefix`: "the tree type carries the nesting, every field name and every
  leaf type, but a prefix is a runtime `String` field, so the plan records
  the one it was compiled from and `apply!` closes the remainder with a
  `===` compare."
- `Prefix`: "the cost is a length check and a short `memcmp`, and in the
  all-literal case the compiler folds it away."
- `_scoped_prefixes`: "a prefix belongs to a *node*, not to a leaf."

## `src/declare.jl`

Swept in `f736ba8f`. The full comments are in `9eb69a8e`.

- `_exact_or_nothing`: "the one catch the time surface's doors share, each
  refusing the `nothing` under its own reason."
- `_passes_frame`: "none of these is user code failing."
- `bundle_names`: "The by-type declarations are asked at nominal `Float64`:
  presence is a property of the declaration's key set … so the bundle shape
  is the same at every activation."

## `src/diagnostics.jl`

Swept in `6e760f7f`. The full comments are in `8c3642ec`.

No citation in the block:

- `_conversion_frame`: why a `Dual` the type does not hold is flagged, since
  one hidden by its type was taken for a constant.
- `ReadResolution`'s `message`: "a mode reaches the log only through an
  output port that returns it", and three notes on why a headless address
  names a name.

The block had a citation, and the reason may not be in what it cites:

- `DiagnosticError`: "a step that throws renders its warnings with the
  collection, because the artifact that would have carried them never
  returned".
- `_probe_value_frame`: "`zero` on a number, which the framework's own
  method calls and which is the owner's code".
- `_snapshot_read`: "a read with a snapshot form points to the snapshot
  that serves a running simulation".
- `_grid_block`: the pool table lists every entry, not only the drivers,
  since a ×1 beside a ×10 shows which entry is innocent.

## `src/executor.jl`

Swept in `80dd23f6`. The full comments are in `6e760f7f`.

- `_cursor_fn`: "A stage entry's function, read off its type: a constant in
  each compiled walk."
- `StageEntry{XT,BN}`'s outer constructors: "only `XT`/`BN` cannot be
  inferred from the arguments."
- `run_at!`: "Every caller passes a concrete `Int` or `ESTABLISH`, so each
  specializes exactly as it did when the annotation was `::Int`."
- `(body::PhaseBody{I,I})(tick)`: "a body without a gated entry walks the
  same list in both variants, so the boundary reuses the interior's
  compiled walk."

## `src/leaves.jl`

Swept in `ab484200`. The full comments are in `3ebe1ee0`.

- `misnamed_position`: "A leaf address could not spell it."
- `_marker_without_type`: "Unrefused, it would read as an abstract entry."
- `_retype_parameter`, the `Vararg` method: "A variadic tuple's tail … is no
  type but carries one, which follows the scalar like any parameter."
- `leaf_eltypes`: "`K = length(leaf_eltypes(P))` is a pure function of
  `P`."
- `reconstruct`: "Fully unrolled; register-level for isbits `P`."

## `src/linearize.jl`

Swept in `be9ab9be`. The full comments are in `ab484200`.

- `_check_seedable`: "A seed is a `Float64` direction written into one slot,
  so a seeded tap lands on a `Float64` leaf."
- `_seeded_tap(::Val{:y}, …)`: "any `Real` leaf is readable, `Float64` or
  not, since a row is a read and not a seed."

## `src/model.jl`

Swept in `660659b6`. The full comments are in `be9ab9be`.

- `integrate!`: "The seam is never entered empty: with no continuous state
  the step degenerates to advancing `t`, the backend is simply not called,
  and no backend contract has to say what it would do at N = 0."
- `_check_checkpoint!`, in the body: "otherwise the comparison would be by
  position between two different models, and the path mismatch above is the
  honest fact".

## `src/readers.jl`

Swept in `d8bce11f`. The full comments are in `660659b6`.

- `GetState`: "The names carry a deliberate `get_` prefix… The prefix names
  that action, and it keeps short common nouns out of the namespace user
  declarations share with domain code."
- `_spell`: "a refusal names the read the way its author wrote it, which is
  what makes a collected list readable."
- `LeafRefusal`: "Not a diagnostic: each caller wraps it in its own kind."
- `walk_steps`: "A discrete store's read runs through it, since a store is a
  value held by reference and laid out as no slots."
- `Reader`: "type-stable and allocation-free for scalar and `SVector`
  leaves, which is what lets a service's per-iteration read cost nothing
  beyond the sweep it follows."
- `_read`, the store methods: "one store type per component type, not per
  model, so the baked store type is what keeps the read inferable."
- `_stores`: "a constant once `K` is in the type."
- `_read(::CellRead, ::SignalTable)`: "The signal table's read is
  store-level, so every gather over a table shares it."
- `_compile_reads`: "The standalone entry point is internal, because a read
  set is only ever compiled inside a client."
- `_compile_reads`: "That is why the collecting pass is factored apart from
  the throw."
- The mount-step banner: "The mount step answers where a selector reads and
  owns the face-level checks; the resolvers answer what is declared there."
- `_read_component`: "What stays here is `_component`'s residue, one case
  over: a level the walk admitted that owns no state of its own."
- `_home_value`: "A snapshot's holder is its store, which serves cells
  alone."

## `src/roster.jl`

Swept in `e75922e1`. The full comments are in `d8bce11f`.

- `_handle`: "`DeviceHandle` is defined after this file, so the field is
  `Any` and every reader pays the assert here, on the frame top too."

## `src/sim.jl`

Swept in `cfa8c982`. The full comments are in `e75922e1`.

No citation in the block:

- `_replay_drain!`, the re-record comment: "re-recording is not a
  re-conversion, the prefix is bit-identical by construction".
- `_replay_drain!`, the keyed-cursor comment: "the entry pass has validated
  every ordinal into the recording's frames", and "the records past a
  `to_boundary` truncation are correctly left unapplied".

The block had a tag, and the reason may not be in what it cites:

- `mode`: "the recording is attached for exactly as long as the mode is
  `:replay`, so one field states both and the two cannot drift apart."
- `checkpoint`: "the loop integrates whole frames, so a checkpoint there
  would have no next frame to continue on."
- `logged`: "the log is loop-task bookkeeping, so reading it beside a
  running loop is the same hazard class as a mid-run `attach!`."
- `detach!`: "A pending undrained batch is discarded with the entry, detach
  being a deliberate reconfiguration."

## `src/stepper.jl`

Swept in `c7747c43`. The full comments are in `cfa8c982`.

- `BS3Stepper`: "Bound with the proposal infinite, so the first step takes
  what the bound and the span allow."
- `discontinuity!(::BS3Stepper)`: "A discontinuity clears the history and
  keeps the proposal, so the step after it is controlled by the integral
  gain alone."

## `src/structure.jl`

Swept in `be185bcf`. The full comments are in `c7747c43`.

- `_fanout`: "Called by the declaring level alone, on its own children's
  endpoints: a parent reading the face reads the level wires this
  recorded."
- `_check_sample_times`, in the body: "The residue bound is stated against
  the multiplier, so an invalid `Dₛ` (or `Δt`) leaves `Φₛ` (or `τ`) with
  nothing to be measured against: the dependent check is skipped, not
  doubled up."
- `_child_scope`, in the body: "A sound one keeps `Φₐ < Dₐ`, so a phase past
  `Int` needs a multiplier past it first."
- `_walk!`, in the body: "only the root's input faces *feed* anything,
  there being no parent above them to claim the obligation."
- `_walk!`, in the body: "the readers are a parent's own body and its wire
  resolution, both later, so nothing below this line reads the row just
  written."
- `_as_int`: "a wide quotient past `Int` is `nothing` too, so its refusal is
  the caller's, never an `InexactError`."
- `_prime_powers`: "the integers factored here are grid denominators, lcms
  of a handful of declared ones, so no prime table is worth a dependency."

## `src/table.jl`

Swept in `ac6082b5`. The full comments are in `be185bcf`.

- `gather_input_barrier`: "Behind the barrier the value arrives from a call
  and nothing is tracked. The call returns the value on the stack,
  allocating nothing, and costs about 3 ns per gathered side."

## `src/trace.jl`

Swept in `f9e0565c`. The full comments are in `ac6082b5`.

- `_replay_writer`: "The schema check above already proved every face
  addressable, so the guard here never fires; it is kept because `Writer`
  would answer an absent face with a `KeyError` rather than with the kind
  that names it."
- `_compile_records!`, in the body: "the drain visits every frame after the
  header's up to `frames` exactly once, so an ordinal outside them names a
  frame that never comes round".
- The entry-pass banner, with a citation: the pass is two-staged, the header
  and the schemas failing fast as a collection, and only then the records
  resolved.

## `src/trim.jl`

Swept in `78c603a5`. The full comments are in `f9e0565c`.

- `solve(::LevenbergMarquardt, …)`, at the break on a step too small to
  represent: "A step the decisions cannot represent is the end of the
  descent, whatever the residuals still are: reported as its own status,
  not dressed up as convergence or as an exhausted iteration count."
- `_check_decisions!`, in the body: "an inverted pair is a box no projection
  can honor: `clamp` would answer the upper bound and the report would name
  a saturation nobody authored."
- `_solve_problem`, before the verdict's `eval!`: "one residual evaluation,
  noise against the solve that produced it."
