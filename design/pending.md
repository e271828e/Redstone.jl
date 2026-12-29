# Pending

What `src/` and `test/` still owe the design, the release work the spec
does not ask for, and the questions the design leaves open, in two lists:
the work order, and the items with no order. Every item here is known and
recorded; none is abandoned. `check_refs.jl` and `check_rows.jl` read this
file, so every `§N` and `D-nnn` below resolves or the tools go red.

## The work order

The bullets stand in working order, the first one next. The first release
is an item of the list, and the items after it are ordered too. Where an
item changes what the spec says, the spec edit is part of the item.

- **The faults that the docstring pass found.** Six, each reproduced by a probe on 2026-12-29 and none
  fixed. They come first because two concern chapters 5, 6 and 9 of the tutorial, which the user has yet to
  review.
  - **The gate of `PID` and `DiscretePID` has the wrong sign under a negative `Ki`** (§13.7, D-554).
    `gated_error` compares the code with the sign of `r - y`, and `Ki` multiplies after it. At `Ki = -0.4`
    and a code of `1`, an error of `-1` still raises `u_int`, and one of `1`, which would lower it, is
    blocked. The trackers are free of it, since they gate `K_int (z_ref - z)`. The candidate gates `Ki e`
    likewise. The docstrings of `PID`, `LQRTracker` and `AbstractAntiWindupController` and
    `design/companions/pid_anti_windup.md` state the present law and change with it.
  - **The tutorial's cascade passes a code of the wrong sign** from `q_ctl` to `θ_ctl`. `q_ctl` has negative
    gains, so it publishes `-1` where its reference is too high, and `θ_ctl` then blocks the error that
    recovers. The wire stands in `cascade` of `examples/src/longitudinal.jl` and in chapters 5 and 6, and the
    fix above does not cure it. No logged boundary of the tutorial's flights has `q_ctl` on its limit, where its
    command peaks at 0.084 rad of 0.5. The cure is a choice for the user, since the tutorial shows it. One is a
    component that negates the code.
  - **A device whose `unblock!` closes what it sends on loses the final snapshot** (§12.4). `_tail!` wakes the
    devices and calls each `unblock!` at once. A sender that closes its socket there lost the final snapshot in
    20 runs of 20, on one thread and on four, with a message of 8 bytes. With the default `unblock!` it lost
    none. The throw counts as shutdown, so nothing is reported. §12.4 says that publishing first "guarantees
    that output devices can flush the true final state", which does not hold for such a device. The cure needs a
    ruling, in the tail or in the contract of `unblock!`.
  - **The message of `ReadResolution` with reason `:deriv_at_rest` is wrong** (§14.4, §14.10, D-488). It says
    that `linearize` evaluates the model before it reads a derivative, but `linearize` refuses `get_deriv` as a
    tap (D-272). Only the `reads` of a `TrimProblem` resolve one.
  - **The message of `TrimCommitResiduals` leaves out a cause** (§14.5, §14.8, D-155). It names `x_projection`
    and a fired handler. A discrete output that depends on a decision moves the committed point too, since the
    search holds that output at its value for the guess. A probe converged with a residual of 0 and committed
    -0.5. `trim!`'s docstring names all three. §14.5 and §14.8 name two, and their change needs the user.
  - **A `stop_reason` that returns no `String` escapes the build as a raw `MethodError`** (§13.5, D-316), from
    the conversion in `_as_type`, with no component named. A `Symbol` and an `Int` do so, and a `SubString`
    converts.
- **The tutorial and the README.** The tutorial builds the longitudinal
  aircraft from scratch in nine chapters, in an arc of six increments.
  Stage reached: increments 1, 1b and 2 are pushed. Increment 3's pages,
  chapters 4 to 8, are committed as `974a49ae`, reviewed cold, fixed as
  `6888b2c6` and `70a37f93`, and pushed, and its record is
  `design/increments/20261130_tutorial_chapters/notes_tutorial_chapters.md`.
  Increment 4, the tracker, is committed as `847a50ae`, reviewed cold,
  fixed as `4abf785c` and pushed, and its record, with the rulings K1 to
  K21, is
  `design/increments/20261201_tutorial_tracker/notes_tutorial_tracker.md`.
  The user's second review pass comes before increment 5. The user reads
  each chapter closely and runs every block by hand, the notes are
  discussed, and the chapter is edited where they call for it. Stage
  reached: the Introduction and chapters 1 to 3 are closed, with the
  inspector and the deployment brought into the first two by R39 to R43 of
  the roadmap and chapters 1 to 3 closed on their own ends by R44, and
  the baseline stands at `d1050b7d`. The agent also read each of the
  three critically at the user's request, chapters 1 and 2 in a
  reopening, and its findings are applied. Chapter 4 is next. The
  inspector's
  v0.1.8 hosts the six models and their images, which the user approved
  on 2026-12-10, so each later chapter of R39 takes its image and link
  with its passage. The workflow and the rulings are in
  `design/increments/20261209_tutorial_review/notes_tutorial_review.md`,
  and the friction found goes to the list of
  `design/increments/roadmap_api_audit.md`.
  Increment 5, the closing, is left.
  The plan, the arc's rulings, the open decisions and the rules for the
  pages are `design/increments/roadmap_tutorial.md`; the increments'
  records are
  `design/increments/20261118_tutorial_example/notes_tutorial_example.md`,
  `design/increments/20261127_tutorial_rates/notes_tutorial_rates.md`
  and
  `design/increments/20261119_tutorial_pages/notes_tutorial_pages.md`. The
  README keeps its quick start, shows three of the chapters condensed with
  the plot and the diagram, and links to the tutorial; the interactive part
  is the binding's few lines until the live inspector gives a recording.
- **The API audit.** The API is reviewed as a whole before the release: the
  friction review first, then the exported-name audit, then the friction
  review's pass over the diagnostic messages, which waits for the names.
  Until the second runs the module exports nothing (D-226). It decides the
  export list, the extension-only surface, the operator side's packaging
  and the boundary cases. The scope and the
  items are `design/increments/roadmap_api_audit.md`.
- **The API docstrings' two later passes**, under
  `design/rules/docstring_rules.md`. An unexported name's docstring follows
  the comment rules of `design/rules/code_rules.md`.
  - The examples pass gives each docstring that earns one a `jldoctest`
    block under rules 35 to 46. The rules were settled on 2026-12-15, ahead
    of the order, and the pilot is done. Eight blocks exist, on
    `Group`'s constructor (D-473), `signal`, `set`, `get_state`,
    `AbstractComponent`, `Fn`, `SumJunction` and `input_passthrough`, whose
    block calls `output_passthrough` too. The rest of the pass is next. One
    question is open from the pilot: `AbstractComponent`'s block fits rule
    45's ten prompts only with every store and port bare, so it shows no
    named one. The order placed the pass after the tutorial and the
    exported-name audit, since a block written earlier imports every name
    it uses. After the audit each block drops the imports the exports make
    redundant, which `design/increments/roadmap_api_audit.md` lists among
    what waits on it.
  - The signature-and-link pass follows the audit's renames, since a rename
    costs a signature line and the Documenter build catches a stale link.
- **The first release.** Registration in General, the tag, the inspector's
  registration, and the announcement, in that order. Registration is quiet and the announcement
  is the public moment, so the announcement waits for everything above.
- **The inspector, stages 2 to 4**: the bridge, an ordinary device serving
  the handle over a socket; the live inspector, values on the diagram; and
  the cockpit, panels over the bridge. What the spec owes, each ruled when
  its stage reaches it: the handle's control verbs and the log-tail view,
  and §11.6's front-end passages checked against the bridge's ruled design,
  its binding and its exit, since a closed tab ends no bridge loop (stage
  2); and a ruling on how §11.7's client half spells a panel, as a
  description, and on §11.7's "assembly panels compose children by path",
  a constraint on that half with no entry (stage 4). `pending` is withdrawn
  (D-546), so stage 2 also owes the read that tells the bridge the loop has
  taken its writes. A candidate acknowledgement is
  among stage 2's pending questions in
  `RedstoneInspector.jl/design/increments/roadmap_later_stages.md`.
- **The user guide and the API reference.** The reference is the Documenter
  build under `docs/`, deployed from master and already live over the
  current docstrings. The guide grows from the tutorial and the companions.
  It owes a recipe for checking that a user's component allocates nothing,
  neutral on the tool: bind a phase body to a name and read a plain call
  on it, interpolated with `$` under BenchmarkTools. It says why a bare
  stage call is not what to read, since `@allocated` reads 0 on a stage
  that allocates only its result, and why a field read inside the
  expression reads bytes on a clean body. The tutorial does not carry it.
  The readings are in item 3 of
  `design/increments/roadmap_test_suite.md`.
  It also owes the rule that calls on one simulation do not overlap (§12.6,
  D-532), beside a run spawned on its own task and stopped from another. It
  says to wait for that run, with `wait(task)`, before reading it. The
  docstring of `Simulation` carries the rule until then.
  It owes the advice on the task that calls a paced run (§12.2, D-592): the root task first, and
  `Threads.@spawn :interactive` under two interactive threads where the prompt is to stay free,
  with the limits of each.
  It owes a note for device authors on what the framework cannot enforce on
  code that shares the loop's process (§11.6, §12.2): to reach a safepoint
  often, since a device's longest stretch without one is added to every
  collection pause, to allocate little, to yield when threads are few, and
  to take on one task at a time. The ruling and its evidence are in
  `design/increments/20261217_pooled_snapshots/notes_pooled_snapshots.md`,
  section 3.
  It owes a recipe for reading a flight between its boundaries, since the framework samples
  nothing there. Interpolate the columns that `series` returns with an interpolation package,
  by a cubic spline for `BS3` and a quintic one for `DP5`. Split at jumps, and read a
  held signal as it is. The schedule gives the ticks and the trace the input changes. Event
  firings are not recorded, so the model publishes something that shows them, such as a mode.
  The evidence is in `design/increments/20261227_step_loop/probes/interpolation/`.
  It owes two notes on the loop of steps, whose rulings are items 12 and 17 of
  `design/increments/20261226_frame_removal/notes_frame_removal.md`. A
  hardware-in-the-loop run sets `lead = 0` and sizes its step for the loop's
  bandwidth, since the time between two waits sets the phase error. A paced run or
  one with devices chooses `h_max` by how long an input may wait, since none lands
  until a step ends.
  It owes the rest on a paced run (§10.7, §12.2), which `run!`'s docstring states in brief. What a
  `lead` costs: one of more steps takes less processor time and lets an input wait longer, and one that
  spans two steps or more in under 10 ms costs more than the default and still runs steps early. The
  timer of 1 ms on Windows, and the setting it leaves on the process. Which threads the thread budget
  counts, and how many to start Julia with.
  It owes a note on the step that `t_end` cuts (§10.5, D-579, D-591). The steps before it are those of a
  run with a later `t_end`, a step that ends within 4 ulps of `t_end` is not cut, and under an adaptive
  method the cut step can stand for several shorter ones, or several can lead to `t_end` where the
  method rejects the cut length.
  It owes a section on offline studies under an adaptive method (§10.2, §10.4, D-589, D-590). When
  `DP5` pays, and when a kinked model starves it. That a start at rest or in trim, or a stiff
  model under `DP5`, wants a short `h_max_start` beside a long `h_max`, and that this bound guards the
  first step alone. That `h_max` sets the default floor, 1 ms at
  1000 s, so a long bound can meet `StepFloor` at a fast transient. That the budget of
  localizations is a step's, so long steps over frequent events spend it and a shorter `h_max` is the
  cure. That `localization_abstol` is due at a tight tolerance. That the log is uneven, and `land_at`
  gives regular instants.
  It owes a section on stiff models (§10.2, D-594). The remedy that comes first, which is to replace a
  fast state by its steady value. When to pick `Rodas5P`, by the fast rate times the tick period and the
  number of states. On a model cheap to evaluate it pays against `BS3` from a product of about 35 at 4
  states, 90 at 12 and 190 at 50, and at `reltol = 1e-6` from about 100, 300 and 1000. The figure is up to
  twice that where every tick moves the fast state by many tolerances, and lower where none does or where
  the model is dear to evaluate. The lower `h_min` that a fast rate times `h_max` past about `1e5` needs.
  The lines of `Project.toml` that set ForwardDiff's `nansafe_mode`, and its `LocalPreferences.toml` form.
  The guard that misses an overshoot inside a step. A jump in a forcing, which
  belongs on a boundary, by a discrete component's output or an event, since a comparison with `t`
  reads the wrong side on one of the two steps that meet there. A pinned output that follows the time,
  which slows the method without a warning. The
  clock at a Unix time, which rounds each step too coarsely for a tight tolerance under any
  method.
  It owes these too, which the docstrings leave out or state in brief.
  - **Instants of `land_at`** (§10.5, D-579, D-591). They cut a step as `t_end` does, above. One within
    4 ulps of a step's end adds no step, so `k * 0.1` meets a tick at `k//10`. A sum such as `t += 0.1`
    drifts past that width, and each of its instants costs a short step. Under a fixed-step method the
    rest of the cut step follows, and the later ends stay in place.
  - **Counting steps** (§12.6). A step that an event divides counts once, and a fixed step that a
    `land_at` instant cuts counts as two. To stand before an event, give `t_until` an earlier instant,
    or declare one in `land_at`.
  - **The bounds of an adaptive method** (§9.2, §10.2, §10.7). A higher `h_min` bounds the work of a run
    at the floor, which loses error control there and warns `StepFloor`. A short `h_max_start` beside a
    very long `h_max` needs a lower `h_min`, since it must be at least twice the floor.
  - **Jumps** (§2.3, §3.1). One written into a `Source`, `Fn` or `Junction`, or a `Switch` whose `select`
    comes from a continuous quantity, lands inside a step. A unit jump at 0.55 s integrated by `RK4` at
    `h_max = 0.1` was off by 0.033 at 1 s, and to rounding alone with a localized `Step` or a
    `Comparator`. A kink such as a clamp needs no event, since its error is of second order. A
    `Comparator` feeds `select` directly, and a `Relay` needs a fold in between.
  - **When an expression deserves a component** (§13.7). Each costs a build entry, a cell, a gather and a
    scatter, so a gain belongs in the consumer's stage. `Fn` is for two children one does not want to
    edit.
  - **Rates** (§6.3, §8.7). How they compose. A child `Relative(D, Φ)` under a scope that ticks every
    `D₀(s)` base ticks at phase `Φ₀(s)` ticks every `D·D₀(s)` at phase `Φ₀(s) + Φ·D₀(s)`, and a phase
    leaves `Δt` alone. A design ratio or an instrument's own rate belongs to the assembly's type, and a
    preference of the deployment is a field that `sample_times` reads.
  - **Workspaces** (§7.3, §8.2). In-place work goes in `ws`, and an isbits copy is returned as the state.
    A random generator lives in `ws`, and the words that fix its next draw in `s`.
  - **What a hidden dependence costs** (§8.2, §13.7). A pinned output passed through `drop_partials`, or a
    `Freeze`, removes that coupling from `linearize` and from the Jacobian of `Rodas5P`. The residuals of
    `trim!` keep it, but its search does not see it, so it converges slowly or stalls. A loop closed
    through a discrete controller reads as open in `linearize`.
  - **The limited integrators** (§10.4, §13.7, D-566). The default divides the step where the input
    crosses zero, at about 20 trial evaluations a departure. With `localized = false` the component leaves
    at the next boundary, with an error of at most about `a h² / 2` a departure, where `a` is the input's
    slope at the crossing. It lands in `x`, or in `v` for the double one, whose `q` then drifts. A
    `FiringBudget` warning names their events, `hit_upper`, `hit_lower`, `leave_upper`, `leave_lower` and
    `reset`, the first four numbered by element over an array.
  - **Which lag to pick** (§13.7). For a scalar, `FirstOrderLag(τ = τ, x0 = x0)` is
    `TransferFunction(num = (1,), den = (τ, 1), u0 = x0)`. The lag also takes arrays, and its state is its
    output.
  - **Controllers** (§5.4, §8.2, §13.7, D-500, D-515, D-554). The material is in `pid_anti_windup.md` and
    `lqr_tracker.md`. How to choose `Tt`, with `√(Ti Td)` or `Ti` as the usual start and a short one in
    standby. Which anti-windup to pick, own limits, `saturation` or `v`, and that `v` alone is always
    followed. The cascade, with the sign of a code under negative gains. Switching without a bump.
    `Tt = 0` on the discrete tier. Starting at a trim. Gain schedules, and when to put `Freeze` on one.
    The tracker's gains from `trim!` and `linearize`.
  - **Trims that do not converge** (§14.7, §14.8, D-262, D-552). Read `residuals` beside `tolerances`. A
    decision in `saturated` sits at its bound. A limit inside the model does not show there, nor does a
    `Pinned` output that hides a decision. A discrete output holds its value for the guess through the
    search, so derive the controller's state in closed form and write it in the condition. Keep the
    default `λ₀`, since a larger one makes the solver crawl. A check belongs on a quantity the model
    measures by itself.
  - **`condition` across packages** (§14.2). A method written without `import Redstone: condition` works
    while its parent is in the same package, and is a `MethodError` once a parent elsewhere calls it.
  - **Long runs and memory** (§9.8, §11.5). A trace grows with no ceiling. A refusal of memory ends the
    run `errored`, and `trace` still returns the earlier batches.
  - **Warnings that cross runs** (§11.8, §12.7). A call that opens a run drops the staged batches and
    keeps the diagnostics, so a write rejected while stopped shows in the next run's first step.
  - **For device authors** (§9.8, §11.4, §11.6, §12.2 to §12.4, D-541, D-571), beside the note above. A
    `stage!` of up to 32 pairs, written out or splatted from a tuple, allocates nothing where each face is
    a `String`, a `SubString{String}` or a `Symbol`. The splat of a `Dict` or a `Vector` allocates. More
    pairs can go in several calls, but a step may start between two. A device that stages without pause can
    delay its own inputs. One that must send the final snapshot reads `latest(handle)` once more after its
    loop. A script that polls `lifecycle` or `latest` holds back every collection by the length of what it
    runs between two calls. An old task is found by the device's instance, so one of another simulation is
    not seen, nor hardware that a new instance finds held.

## Unordered

Items with no order among them. Nothing prevents any of them before the
first release, but each is low priority, additive, and lands without
breaking user code, and each may benefit from user feedback first.

- **Diagnostic records allocate** (§11.8, D-317). A report copies its
  writer's ring, so a diagnostic reported at every step allocates a record a
  step. The budgets and the floor no longer do so, since they report once per
  episode (D-583). What is left is a writer whose every batch is at fault. The log
  also keeps the records of each boundary that has any on the heap, in
  `RunLog`'s `noisy`, the pattern that lengthened the trace's pauses (D-543).
  Only a run already degraded pays it, and a cure touches §11.8's design, so
  its cost in a paced run is measured first. The finding on `StepFloor` is in
  item 3 of `design/increments/roadmap_test_suite.md`.
- **A paced loop held on its thread** (§12.2, D-592). Beside 6 busy processes a loop spawned in the
  default pool started 40% of its steps late, and one held on a thread of that pool 3.3%. `run!`
  could make its task sticky while it runs, on the thread it is on, so a call from the root task
  keeps that thread. §12.2 has the framework pin none, and a held loop waits for a busy
  device on its thread, so it needs a ruling. It gains nothing beside 3 busy processes or fewer.
  Not started. First the cause is found, and Linux is measured. The figures are in
  `design/reports/20261228_spawned_loop/report.md`.
- **The lateness figures on Linux** (§9.8, §10.7). Nothing was measured
  there, and the user has no Linux machine. The release notes claim no figure
  for Linux until a quiet host runs the tree of
  `design/reports/20261211_publication_garbage/report.md` against the tip.
- **The NLopt fallback** (§14.8, H 4.5): `NLoptBackend(:LN_BOBYQA)` as a
  package extension, the squared and normalized objective at `stopval = 1`,
  and the nominal-activation loop it would run on.
- **Log and trace persistence.** The in-memory artifacts are settled (§11.2,
  §11.5) and nothing on-disk is. These questions wait for real users:
  - the HDF5 export scope, the whole snapshot log or selected subtrees;
  - the trace file format, which doubles as the reproducibility carrier and
    whose positions the replay pointers name (§13.4);
  - what a loaded trace is in memory, and whether replay reads it packed.
    `trace(sim)` decodes the run's bytes into heap records of about six
    times their size, and `replay!` builds a converted record for every
    batch (§11.5, D-543). It also builds a whole `Writer` for each recorded
    schema, in `_compile_feed` (`src/sim.jl`). A replayed record is loaded into
    that writer's taken batch, but nothing stages into its pending one, so the
    question includes what a replayed writer is;
  - whether the trace header holds the build-free half of the `Deployment`,
    a D-254 question. It now holds the whole, and through it the `Build`
    with the component instances, which the deployment's `==` excludes, so
    replay never compares it;
  - the bullet of `flight_case_studies.md` section 1 on the flat vector,
    reworded: it names OrdinaryDiffEq, which §10.2 dropped, and HDF5 logging
    among its users.
- **The final release of Julia 1.14.** Until then a job under 1.14 that fails leaves CI green, and
  a failure under 1.14 blocks a push only where the cause is ours. On that release:
  - `CI.yml` drops `continue-on-error`, and its matrix takes `1.14` for `~1.14.0-0`;
  - the two passages of `design/rules/code_rules.md` on the time before the release go, under "The
    gate" and in the paragraph on CI;
  - the gate runs on the final version, and the two versions are compared again on a quiet machine
    with `JULIA_OBJCACHE=0`, since 1.14 otherwise loads native code from its cache on disk;
  - the user rules on whether 1.14 becomes the primary version, the one that the gate runs under both
    sets of flags. The minimum version, now 1.13, is settled at the first release.
- **The operator interrupt on Julia 1.15** (§12.4, D-132, D-394). Julia
  master delivers Ctrl-C as a cancellation, not an `InterruptException`, so
  the mechanism of §12.4 stops working there while its contract can stay.
  The 1.14 branch reverted that work (JuliaLang/julia#64651), and
  1.14.0-beta2 delivers Ctrl-C as 1.13 does:
  `design/reports/20261201_ctrlc_julia_114_beta2/report.md`. The break and a
  candidate design are `design/reports/20261016_ctrlc_julia_114/report.md`,
  which predates master's severities, its check that unwinds to a
  cancellation point, and its shielded `disable_sigint`. It is taken up
  when 1.15 branches or its cancellation names become public
  (JuliaLang/julia#64025), whichever comes first. The build tests for an
  `InterruptException` too, outside §12.4 and outside both reports, and
  the item covers those sites: `_passes_frame` and the guard of
  `_value_spelling` in `src/declare.jl` (§13.2). It also covers two bare
  `catch` blocks that take an interrupt for a failed conversion or lookup, in
  the compilation of a replayed record (`src/trace.jl`) and in `_constant`
  (`src/descriptor.jl`).
  In `src/devices.jl` and `src/sim.jl`, `rg 'sigatomic|InterruptException'`
  finds the masks that go. Among them are those that run a device's hook once
  (`_run_hook`, `_shutdown!`, `_unblock!`, `_tail!`). Two gaps are left to this
  item. A Ctrl-C that lands as a device's task ends (`_wrap`) can be lost where
  device tasks share thread 1, as under `-t 1,0`, and the run goes on until a
  second press or its end. A request that stays set cannot be lost so. And a
  logging backend that hangs on the warning of a failed `init!` (`_log_failure`)
  or on the residue (`_present_residue`) takes several fast presses to leave.
  Unmasking the log alone is no cure. Julia's logging catches the interrupt
  itself, and the stop it asked for is lost.
  It covers a staging cell's busy span too, which a forced interrupt leaves
  busy for good (§11.4, D-545).
  No interrupt handling is added before then, since the new delivery replaces
  it all.
- **What the first implicit method leaves open** (§10.2, §14.10, D-594 to D-600). `Rodas5P` is
  shipped, and each item below is additive. The figures are in
  `design/increments/20261228_implicit_fable/notes_implicit_fable.md` and in `studies/` beside it.
  - Sparse or block linear algebra, and a coloured seeding, from the structure the build already
    has. It is what takes the method to 50 states and more.
  - A W-method with one Jacobian per tick, for a dear flow. `ROS34PW2` is the candidate (D-596).
  - A check of `J·v` against one difference of the flow along `v`, which finds a stop-gradient that no
    declaration shows. How often it warns in vain at a kink is measured first (D-599).
  - A start very near a singular slope, where every partial is finite and huge. At `1e-10` to `1e-14`
    from the zero of an angle `atan(w, u)`, `Rodas5P` ended up to 15,200 tolerances off without a sign,
    where `BS3` stayed under two. The method as published does the same. No cure is known (D-597,
    `studies/conference/near.jl`).
  - The attempt budget at a very fast state. At a fast rate times tick period of 1e4 some steps still
    spend it, under the fivefold shrink too (D-594).
- **What the stepper seam hands a backend** (§10.2, §10.3, D-447, D-534, D-595). `attempt!` and
  `start!` take a stepper and the whole `Model` that owns it, so a backend can reach its
  owner's deployment, position and diagnostics. To analyze and decide.
  - `Rodas5P` surfaced it. Its stepper is bound to one executor, whose modes and cursor it shares, and
    nothing says that the two arguments must match.
  - The backends use the `Model`'s executor, the attempt's ordinal in its cursor, and its `fresh` flag, the
    step loop's permission for the next evaluation to skip the sweep (D-447). `Rodas5P` also files
    `NonfinitePartial` into the model's diagnostic cell, by the step count and the episodes that the
    `Model` keeps.
  - The flag has a trap too. The first `evaluate!(model)` uses the permission up, and it is valid at the
    step's start alone. A backend whose first evaluation stood elsewhere would read signals of another
    state without an error. No backend does, and no rule says so.
  - The leading candidate is `attempt!(stepper, executor, h)`, with the start evaluated by the framework.
    `ẋbuf` then holds the start's derivative at every attempt, a retry included, and at `start!`. A backend
    owes `start_point` that derivative anyway. `fresh` becomes a local of the step loop. The candidate must
    still hand `Rodas5P` the ordinal, which the cursor carries, and a way to report a partial.
  - The alternative moves the flag to the executor, where it would read as a standing property of the
    table, which it is not. A stepper that keeps its executor would rule out a mismatch, but it would
    hold what it does not own (`design/rules/code_rules.md`, "Source").
  - The analysis covers the stage ordinals of the cursor, the bits of every method's results, the test
    steppers that wrap another, and the step time, since this is the hot path. It comes before any decision
    to make the seam public (`design/increments/roadmap_api_audit.md`), which would freeze the signature.
- **A component backed by an external library, demonstrated** (§8.2,
  §14.10, D-266). The FFI door of §8.2 is designed and has never been
  exercised. Add to the examples package the twin of one discrete
  controller behind the same contract, its stage bodies calling a C or Rust
  library through `@ccall`, with a test that compares the two on one input
  trace within a tolerance. The external code takes its state in and
  returns it, since a stage mutates nothing (§4.1). It answers how the
  build's checks treat a stage whose body is a foreign call, whether the
  wrapper steps without allocating, and what trim and linearization need
  from it, pinned inputs or a local derivative rule. The Simulink
  explainer's page describes the workflow as not built until this lands.

- **A cheaper quiet publication** (§11.2, §11.8). Each writer's status holds two sets of
  counts, a counter per kind in each, and every publication copies and compares them with
  nothing to report. One more kind took about 15 ns a step of a light model. The loop
  could skip the counts where nothing was reported. Not started, and it needs its own
  design and measurement. The figures are in
  `design/increments/20261226_abandoned_device/notes_abandoned_device.md`.
- **A fixed-step form of `Rodas5P`** (§10.2, §10.5). `Rodas5P` is the adaptive implicit method. The
  form takes one step a tick,
  with no error test, so its cost is the same whatever the stiffness. With 10 ms ticks and a fast
  rate of 1e4 rad/s, `BS3`, the adaptive form and the fixed one cost 698, 370 and 70 µs per simulated second
  at 4 states, and 2600, 8148 and 1523 at 48. The machine was loaded. The fixed form's end
  error was 5 to 6 times the adaptive one's. Nothing bounds it, and in a step of 10 ms the form keeps 0.75
  of a mode at 350 rad/s without a sign. Not started. It is a public choice, so it needs a ruling.
  The figures are in section 8 of
  `design/increments/20261228_implicit_fable/notes_implicit_fable.md`.
- **A better treatment of partials that are not finite under `Rodas5P`** (§10.2, §14.10, D-597).
  One `sqrt` or `norm` at zero makes a whole row of the Jacobian `NaN`. The method reads such
  partials as zero and warns, and the warning names ForwardDiff's preference `nansafe_mode`. The steps
  can then be shorter than an explicit method's. A parked body with a fast airspeed lag took
  173,759 attempts at `reltol = 1e-6`, to 22,566 of `BS3` and 3,808 under the preference.
  - The candidate evaluates the row again beside the state. One such pass moved every state by a part of
    its tolerance. It took 3,707 attempts on that body, but it failed two cases that `BS3` runs. An angle
    of attack `atan(w, u)` from rest ended 5e-4 off at both tolerances tried, without a
    sign, and `1 - sqrt(level)` from an empty tank threw.
  - Both failures come from the huge slope found beside the singular point, so a pass needs a cutoff
    on what it accepts. A second prototype has one, and moves only the states that are exactly zero.
    It ran both cases right, but it cannot part two equal states that are not zero. It is
    `design/increments/20261228_implicit_fable/studies/prototype/j8.jl`.
  - A new pass is judged on those two cases, the parked body, two equal states, and a root input at zero.

## Deviations

What is built in a shape the spec's is not. Transactional: the commit
introducing a deviation adds its bullet, and the one retiring it deletes it.
Where the code's shape is coherent and the spec may be what moves, the call
is the user's. The ruling lands by the route its change takes
(`design/rules/increment_rules.md`), and the bullet retires with it.
