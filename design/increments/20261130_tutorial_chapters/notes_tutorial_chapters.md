# Notes: the tutorial's increment 3, chapters 4 to 8

Increment 3 of `../roadmap_tutorial.md`: the pages of chapters 4 to 8 over
the functions of increments 1 and 1b, in increment 2's shape. The prototype
is the implementation, so this file is the increment's record and no brief
is written. It holds the state reached, the shape built, the rulings local
to the increment, the pins with their mutants, the friction found, what is
left and the cold review's charter. The rulings that reach the whole arc
are the roadmap's R30 to R32. Section 9 holds the cold review, with the
rulings on its findings.

## 1. The state on 2026-11-30

- **The division of the work** is the user's, for this increment: the
  coordinator writes the pages' prose, and high-tier agents do the rest. Two
  prototypers built the pages' code with a placeholder per paragraph, one
  for chapters 4 and 5 and one for chapters 6 to 8, each in its own
  worktree. The coordinator then wrote every paragraph against the built
  output, changed the code blocks section 2 lists, and merged the two
  worktrees into one.
- The patch is `prototype_tutorial_chapters.patch` beside this file, the
  merged worktree's `git diff` against `1d355064`. It touches eight files,
  +1868, and `git apply --check` passes on the real tree at `454c5d71`.
- The gates, run by the coordinator in the merged worktree on Julia 1.13.3
  after the last edit:
  - `julia --startup-file=no --project=docs docs/make.jl`: green, every
    block run and every `@ref` resolved, one warning, the local "skipping
    deployment".
  - `julia --startup-file=no --project=examples -e 'using Pkg; Pkg.test()'`:
    268 of 268, against 227 of 227 at the tip.
- The merged worktree is
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_3a`, detached at
  `1d355064`. `tutorial_3b` beside it held chapters 6 to 8 alone and is
  superseded. The probes, the logs, the skeletons before the prose, the
  outputs files and the hunks of the rejected alternatives are
  `tutorial_3a_probes/` and `tutorial_3b_probes/` beside them, with the
  prototypers' own notes inside. The paths this record cites as
  `hunk_*.md`, `hunks/*` and `p0*` are relative to those two folders, kept
  since 2026-12-01 as `probes/3a/` and `probes/3b/` beside this file.
- The prototypers ended at 312k and 334k tokens. The second was stopped
  after its report, with two stale wait loops of its own killed. Neither
  answers another session.
- **What the coordinator did not verify.** The mutants, every probe figure
  and the build time each page adds are the prototypers'. The coordinator
  ran the two gates, read the built output of every block, and looked at
  six of the nine figures.
- The user ruled on every reading on 2026-11-30, section 3. The record and
  the roadmap's amendments are this docs commit. The patch has not landed.

## 2. What the worktree builds

| File | Lines | What |
|---|---|---|
| `docs/src/tutorial/loop.md` | 432 | chapter 4, "A first loop", ends at `pitch_hold` |
| `docs/src/tutorial/autopilot.md` | 442 | chapter 5, "The autopilot", ends at `autopilot` and `cruise` |
| `docs/src/tutorial/engage.md` | 382 | chapter 6, "Hands on and off", ends at `piloted` and `hand_flown` |
| `docs/src/tutorial/approach.md` | 271 | chapter 7, "Approach and touchdown", ends at `approach` |
| `docs/src/tutorial/replay.md` | 188 | chapter 8, "The flight, again", builds nothing |
| `docs/make.jl` | +5 | the five pages in the "Tutorial" group |
| `docs/src/tutorial/index.md` | +5 | the five list lines |
| `examples/test/test_longitudinal.jl` | +143 | 41 assertions, two helpers, no existing pin moved |

Nothing under `src/` or `examples/src/` changes.

The coordinator's changes to the prototypers' code blocks, each built:
- chapter 4: the group's block ends on `Simulation(model; …)` and not on
  `build(model)`; the delay block also prints the phase the delay costs.
- chapter 5: two displayed lines, `inspect(deployment)`, not run.
- chapter 6: the standby commands are drawn solid black, not dashed.
- chapter 7: the termination block prints `(t, source)` and not the raw
  record.
- chapter 8: the checkpoint block prints `(t, frame)`, without the boundary
  ordinal.
- chapters 4 to 7 close on the chapter's own shipped names.

## 3. The rulings local to the increment

Each was a reading of a prototyper or of the coordinator, put to the user
with a recommendation. The user took every recommendation on 2026-11-30.
The hunk a ruling rejects is named where one was kept.

**C1. Chapter 4 shows the margins in three parts.** `linearize` on the
closed group gives the eigenvalues and a DC gain of 1. The check, by R24,
is the closed-loop `A` and `B` assembled by hand from the aircraft's own
and the two gains, equal to the framework's to 0.0. The margins come from
nine lines of plain code: crossover at 7.38 rad/s, phase margin 38.7°,
delay margin 92 ms, no finite gain margin. This retires the roadmap's open
decision. Rejected: a Bode figure, the page's third for a claim the numbers
carry (`hunk_ch4_bode_figure.md`); and ControlSystemsBase
(`hunk_ch4_controlsystemsbase.md`), which shortens the margins to two
lines, adds a docs dependency and an install line, and puts a black box
where R24 wants a second computation.

**C2. The design comes before the flight.** The page linearizes the loop at
rest and then flies the step. `linearize` needs the loop at rest, so the
step first would cost a second `init!`. The `ẋ₀` column is the evidence
that the loop rests, with no run.

**C3. `pitch_hold` appears whole at the discrete step.** The continuous
loop is first a value, `model = Group(…)`, and the function with its
keyword comes where `DiscretePID` and `Absolute` get their paragraph. The
group's wires appear twice. Rejected: the function whole from the start,
which shows two names before their paragraph; and a method redefined with
a keyword.

**C4. The group's block ends on the `Simulation`.** The coordinator's
change to the prototype, which ended on `build(model)`. That prints twenty
lines with anchor and phase columns the chapter cannot explain yet, and
brings `build` into a row that does not list it.

**C5. Chapter 4 shows a second refusal.** The continuous condition, with
`x.q`, applied to the discrete PID is refused as `ConditionResolution`. The
arc's row does not name it. Every reader who changes the tier meets it, by
rule 23, and it gives the store `s` its paragraph. It is friction item 1 of
increment 1.

**C6. The gap between the tiers has a hand check.** A sampled controller
acts as the continuous law behind a delay of half a sample. With that
delay as a first-order Padé state on the hand-built loop, the linear model
peaks at 0.08205 rad, against the discrete flight's 0.08200 and the
continuous flight's 0.07991. A full-sample delay gives 0.0844 and misses.
Rejected: one sentence on the 4.2° the delay costs, which explains and
checks nothing.

**C7. The base tick shows in the deployment line.** With one anchor and no
`Δt_base` the deployment derives `1//50`, and the `Simulation` prints it.
The page says the framework derived it. Rejected: the `Deployment`'s whole
printout in chapter 4.

**C8. Chapter 5 writes the root's ten wires inline.** By rule 15 a helper
that exists only so later chapters share it is a forward reference. The
closing check against the package holds bit for bit with the wires
reordered. Chapter 6 imports `feedback_wires` with a sentence that says
what it holds. Rejected: defining it in chapter 5
(`hunk_ch5_feedback_wires.md`).

**C9. The missing `Δt_base` is shown as its refusal.** At the tip a
deployment without it is refused as `DeploymentInvalid`, naming the
fourteen unanchored components. Friction item 13 of increment 1 and item 4
of increment 1b, the silent doubling, are cured.

**C10. The deployment's printout is the evidence of the three rates.** The
page builds `Deployment(build(autopilot(solution)); …)`, shows its
schedule and its chart, and flies `Simulation(deployment)`. It costs about
fifty lines of output and two names the row did not list, which the
roadmap's row 5 now lists. Rejected: a block over the log that finds when
each controller's output changes, longer and redundant with the chart.

**C11. The sensor noise gets a figure and a check.** Two seconds of the
true altitude beside `h_meas`, and the noise's deviation at the ticks,
0.132 m against the 0.134 m its density declares. The rest block, with the
noise off, stays. Rejected: the step flown again with the noise off, a
second 120 s run for a weaker claim.

**C12. The inspector's diagram is the hosted picture, linked.** The page
embeds `img/cascade.png` of the inspector's hosted page as a link to the
live cascade level, as the inspector's README does, with two displayed
lines, `inspect(deployment)`. This retires the roadmap's open decision.
The hosted fixture is pinned at core `ecae8cb9`: its root and cascade
levels are the page's model, and inside a sensor it shows the port
`signal`, which is `truth` at the tip. The inspector's next pin bump cures
it, and that bump must also edit its fixture script's import of
`aircraft`, which no longer exists. Rejected: the hero picture, which is
the whole model; and code that writes the descriptor
(`hunk_ch5_descriptor.md`), which needs a JSON package in the docs
environment.

**C13. Chapter 6 redefines `cascade(; standby = false)` whole**, 25 lines,
as the package spells it. Rejected: importing it and printing the wires
the keyword adds, 4 lines, which imports the chapter's own feature and
leaves `tracking` on the PIDs out of view (`p03/cascade_option_ii.jl`).

**C14. The algebraic loop comes from a first `selection` with no delays.**
`piloted` is written once, in its final form, and building it is refused
with two `AlgebraicCycle` diagnostics. The cure redefines `selection` with
its two `UnitDelay`s. The first version takes a `solution` it does not use
and names an output `δe_prev` before any delay exists, and the prose says
both. The latch is in the first version, since `piloted` could not
otherwise be written once. Before the refusal the prose gives the rule to
predict a loop, for R13: a cycle of wires is an algebraic loop when every
output on it is computed by `y_direct`. Rejected: the test's bypass of the
finished model, which reads as surgery and not as a mistake.

**C15. The scenario is a function over durations**, `step!(sim; t_plus = …)`
with 5, 2 and 23 s. No call advances to an absolute instant and keeps the
run open (`p03/step_t_end.jl`).

**C16. Chapters 7 and 8 type the scenario again**, 18 and 17 lines. R5 and
L2 put the scenario in the run. Rejected: shipping `fly_by_hand!` and
`descend!` in the examples package (`hunks/ship_scenario.patch`), which
makes the scenario a name of the package.

**C17. The thinned log is explained and nothing is set.** After 290 659
frames the log holds 65 538 snapshots, with no warning. The page says why
and names `log_max = Inf`, which costs about 400 MB on this flight
(`p02/approach_probe.jl`), a figure the page does not quote.

**C18. Chapter 7's figure is the altitude over the flight path angle.**
The altitude and its reference overlap at that scale, and the angle holds
−0.03 rad to the ground, which shows that nothing flares.

**C19. Localization is shown as the stop between two frame tops**,
726.645, 726.6468 and 726.6475 s.

**C20. Chapters 7 and 8 read fields.** The termination record, the trace
and the checkpoint print as raw structs, so the pages show
`(t, source)`, four fields of the trace, and the checkpoint's instant and
frame. The boundary ordinal is left out, since the page would have to
explain it.

**C21. The `CheckpointMismatch` refusal is told and not shown.** It runs
to 3365 characters of path lists.

**C22. Chapter 8 closes with no check and no import**, on a short section,
"Where the flight ends".

**C23. Two survivors are accepted.** No mutant found turns the delay
margin's pin red, since the crossover and the phase margin move together
and both are pinned. The pin on the log's length pins the framework's
`log_max` default, which no mutant of the examples reaches.

## 4. The pins

All in `examples/test/test_longitudinal.jl`. A mutant marked "ran" turned the
pin red.

| Chapter | Pin | Probed | Mutant |
|---|---|---|---|
| 4 | `ẋ₀` at rest | 4.6e-12, ≤ 1e-10 | `plant/γ → θ_ctl/y`, ran |
| 4 | hand-built `A`, `B` against `linearize` | 0.0, ≤ 1e-12 | `Kp = -2.5`, ran |
| 4 | `ωn`, `ζ` of the closed short period | 8.319539, 0.246093 | `Kp`, `Iyy`, ran |
| 4 | crossover and phase margin | 7.38244, 38.7476° | `Iyy = 2000`, ran |
| 4 | delay margin | 0.0916057 | none found: survives `Iyy` |
| 4 | phase within (−180°, 0°) | true | none tried |
| 4 | derived base tick | `1//50` | `Absolute(1//100)`, ran |
| 4 | `x.q` on the discrete PID refused | `ConditionResolution` | the discrete tier dropped, ran |
| 4 | `u` changes 450 times, on the 50 Hz grid | true | `Absolute(1//100)`, ran |
| 4 | continuous peak at 0.42 s | exact | `Kp`, ran |
| 4 | gap between the tiers | 0.0021135 | `Kp`, ran |
| 4 | delayed loop's peak against the discrete peak | 5.4e-5, ≤ 1e-4 | `Kp`, ran |
| 5 | no `Δt_base` refused, 14 paths named | exact | `q_ctl = Absolute(1//200)`, ran |
| 5 | peak, within 1 m | 1050.06328, 24.3325 s | `h_ctl` `Kp`, ran |
| 5 | altitude noise at the ticks | 0.132178 | seed 8, ran |
| 6 | by-hand extremes | 988.0250, 1016.7352 | `Cmq`, ran |
| 6 | steady elevator change | 0.00236, in [0.0015, 0.0035] | `q_ctl` `Kp`, ran |
| 6 | the engage's jump below the steady change | ordering | not run |
| 7 | `input_wires(approach(solution))` | five pairs | the default prefix, ran |
| 7 | γ and V at the stop | −0.030258, 50.0034 | `V_ctl` `Ki = 0`, ran |
| 7 | the stop inside a frame | true | a `Bool` guard, ran |
| 7 | log length, last logged time | 65538, the stop | none in the examples |
| 8 | trace header, records, last frame, schemas | 0, 3 + writes, the stop's frame, the harness | schemas: inputs swapped, ran |
| 8 | checkpoint instant and counters | 60.0, 24000, 24001 | not run |

## 5. Friction, for the API audit's friction review

From chapters 4 and 5:
1. `show(::Group)` prints the raw parametric struct.
2. A face of an inner group has no selector: the page reads
   `get_output("sensing/air_data/h_meas")`.
3. `show(::Simulation)` gives the deployment's one line; the schedule needs
   `Deployment(build(model); …)`.
4. A derived base tick prints exactly like a passed one.
5. The discrete pitch hold's deployment lists anchors `A₀` and `A₁`, both
   `1//50`, for one anchor.
6. `DeploymentInvalid` reads "is/are unanchored", and the two `TapResolution`
   texts use "unseedable by tier", "partials at any activation" and "the step
   map Φ".

From chapters 6 to 8:
7. `Checkpoint`, `Trace` and `TerminationRecord` have no compact `show`.
8. `step!(sim; t_end = 5)` advances one frame and returns 1; no call advances
   to an absolute instant and keeps the run open.
9. `series(a, …) == series(b, …)` is false for bitwise-equal logs.
10. One read set cannot mix a mounted face with root-level selectors.
11. A library name's bare `@ref` fails on a page whose module is `Redstone`.
12. `CheckpointMismatch` against another model prints whole path lists, 3365
    characters.
13. A checkpoint's instant is only at `cp.state.t`.

`../roadmap_api_audit.md`'s index of friction sources gains increment 1b's
seven items and this list in this increment's docs commit.

## 6. Bookkeeping and what is left

The docs commit, this one: this folder with its patch;
`../roadmap_tutorial.md` with R30 to R32, rules 6, 9, 12 and 18 amended in
place, rows 4 and 5 of the arc, and the two open decisions retired;
`../roadmap_api_audit.md`'s index of friction sources; and the `pending.md`
bullet's stage. The battery runs before it.

Left, in order:

1. **The pages' commit.** The patch applied to the real tree with
   `git apply`, then both gates there. Before any runner, the real tree's
   untracked `Manifest.toml` is resolved under `--project=docs` if the
   build asks. Nothing under `src/` or `test/` changes, so the main gate
   does not run. Another session works on the real tree: list the peers
   and stage explicit paths only.
2. **One cold review**, section 7, its fixes as one commit, and the
   reviewer's check of the delta.
3. **The user's diff of the arc, then the push.**
4. **The scratch.** What this record cites from the two probes folders is
   committed here first: the hunks, the probes named in section 3, the
   mutant scripts with their outputs. Then both worktrees and their probes
   go.

Out of scope, with where each is recorded:

- `../../companions/longitudinal_aircraft.md` does not quote chapter 4's
  margins or the delay check. A sentence there is a docs commit of its
  own.
- The cumulative closing imports of chapters 1 to 3, which R30 leaves.
- The inspector's pin bump and its fixture script: that repo's work.
- Every friction item of section 5: the friction review of the API audit.
- Chapter 9 and the README: the roadmap's increments 4 and 5.

## 7. The cold review

One independent high-tier agent over the whole increment, with an open
mind, its probes outside the tree. An empty review is acceptable.

- **The gates.** The docs build and the examples' runner on Julia 1.13.
- **The pages against their rules.** The five pages against the roadmap's
  rows 4 to 8, R2, R3, R10, R19 and R24 to R32, and the rules for the
  pages as amended. The reviewer reads as the reader the roadmap names
  and reports what that reader could not follow. The prose is the
  coordinator's and had no second reader.
- **The numbers.** Each number in the prose against the page's built
  output and against its pin in section 4.
- **The claims about the framework.** Each sentence that says what the
  framework does, checked against the spec or the code: the base tick's
  derivation, what `linearize` holds frozen, the rule that predicts an
  algebraic loop, the latch's timing, how the log thins, what a trace and
  a checkpoint hold, and why the noise repeats in a replay.
- **The physics and the control.** The loop transfer's sign and the
  margins, the Padé form of the delay and its matrices, the cascade's
  table against `../../companions/longitudinal_aircraft.md` section 4,
  and the hold and the standby against
  `../../companions/pid_anti_windup.md` sections 4 and 11.
- **The code.** Each name, path and function against
  `examples/src/longitudinal.jl`, by rule 13.
- **The mutants.** Those of section 4 first, the ones marked "not run"
  among them, then its own, each reverted alone on a scratch copy.
- **The links.** The companions' GitHub anchors against the headings they
  name, the glossary anchors, and the inspector's three hosted addresses.
- **Acceptable without a fix.** The `§` and `D-nnn` inside a message
  printed whole, and C23's two survivors.

## 8. The handover

Written on 2026-11-30, when the coordinating session handed over after the
record's commit, `d2b383ad`, at 360k tokens of its context.

- **Read, in this order.** `AGENTS.md`; `design/rules/increment_rules.md`,
  whole; `../roadmap_tutorial.md`, whole; this file; and
  `design/rules/code_rules.md`, whole, before the patch lands, since it
  touches `examples/test/`.
- **What comes next** is item 1 of section 6, the pages' commit. At the
  handover another session's main gate, `test/runtests.jl`, was running on
  the real tree, so the patch was not applied. Check `ps` for a `julia` on
  the real tree before applying it.
- **Every ruling is on file.** The arc's are the roadmap's R1 to R32, and
  the increment's are section 3. None lives only in the old transcript.
- **The prose had one author and no second reader.** The cold review's
  charter, section 7, asks for that reading first.
- **Agents.** None is running, and neither prototyper can be resumed. A
  change to a page goes to a fresh agent or to the coordinator, in the
  merged worktree, with both gates run again and the patch cut again as
  the worktree's `git diff` after `git add -N` on the five new pages.
- **The coordinator pushed nothing.** `git log origin/master..HEAD` lists
  what is not on the remote, the other session's commits among them.

## 9. The cold review and its rulings

On 2026-11-30 the successor session landed the patch as `974a49ae`, with
both gates green on the real tree, and launched the review of section 7 at
that commit. The
reviewer worked in the worktree `tutorial_3_review` beside the other two,
with its probes, its mutant driver and logs, its notes and the built output
as text in `tutorial_3_review_probes/`.

- **The verdict.** Every number in the prose matches the built output, both
  gates are green in the reviewer's worktree, and every mutant of section 4
  turns its pin red. The faults are in what the prose says of the framework
  and of the physics, with one break of R19 and one weak pin.
- **The mutants.** Thirty ran, sixteen on section 4's pins and fourteen of
  the reviewer's own, each applied alone and reverted. Twenty-eight went
  red. The two "not run" of section 4 were run: the checkpoint's counters
  go red under a shifted boundary ordinal in `src/sim.jl`, and the
  ordering pin on the engage's jump survives. The two survivors are the
  cascade's `Tt` at 0.05 and at 0.03, C25 below. The phase's pin, "none
  tried", goes red under a flipped `Cmδe` and under `CD0 = 0`. Under
  `q_ctl`'s `Kp` at −0.25 the steady change's own pin held, and three
  others went red.
- **Not verified by the reviewer.** The inspector's navigation beyond its
  three addresses, which answer; the main gate, since nothing under `src/`
  changed; CI on Linux; and the build time per page.

**Fixed as the reviewer proposed**, with no ruling needed:

- Chapter 6 said the pitch-rate controller computes its command from the
  value to follow within the instant. `DiscretePID`'s `y_direct` reads `r`,
  `y` and the store, and `v` enters in `s_update`. The build refuses the
  cycle because it takes a discrete component's `y_direct` output to follow
  every input, and the page now says that. The rule of C14 stands.
- Chapter 6 said the pilot "lowers the elevator" for a nose-up input. A
  positive `δe` pitches the nose down, so the pilot pulls back.
- Chapter 5 called the schedule's other columns "phases and offsets, all
  zero". It now names `A₀` as the base grid and `Dₐ` as `D₀` repeated, and
  links the rate scopes.
- Chapters 6 and 8 called the simulation "stopped" between two calls to
  `step!`, the state the framework calls `initialized`, while chapter 7
  loops on `:stopped`. The word is gone from both, and chapter 7 says what
  `lifecycle` reads.
- Chapter 6 said a standby controller "ignores its error". Only its
  integral term stops integrating it, and the proportional term still
  passes it on, as the page says further down.
- Chapter 7 said a numeric guard fires when the number "changes sign". It
  fires when the number rises through zero.
- The Introduction's install lines gain `ComponentArrays`, which chapters 3
  and 4 import. The gap dates from increment 2.
- Six small points: "the two innermost loops", which named the airspeed
  loop; the `ξ` row's entry, which is `-Ki`; the two spellings of a signal
  with several readers in chapter 5; "`==` is equality to the bit"; the
  window from 160 s in chapter 7; and the cascade's comment on the holds,
  which sat above `input_wires` on the page and in the package.

**The rulings.** The user took every recommendation on 2026-12-01. Two
reach the arc and are the roadmap's R33, the discrete primitive in row 5,
and R34, rule 19's links.

**C24. Chapter 6 reads its altitude through the face `h`.** `piloted`
publishes the face and only chapter 7 wired it, which broke R19, as the
page admitted. The flight's read and the closing check now select
`get_output_face("h")`, so the face has a use in its own chapter and the
model does not change. Rejected: dropping the face from `piloted`, with
`approach` wrapping it as `Group(piloted(…); output_wires = …)`, which
changes the package and brings the copy form into chapter 7; and ruling an
exception to R19.

**C25. The engage's two jumps are pinned by value**, 0.000628 rad within
5e-5 and 0.010587 within 2e-4. The elevator's was pinned by a ceiling of
0.005 and by the ordering against the steady change, and both `Tt` mutants
moved it by about 40% unseen. Rejected: tightening the seven ceilings the
reviewer lists beside it, each loose by under a factor of two.

**C26. Chapter 4's step closes on the slow mode.** The page said the pitch
angle "settles on" its reference, and the figure ends below it. The page
now says the last of the gap closes at the pace of the slowest eigenvalue
it lists, −0.05 rad/s. Rejected: "2% short at 9 s", a number that would
need a pin.

**C27. Chapter 5 says the filter never reaches a command.** `cruise` sets
`yf` on controllers with `Kd = 0`. Rejected: dropping `yf` from `cruise`,
a change to the package for a sentence's worth of doubt.

**C28. Chapter 6's first block imports every name of the examples it
uses**, as rule 9 asks and the other four pages do. Rejected: amending
rule 9 to allow an import at the point of use.

**The fix and the delta check.** The docs commit with these rulings is
`2ed89acf`, and the fix commit is `6888b2c6`, eight files, written by the
successor session with no fixer, the prose being the coordinator's by the
user's division of the work. On the real tree the docs build is green and
the examples' runner reads 270 of 270. The reviewer, resumed with its
context intact, read the delta and ran both `Tt` mutants again. Both go
red on the new pins, and every finding is cured. It faulted three of the
new sentences, which `70a37f93` corrects, with the docs build run again:

- Chapter 5 said the rate scopes are the groups that declare
  `sample_times`. Those are `sensing` and `cascade`, and the printout's
  rate scopes are the three sensors, the groups an entry names.
- Chapter 8 said `checkpoint` takes a simulation with its run open, which
  read as a requirement. It also takes a run stopped at a frame top.
- Chapter 6 limited the presumption on a `y_direct` output to a discrete
  component. The build refuses any such cycle by its structure, and the
  code decides only the diagnostic's verdict.

The reviewer did not read the roadmap's change, and nobody ran the gates
after `70a37f93`'s three sentences beyond the docs build, since nothing the
examples' runner reads changed.

**Friction found by the review**, for the API audit's friction review
beside section 5: the deployment's `rate scopes` table lists the groups an
entry of `sample_times` names, where the glossary defines a rate scope as
the declaring assembly's `sample_times`.

**Left**: the user's diff of the arc, the push, and the scratch, by section
6. The reviewer ended at 388k tokens and answers only its launching
session. Its worktree is detached at `6888b2c6`.

**What the record keeps of the scratch**, committed on 2026-12-01 as
`probes/` beside this file, before any worktree goes:

- `probes/3a/`, from `tutorial_3a_probes/`: the four `hunk_*.md`, the
  probes `p01` to `p05` with their outputs, the mutant driver with its three
  outputs, the page timing and the prototyper's notes.
- `probes/3b/`, from `tutorial_3b_probes/`: `hunks/ship_scenario.patch`,
  the probes under `p01/`, `p02/` and `p03/`, the mutant driver with its two
  outputs, the build times and the prototyper's notes.
- `probes/review/`, from `tutorial_3_review_probes/`: the mutant driver with
  its output, the delta check's two runs included, the three probes with
  their logs and the reviewer's notes.

Left out, each derivable from the tree or of no use to the record: the
three built sites, the skeletons before the prose and the scripts that
filled them, the build and gate logs, the rejected Bode figure's PNG, the
per-mutant logs, the fetched pages of the inspector, and the copies of the
package's and the testset's files.

**The push and the extractor.** The user asked for the push on 2026-12-01,
and `origin/master` took the arc at `b13942b3`. The two prototypers and
the reviewer had each written a script that prints a built page's blocks
beside their outputs. One is promoted to `design/tools/page_outputs.jl`,
in Julia as the other tools are, and its text matches the first
prototyper's script on all eight pages but for two `@repl` blocks, where
that script glued two prompt lines together. The roadmap's rule 26 names
it. `probes/3b/make_dev.jl` is the second prototyper's build of the named
pages alone, kept as run. The user then ruled that the site's
`docs/make.jl` takes page names for such a build, so that the theme and
the settings have one home. Chapter 6 alone builds in 27 s against 55 s
for the site, with the same outputs, and the roadmap's rule 25 names the
call.

**The scratch is cleared.** The three worktrees, their probes folders and
the coordinator's draft notes and patch beside them are gone, each read
first: the first worktree's diff was the committed patch, the second was
superseded by it, and the reviewer's was clean. Nothing of this unit is
left outside the repository.
