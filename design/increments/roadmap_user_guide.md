# Roadmap: what the user guide owes

The items that the user guide of `../pending.md`'s work order must cover somewhere.
`../pending.md`'s bullet carries the state of the work.

This is not an outline of the guide. Its structure is not decided, and nothing here decides it. Each
item stands alone and goes wherever the final structure has a place for it. The headings below only
help to find an item, and neither they nor the order of the items mean anything more. A new item is
added under the heading that fits it best, with the sections and entries it rests on, and an item is
deleted when the guide covers it.

## Modelling

- **Jumps** (§2.3, §3.1). One written into a `Source`, `Fn` or `Junction`, or a `Switch` whose
  `select` comes from a continuous quantity, lands inside a step. A unit jump at 0.55 s integrated
  by `RK4` at `h_max = 0.1` was off by 0.033 at 1 s, and to rounding alone with a localized `Step`
  or a `Comparator`. A kink such as a clamp needs no event, since its error is of second order. A
  `Comparator` feeds `select` directly, and a `Relay` needs a fold in between.
- **When an expression deserves a component** (§13.7). Each costs a build entry, a cell, a gather
  and a scatter, so a gain belongs in the consumer's stage. `Fn` is for two children one does not
  want to edit.
- **Rates** (§6.3, §8.7). How they compose. A child `Relative(D, Φ)` under a scope that ticks every
  `D₀(s)` base ticks at phase `Φ₀(s)` ticks every `D·D₀(s)` at phase `Φ₀(s) + Φ·D₀(s)`, and a phase
  leaves `Δt` alone. A design ratio or an instrument's own rate belongs to the assembly's type, and
  a preference of the deployment is a field that `sample_times` reads.
- **`Absolute` or `Δt_base`** (§8.7, §9.2, R46 of `roadmap_tutorial.md`). An `Absolute` entry is for
  a rate that is a fact about the modeled system, such as a sensor that delivers at 50 Hz whatever
  runs around it. Two entries of one period are two clocks that agree by arithmetic. Children that
  must tick together share a grid and take `Relative` entries, and the deployment passes `Δt_base`.
  The tutorial shows no `Absolute` entry.
- **Workspaces** (§7.3, §8.2). In-place work goes in `ws`, and an isbits copy is returned as the
  state. A random generator lives in `ws`, and the words that fix its next draw in `s`.
- **`condition` across packages** (§14.2). A method written without `import Redstone: condition`
  works while its parent is in the same package, and is a `MethodError` once a parent elsewhere
  calls it.
- **Checking that a component allocates nothing.** A recipe for a user's component, neutral on the
  tool: bind a phase body to a name and read a plain call on it, interpolated with `$` under
  BenchmarkTools. It says why a bare stage call is not what to read, since `@allocated` reads 0 on a
  stage that allocates only its result, and why a field read inside the expression reads bytes on a
  clean body. The tutorial does not carry it. The readings are in item 3 of `roadmap_test_suite.md`.
- **Signals that a consumer queries** (§4.4, D-008, D-518, R14 of `roadmap_tutorial.md`). A port can
  carry a parametric field, such as a uniform wind or a flat terrain, as an isbits struct that each
  consumer evaluates at its own point. Bulk data, such as a heightmap, never travels on a port. The
  function that builds the model loads it once and hands the one object to each component that
  queries it. The part that varies travels as a signal, and the consumer joins the two.

## Integration

- **Instants that cut a step, `t_end` and those of `land_at`** (§10.5, D-579, D-591). An instant
  changes no step before the first one it cuts. One within 4 ulps of a step's end cuts nothing, so
  `k * 0.1` meets a tick at `k//10`. A sum such as `t += 0.1` drifts past that width, and each of its
  instants costs a short step. Under a fixed-step method the rest of a step that `land_at` cuts
  follows, and the later ends stay in place. Under an adaptive method the cut step can stand for
  several shorter ones, or several can lead to the instant where the method rejects the cut length.
- **Counting steps** (§12.6). A step that an event divides counts once, and a fixed step that a
  `land_at` instant cuts counts as two. To stand before an event, give `t_until` an earlier instant,
  or declare one in `land_at`.
- **The bounds of an adaptive method** (§9.2, §10.2, §10.7). A higher `h_min` bounds the work of a
  run at the floor, which loses error control there and warns `StepFloor`. A short `h_max_start`
  beside a very long `h_max` needs a lower `h_min`, since it must be at least twice the floor.
- **Offline studies under an adaptive method** (§10.2, §10.4, D-589, D-590). When `DP5` pays, and
  when a kinked model starves it. That a start at rest or in trim, or a stiff model under `DP5`,
  wants a short `h_max_start` beside a long `h_max`, and that this bound guards the first step
  alone. That `h_max` sets the default floor, 1 ms at 1000 s, so a long bound can meet `StepFloor`
  at a fast transient. That the budget of localizations is a step's, so long steps over frequent
  events spend it and a shorter `h_max` is the cure. That `localization_abstol` is due at a tight
  tolerance. That the log is uneven, and `land_at` gives regular instants.
- **Stiff models** (§10.2, D-594). The remedy that comes first, which is to replace a fast state by
  its steady value. When to pick `Rodas5P`, by the fast rate times the tick period and the number of
  states. On a model cheap to evaluate it pays against `BS3` from a product of about 35 at 4 states,
  90 at 12 and 190 at 50, and at `reltol = 1e-6` from about 100, 300 and 1000. The figure is up to
  twice that where every tick moves the fast state by many tolerances, and lower where none does or
  where the model is dear to evaluate. The lower `h_min` that a fast rate times `h_max` past about
  `1e5` needs. The lines of `Project.toml` that set ForwardDiff's `nansafe_mode`, and its
  `LocalPreferences.toml` form, both ignored in silence unless the project names ForwardDiff. The forces
  to smooth, those that follow the direction of a velocity and do not vanish with its size, as a tyre's
  or Coulomb friction (D-605). The guard that misses an overshoot inside a step. A jump in a
  forcing, which belongs on a boundary, by a discrete component's output or an event, since a
  comparison with `t` reads the wrong side on one of the two steps that meet there. A pinned output
  that follows the time, which slows the method without a warning. The clock at a Unix time, which
  rounds each step too coarsely for a tight tolerance under any method.
- **The limited integrators** (§10.4, §13.7, D-566). The default divides the step where the input
  crosses zero, at about 20 trial evaluations a departure. With `localized = false` the component
  leaves at the next boundary, with an error of at most about `a h² / 2` a departure, where `a` is
  the input's slope at the crossing. It lands in `x`, or in `v` for the double one, whose `q` then
  drifts. A `FiringBudget` warning names their events, `hit_upper`, `hit_lower`, `leave_upper`,
  `leave_lower` and `reset`, the first four numbered by element over an array.

## Runs

- **Calls on one simulation do not overlap** (§12.6, D-532), beside a run spawned on its own task
  and stopped from another. It says to wait for that run, with `wait(task)`, before reading it. The
  docstring of `Simulation` carries the rule until then.
- **The task that calls a paced run** (§12.2, D-592). The root task first, and
  `Threads.@spawn :interactive` under two interactive threads where the prompt is to stay free, with
  the limits of each.
- **The rest on a paced run** (§10.7, §12.2), which `run!`'s docstring states in brief. What a
  `lead` costs: one of more steps takes less processor time and lets an input wait longer, and one
  that spans two steps or more in under 10 ms costs more than the default and still runs steps
  early. The timer of 1 ms on Windows, and the setting it leaves on the process. Which threads the
  thread budget counts, and how many to start Julia with.
- **`lead` in a hardware-in-the-loop run.** Such a run sets `lead = 0` and sizes its step for the
  loop's bandwidth, since the time between two waits sets the phase error. The ruling is item 12 of
  `20261226_frame_removal/notes_frame_removal.md`.
- **`h_max` in a paced run or one with devices.** It is chosen by how long an input may wait, since
  none lands until a step ends. The ruling is item 17 of
  `20261226_frame_removal/notes_frame_removal.md`.
- **Reading a flight between its boundaries**, since the framework samples nothing there.
  Interpolate the columns that `series` returns with an interpolation package, by a cubic spline for
  `BS3` and a quintic one for `DP5`. Split at jumps, and read a held signal as it is. The schedule
  gives the ticks and the trace the input changes. Event firings are not recorded, so the model
  publishes something that shows them, such as a mode. The evidence is in
  `20261227_step_loop/probes/interpolation/`.
- **Long runs and memory** (§9.8, §11.5). A trace grows with no ceiling. A refusal of memory ends
  the run `errored`, and `trace` still returns the earlier batches.
- **Warnings that cross runs** (§11.8, §12.7). A call that opens a run drops the staged batches and
  keeps the diagnostics, so a write rejected while stopped shows in the next run's first step.

## Devices

- **Advice for device authors** (§9.8, §11.4, §11.6, §12.2 to §12.4, D-541, D-571).
  - What the framework cannot enforce on code that shares the loop's process. To reach a safepoint
    often, since a device's longest stretch without one is added to every collection pause, to
    allocate little, to yield when threads are few, and to take on one task at a time. The ruling and
    its evidence are in `20261217_pooled_snapshots/notes_pooled_snapshots.md`, section 3.
  - Staging. A `stage!` of up to 32 pairs, written out or splatted from a tuple, allocates nothing
    where each face is a `String`, a `SubString{String}` or a `Symbol`. The splat of a `Dict` or a
    `Vector` allocates. More pairs can go in several calls, but a step may start between two. A device
    that stages without pause can delay its own inputs.
  - Reading. A device that must send the final snapshot reads `latest(handle)` once more after its
    loop. A script that polls `lifecycle` or `latest` holds back every collection by the length of
    what it runs between two calls.
  - Old tasks. One is found by the device's instance, so one of another simulation is not seen, nor
    hardware that a new instance finds held.

## Control, trim and linearization

- **Which lag to pick** (§13.7). For a scalar, `FirstOrderLag(τ = τ, x0 = x0)` is
  `TransferFunction(num = (1,), den = (τ, 1), u0 = x0)`. The lag also takes arrays, and its state is
  its output.
- **Controllers** (§5.4, §8.2, §13.7, D-500, D-515, D-554). The material is in
  `../companions/pid_anti_windup.md` and `../companions/lqr_tracker.md`. How to choose `Tt`, with
  `√(Ti Td)` or `Ti` as the usual start and a short one in standby. Which anti-windup to pick, own
  limits, `saturation` or `v`, and that `v` alone is always followed. The cascade, with the sign of
  a code under negative gains. Switching without a bump. `Tt = 0` on the discrete tier. Starting at
  a trim. Gain schedules, and when to put `Freeze` on one. The tracker's gains from `trim!` and
  `linearize`.
- **Trims that do not converge** (§14.7, §14.8, D-262, D-552). Read `residuals` beside `tolerances`.
  A decision in `saturated` sits at its bound. A limit inside the model does not show there, nor
  does a `Pinned` output that hides a decision. A discrete output holds its value for the guess
  through the search, so derive the controller's state in closed form and write it in the condition.
  Keep the default `λ₀`, since a larger one makes the solver crawl. A check belongs on a quantity
  the model measures by itself.
- **What a hidden dependence costs** (§8.2, §13.7). A pinned output passed through `drop_partials`,
  or a `Freeze`, removes that coupling from `linearize` and from the Jacobian of `Rodas5P`. The
  residuals of `trim!` keep it, but its search does not see it, so it converges slowly or stalls. A
  loop closed through a discrete controller reads as open in `linearize`.
- **Reusing a trim problem or a tap set in a larger model** (§14.9, D-277, R14 of
  `roadmap_tutorial.md`). Written for a component alone, it serves wherever that component sits,
  through `at`. How its input names resolve there. The tutorial shows `at` on conditions only.
