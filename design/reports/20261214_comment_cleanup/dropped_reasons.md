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
