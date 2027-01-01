# Roadmap: the tutorial

The live roadmap for the tutorial, settled in discussion on 2026-11-17 and
amended on 2026-11-18, 2026-11-19, 2026-11-27, 2026-11-30, 2026-12-01,
2026-12-02, 2026-12-10, 2026-12-11 and 2027-01-01. It
states the tutorial's aim and arc, names the rulings the discussion
settled, stages the work in six increments, lists the decisions each
increment still needs, and holds the draft rules the pages are written to.
The rulings of 2026-11-18 on increment 1's prototype amend the arc and R5,
R6 and R10 below in place, and those of 2026-11-19 on increment 2's
prototype amend rows 1 and 3 of the arc, R2, R12 and the rules for the
pages. Those of 2026-11-27 on the example's rates and sensing, R25 to
R28, amend R4 and row 5 of the arc in place, with the numbers the rework
ruled. Those of 2026-12-10 on the inspector, R39 to R42, amend rows 1, 4,
6, 7 and 9 of the arc and rule 16 in place. That of 2026-12-11 on the
deployment's constructor, R43, amends R40, and that of the same day on the
closing imports, R44, ends the exception R30 left. The second pass's
ruling on package links, of the same day, amends rule 19 in place. Those of
2027-01-01 on chapters 4 and 5, R45 to R48, amend rows 4 and 5 of the arc, R25
and R28 in place.
Its
`pending.md` bullet carries the state of the
work; this file carries the plan. The probes behind the rulings are
`20261117_tutorial/notes_tutorial.md`, with their scripts beside it. A
ruling made later on the whole arc is appended here, dated; a ruling local
to one increment goes to that increment's notes.

## What the tutorial is

- The prose is for humans. The likely reader is a controls or GNC engineer
  coming from Simulink, or a Julia user coming from the SciML stack.
- That reader may have an agent write the code. Three jobs remain theirs:
  deciding whether to adopt, specifying what to build, and reviewing what
  comes back.
- The tutorial therefore teaches concepts and shows evidence. Code appears
  whole beside real output and is not explained line by line. The
  reference carries the syntax.
- Every code block is complete and runnable, imports included, because a
  user's agent imitates worked examples.
- Writing the code is what finds the API's friction, whatever the prose
  does, so the tutorial still precedes the API audit.

## The arc

One model, the longitudinal aircraft, built from scratch. Each chapter
ends at a name of the examples package, a function or chapter 1's
component, so a reader who skipped a chapter imports its end state.

| # | Chapter | The reader builds | Domain idea | Framework features | Evidence shown |
|---|---|---|---|---|---|
| 1 | The aircraft | `Longitudinal`, run off trim | five ODEs | continuous primitive, declarations, the primitive as the model's root, a condition, the step and `h_max`, the deployment, the inspector's diagram, `run!`, `series` | the phugoid plot |
| 2 | Trim | the level-flight problem | equilibrium, three unknowns | conditions, `TrimProblem`, the report | the solver within 1% of the hand estimate |
| 3 | Linearize | the tap set | modes as eigenvalues | taps, `labeled`, exact Jacobians, the choice of `h_max`, an adaptive method's tolerance | the Jacobian against finite differences, the eigenvalues against chapter 1's period |
| 4 | A first loop | pitch hold, continuous then discrete | a pitch-rate loop inside a pitch-attitude loop | `Group`, wires, the path `"plant"`, `at` and `combine`, the store, the base tick, the inspector's diagram | margins from `A` and `B`, the gap between the tiers |
| 5 | The autopilot | the cascade, actuators, sensing | cascade, actuator, sensor noise | hierarchy, faces, a discrete primitive, the library, three rates as `Relative` multipliers of the base tick, the deployment's schedule, `override`, the inspector's diagram | the altitude step |
| 6 | Hands on and off | the engage switch, the tracking wires | bumpless engage | `stage!`, `NoFeedthrough`, `UnitDelay`, the inspector's diagram | a bumpless engage |
| 7 | Approach and touchdown | the ground and a stop request | a descent to the ground | localized event, `StopRequest`, the termination record, a boundary computed by `input_passthrough` through a function of the `Group`, the inspector's diagram | `h = 0` at the stop |
| 8 | The flight, again | nothing new in the model | none | trace and replay, checkpoint and restore | a bit-identical replay of the whole flight, a second approach from a checkpoint |
| 9 | A second controller, optional | the LQR tracker, a new `selection` | multivariable control | the trim and linearize pipeline feeding parameters, vector signals, `Select` over an enum, the inspector's diagram | the eigenvalue match, the airspeed excursion against the cascade's |

## Settled in discussion

**R1. One model, built step by step from scratch.** A single model shows
composition, which is the framework's thesis, and follows the real GNC
workflow. Rejected: several mini-tutorials on ad-hoc models, since toy
models never show scale and each is another model to keep tested; and two
models, the README's loop for mechanisms beside the aircraft for workflow.
The chapter-end functions answer the single model's main cost, that
chapter N needs chapters 1 to N-1.

**R2. Four rules for the physics.**
- State, do not derive. The equations appear once and each line of
  `x_deriv` mirrors one. Derivations stay in the companions, linked.
- One domain idea per chapter, the one the framework feature needs.
- Rigor through checks against hand results, shown as output. The
  companions already hold them: the hand trim estimate, the reduced short
  period, Lanchester's phugoid. R24 narrows which of them a page
  shows.
- Design numbers are given with one sentence and a link, never a tuning
  argument.

**R3. Chapter 4 designs in continuous time and deploys in discrete time.**
The continuous `PID` closes the loop so `linearize` gives its margins. The
discrete loop then refuses the same call with `TapResolution`, which
explains why the design was continuous and is a natural place for a
diagnostic. The linearization pays off through the PID here, with gains
checked against `A` and `B` in code, so the payoff does not wait for the
tracker.

**R4. The cascade runs at three rates.** Each controller runs at the rate
of the sensor that feeds it, by R26. At the base tick the pages pass, 5 ms,
the pitch-rate loop runs at 200 Hz, the attitude loop at 50 Hz and the
altitude and airspeed loops at 10 Hz. Before increment 1 every discrete
component ran at 50 Hz, and the example showed one rate only. Increment 1
built two rates, 50 and 10 Hz, and increment 1b the three.

**R5. An engage switch replaces the switch between two autopilots in the
main path.** Chapter 6 selects between the pilot's commands and the
cascade, with a `Bool` root input and a `Switch`. It carries the same
framework content: a standby controller that tracks, a bumpless engage and
the prediction that the tracking wires close no algebraic loop. Every reader
knows an
engage button, and the chapter needs no LQR theory. It also gives the
scenario the later chapters fly: by hand through staged inputs, then
engaged.

**R6. Chapter 6 was split in two.** The cut is between changing the model
and using the run. The run's chapter, "The flight, again", is the only one
where the model does not grow. Since R18 it is chapter 8 and works on the
final model: it replays the whole flight and restores a checkpoint taken
at the top of the descent to fly a second approach.

**R7. The approach flies under the autopilot.** The reference descends at
about 1.5 m/s, the companion's glide angle at 50 m/s, and the ground stops
the run. There is no flare and the text says so. This makes the tutorial
one flight. The fallback, if the prototype finds it too heavy, is today's
open-loop glide placed after trim.

**R8. The LQR tracker is an optional last chapter.** It showcases a more
advanced design workflow through `ControlSystemsBase` and
`lqr_tracker.md`, which reassures demanding GNC readers. It is the one
chapter where the trim's operating point and the linearization's matrices
become a component's parameters with no number copied by hand. Three
conditions:
- It comes last and is marked optional. The flight ends at chapter 8.
- It opens with evidence: the continuous `LQRTracker`'s closed loop
  against the design's eigenvalues, and the comparison with the cascade.
- It states and does not derive. `lqr_gains` appears whole and the theory
  stays in `lqr_tracker.md`.

Rejected: dropping the tracker; keeping the two-controller model as a
version the tutorial does not reach, which would break the admission
guideline that every example is the subject of a chapter
(`examples_inventory.md`, section 2).

**R9. The enum arrives in chapter 9.** Chapters 6 to 8 keep the `Bool` and
the `Switch`. Chapter 9 rebuilds the `selection` group on `Select` over an
enum of three modes, changes the root input's type, and reuses the
sensing, cascade and actuator groups as they are. Rejected:
- Three enum values defined upfront. `Select` has one input per instance
  and an unfed input is refused as `UnconnectedInput`, so chapters 6 to 8
  would carry a placeholder wire, a forward reference to an optional
  chapter, and a mode that silently does what the placeholder does. Each
  controller would also need a junction to derive its `engaged`.
- Two values first and a third later. A Julia enum is closed and its
  instances are constants of the module.
- A second `Bool` and a second switch behind the first. It keeps chapter
  6's model strictly contained, but ends with two `Bool` inputs where one
  enum says more.

**R10. The deployment is taught where each quantity first matters.** (Amended on
2026-12-27: the frame is gone, D-577, so `h_max` arrives in chapter 1, and the algorithm
and the tolerance in chapter 3. `h_min` has a default, D-587, and no chapter names it.) The
frame arrives in chapter 1, since the first run cannot be written without
it. The algorithm, `h_max` and `h_min` arrive in chapter 3, where the
plant is still continuous and the linearization has just given the two
time scales. The base tick arrives in chapter 4 with the first discrete
component, and chapter 5's three rates extend it. Rejected: a chapter of
its own, which presents four quantities before the reader needs any; and
the algorithm in the approach's chapter, since a tick where a component is
due ends a step, so under a 50 Hz autopilot an adaptive method has little
room.

**R11. Each pin of the example is probed once.** The testset's probed pins
and the numbers in `longitudinal_aircraft.md` section 4 move with any
change, so variants are prototyped beside the example first. The change
need not wait for the inspector: `RedstoneInspector.jl` pins this repo by
revision, `6afd6fb` today, and its fixtures are committed files that
regenerate only at a deliberate bump. The cost falls at that bump, when
`closed_loop.json` and the frontend tests that pin it change together.

**R12. The pages are executable.** Documenter `@example` blocks generate
the outputs and the plots at build time, so the tutorial cannot rot and
the evidence is real. The docs environment gains `RedstoneExamples` and
CairoMakie, by R21.

**R13. Two success criteria.**
- A fresh agent given only the public surface and the tutorial builds a
  model from another domain. Where it stumbles is friction for the API
  audit or a gap in the docs.
- A reader can predict that a wire closes an algebraic loop, and say why.

**R14. Four features stay out and go to the user guide**: real-time
pacing and devices, until the live inspector exists; function-valued
signals; and mounting. A feature enters only where an engineer flying
this problem would reach for it.

**R15. The cycle's verdict is reworded.** A real verdict that rests on a
structurally traced member will read "presumed real". It rode with the
pending pass over the diagnostic messages, recorded there in `3049361`.
D-493 then dropped the cycle's verdict, in `bf8471b9` and `c43bef0a`, so
nothing is left to reword.

**R16. The work is a multi-increment arc.** A whole-tutorial prototype is
too large for one increment, and the example is the part every chapter
depends on and the part with real unknowns. The cuts are the sequence
below.

**R17. A rule for friction.** What the writing finds in the API goes to
the friction review's list in `roadmap_api_audit.md`. Until 2026-12-09
each increment's notes recorded their own, and the list was collated from
them that day. A small fix lands as its own commit, and anything larger
waits for the friction review of the API audit in `pending.md`. The arc
does not stall on API changes.

## Ruled on 2026-11-18

The user's rulings on the readings of increment 1's prototype that reach
the whole arc. The readings local to the increment go to its notes.

**R18. The approach is chapter 7 and "The flight, again" is chapter 8.**
R6 had the run's chapter first, with its checkpoint as the approach's
starting point. That cannot be built: the approach grows the model, and a
checkpoint is checked against its deployment, so the restore is refused
as `CheckpointMismatch`. With the order swapped the run's chapter works on
the final model. Its replay covers the whole flight, touchdown included,
and its checkpoint has an honest job, a second approach from the top of
the descent. Rejected: keeping the order, with the approach re-flying
chapter 6's scenario on the grown model and the checkpoint used only for
a second continuation in level flight.

**R19. A chapter's model carries nothing that only a later chapter
uses.** This is R9's reason made a rule. Its first instance is the
cascade: chapter 5 builds it without the tracking inputs, and chapter 6
turns tracking on and adds the wires, through a keyword of the cascade's
function. Rejected: one cascade with its standby faces from chapter 5 on,
fed there by signals that are never read. The hold's `engaged` input
stays in chapter 5, because the hold chain brings it.

**R20. The rules for the pages live in this file.** They are the last
section below. They move to a file of their own under `design/rules/`
only if a second tutorial is written.

## Ruled on 2026-11-19

The user's rulings on the readings of increment 2's prototype that reach
the whole arc. The readings local to the increment go to its notes,
`20261119_tutorial_pages/notes_tutorial_pages.md`, with the probes'
figures.

**R21. The figures are CairoMakie's.** Inside an `@example` block Plots
with GR emits SVG, which grows with the log: 434 KB for chapter 1's
phugoid, and about 1.2 MB per line for chapter 7's whole log. A PNG there
needs a save line in view, against rule 12 of the pages. CairoMakie emits
a PNG of fixed weight, 88 KB for the same figure. The cost is build time:
on the prototyper's machine the docs environment's cold precompile goes
from 28 s to 145 s and a warm build from 7.5 s to about 31 s. The workflow
does not change. Rejected: Plots with GR, the lighter package with the
shorter call. It also has ControlSystemsBase's recipes, where that
package's Makie module is marked experimental and draws a coarse margin
plot, so a frequency response, if chapter 4 shows one, is drawn with plain
`lines`.

**R22. The pages sit under `docs/src/tutorial/` and are live from the
pilot on.** A page's file is named by its subject with no number, as
`aircraft.md`, so its address survives a reordering. `index.md`, titled
"Introduction", holds the install lines and lists the chapters that exist.
The sidebar holds them as the group "Tutorial" with numbered labels, and
`collapselevel = 1` folds the group unless one of its pages is open. The
pages are public with three chapters of nine because a page in `pages`
runs on every build, the index promises nothing, and the site is not yet
announced. Rejected: numbered file names; and keeping the pilot out of
`pages` until increment 3, where `pagesonly` would leave it unbuilt.

**R23. The rules for the pages are revised on the pilot.** Rules 6, 12,
17, 18, 19, 20 and 22 below changed in place, each on a point where the
three pages pinched. Row 1 of the arc gained the condition and the group,
which the first run cannot be written without.

**R24. A check must hold.** R2 asks for checks against hand results, and
the user's reading of the pilot narrowed it. A hand estimate that misses
checks nothing and leaves a gap to explain: Lanchester's frequency is 20%
high on this aircraft, for a reason that needs the short period, so it
left chapters 1 and 3. Where the framework computes what a few lines of
plain code can compute another way, that comparison is the check: chapter
3 sets `linearize`'s `A` against central differences of the reader's own
`x_deriv`. Rejected: keeping the reduced short period and Lanchester's
damping beside it, the first unclear without its derivation and the second
an agreement the parameters happen to give.

## Ruled on 2026-11-27

The user's rulings on the example's rates and its sensing, made in a
session on `RedstoneInspector.jl`'s release. The inspector drew
`autopilot`'s cascade in five rate colors for two rates, one color per
anchor, which is what raised them. They rule a rework of increment 1's
functions. The rework's own readings go to its notes.

**R25. The example's rates are `Relative`.** From chapter 5 on the model
declares no `Absolute` entry. Today every discrete component has one:
`autopilot` declares eight anchors and `closed_loop` ten. That teaches
the form the design document's §8.7 rejects as the default, where an anchor is
for a rate that is a fact about the modeled system. Two `Absolute` entries of
one period tick together because the numbers agree. A `Relative` entry locks a
child to its scope by construction. `pitch_hold` kept its `Absolute(1//50)`
until R46, which leaves no `Absolute` entry in the tutorial. Rejected:
retiming the model in the inspector's fixture script alone, which would picture
a model the tutorial does not build.

**R26. The sensing measures everything the cascade reads.** Today only
`h` passes through `sensing`, and `θ`, `q` and `V` reach the cascade from
the plant, which is arbitrary. The sensing holds three sensors, each with
its own noise: an IMU for `q`, the fastest; an INS for `θ`, a few times
slower; and an air data system for `h` and `V`, slower still. Each
controller of the cascade runs at the rate of the sensor that feeds it.
The cascade then runs at three rates, where R4 has two.

**R27. The root declares no `sample_times`.** `sensing` and `cascade`
take the default and share the root's grid, so a sensor and its
controller tick together by construction. The model states no seconds.
The tick's length is the deployment's `Δt_base`, which by the design document's
§9.2 the deployment must pass, since the model holds unanchored components. The
pages therefore pass `Δt_base` from chapter 5 on and say why: the model states
how the rates relate, and the deployment how long a tick is. Rejected:
`Absolute` on both assemblies at one period, to show the form. They would be two
clocks that agree by arithmetic, the inspector would color three rates as six,
and an entry written twice to match is the habit R25 ends. Rejected: one anchor
on a parent of both, which states seconds in the model on one clock, at the cost
of a level of hierarchy and of a root that no longer shows the loop.

**R28. One constant holds the multipliers, and each entry is written
out.** `sensing` and `cascade` both read the sensors' multipliers from
one constant of the examples module. Three root functions build both
assemblies, and a constructor parameter passed to each could differ.
Every child that follows a sensor has its entry, the IMU and `q_ctl`
included, although their multiplier is 1 and an omitted key means
`Relative(1)`. The omitted key would fix that pair at 1 whatever the
constant says. `sensing` spells its three entries as the cascade spells
its four, so each controller reads beside its sensor. The root, and the
children inside each sensor, still show the default. (Amended on 2027-01-01:
since `9eff5f36` `sensing` writes `map(Relative, sensor_multipliers)`, which this
ruling had rejected for a form unlike the cascade's. The sensors bear the
constant's own names, so the `map` cannot pair an entry wrongly. The cascade's
controllers bear other names, and their entries stay written out.)

## Ruled on 2026-11-30

The user's ruling on chapter 1's model, made in a session that began as a
question on that chapter and grew into the read surface increment. That
increment applies it. Its record, with the other rulings of the session,
is `20261130_read_surface/notes_read_surface.md`.

**R29. Chapters 1 to 3 run the bare primitive, and `Group` arrives in
chapter 4.** `Longitudinal()` is the model's root (D-208). Its inputs are
the root inputs, a condition is one `set` with no `at`, and a read names
the root by the empty path, as in `get_deriv("", :V)`. Chapter 4 puts the
aircraft under a group beside its controller, where it takes the path
`"plant"`. A group with one child and two pass-through wires gave the
reader of chapter 1 nothing to see, and it brought `Group`, wires, `at`
and `combine` into the chapter that teaches the component. Chapter 1 ends
at `Longitudinal` itself, and `aircraft()` leaves the examples: a function
that only returns `Longitudinal()` is the wrapper again. This supersedes
R23's clause that the first run cannot be written without the group, and
rows 1 and 4 of the arc are amended. Rejected: the group kept, with a
sentence saying the aircraft could be the whole tree, which the rewrite
of `c3ead6e7` has. The chapter stays heavy, and the sentence explains the
group by chapters the reader has not seen. Rejected: one spelling of the
plant's path across all nine chapters, the reason the group was there. It
serves the testset more than the reader, and chapter 4 writes its own
conditions and taps in any case.

## Ruled on 2026-11-30, on increment 3

The user's rulings on the readings of increment 3's prototype that reach
the whole arc. They amend rules 6, 9, 12 and 18 of the pages in place, and
rows 4 and 5 of the arc gain the features their pages could not be written
without. The readings local to the increment go to its notes,
`20261130_tutorial_chapters/notes_tutorial_chapters.md`.

**R30. A page's closing import names its own end.** Chapters 4 to 7 close
on the names their chapter ships, as
`import RedstoneExamples: piloted, hand_flown`, and a page's first block
imports the names the page uses. Chapter 5 does not use chapter 4's
`pitch_hold`, so a first block that imports the previous end state and a
closing import that lists what the next chapter starts from both pinched.
Chapter 8 builds nothing and closes without an import. Chapters 1 to 3
keep their cumulative lists until a pass over them. Rejected: a cumulative
list on every page, ten names by chapter 7, most of them unused by the
chapter that follows.

**R31. A second signal on a signal's axis is black and solid.** Chapter 5
draws the altitude's measurement beside the altitude, and chapter 6 the
standby cascade's commands beside the commands in force. Neither is a
reference or a comparison run of the same signal. Rejected: black and
dashed, the comparison run's form, which reads as hatching on a noisy
signal.

**R32. A call that starts a server is displayed and not run.** Chapter 5
shows `inspect(deployment)` in a plain block, since the call starts a
local server, which a docs build cannot run. Rejected: leaving the call
out, so that the page shows a picture and no way to draw one's own.

## Ruled on 2026-12-01, on increment 3's review

The user's rulings on two findings of increment 3's cold review that reach
the whole arc. The findings local to the increment are ruled in section 9
of its notes.

**R33. Row 5 lists the discrete primitive.** Chapter 5 writes `Measurement`,
the first discrete component of the reader's own, with `s_init` and
`y_feedthrough`. The sensing cannot be built without it, and chapter 6's rule to
predict an algebraic loop rests on `y_feedthrough` and the `NoFeedthrough`
mark. The page stood, and the row
gained the feature, as rows 4 and 5 gained theirs by the rulings above.

**R34. A page links its first reference to each other chapter.** Rule 19
asked for a link on every reference. Chapters 1 to 3, which the user judged
on the pilot, link the first on each page, and chapters 4 to 8 follow them.
Rule 19 is amended in place. Rejected: linking every reference, 25 more
links in chapters 4 to 8, each beside one that already leads there.

## Ruled on 2026-12-01, on increment 4

The user's rulings on increment 4's prototype that reach the whole arc.
They amend rule 6 of the pages in place. The readings local to the
increment go to its notes,
`20261201_tutorial_tracker/notes_tutorial_tracker.md`, as K1 to K17.

**R35. The INS measures the flight path angle from chapter 5 on.** Chapter
9's tracker reads the state `(V, γ, θ, q, h)`, and `sensing` measured
everything in it but `γ`. `sensing` gains the measurement `γ_meas` on the
INS, which gives the velocity vector, and chapters 5 to 8 carry a
measurement nothing reads. This is an exception to R19, taken so that
`sensing` is one function across the arc. Chapter 5's page justifies it by
the sensor and not by chapter 9, since rule 21 forbids a promise.
Rejected: `γ` read from the plant, which R26 ended for the cascade; and a
`γ` measurement behind a keyword of `sensing` or in a group of chapter 9's
own, either of which gives the arc two sensing models.

**R36. A controller that reads several sensors runs at the fastest one's
rate.** R26 runs each controller at the rate of the sensor that feeds it,
and the tracker reads all three. It takes the IMU's multiplier. The
increment's notes hold what the other two multipliers do, as K3 and K17.

**R37. A closing import carries the values its end's root inputs take.**
Chapter 9's model takes a `FlightMode` on its root input `mode`, and the
package exports nothing, so the page closes on
`import RedstoneExamples: flight_modes, manual, MANUAL, CASCADE, TRACKER`.
This reads R30's "names its own end" as the end and what a reader needs to
drive it. Rule 6 is amended in place. Rejected: the two-name import, which
leaves a reader with a model whose mode they cannot write; and an export
of the enum, in a module that exports nothing until the API audit.

## Ruled on 2026-12-02, on the input mark

The user's ruling on chapter 6 that follows from D-500. It is R10 of
`roadmap_input_feedthrough.md`, and it amends R5, R33 and row 6 of the arc
in place.

**R38. Chapter 6 predicts that the tracking wires close no loop, and shows
no refusal.** The library's controllers mark their tracking input
`NoFeedthrough` (D-500). The wires from the switches back to the cascade
then close no algebraic loop, and the two command delays go. One section,
"The tracking wires", replaces "The loop the tracking wires close" and "A
delay that breaks it". The reader follows the elevator's wire round its
ring and predicts from the declarations that the ring is open. An output
from `y_state` follows no input, and one from `y_feedthrough` follows every
input that is not marked. R13's second criterion stands, and the rule the
reader learns is complete. The page shows the mark by printing a PID's
`u_types`, and says that the framework enforces the mark and does not trust
it. It points at the quick start's refusal and shows none of its own, since
the model has no natural ring left and a contrived one teaches less. The
latch on `engage` keeps `UnitDelay` in row 6. Rejected: keeping the delays,
which lag the commands by one tick for a loop that is not there.

## Ruled on 2026-12-10, on the inspector

The user's rulings in the second review pass, after chapter 1 closed. They
bring the inspector from chapter 5 forward to chapter 1, and the deployment
with it. They amend rows 1, 4, 6, 7 and 9 of the arc and rule 16 in place,
and they supersede L21 of
`20261119_tutorial_pages/notes_tutorial_pages.md`. What was probed on the
way is `../reports/20261210_inspector_in_docs/report.md`.

**R39. The inspector enters in chapter 1 and stays.** Chapters 1, 4 and 5
give it a section, and chapters 6, 7 and 9 a sentence with the diagram.
Chapters 2, 3 and 8 build no new model and show none. The reader learns the
call and the page while the model is one block, and from then on sees each
model they build. Chapter 5's section no longer introduces the package.
What each section teaches of the page is its chapter's to rule in the
pass. Rejected: the inspector in chapter 5 alone, where the tool and a
tree four levels deep arrive together; and a diagram in every chapter,
which shows one model three times over.

**R40. Chapter 1 builds the deployment before the simulation.** The page
writes `Deployment(build(Longitudinal()); Δt_frame = 1//100)`, with one
clause on `build`, as chapter 5 does. It calls the deployment the built
model placed on its time grid, and never the compiled model, since the
specialized code is the `Model`'s. The passage sits in "The root and the
frame": the deployment, the `inspect` call with its diagram,
`Simulation(deployment)`, and a sentence on the direct form,
`Simulation(Longitudinal(); Δt_frame = 1//100)`, which chapters 2 to 4
keep. A reader who sees a component become a simulation asks what stands
between the two, and the simulation's summary already prints a deployment
that the page did not explain. `inspect(deployment)` is then one spelling
in every chapter. R10 stands: it places the deployment's quantities, and
the frame is chapter 1's. Chapter 5's "You can make it yourself" becomes a
reminder. The page does not name `Model`, and whether chapters 2 and 3 do
is theirs to rule. Rejected: a `Deployment(root; …)` method, new API for
one line of one chapter, which goes to the friction review as F45;
`inspect(Longitudinal())`, which draws the build with no frame; and
`inspect(sim)`, which the inspector keeps for its live session.

**R41. A page shows the diagram as the inspector's hosted image, linked to
its hosted example.** This is C12's form, of
`20261130_tutorial_chapters/notes_tutorial_chapters.md`, extended from
chapter 5 to every chapter of R39. The call stays displayed and not run,
by R32, and the image is the one output on a page that its build does not
produce. The inspector's releases host each chapter-end model and its
image (`RedstoneInspector.jl/design/build_release.md` answer 6), and the
core's docs build needs nothing from the inspector. Both hosted files can
lag a chapter until the inspector's next pin bump. The reader's own call
draws their own model and cannot lag. Rejected: a descriptor written by
the docs build and read by the hosted page, which that page refuses by its
rule on addresses, and which would show a local build the published file;
the inspector's page copied into the docs site, behind a link or in a
frame, with its image taken by a headless browser in the build, which
works and ties the docs build to a pinned bundle, a JSON writer and
Chrome, with the two repos pinning each other; and the link with no image.

**R42. The Introduction installs the inspector and drops the clone's
paragraph.** The install block gains one line, by address at the
inspector's `release` branch until both packages register. The paragraph
on a clone and `--project=docs` goes, since the block serves every reader,
and L21 is superseded. Checked on 2026-12-10 in a fresh environment: the
block gives the core's tip and the inspector's v0.1.6, and the two load
together.

## Ruled on 2026-12-11, on the deployment's constructor

The user's ruling while chapter 1's passage was written. It amends R40.

**R43. `Deployment` takes a root, and chapter 1 names no `build`.** The
page writes `Deployment(Longitudinal(); Δt_frame = 1//100)`. R40's clause
on `build` existed only because the constructor took a `Build` alone, and
it explained a step the chapter's reader has no use for. `b180d421` adds
the form, which calls `build` first, as `Model(root; …)` and
`Simulation(root; …)` do. Each constructor of the chain then takes every
artifact before it, so the form completes a rule the code already
followed. R40's rejection of the method is withdrawn, and F45 is settled.
Whether chapter 5 keeps `Deployment(build(…); …)`, as the place that names
`build`, is chapter 5's to rule in the pass.

## Ruled on 2026-12-11, on the closing imports

The user's ruling in the second review pass, on chapter 2. It ends the
exception R30 left for chapters 1 to 3.

**R44. Chapters 1 to 3 close on their own ends, as the others do.** A
page's last section points the reader to the names of `RedstoneExamples`
for what the page just built. What the next chapter needs is that
chapter's own business, and its first block states it. Chapter 2 closes on
`import RedstoneExamples: level_flight` and chapter 3 on
`import RedstoneExamples: longitudinal_taps`, each under the sentence
chapters 4 to 7 use, "From here on, import the shipped name." Chapter 1
already imported `Longitudinal` alone, and it takes the sentence. R30 kept
the three cumulative lists until a pass over them, and this is that pass.
R30 holds the alternative it rejected.

## Ruled on 2027-01-01, on chapters 4 and 5

The user's rulings on the critical reading of the two chapters. The figures
behind them are in the last subsection of
`20261209_tutorial_review/notes_tutorial_review.md`.

**R45. Chapter 4's loop is the cascade's two inner loops.** The pitch hold is a
pitch-rate loop on the elevator and an attitude loop around it, with the gains
that chapter 5 keeps. The user asked that the pitch damper come first and that
chapter 5 preserve it, so that the tutorial's sense of progression is not broken.
Rejected: the single PID from the pitch angle to the elevator, which halves the
short period's damping and which chapter 5 then discarded; and the damper alone,
whose closed `A` is singular and whose held rate reference settles nowhere.

**R46. Chapter 4 passes the base tick and declares no rate.** The discrete pitch
hold has two controllers at one rate, so two `Absolute(1//50)` entries would be
the pattern R25 rejects, two clocks that agree by arithmetic. The model states no
`sample_times`, and the deployment passes `Δt_base = 1//50`. The refusal of a
deployment without a base tick moves from chapter 5 to chapter 4, and chapter 5
keeps the multipliers. `Absolute` leaves the tutorial. The quick start uses it, and
`roadmap_user_guide.md` holds an item on it.

**R47. The cascade's pitch-rate gains are 0.4 and 1.2.** They replace 0.2 and 0.4,
which B2 of `20261127_tutorial_rates/notes_tutorial_rates.md` had kept. Chapter 5
says that each loop is several times slower than the one inside it, and with the
old gains the two inner loops crossed over at the same 1.1 rad/s. Rejected:
dropping the claim and explaining the wobble in the climb; attitude gains of 2.5
and 0.5, which put the attitude loop on its limit in the 50 m step; and pitch-rate
gains of 0.3 and 0.8, whose slow mode is damped 0.35.

**R48. Chapter 4 closes its loops by the two textbook formulas.** The closed loop
assembled by hand comes from the general formulas for a chain of two systems and
for the feedback around it, and not from matrices written out for this loop. They
are equations (3.9-2) and (3.9-7) of Stevens, Lewis and Johnson. The margins use the
chain that the same formulas build, one cut per loop. The Padé check of the
sampling delay goes, and with it C6 of
`20261130_tutorial_chapters/notes_tutorial_chapters.md`.

## Open decisions

Each names the increment that needs it ruled. Increment 1's three are
ruled in its notes, `20261118_tutorial_example/notes_tutorial_example.md`:
the names of the chapter-end functions as L1, the approach's reference,
staged by the run, as L2, and `approach` in place of `descent()` as L3.
Increment 2's two are ruled above: the plotting package and the build's
time budget as R21, and where the pages sit as R22. Increment 1b's three
are ruled in its notes, `20261127_tutorial_rates/notes_tutorial_rates.md`:
the base tick, the multipliers and the frame as B1, with the gains kept as
B2; the rates of `selection` and of the actuators as B4; and the sensors'
names and noise densities as B5 and B7. Increment 3's two are ruled in its
notes, `20261130_tutorial_chapters/notes_tutorial_chapters.md`: what
chapter 4 shows of the margins as C1, and how chapter 5 shows the
inspector's diagram as C12. Increment 4's one is ruled in its notes,
`20261201_tutorial_tracker/notes_tutorial_tracker.md`: the enum's name,
its instances' names and the name of chapter 9's selection as K1.

- **The cold agent's task.** Increment 5.
- **Which three chapters the README condenses.** Increment 5.

## The sequence

Each increment runs the pipeline of `rules/increment_rules.md`. The suite
stays green throughout. Increments 1 and 2 need nothing from each other
and touch different files, `examples/` and `docs/`, so they run in either
order or side by side.

1. **The example's main path.** The model of chapters 1 to 8 as
   chapter-end functions in `examples/src/longitudinal.jl`: pitch hold on
   both tiers, the cascade at two rates with its actuators and sensing,
   the engage switch with the pilot's commands, and the approach to the
   touchdown. Its testset and the numbers of `longitudinal_aircraft.md`
   move with it. Today's `closed_loop` stays untouched beside the new
   functions. This increment holds the technical unknowns, the retuning
   for two rates and the approach under the autopilot, and its prototype
   may still change the arc. Needs nothing.

1b. **The example's rates and sensing.** Added on 2026-11-27 by R25 to
   R28. A rework of increment 1's functions: `sensing` gains its three
   sensors, the rates become `Relative` under one constant, and the root
   functions' wires follow, with the testset's pins and the numbers of
   `longitudinal_aircraft.md`. `pitch_hold` and today's `closed_loop`
   stay untouched. It expected a second retuning, since `q_ctl` moves to
   the IMU's rate and the cascade to three rates, and needed none. It runs
   before `RedstoneInspector.jl`'s release, whose README pictures this
   model. Its record is
   `20261127_tutorial_rates/notes_tutorial_rates.md`. Needs 1.

2. **The scaffold and chapters 1 to 3.** The docs environment with
   `RedstoneExamples` and the plotting package, the `@example` setup, the
   plot conventions and the pages of chapters 1 to 3. These chapters use
   only the plant, the trim problem and the taps, which the arc leaves
   unchanged. This increment holds the style unknowns and works as a
   pilot: the user judges the voice and the page shape on three chapters
   before six more are written. Needs nothing.

3. **Chapters 4 to 8.** Five pages over the functions of increments 1
   and 1b, in increment 2's shape. Needs 1, 1b and 2.

4. **The tracker.** Chapter 9's model, which replaces today's
   `closed_loop` and composes increment 1's groups with a new
   `selection`, its testset, the companion's numbers and its page. The
   model and the page travel together because the chapter is optional and
   its risk, the bumpless figures across two rates, should not block
   chapters 1 to 8. Needs 1 and 2. It takes up the friction item on
   `lqr_gains`' weights, which stand by position, section 4 of
   `20261121_tutorial_loose_change/notes_tutorial_loose_change.md`. Its
   record is `20261201_tutorial_tracker/notes_tutorial_tracker.md`.

5. **The closing.** The README's condensed chapters and the cold-agent
   test of R13. Needs 3.

## Risks

- The retuning for two rates, or the approach under the autopilot, may
  not give clean figures. The fallbacks are one rate, and R7's open-loop
  glide.
- The standby tracking and the bumpless figures were measured with every
  discrete component at 50 Hz. Across two rates they may degrade, which
  is increment 4's to find. It found the handovers clean across three
  rates. It also found that the tracker's design had flown at 50 Hz only
  because a rate limiter at the controller's own rate hid 10 ms of delay,
  and the user had the design retuned to be robust, K11 and K12 of its
  notes.
- CairoMakie adds load and build time to the docs workflow. R21's figures
  are one machine's, and the CI's are estimates until the first push.
- Between increments 1 and 4 the package holds today's `closed_loop`
  beside the new functions, so some wiring exists twice for a while.
  Increment 4 removes it.
- Friction found in the writing may ask for API changes. R17 bounds it.
- The inspector's hosted examples and images can lag a chapter-end model
  until its next pin bump. R41 accepts it.

## The rules for the pages

Drafted before any page and revised on 2026-11-19 against chapters 1 to
3, by R23. An agent that writes or reviews a page reads it first. R2
governs the physics and is not repeated here. Rule 2, the voice, began as
the coordinator's guess, and the user confirmed it on the pilot.

### The reader and the voice

1. **The reader is the one "What the tutorial is" names.** They know Julia
   and control or simulation. They have never opened `design.md`.
2. **The page speaks to the reader as "you".** It uses the present tense
   and the active voice.
3. **Short sentences and plain words.** Few parentheticals and em dashes,
   no colon as a connector inside a sentence, no roundabout phrasing.
4. **No praise.** The page never calls the framework simple, powerful or
   elegant. The output makes the case.
5. **A familiar name is used once where it shortens the explanation**, as
   in "what Simulink calls an algebraic loop". The page never compares
   merit with another tool.

### The page

6. **A page has one shape.** It opens with what the chapter builds and the
   result it ends at. Then come the steps, each a need, the code that
   meets it and its output. A check against a hand result follows the
   step it checks. The page closes by naming the chapter's end in the
   examples package and how to import it. By R30 the closing import
   names that end alone, and a page that builds nothing closes without
   one. By R37 it also carries the values the end's root inputs take,
   such as an enum's instances.
7. **The arc's table fixes the content.** A page carries its row's domain
   idea and framework features and no others.
8. **A concept gets one paragraph before the code that uses it.** The
   code is not explained line by line.
9. **A page starts cold.** Its first block imports from
   `RedstoneExamples` the names the page uses, each an earlier chapter's
   end state or a part of one, by R30.
10. **A mistake is shown where the arc names one**, with the message the
    build really prints, whole.
11. **A page is as long as its row of the arc needs, and no longer.** Its
    length follows from rules 7 and 8. No word count is a target, and a
    page is never padded or cut to reach one. Chapters 1 to 3 are the
    reference for the pace.

### The code

12. **Every block is whole and runs in page order.** No hidden setup,
    except a plot theme. Every name is imported in view. A page's blocks
    share one named module, and a refusal runs in an `@repl` block of the
    same name. A block ends on a value worth showing or on a definition,
    since Documenter does not honor a trailing `;`. An `@meta` block is not code. The
    closing import is displayed and not run, since it would collide with
    the page's own definitions. By R32 a call that starts a server is
    displayed and not run too.
13. **The names are the package's.** Components, paths, faces and
    functions are spelled as `examples/src/longitudinal.jl` spells them.
14. **The page builds by hand what the package ships.** Where it is cheap,
    the page checks its own model against the package's function on a run.
15. **By R19, a block carries nothing that only a later chapter uses.**

### Output, figures and numbers

16. **Output is real.** It comes from the build and is never typed or
    trimmed by hand. Code that would print too much prints less. By R41
    the inspector's image is the one exception, hosted and not built.
17. **A number in the prose is one the page's output shows**, rounded. The
    examples' testset pins each number a model produces. A hand result the
    page computes from the parameters is not pinned. A number typed into a
    page's code is the companion's, and the testset pins the page's run
    with it.
18. **One claim per figure.** Axes carry the quantity and its unit, time
    is in seconds, and a signal keeps its color across chapters. A figure
    is the last value of its block, which the build writes as a PNG. The
    theme is set in `docs/make.jl`. Each signal has its own axis, stacked
    over a shared time axis, and each call names its color:

    | Signal | Color |
    |---|---|
    | `V` | `:royalblue` |
    | `h` | `:darkorange` |
    | `θ` | `:seagreen` |
    | `γ` | `:mediumpurple` |
    | `q` | `:teal` |
    | `α` | `:goldenrod` |
    | `δe` | `:crimson` |
    | `δt` | `:slategray` |

    A reference takes its signal's color, dashed. A comparison run of the
    same signal is black, dashed. By R31 a second signal on a signal's
    axis, such as its measurement or a standby command, is black and
    solid.

### Terms and links

19. **The glossary's words only.** The first mention of a glossary term
    links to the glossary page, and an API name links to its reference
    entry, as `docstring_rules.md` rules 25 and 27 do. A component is a
    component, never a block. A name of the examples package takes no
    link while that package has no reference page. By R34 a page's first
    reference to another chapter links to its page. A third-party
    package's first mention in a page's prose links to its repository, by
    the second pass's ruling 11 on chapter 3.
20. **No `§` and no `D-nnn` in the prose.** A message printed whole by
    rule 10 or rule 16 keeps what it cites. A derivation is linked to its
    companion by its GitHub address on master, as the README links it, and
    never restated.

### What a page never does

21. It promises no future feature.
22. It explains no Julia, except in one sentence where a Julia rule is a
    trap of the framework, such as importing a function before extending
    it.
23. It hides no failure: a refusal that the reader will meet is shown.

### For the agent

24. **Friction goes to the friction review's list** in
    `roadmap_api_audit.md`, by R17, each item with the call that showed
    it.
25. **The docs build is green** before a page is reported, and every pin
    the page relies on exists in the examples' testset. That build is the
    whole site's. For work on a page,
    `julia --project=docs docs/make.jl engage` builds the named pages alone
    into `docs/build_pages`.
26. **Rule 17's check reads the built page as text.**
    `julia design/tools/page_outputs.jl docs/build/tutorial/<page>.html`
    prints each block beside the output the build gave it. No agent writes
    its own extractor.
