# Roadmap: the no-feedthrough input

What the first two bullets of `pending.md`'s work order cover: two renames,
then a mark on an input that no output stage reads. It records a design
discussion with the user on 2026-12-02, at tip `af63e0c5`. `pending.md`'s
bullets carry the state. Nothing here is prototyped. Section 11 lists the
user's rulings and what is open, and section 12 lists what is unverified.

This file uses the names the renames land: `y_feedthrough` for today's
`y_direct`, and `u_int` for the controllers' state `q`. Section 9 is the
exception.

## 1. The problem

The build presumes that every stage-2 output reads every wired input (§5.3,
D-006). An input that only the update law reads therefore adds a
feedthrough edge when its component has a stage-2 output. §5.4's last
paragraph records this and expects such components to be integrator-shaped,
with no stage-2 output.

The library's four controllers contradict that. `PID`, `DiscretePID`,
`LQRTracker` and `DiscreteLQRTracker` compute their command in stage 2 and
read several inputs in the integral law alone. The tracking input `v` is
one. The standby pattern wires `v` from a switch that selects the
controller's own `u`, so the build refuses an `AlgebraicCycle` that is
artificial by §5.4's test. The tutorial's engage chapter breaks it with a
`UnitDelay` on each selected command, at one base tick of lag.
`design/companions/pid_anti_windup.md`, section 3, records the refusal.

The ladder of §5.4 offers this case a split of the controller or a
refactoring. Both change the controller's code, and neither is natural
here.

## 2. The feedthrough table

A component's instantaneous dependence is a table with its outputs as rows
and its inputs as columns. A cell is filled when that output reads that
input within the instant. `DiscretePID` with tracking:

| | `r` | `y` | `v` |
|---|---|---|---|
| `u` | ● | ● | |
| `u_raw` | ● | ● | |
| `saturated` | | | |

Asking an author for the whole table would be exact and tedious. The
design declares its two margins instead.

| Declaration | Says | Enforced by |
|---|---|---|
| a port returned from `y_state` | its row is empty | `y_state`'s bundle has no `u` |
| `NoFeedthrough` on an input | its column is empty | `y_feedthrough`'s `u` omits the face |

The build presumes every other cell filled. Those are the cells where a
`y_feedthrough` port meets an unmarked input.

One rule covers both margins: a stage depends on exactly the inputs its
bundle carries. `y_state`'s bundle carries none, by its name.
`y_feedthrough`'s carries the unmarked ones. A `y_feedthrough` whose inputs
are all marked is a `y_state` under another name, and it is legal (R1).

The two margins are not interchangeable. A component gets one visit per
output function in the sweep. A mark changes what a function sees, not how
many visits its component gets. So:

- An output that needs a late input needs a second visit, which is the
  second stage. The rigid body's acceleration needs the force.
- A late input that only the update needs requires no extra visit. The
  mark says so. The PID's integral term needs `v`, and no port does.

What neither margin declares is an empty cell inside the presumed block.
Two `y_feedthrough` ports that each read a different input, cross-coupled
through a neighbor, still close a cycle. That is the third loop shape, and
it keeps §5.4's ladder.

### The decision by case

The remedies read better as a decision than as a ladder.

1. The output should depend on the input within the instant, all the way
   round the loop. The loop is real, and the cure is a state or a delay
   (§5.5).
2. Otherwise, find the member whose output on the loop does not use its
   input on the loop.
   - The output uses no input. Return it from `y_state`.
   - No output uses the input. Mark it `NoFeedthrough`.
   - Neither holds. Refactor the wire away, or split the component (§5.4).

## 3. The mark

### The declaration

`NoFeedthrough{V}` wraps a whole entry of `u_types`, as `Pinned{V}` does.

```julia
u_types(::DiscretePID{V}) where {V} = (r = V, y = V, v = NoFeedthrough{V})

y_feedthrough(c::DiscretePID, (; s, u, Δt))   # u is (; r, y)
s_update(c::DiscretePID, (; s, u, y, Δt))     # u is (; r, y, v)
```

- `y_feedthrough`'s bundle omits every marked face. Under a bare contract
  that is marked, the bundle has no `u`.
- `x_deriv`, `s_update`, the guards and the handlers keep the full `u`.
  They run after the sweep, so they read this instant's value.
- The build adds no feedthrough edge for a marked face.

### Why it is safe

There are three ways to treat such a declaration.

1. Trust it. The stage still receives every input. A wrong mark reads a
   cell the sweep has not refreshed, possibly from another RK stage, in
   silence.
2. Trust it and trace. A trace refutes a wrong mark and cannot confirm a
   right one, which is why D-493 dropped the tracer.
3. Enforce it through the bundle. The mark decides what the stage
   receives, so a read of a marked face throws a `FieldError`.

The mark is the third. D-006 rejected per-output declarations because
"under-declaration = silent wrongness". That holds for the first two and
not for the third. Each mistake then has a loud or a harmless outcome:

- A mark on an input `y_feedthrough` reads. The build's stage probe throws
  when the read is on the probed path. On another path the first execution
  throws at run time, as a `StepError` naming the component and the stage.
- A missing mark. The build keeps the edge and refuses the cycle as today.

The guarantee is that a wrong mark never yields a silently wrong value. It
is not that every wrong mark fails at build. Two limits:

- The build cannot catch a read on a branch its probe does not run.
- An update can pass a value to the next `y_feedthrough` through `ws`.
  `y_state` has the same gap today, and the purity rule covers both (§5.3).

### What the build changes

- `_outputs` in `src/build.jl` skips a marked face in its loop over a
  consumer's faces, beside its skip for a stage-1 producer. Kahn's sort
  and the cycle decomposition do not change.
- The stage-2 entry of the executor is built with the narrowed inputs, so
  it gathers fewer cells.
- `invoke_probed` in `src/declare.jl` classifies a `FieldError` against the
  bundle's own type. A read of a withheld face is a `FieldError` against
  the type of the bundle's `u`, so the classification gains an arm (§5.2,
  §13.2).
- `show`'s `feedthrough:` line and the descriptor's edges follow the mark.
- The cycle message names the mark among its exits (§13.8).
- Linearization and trim differentiate the code that runs, so they do not
  change.

Existing models keep their values, since every removed edge was false. The
execution order can change, so a test that pins the order may move.

## 4. The worked example

A body carries its velocity and its fuel mass. It publishes the velocity
and the acceleration. An aerodynamics component returns the force from the
velocity. A gravity-fed tank drains at a rate set by the acceleration.

```julia
struct Aero <: AbstractComponent; k::Float64; end
x_init(::Aero)  = nothing
u_types(::Aero) = (v = Float64,)
y_types(::Aero) = (F = Float64,)
y_feedthrough(c::Aero, (; u)) = (F = -c.k * u.v * abs(u.v),)

struct Feed <: AbstractComponent; k::Float64; end
x_init(::Feed)  = nothing
u_types(::Feed) = (a = Float64,)
y_types(::Feed) = (flow = Float64,)
y_feedthrough(c::Feed, (; u)) = (flow = c.k * abs(u.a),)

struct Body <: AbstractComponent end
x_init(::Body)  = (v = 50.0, m = 10.0)
y_types(::Body) = (v = Float64, a = Float64)

vehicle() = Group((body = Body(), aero = Aero(0.3), feed = Feed(0.01));
    local_wires = ("body/v" => "aero/v",  "aero/F"    => "body/F",
                   "body/a" => "feed/a",  "feed/flow" => "body/flow"))
```

The wiring closes two loops through the body, and neither is real. The
body's table has an empty row and an empty column.

| | `F` | `flow` |
|---|---|---|
| `v` | | |
| `a` | ● | |

**One output function, with the mark.**

```julia
u_types(::Body) = (F = Float64, flow = NoFeedthrough{Float64})

y_feedthrough(::Body, (; x, u)) = (v = x.v, a = u.F / x.m)   # u is (; F)
x_deriv(::Body, (; y, u))       = (v = y.a, m = -u.flow)
```

The mark removes the edge from `feed`. The `aero` loop stays, since `v`
comes out of the function that waits for `F`. Marking `F` as well removes
the port `a`, which `y_feedthrough` can then no longer compute.

**Two output functions, no mark.** Today's design.

```julia
u_types(::Body) = (F = Float64, flow = Float64)

y_state(::Body, (; x))          = (v = x.v,)
y_feedthrough(::Body, (; x, u)) = (a = u.F / x.m,)
x_deriv(::Body, (; y, u))       = (v = y.a, m = -u.flow)
```

The `aero` loop is gone, since consuming a stage-1 port adds no edge. The
`feed` loop stays, because the build presumes that `a` reads `flow`.

**Two output functions, with the mark.**

```julia
u_types(::Body) = (F = Float64, flow = NoFeedthrough{Float64})

y_state(::Body, (; x))          = (v = x.v,)
y_feedthrough(::Body, (; x, u)) = (a = u.F / x.m,)           # u is (; F)
x_deriv(::Body, (; y, u))       = (v = y.a, m = -u.flow)
```

Both loops are gone. The sweep runs `body` stage 1, then `aero`, `body`
stage 2 and `feed`. The flow reads this instant's `flow`.

| Scenario | `aero` loop | `feed` loop | Builds |
|---|---|---|---|
| one function, mark | refused | cured | no |
| two functions, no mark | cured | refused | no |
| two functions, mark | cured | cured | yes |

## 5. The alternatives weighed

Raw material for the log entry's rejections.

- **A trusted flag**, and **a flag checked by a trace.** Section 3.
- **A marker on an output type**, `v = FromState{Float64}`, in place of
  `y_state`. The framework enforces a declaration by controlling what a
  function receives. It can withhold an argument from a function. It
  cannot withhold the inputs from part of a body. With one function the
  scheduler must call it early with a stale input, keep the marked port
  and call it again. The mark is then trusted, and every such component
  runs twice per sweep, as D-006's rejected "traced multi-pass" did. Kept
  beside two functions, the marker repeats what the build reads from
  `y_state`'s return, and it is the stage tag §8.2 refuses (D-033).
- **N output groups with declared input subsets**, D-006's first rejected
  alternative. Each group declares its ports and its reads, and the build
  schedules groups. It subsumes both margins and cures the third loop
  shape. For an update-only input it adds no third function, so it is the
  mark in a longer spelling. Its costs come with the third function. Ports
  need a group tag, since the remainder rule of §8.2 works with two stages
  only. A group that reads a sibling's ports adds edges inside the
  component. And it reverses step 1 of
  `design/companions/fused_evaluation_lineage.md`. No tree shows the third
  shape resisting the ladder (D-493). The mark keeps groups open: a later
  group's reads would narrow further, and the mark would still say that no
  group reads the face.

  An invented instance of the third shape, for the record. A body
  publishes `v` from state, `v_air` from the wind and `a` from the force,
  and the aerodynamics maps `v_air` to the force. No margin is empty beyond
  `v`'s row. Three groups would order it. So does §5.4's refactoring, with
  the aerodynamics computing `v_air` from `body/v` and the wind.
- **Replacing the two stages by groups.** Not recommended even at no cost
  of change. The stage names carry the dependence class at every
  definition site with no annotation, and either every author pays a
  declaration or two spellings coexist.
- **A split of each controller into an assembly**, with an integral child
  that has no stage-2 output. It cures the loop with no new concept. `u_int`
  becomes a public port, a `state` read moves to the child's path, a
  parameter both halves read fans in through `input_wires`, and a user's
  own controller of the same shape stays trapped. Not taken (R3).
- **Keeping the delay.** It changes the model by one tick of lag for a
  loop that is not there.

The fused idiom bears on the mark (D-015). It does not justify the two
stages by itself, since one output function would serve it. It is the
reason components need them: a law fused into an output stage gives a
component a port that reads inputs beside its ports from state. It also
limits the mark. A law fused into `y_feedthrough` makes every input it
reads a feedthrough input, so a law that reads a marked input stays in the
update. A value that depends on a marked input has no cell, and two
post-sweep functions that need it each compute it.

## 6. The comparison with Simulink

From memory, and to be checked before it enters the log or a companion.

An S-function flags each input port as direct feedthrough or not, and has
one output function. So Simulink declares empty columns and cannot declare
an empty row. A block that mixes outputs from state with outputs from
inputs is split on the canvas, which is cheap where an integrator is its
own block. The flag is trusted: an output function that reads an input
flagged as not direct gets an undefined value.

Redstone's components are large, because the fused idiom keeps a law and
its integrator together. Mixed rows are the norm, so the row margin is the
primary one here. With the mark it has both margins, and both are
enforced. `pid_anti_windup.md`, section 11, notes that Simulink's PID
block takes its tracking signal on a `TR` port.

## 7. The library's controllers

Every stage in `src/library.jl` was read. Only the four controllers pair a
`y_feedthrough` with inputs it does not read. The stateless components
read everything. The integrators, the lags and the delays have no
`y_feedthrough` and add no edge today. `RateLimiter`, `Backlash` and the
linear systems with a nonzero `D` read their one port.

### The faces to mark

| Face | Controllers | Read by |
|---|---|---|
| `saturation`, `engaged`, `v` | all four | the integral law, through `gated_error` and `correction_reference` |
| `Ki`, `Tt` as ports | `PID`, `DiscretePID` | the integral law |
| `z` | both trackers | the integral law, `K_int * (z_ref - z)` |
| `K_int`, `Tt` as ports | both trackers | the integral law |

All of them are marked, not `v` alone (R9). Each is a fact
of the law, and the docstrings describe these edges as artifacts. A mark
is a commitment. Adding one later breaks nothing. Removing one can close a
cycle in a user's model. A variant whose output jumps to `v` within the
instant would need `v` unmarked.

### The edits

- `axis_ports` wraps its three types. One edit serves both families.
- Each parent's `u_types` wraps the scheduled parameters of the integral
  law, and the tracker's `data_ports` wraps `z`.
- `parameters(c, u)` builds the whole roster from `merge(c.fixed, u)`. In
  `y_feedthrough` it would name a scheduled `Ki` that the narrowed `u`
  lacks, so it must change.
- The limits stay inside the controllers. Their comment gives the cycle
  through an external clamp as the reason. That reason goes, and the
  variant without tracking still uses them.

### Left alone

- The controllers stay single primitives (R3).
- The stored `saturated` code of the discrete controllers stays (R4). With
  `saturation` marked, the inner controller could publish a fresh code
  from `y_feedthrough`, and an outer hold would engage one tick sooner.
  The companion's two reasons for the store are the cascade cycle, which
  the mark removes for a marked consumer, and a flip on a tick boundary,
  which a discrete stage-2 output meets too. The reasons to keep it are
  others. A stored code is safe for any consumer, where a fresh one closes
  a real loop through a memoryless consumer that feeds the inner
  reference. The hold's timing changes, so the tutorial's results and the
  companion's tables move. And the store loses a field. It is a decision
  of its own, to be ruled after the mark lands.

## 8. The tutorial

- `engage.md` drops the delays `command_δe` and `command_δt`. Its latch
  stays. `tracker.md` drops its two command delays.
- The sections "The loop the tracking wires close" and "A delay that
  breaks it" lose their subject, since the tracking wires close no loop.
- `roadmap_tutorial.md` rules the loop into chapter 6. Its R5 gives the
  chapter "the algebraic loop when the delay is missing". Its table lists
  "the loop error" and `UnitDelay` for chapter 6. Its R13 asks that a reader
  can predict that a wire closes an algebraic loop, and say why. Its R33
  rests that prediction on the stage's name.
- One short section replaces the two (R10). The
  reader follows the elevator's tracking wire round its ring and predicts
  from the declarations whether it closes a loop. The command comes from
  `y_feedthrough`, so it can follow an input within the instant. The
  input `v` is `NoFeedthrough`, so the command does not follow that one,
  and the ring is open. R13 stands, and the rule the reader learns is
  complete: an output from `y_state` follows no input, and one from
  `y_feedthrough` follows every input that is not marked.
- The chapter then shows no refusal. The model has no natural ring left,
  since the aircraft's state breaks every other one, and a contrived ring
  teaches less. The section points at the quick start's refusal in
  `index.md`. R5's clause, the table's entry for chapter 6 and R33's
  sentence are amended to match.
- A reader who only wires library components reads the mark there and
  never writes it. An author meets it at the cycle diagnostic.

## 9. The two renames

This section goes when the renames land.

### `y_direct` to `y_feedthrough`

§5.3 already calls the stage "the feedthrough stage" and `y_state` "the
no-feedthrough stage", so the rename aligns the API with the prose and
gives the stage, the mark and the glossary one word. D-220 chose "direct"
as short for direct feedthrough and weighed no `feedthrough` spelling.

Its costs: thirteen characters against eight, most felt in the stateless
one-liners. "Feedthrough" also names the `D u` term alone in linear
systems. And a fully marked `y_feedthrough` has no feedthrough.

Occurrences of `y_direct` at `af63e0c5`, by `rg -c`, to be recounted when
the sweep starts:

| Where | Count |
|---|---|
| `src/` | 55 |
| `test/` | 115 |
| `design/spec.md` | 50 |
| `design/companions/` | 34 |
| `docs/` | 8 |
| `README.md` | 4 |
| `examples/` | 2 |
| `RedstoneInspector.jl/` | 41 |

- The ruling lands first as a docs commit: the spec's sweep and a log
  entry that amends D-220. The code, the tests, the docs and the
  companions conform in the next commit. The log is not swept.
- The frozen reports and the increments' records keep the old name, so
  `AGENTS.md` takes a one-line hook for it.
- The inspector's repo needs its own sweep. `frontend/live/driver.jl`,
  `test/runtests.jl` and `scripts/synthetic.jl` define components with
  `y_direct` and break against the renamed core. Its fixtures hold the
  name inside docstring text and are regenerated. The descriptor's format
  carries no stage name and does not move. Its own frozen records keep
  the old name.
- The cursor's `:y_direct` symbol reaches the rendered `StepError` text
  that `test_diagnostics.jl` pins.
- Done when the gate passes with the count it had, the battery is green,
  and a grep for `y_direct` finds only the log, the frozen records and
  the hook.

### The controllers' `q` to `u_int`

`q` clashes with the pitch rate. `loop.md` taps `get_state("plant", :q)`
beside `get_state("θ_ctl", :q)` and relabels the second.

`ξ` was weighed and not taken. `design/companions/lqr_tracker.md`, section
3, uses it for the integral of the error, and relates it to the state as
`q = -K_ξ ξ`. The examples' `K_ξ` and `qξ` follow that meaning. The state
is the integral term, with the gain inside the integral. `ξ` is also the
aileron angle in the British notation. The same companion already calls
the term `u_int`, a part of the command in the command's units, beside the
ports `u` and `u_raw`. `integral` was the plainer alternative, at more
length.

- In scope: the stores of `PID`, `DiscretePID` and `DiscreteLQRTracker`,
  their docstrings, both controller companions, the inventory, the tests
  and `loop.md`.
- Unaffected: `LQRTracker`, whose one state is bare.
- Left alone: `LimitedDoubleIntegrator`'s `q` and `v`, a position beside
  its velocity.
- Its own commit after the stage's rename, the companions and the
  inventory first.

## 10. What the spec, the log and the records owe the mark

- §5.2: "no dependency annotations anywhere" gains its one exception, and
  the bundle law's row for `u` says what `y_feedthrough` receives.
- §5.3: the conservatism narrows to the inputs the bundle carries, stated
  as the one rule of section 2.
- §5.4: the last paragraph goes, and the ladder is reworded as the
  decision by case.
- §8.2: the mark joins the input contract's text, with its rules beside
  `Pinned`'s.
- §13.8 and the message: the mark as an exit.
- A log entry that takes the narrowed part of D-493's third rejected
  alternative, annotates D-006, and carries section 5's rejections.
- A companion for the table, the decision by case and the worked example,
  written from sections 2 and 4 with the names as landed. This file then
  keeps a pointer.
- `pid_anti_windup.md`, sections 3, 9, 10 and 11, `lqr_tracker.md`, the
  inventory rows and the four docstrings, which describe the false edges.

## 11. The rulings so far, and what is open

Ruled by the user on 2026-12-02:

- **R1.** A fully marked `y_feedthrough` is legal.
- **R2.** The item goes to the top of the work order. It arose from the
  tutorial and feeds back into it.
- **R3.** The controllers stay single primitives.
- **R4.** The stored `saturated` code stays, and its question is ruled
  after the mark lands.
- **R5.** `y_direct` becomes `y_feedthrough`, ahead of the mark.
- **R6.** The controllers' `q` becomes `u_int`, and
  `LimitedDoubleIntegrator`'s stays.
- **R7.** The mark is named `NoFeedthrough`. `UpdateOnly` was the
  placeholder. It is slightly off, since guards and handlers read the
  input too. `Indirect` is shorter and needs a gloss.
- **R8.** The mark sits in `u_types`. A wrapper and a method each add one
  name. The wrapper names the face once, serves contracts computed from
  type parameters, and reads naturally on a bare contract. It is outermost
  over `Pinned`, as in `NoFeedthrough{Pinned{Float64}}`, since it
  describes the face and `Pinned` the value. It is refused in `y_types`
  and below the top of an entry.
- **R9.** Every face of section 7's table is marked.
- **R10.** The tutorial's chapter 6 replaces its two sections on the loop
  by one on predicting it, and shows no refusal. Section 8.

Open:

- Whether a mark on a component with no `y_feedthrough` is legal. It has
  no effect. A refusal would hit a generic type whose stages depend on
  its type parameters.
- The diagnostic's kind and wording for a read of a marked face.
- How `show` and the descriptor render a marked face.

## 12. Unverified, and the probes owed

- That no tree shows the third loop shape rests on D-493's sentence. No
  search was made.
- `examples/` and the test fixtures were not swept for controllers of the
  library's shape.
- Who reads a raw `u_types` entry, and so must strip the mark. The
  passthrough helpers of `src/assembly.jl` and the readers of `data_ports`
  are the first to check.
- That a read of a marked face on an unprobed branch surfaces as a
  `StepError` naming the component and the stage.
- That the standby loop, wired with no delay, builds for each controller
  under `(Float64, LinearizeDual)`, and that removing the mark restores
  the refusal.
- That the narrowed stage entry steps without allocating.
- The Simulink facts of section 6.
