# One step, end to end: the loop mapped to the implementation

*Companion explainer, non-normative. The design document ([§2.1][s2-1], [§10.4][s10-4], [§10.5][s10-5] and
[§10.6][s10-6]; the seam in [§10.2][s10-2], publication in [§11.2][s11-2]) wins wherever the two disagree.
Every function named here is the implementation's, and the code moves more often
than the design document. Function names are given without line numbers for that
reason, and `grep` finds them. The figures come from
`design/increments/20261227_step_loop/probes/step_walkthrough.jl`, run on Julia
1.13.5.*

This document follows a single step through the run loop and names, at each
stage, the function that performs it. It exists because the design document
states the loop's rules across four sections, and the implementation spreads
their mechanics across several files. `sim.jl` owns the advance loop, the drain
and publication. `step.jl` owns the step, its position in the schedule and its
localization. `model.jl` owns the boundary routine, the event phase and the
seam's framework side, which is the attempt loop and the shaping rule.
`stepper.jl` owns the explicit backends and what every backend shares,
`rosenbrock.jl` and `jacobian.jl` the implicit one, and `executor.jl` the
compiled walks and the event registers. A reader with the code open beside this
document can follow one step and know which rule each line serves.

Four words carry the text ([§2.1][s2-1], [§10.5][s10-5]).

- A *step* is one pass of the loop, a drain and the stretch it integrates. It
  runs from one boundary that is not a `t*` to the next.
- A *substep* is what the integrator advances in one accepted attempt. A step is
  one substep unless a localized event divides it.
- A *due instant* is one at which a discrete component is scheduled to run.
- A *span* is the stretch between two due instants.

The running example is a deployment with `h_max = 1//100` and
`Δt_base = 1//25`. The model holds a continuous plant with a localized
sign-form guard, and a discrete controller with `(D₀, Φ₀) = (1, 0)`, which ticks
at every base tick. The method is the default, `RK4`. Every base tick is a due
instant, so the spans are 40 ms long and take four steps of 10 ms each. The step
followed is the eighth, from `t = 0.07` to `t = 0.08`, where base tick `2` lies.
The guard crosses inside it. Section 3 notes where the seventh step, which ends
where nothing is due, differs. Section 5 follows an adaptive method, `BS3`, on
an example of its own.

```
step:       |----5----|----6----|----7----|--8-•----|----9--
            0.04      0.05      0.06      0.07 t*   0.08
            due                                     due
            |---------------- span -----------------|
```

## Section 1: The advance loop and the drain

**The step's start.** One iteration of `_advance!`, the loop in `sim.jl`, is one
step. `run!` and `step!` both enter that loop. Before the step come the
controls of the run, in this order.

- The pause block, where a paused run parks.
- The stop word ([§12.1][s12-1]).
- The halts. They are the policy's `t_end`, the count of steps or the instant
  that `step!` was given, and the end of a recording under replay.
- The yield to other tasks and the pacer's wait ([§10.7][s10-7], [§12.2][s12-2]).

It then computes the next instant that the step must not cross, the least of
the run's next `land_at` instant and the end time, and hands it to `run_step!` in
`step.jl`. That is the step behind the public `step!(model)`. The model never
sees the rest of the run's instants:

```julia
# sim.jl, _advance!
t_cut = next_instant ≤ length(land_at) ? min(t_stop, land_at[next_instant]) : t_stop
...
hit = run_step!(model, hooks, t_cut, continued)
continued = true
hit && (requester = _stop_hit(sim, ignored))

# step.jl, run_step!
position = model.position
position.i > position.steps && _open_span!(model, position.due)
model.steps += 1
_phase!(model.executor.cursor, :drain)
wrote = step_start!(hooks)
wrote && discontinuity!(model.stepper)
_integrate_step!(model, hooks, land_at, continued && !wrote)
```

`hooks` is the advance's `LoopHooks`, built once per advance. It carries the
simulation, `ignored`, the paths of the requesters the advance ignores
([§13.5][s13-5]), and `pacer`, the run's pacer ([§10.7][s10-7]), which `step!` leaves
`nothing`. The model reaches the simulation only through the two hooks.
`step_start!` runs `drain!`, and `settled!` runs `publish!` and then
`_stop_hit`.

Three things happen in order, all inside the step's one `try`, in `_hosted`
([§13.4][s13-4]). The first hook applies the staged writes. The integration carries the
continuous state from `0.07` to `0.08` and fires any localized event on the way.
The boundary routine then runs at the step's end.

**The position.** `model.position` says where the clock stands in the schedule
([§10.5][s10-5], [D-581][d-581]). It holds the span's two ends as base-tick indices, `start`
and `due`, its count of equal steps, `steps`, and the index `i` of the step that
ends next. At the start of the eighth step it reads `start = 1`, `due = 2`,
`steps = 4` and `i = 4`. The step after it finds `i = 5`, past the count, and
`_open_span!` moves the position on before the drain:

```julia
due = !isempty(rows) ? _next_due(rows, start) : fixed ? start + 1 : typemax(Int)
due ≤ clock.last_position ||
    _refuse_boundary(model, :range, _exact_instant(clock, due))
position.start, position.due, position.i = start, due, 1
...
position.steps = cld((due - start) * denominator(bound), numerator(bound))
```

`_next_due` finds the next due instant from the schedule rows by integer
arithmetic ([D-445][d-445]). `bound` is `h_max` in base ticks, here `1//4`, so the span
of one tick takes `⌈1 / (1/4)⌉ = 4` steps ([D-449][d-449]). A span past the last
instant that the clock's integers can count is refused here, ahead of the drain,
so a step that cannot run applies no input ([D-572][d-572]).

**The drain.** `drain!` in `sim.jl` first writes the clock into
`run.last_drain`. It then goes through the writers in a fixed order, the devices'
as they were attached, the harness writer and the loop's own. It takes each one's
staged batch, records it in the trace under that same clock ([§11.5][s11-5], [D-584][d-584]),
applies it to the root-input cells, and folds the writer's diagnostic cell into
its account ([§11.8][s11-8]). The model's own cell, `step_diag`, folds into the loop's
account last. In `:replay`,
`_apply_records!` applies instead every record of the recording whose time the
clock has reached ([D-101][d-101], [D-584][d-584]).

The root inputs are now the values that every sweep in this step reads. That
matters for the validation in section 2, since a root input that flips a guard
here makes an edge with no crossing inside the step. A drain that wrote a value
also raises the stepper's discontinuity notice ([§10.2][s10-2], [D-452][d-452]), which `RK4`
ignores and section 5's method reads.

## Section 2: Integration and localization

**`_integrate_step!`** fixes the step's end before anything is integrated. Under
a fixed-step method that end comes from the position, never by accumulation:

```julia
target = oftype(clock.t, fixed ? _step_end(clock, position) : position.t_due)
clock.t < target || _refuse_boundary(model, :resolution, ...)
if fixed
    t_limit = _crosses(clock, target, land_at) ? oftype(target, land_at) : target
    step_length = executor.has_localized ? _fixed_length(clock, position) : 0.0
else
    t_limit, step_length = target, 0.0
end
```

`_step_end` is the float nearest the span's exact start plus `i/steps` of its
length ([D-456][d-456]), here `0.08`. A step whose end reads the clock of its start is
refused as a `ClockLimit` ([D-572][d-572]).

`_crosses` asks whether the step would pass the instant it was handed. Where it
would, the step ends at that instant instead ([D-579][d-579]). The position then keeps its
index, so the next step takes the rest, up to the same `target`, and no later
step end moves. An instant within 4 ulps of either end cuts nothing. The
example declares none.

The loop below takes the step's substeps. Under a fixed-step method each turn
offers the whole distance left:

```julia
while true
    t = clock.t
    ...                                        # whether the step starts a run, section 5
    _evaluate_start!(model, fresh, starts_run ? :start : :integrate)
    if fixed
        h, t_end = t_limit - t, t_limit
        integrate_substep!(model, h, t_end, t_limit)
    else
        ...                                    # a proposal, section 5
    end
    clock.t = executor.has_localized ?
        _localize!(model, t, h, t_end, step_length, localizations) : t_end
    closes = clock.t == t_end
    closes && t_end == target && (position.i += 1)
    is_due = closes && position.i > position.steps && !isempty(rows)
    boundary!(model, is_due ? position.due : OFF_TICK)
    settled!(hooks) && return true
    closes && return false
    localizations += 1
    fresh = true
end
```

A substep integrates by the distance between its two clocks ([D-455][d-455]).
`_localize!` returns the clock of the boundary that the substep reached. That is
`t_end` where no event localizes, and the step then closes. It is the `t*` of
the earliest event otherwise, and the loop turns again for what is left. So a
`t*` divides the step and never ends it ([D-577][d-577]). A model with no localized
event skips the call.

**The start of a substep.** `_evaluate_start!` in `model.jl` sets the cursor phase to
`:integrate` and the attempt to 1, and evaluates the model where the substep starts.
It then hands the start to the backend by `open_substep!`, which copies the state and
the derivative into `x₀` and `k[1]` ([D-604][d-604]). `fresh` says that the table is still the
last boundary's. It holds when the step continues the last one of the same advance and
the drain wrote nothing, and again after a `t*`. The evaluation is then `rhs()` alone,
with no sweep ([D-447][d-447], [D-577][d-577]).

**One substep.** `integrate_substep!(model, h, t_end, t_limit)` in `model.jl` is
the `Model`'s attempt loop. It crosses the stepper seam ([§10.2][s10-2]) to the backend's `attempt!`
in `stepper.jl`. That is one generated method for `RK4`, `Heun`, `BS3` and `DP5`,
built from each method's tableau. The implicit `Rodas5P` has its own in
`rosenbrock.jl` (section 5). For `RK4` it expands to this:

```julia
x .= x₀ .+ (1 / 2 * h) .* k[1]; clock.t = t + 1 / 2 * h
evaluate!(model); copyto!(k[2], ẋ)
...
xnext .= x₀ .+ (h / 6) .* (1 .* k[1] .+ 2 .* k[2] .+ 2 .* k[3] .+ 1 .* k[4])
```

It writes the substep's end into its own trial buffer, `xnext`, and returns
`true`, an acceptance. Each RK stage is one `evaluate!`, and evaluating the
right-hand side means running the sweep ([§5.3][s5-3]):

```julia
executor.cursor.index += 1
executor.bodies.sweep_1()  # y_state block, interior variant
executor.bodies.sweep_2()  # y_feedthrough block, interior variant
executor.bodies.rhs()      # x_deriv block
```

The zero-argument call on a `PhaseBody` in `executor.jl` walks the interior
chunks, which hold the continuous entries only ([D-147][d-147]). `run_entry!` calls the
author's function on a bundle of views and commits what it returns, a stage's
ports into the table and a derivative into `ẋbuf`. The controller's output cells
are not touched at any of the four evaluations. That is the zero-order hold, by
absence rather than by a runtime test ([§10.5][s10-5]).

When the backend accepts, `integrate_substep!` writes the clock at the substep's
end. It runs `_check_finite!` over the trial before anything reads it
([§13.4][s13-4]), and copies the trial into the state buffer. `RK4` never rejects.
Section 5 follows a backend that does.

**Arrival sweep and trigger.** `_localize!` finds the state at `0.08` in the
buffer and sets the cursor phase to `:arrival`. `_sample_guards!` runs one
interior sweep and then walks the guards. Each guard's sample goes into the
predicate register `now` and the numeric register `σ`, and the arrival samples
are kept as `σ1`:

```julia
triggered[i] = events.localized[i] && !events.prior[i] && σ1[i] ≥ 0
```

An event triggers when its policy is localized, its prior at the last settled
boundary was not-holding, and it holds now ([§10.4][s10-4]). If nothing triggers, the
function returns `t_end` and the step goes straight to section 3. Here the
plant's guard triggers.

**The θ = 0 validation.** The arrival state stays in the stepper's `end_point`.
The state at the substep's start comes back from the seam's `start_point`, goes
into the buffer with the clock at `t`, and is swept once more under the phase
`:validation`:

```julia
copyto!(executor.xbuf, first(start_point(stepper)))
executor.clock.t = t
_phase!(executor.cursor, :validation)
_sample_guards!(model)
copyto!(σ0, σ)
for i in eachindex(triggered)
    triggered[i] &= σ0[i] < 0
end
```

This is where an edge that the drain caused is filtered out. If the guard
already holds at `θ = 0` with this step's inputs, there is no crossing to find.
The trigger is dropped, the arrival state is put back, and the event fires in
the boundary at the step's end. It consumes no budget. The reasoning is
`localization_validation_walkthrough.md`'s.

**Root-finding.** One `evaluate!` at the arrival state leaves `ẋₙ₊₁` in
`executor.ẋbuf`, which completes the four values the cubic Hermite interpolant
needs. The trials below run no flow, so it stays there. Then `_crossing` runs
ITP ([D-018][d-018]) on `θ ∈ [0, 1]`. Each iteration is one trial:

```julia
_phase!(executor.cursor, :trial, j + 1)
dense!(stepper, executor.xbuf, executor.ẋbuf, θ, h)
executor.clock.t = t + θ * h
_sample_guards!(model)
```

`dense!` in `stepper.jl` writes `x̂(θ)` from the `start_point` pair, the
`end_point` state and the `ẋ₁` it is handed. `DP5` has its own method, which adds a
quartic term over the substep's stages ([D-589][d-589]). `Rodas5P` has one too, over the
substep's ends and its stages, and it leaves `ẋ₁` unread ([D-594][d-594]). A trial is an
interior sweep on raw, unprojected state, and the discrete cells hold through
every trial. The cursor phase `:trial` with the iteration's ordinal is what a
`StepError` reports if a guard throws here ([§13.4][s13-4]).

The bracket closes at a width in time ([D-582][d-582]). It is `localization_abstol`
where the deployment gives one, and `localization_reltol` of the step's planned
length otherwise. Here that is `1e-6 · 0.01 s`, or 10 ns.

The earliest `θ★` across the triggered events wins. A `θ★` of exactly one is
discarded as a crossing at the substep's end, and so is a `t*` whose clock
reaches `t_end`. Otherwise `dense!` writes the interpolated state into the
buffer and `_localize!` returns `t* = t + θ★·h`, or the next float after `t`
where that sum rounds onto it. In the example `t*` is `0.07266`.

**The `t*` boundary.** Back in `_integrate_step!` the clock moves to `t*`. The
step has not closed, so the boundary runs with nothing due,
`boundary!(model, OFF_TICK)` in `model.jl`:

```julia
_phase!(executor.cursor, :project)
_walk(executor.events.projections)
fired = event_phase!(model, tick)
if tick != OFF_TICK
    _phase!(executor.cursor, :ticks)
    executor.bodies.ticks(tick == ESTABLISH ? 0 : tick)
end
(fired || tick != OFF_TICK) && discontinuity!(model.stepper)
```

Projection comes first. The walk rebuilds each component's `x` from the buffer,
applies `x_projection` and writes it back whole ([§5.3][s5-3]). Authority over the
state rests here, not with the raw trials.

Then comes `event_phase!` ([§10.6][s10-6]). Round one is the boundary sweep,
`_round!(model, OFF_TICK)`, which is the two zero-argument sweeps. It is the
interior walk again, with no discrete entry in it ([D-185][d-185]). The registers are
then armed for this boundary, `last` from `prior` and the counts cleared, and
the iteration runs:

```julia
_walk(events.guards)
for i in 1:n_events
    edge = !events.last[i] && events.now[i]
    eligible = edge && events.count[i] < budget
    firing = eligible && !events.comp_fired[events.owner[i]]
    ...
end
any_fired || break
_walk(events.handlers)
_round!(model, tick)
```

An event fires when it presents an edge, its firing count is below
`firing_budget`, and no event of the same component fired this round. An
eligible event that is blocked keeps its edge for the next round ([D-191][d-191]). The
walk over the handlers runs those marked to fire. It writes the returned `x`
into the buffer, merges `m` into the mode store, and projects that component
again. A fresh sweep follows, and the loop goes around until a round fires
nothing. At quiescence the priors are updated from the settled samples.

The controller played no part in this boundary, since nothing is due at a `t*`.
The plant's handler fired, so the boundary raises the discontinuity notice as it
settles.

`settled!(hooks)` then runs the loop's hook. `publish!` captures a snapshot,
copies it into the log and bumps the wait counter ([§12.3][s12-3], [D-230][d-230]). The `t*`
snapshot is a published consistency point like any other, and `_stop_hit` scans
the stop requests on it ([§13.5][s13-5]). If one holds, `settled!` returns `true`.
`_integrate_step!` then returns at once, with the rest of the step unrun and the
clock at `t*`. The run can be checkpointed there, and a run restored from it opens
a new step at `t*` ([D-581][d-581]). If none holds, the localization count goes up and
the loop turns again.

**The remainder substep.** The next turn reads `t = t*` off the clock and offers
the distance left, `0.08 − t*`. `integrate_substep!` runs a full RK4 step from the
state the handler left. A one-step method restarts from a new state at no cost,
which is why the seam admits nothing else ([D-017][d-017]). The arrival sweep at `0.08`
finds no new edge, so `_localize!` returns `t_end` and the step closes.

Had the remainder triggered again, the loop would localize once more, up to
`localization_budget` times in the step ([D-582][d-582]). Past that budget, a further
crossing fires at the boundary that ends the substep it crosses in. A
`ChatteringBudget` warning goes into the model's `step_diag`. It is filed once
per episode, a run of consecutive steps with the fault ([§10.4][s10-4], [D-583][d-583]).

## Section 3: The boundary at the step's end, and publication

**The tick boundary.** The step closed at its planned end, so `position.i` goes
to 5. That passes the span's four steps, and the instant is due. The loop calls
`boundary!(model, 2)`, the same routine as at `t*`. The difference lies in the
argument. `_round!` with a tick calls `sweep_1(tick)` and `sweep_2(tick)`, the
one-argument variant of the phase body. It stores the tick in the cursor and
walks the full list of chunks. Continuous entries run as before. Each discrete
entry is wrapped in a `Gated`, whose `run_entry!` is the [§6.3][s6-3] gate:

```julia
(tick == ESTABLISH || (tick - gated.Φ) % gated.D == 0) && run_entry!(gated.entry, buffers)
```

With `tick = 2` and `(D₀, Φ₀) = (1, 0)` the controller is due. Its `y_state`, if
it has one, runs in the stage-1 walk from the current `s`. Its `y_feedthrough` runs in the
stage-2 walk from the freshly swept inputs. Its cells now carry `y[k]` computed
from `s[k]`. The event iteration proceeds as at `t*`. Every sweep of the iteration
uses the same due set, since the tick index is the boundary's and does not change
between rounds.

After quiescence, `bodies.ticks(tick)` walks the update block through the same
gate, under the cursor phase `:ticks`. The entry computes `s_update` off the
settled table and writes `s[k+1]` into the component's store. Updates run last,
so they read post-transition values, and they run after the output stages. The
sampled-data recursion therefore holds by construction, outputs from `s[k]` and
then the update to `s[k+1]` ([§10.6][s10-6]). A tick ran, so this boundary raises the
discontinuity notice too. The controller's new output is a step in the input
that the next step's stages read.

**A step's end with nothing due.** The seventh step ends at `0.07` with
`position.i` at 4, still inside the span. The loop calls
`boundary!(model, OFF_TICK)`. Projection and the event phase run in full, the
sweeps are the zero-argument ones, and no `ticks` body runs at all. The
controller's cells still hold the values it published at `t = 0.04`, and its `s`
is untouched until `t = 0.08`. This selection by the argument is the whole of
the discrimination [§10.5][s10-5] describes. The gate reads a tick index, and a
boundary with nothing due has none.

**Publication.** The turn ends with `settled!(hooks)`. `publish!` takes a pooled
snapshot that no reader holds. It writes the clock, the boundary ordinal and a
capture of the signal table into it, then stores it as `latest`, logs it and
wakes the waiters ([§11.2][s11-2]). `_stop_hit` scans the stop requests on that
snapshot. If an honoured one holds, `run_step!` returns `true`. The loop reads the requester
again off the same snapshot and returns `ModelRequestedStop(requester)`
([§13.5][s13-5]). Otherwise the loop proceeds to the next step's start, and the cursor's
trail restarts at `:drain`. The phases that follow are `:integrate`, `:arrival`,
`:validation`, `:trial`, `:project`, `:round`, and `:ticks` where something is
due. Under an adaptive method a run's first step enters `:start` before
`:integrate`, for its starting estimate (section 5). Under `Rodas5P` a substep whose
start has a finite derivative enters `:jacobian` right after it, and `:integrate`
follows. On a run's first step the probe's `:start` comes between them.
A `StepError`'s cursor names one of them ([§13.4][s13-4]), and its `t_entry` is the
time the step started from, here `0.07`, whatever `t*` came before the throw.

**Boundary count.** The eighth step published twice, at the `t*` and at the due
instant. The seventh published once. `step!(sim)` counts each as one step.

## Section 4: Boundary zero, for contrast

The simulation's `init!` runs boundary zero through the model's `init!`. That
one sets the clock at the origin and calls `_place!`, which recovers the position
from the clock and so opens the first span. It then calls `boundary_zero!` under
the catch that marks a throwing model not consistent ([§13.4][s13-4], [D-223][d-223],
[D-527][d-527]). `boundary_zero!` is `boundary!(model, ESTABLISH)`.

The sequence is the ordinary one with one difference. `ESTABLISH` is a marker in
place of a tick index, and the gate admits every discrete output stage against
it, due or not ([§14.5][s14-5], [D-205][d-205]). The `t₀` snapshot therefore carries the
authored world fully evaluated. The update block runs as `bodies.ticks(0)`, the
ordinary gate at index `0`, which admits exactly the `Φ₀ = 0` components
([§6.3][s6-3]). The model's `init!` then calls `settled!(hooks)`, which publishes the
`t₀` snapshot. Nothing in the loop above is entered, since boundary zero has no
drain and integrates nothing.

## Section 5: Steps under an adaptive method

An adaptive method chooses each step's length under error control ([§10.2][s10-2]). Of
sections 1 to 3, three places change. The step's end comes from shaping a
proposal instead of dividing the span in advance. The attempt loop meets
rejections. After a `t*`, the rest of the step is shaped from a proposal too.
The drain, validation and root-finding, the boundaries and publication are as
above. This section follows the steps between two due instants of a run and
quotes the lengths they took.

**The example.** A first-order lag with `τ = 0.05 s` prefilters the root input
`ref`. A damped oscillator, the plant, is driven by a discrete proportional
controller due at every base tick, `(D₀, Φ₀) = (1, 0)`, which reads the lag's
output against the plant's. A localized sign-form guard watches the lag's output
rise through `0.75`, and its handler writes only its own mode. The deployment
is:

```julia
Simulation(model; h_max = 1//10, Δt_base = 1//20, h_min = 1//10_000,
           algorithm = BS3(reltol = 1e-4, abstol = 1e-7))
```

The run starts at rest with `ref = 0.5`. At `t = 0.6` the caller stages
`ref = 1.0`. The due instants ahead are `0.65`, base tick 13, and `0.7`, base
tick 14. The position holds each span with a count of one, `steps = 1`, and
`t_due`, the clock of its end. No count of steps is known in advance.

**The notice.** The drain at `0.6` wrote `ref`, so `run_step!` raises the
discontinuity notice before the first substep. `BS3` clears its controller's
memory and keeps its proposal:

```julia
discontinuity!((; control)::RKStepper) = (control === nothing || (control.memory = 0.0); nothing)
```

The memory was already clear here. The tick at `0.6` raised the notice too, and
two notices before a substep mean one. The proposal the backend keeps is that of
the last step before `0.6`, `0.0283`.

**The shaping rule.** Before it evaluates a substep's start, the loop in
`_integrate_step!` asks whether the step starts a run. Its other branch then uses the
answer:

```julia
# an infinite proposal marks a run's first step, below
starts_run = !fixed && propose(model.stepper) == Inf
...
starts_run && _start_stepper!(model, t_limit, land_at)
(h, t_end) = _shaped(model, propose(model.stepper), t, t_limit)
# past the shaping, which `land_at` never enters
if _crosses(clock, t_end, land_at)
    t_end = oftype(t_end, land_at)
    h = t_end - t
end
(h, t_end) = integrate_substep!(model, h, t_end, t_limit)
t < t_end || _refuse_boundary(model, :resolution, _exact_sum(t, h))
if localizations == 0
    t_limit, land_at, step_length = t_end, Inf, _seconds(h)
end
```

`_shaped` in `model.jl` clamps the proposal into `[h_min, h_max]` and divides the
distance `r` to the due instant into equal steps no longer than it ([D-460][d-460]). It
counts the steps in `_shaped_steps`:

```julia
cap = _clamped(model, proposal)        # max(min(proposal, h_max), h_min)
floor_steps = max(1.0, floor((r + slack) / h_min))
cap ≥ r ? 1.0 : max(1.0, min(ceil((r - slack) / cap), floor_steps))
```

From `0.6` the distance to the due instant is `0.05`, so the count is
`⌈0.05 / 0.0283⌉ = 2` and the length is `0.025`. Taking `0.0283` and then a
remnant of `0.0217` would end the span on a step the controller never asked for.
Equal division leaves no remnant. The rule runs again at every step's start,
from the clock, so the division is never a plan carried from one step to the
next. A step's end before the due instant is the clock plus the accepted length,
on no grid. `slack` is 4 ulps of the larger of the clock and the due instant, so a
proposal that divides the distance exactly takes its count and no step more.

With nothing discrete in the model no instant is due, `t_due` is `Inf`, and the
step is the clamped proposal ([D-578][d-578]).

**A rejected attempt.** `BS3` has four stages. The first is the start's, and `attempt!`
evaluates the other three. The fourth is
the derivative at the trial's end, and the four give the difference between the
third-order solution and the embedded second-order one. The error is that
difference over `abstol + reltol·max(|xₙ|, |xₙ₊₁|)`, the maximum over the state,
on values alone. The drained reference moved the lag's derivative from about
zero to `10 s⁻¹`, so the attempt of `0.025` scores about 9.3, and `_decide!`
rejects it with a shrunken proposal:

```julia
shrink = isfinite(scaled_error) && attempt < strongest_from ?
         max(STEP_STRONGEST, STEP_SAFETY * scaled_error^(-1 / order)) : STEP_STRONGEST
control.proposal = h * shrink
```

`strongest_from` is the method's own, and no attempt of `BS3` or `DP5` reaches it.
Under `Rodas5P` it is 2, so a substep's second rejection shrinks the length fivefold, and
so does each later one ([D-594][d-594]).

`integrate_substep!` then discards the trial unread and puts the substep's start
back:

```julia
copyto!(executor.xbuf, first(start_point(model.stepper)))
clock.t = t
...
(h, t_end) = _shaped(model, propose(model.stepper), t, t_limit)
```

The stages wrote the state buffer and the clock as scratch, and the first two
lines undo both. The stages also left the table at a stage point, which does not
matter. The retry goes from the derivative that the stepper kept, and evaluates
nothing at the start ([D-604][d-604]). It is shaped by the same rule, toward the same limit. The
proposal `0.0107` gives a count of 5 and a length of `0.01`, which scores 1.13
and is rejected too. The proposal `0.00865` gives a count of 6 and a length of
`0.008333`, which scores 0.70 and is accepted. The cursor's attempt reads 3,
which is what a `StepError` here would name ([§13.4][s13-4]).

**The controller.** An accepted attempt proposes the next length. With the memory
clear, the factor is the elementary `0.9·err^(-1/3)`, so the step of `0.008333`
at 0.70 proposes `0.008465`. With a memory, the factor is the
proportional-integral one, which also weighs the previous accepted error:

```julia
factor = control.memory == 0.0 ? STEP_SAFETY * scaled_error^(-1 / order) :
         STEP_SAFETY * scaled_error^-pi_error * control.memory^pi_memory
control.proposal = h * clamp(factor, STEP_SHRINK, STEP_GROWTH)
control.memory = max(scaled_error, STEP_MEMORY_FLOOR)
```

The order and the two gains are the method's, read from `_control_constants`. `BS3`'s
order is 3 ([D-589][d-589]).

The second step, from `0.608333`, scores 0.53 and proposes `0.00829`. From
`0.616667` the distance `0.033333` fits four steps of `0.008333`, but the
proposal is shorter, so the count is 5 and the length is `0.006667`. A step never
exceeds the proposal, except by the slack or at the floor. The first four steps
end at `0.608333`, `0.616667`, `0.623333` and `0.63`, and each one's end
publishes a boundary. Each start drains, reads the stop word and meets the pacer.

**A `t*` inside a step.** The fifth step starts at `0.63`. Its substep of
`0.006667` is accepted, and that fixes the step's latest end, `0.636667`, in
`t_limit` ([D-577][d-577]). The arrival sweep finds the guard holding. Validation and
root-finding run as in section 2 and place `t*` at `0.634652`. The lag's exact
crossing is `0.6 + 0.05·ln 2 ≈ 0.634657`.

The `t*` boundary settles, and the loop turns again inside the same step. The
handler fired, so the boundary raised the notice and the memory is clear. The
proposal is still the one that the whole accepted substep gave, `0.00741`. The
rule shapes it toward `t_limit` and not toward the due instant. What is left is
`0.002015`, shorter than the proposal, so one substep closes the step at
`0.636667`. A shorter proposal would have divided what is left, and the first
end that is not a `t*` would have closed the step sooner.

The fixed end is what makes a step close. Without it, an event that keeps
recurring could end every substep before its end, and the step would never drain
again nor read a stop.

**To the due instant.** The substep of `0.002015` scores 0.0043, and its proposal
grows to `0.0112`. From `0.636667` the distance `0.013333` divides in two, and
one step of `0.006667` is taken. It proposes `0.00467`, so the `0.006667` left
divides in two again. At `0.646667` the proposal, `0.00608`, exceeds the
`0.003333` left. `_shaped` then returns the due instant itself as the end, so the
clock lands on `0.65` exactly.

**The tick and the next span.** The boundary at `0.65` runs the controller's
output stage and update, as in section 3, and the tick raises the notice. The
next step opens the span to `0.7`. The proposal `0.00465` divides it into eleven
steps of `0.004545`, and the first of them is taken. Its proposal, `0.0130`,
divides the remaining `0.045455` into four, and one step of `0.011364` is taken.
Its proposal, `0.00815`, divides the remaining `0.034091` into five, and one step
of `0.006818` is taken. The last three steps are `0.009091` each.

**The count.** From `0.6` to `0.7` the loop took 14 steps. They made 17 attempts, 2
of them rejected, and published 15 snapshots, which are the `t*`, the two due
instants and the twelve other step ends. Every substep evaluates its start
once, and every attempt the other three stages, rejected or not. `RK4` under the
same deployment takes each span in one step, so it takes 2 steps and publishes three snapshots, at the `t*` and at the two due
instants. Its `t*` is `0.635221`, located on the dense output of one substep
across the whole span.

**The floor.** Nothing here comes near it. From `0.6` the shortest step the rule
allows is `0.05 / ⌊0.05 / 0.0001⌋ = 0.0001`. Two branches of
`integrate_substep!` reach it:

```julia
accepted || (_at_floor(model, h, t, t_limit) &&
             (accepted = _report_floor!(model, t, h, attempt, :rejected)))
...
if attempt == model.deployment.attempt_budget
    (h, t_end) = _shaped(model, Float64(model.deployment.h_min), t, t_limit)
    _report_floor!(model, t, h, attempt, :budget)
```

A rejected attempt that the rule could not shape shorter is committed anyway, and
`StepFloor` records it with the reason `:rejected`. A substep whose attempts
reach `attempt_budget`, 7 by default, takes its next attempt at the floor, with
the reason `:budget`. The warning goes to the model's `step_diag`, once per
episode ([D-583][d-583]). A forced substep may be up to just under `2·h_min` long, since
the floor is read by count.

**Across runs.** `checkpoint_stepper` reads the backend's carried pair, the
proposal and the memory, into the checkpoint's state, and `restore_stepper!`
writes it back with no notice. A restored run therefore proposes what the
original proposed ([§12.6][s12-6]). `init!` calls `reset_stepper!` before boundary zero,
which sets the pair to `(Inf, 0.0)`. The infinite proposal marks a run with no
attempt behind it, and `starts_run` in the loop above tests for it.
The start is then evaluated under the cursor phase `:start`, and `_start_stepper!` in
`model.jl` calls the backend's `start!`. `BS3`, `DP5` and `Rodas5P` evaluate the model
there once more, at a probe within `h_min` of the start. From the two derivatives
they set the proposal, no longer than the deployment's `h_max_start` ([D-590][d-590]).
`_start_stepper!` then puts the state buffer and the clock back, and `_shaped`
shapes the estimate as it does any proposal. A model at a `Dual` takes the steps its
`Float64` twin takes, since the error reads values alone.

**An implicit attempt.** `Rodas5P`'s `attempt!` in `rosenbrock.jl` takes the place of
the one above, and the rest of this section holds under it ([§10.2][s10-2], [D-594][d-594]). Its
`open_substep!` keeps the start as any method's does. It then calls
`evaluate_jacobian!` in `jacobian.jl`, unless the start's derivative is not finite. That
one sets the phase to `:jacobian`, and `flow_jacobian!` beside it computes the partials of the
derivative to the state and to the time. The latter copies the state, the clock, the root
inputs and the controller's held cells into a second executor at `ServiceDual`, which
holds the model's own modes. It seeds the states and then the clock, in groups of eight,
and evaluates once per group ([D-595][d-595], [D-600][d-600]). `_zero_nonfinite!` puts zero for each
partial that is not finite and files `NonfinitePartial` ([D-597][d-597]). Every attempt uses this one
Jacobian, since each starts where the substep did ([D-596][d-596]). The matrix is factored
once an attempt, and each of the eight stages is solved with it, the last seven after an
evaluation of their own. A stage that comes out not finite ends the attempt as a
rejection.

<!-- citation link definitions — generated by tools/linkify.jl; do not edit -->
[d-017]: ../log.md#d-017--framework-owned-simulation-loop-with-a-stepper-seam
[d-018]: ../log.md#d-018--tier-2-event-localization-via-dense-output-and-bracketed-root-finding
[d-101]: ../log.md#d-101--implement-replay-as-the-ordinary-loop-with-two-substitutions
[d-147]: ../log.md#d-147--split-the-sweep-into-static-interior-and-boundary-variants
[d-185]: ../log.md#d-185--adopt-the-phased-two-form-sample-time-declaration
[d-191]: ../log.md#d-191--defer-not-consume-the-edge-on-a-blocked-event
[d-205]: ../log.md#d-205--boundary-zero-publishes-every-discrete-output-stage-due-or-not
[d-223]: ../log.md#d-223--host-the-runtime-catch-in-boundary-zero-under-the-services-disposition
[d-230]: ../log.md#d-230--stamp-the-snapshot-with-the-trajectorys-boundary-ordinal-not-the-wait-counter
[d-445]: ../log.md#d-445--advance-the-frame-through-boundaries-on-three-lattices
[d-447]: ../log.md#d-447--run-a-steps-first-stage-over-a-fresh-table-as-the-flow-alone
[d-449]: ../log.md#d-449--bound-the-step-by-h_max-and-take-each-span-in-equal-steps
[d-452]: ../log.md#d-452--split-each-step-between-a-proposing-backend-and-a-shaping-model
[d-455]: ../log.md#d-455--integrate-every-step-by-the-float-distance-between-its-two-clocks
[d-456]: ../log.md#d-456--write-each-clock-the-model-knows-exactly-as-the-float-nearest-its-instant
[d-460]: ../log.md#d-460--shape-a-proposed-step-between-the-floor-and-the-bound-and-accept-at-the-floor
[d-527]: ../log.md#d-527--mark-a-run-opened-at-its-doors-last-write-and-make-the-models-status-a-boolean
[d-572]: ../log.md#d-572--let-the-clock-alone-limit-a-run-and-refuse-the-step-it-cannot-resolve
[d-577]: ../log.md#d-577--run-the-loop-by-steps-and-remove-the-frame
[d-578]: ../log.md#d-578--require-h_max-and-count-a-run-on-the-base-tick-alone
[d-579]: ../log.md#d-579--end-a-step-at-t_end-and-at-the-instants-of-land_at
[d-581]: ../log.md#d-581--take-a-checkpoint-wherever-a-run-rests-and-store-no-position-in-it
[d-582]: ../log.md#d-582--localize-to-a-fraction-of-the-step-or-a-width-in-seconds-under-a-budget-per-step
[d-583]: ../log.md#d-583--report-a-budget-or-a-floor-once-per-episode
[d-584]: ../log.md#d-584--key-the-trace-by-the-time-of-the-drain-and-carry-the-last-drain-in-a-checkpoint
[d-589]: ../log.md#d-589--ship-dormandprince-54-as-the-second-adaptive-backend-for-offline-studies-of-smooth-models
[d-590]: ../log.md#d-590--estimate-an-adaptive-runs-first-step-from-the-model-and-bound-it-by-h_max_start
[d-594]: ../log.md#d-594--ship-rodas5p-a-rosenbrock-method-of-order-54-as-the-implicit-backend-for-stiff-models
[d-595]: ../log.md#d-595--take-an-implicit-methods-jacobian-by-the-seeded-pass-in-a-scratch-executor-of-the-steppers
[d-596]: ../log.md#d-596--keep-an-implicit-methods-jacobian-across-a-rejection-and-never-across-steps
[d-597]: ../log.md#d-597--read-a-partial-that-is-not-finite-as-zero-under-an-implicit-method-and-warn-once-per-episode
[d-600]: ../log.md#d-600--take-an-implicit-methods-derivative-by-the-time-from-the-same-seeded-passes-and-let-source-walk
[d-604]: ../log.md#d-604--hand-a-backend-each-substeps-start-once-and-let-every-attempt-go-from-it
[s10-2]: ../design.md#102-the-stepper-seam
[s10-4]: ../design.md#104-localization-mechanics
[s10-5]: ../design.md#105-multi-rate-execution-sweeps-spans-and-the-clock
[s10-6]: ../design.md#106-event-iteration-at-boundaries-to-quiescence-budgeted
[s10-7]: ../design.md#107-real-time-pacing
[s11-2]: ../design.md#112-outbound-snapshot-publication
[s11-5]: ../design.md#115-inbound-the-input-trace
[s11-8]: ../design.md#118-diagnostics-and-liveness-the-per-writer-diagnostic-cell
[s12-1]: ../design.md#121-control-plane
[s12-2]: ../design.md#122-loop-scheduling-wait-primitive-yields-thread-budget
[s12-3]: ../design.md#123-the-next-snapshot-wait
[s12-6]: ../design.md#126-run-lifecycle-and-partial-advance
[s13-4]: ../design.md#134-runtime-failures-one-catch-site-an-execution-cursor
[s13-5]: ../design.md#135-termination-is-a-state-not-an-exception
[s14-5]: ../design.md#145-boundary-zero-an-ordinary-boundary-with-authored-incoming-transitions
[s2-1]: ../design.md#21-time-and-boundaries
[s5-3]: ../design.md#53-structural-feedthrough-stage-roles-execution-order-and-step-boundaries
[s6-3]: ../design.md#63-rates-down-the-hierarchy
