# Notes: the tutorial's second review pass

The user's second pass over the nine chapters of `../roadmap_tutorial.md`,
before increment 5. The user reads each chapter closely and runs every
block by hand, the notes are discussed, and the chapter is edited where
they call for it. This file takes each ruling as it is made, with its
reason. Section 1 is the workflow. The friction the pass finds goes to
the friction review's list in `../roadmap_api_audit.md`, under the source
`P`. The pass's bullet in `../../pending.md` holds the stage reached.

## 1. The workflow

The pass compares two trees, a baseline and the real tree. The paths below
are read from the repository's root.

- **The baseline** is `../Redstone.jl-worktrees/tutorial_baseline`, a
  worktree detached at the commit the pending bullet names, `9f860e02` at
  the start, with the root `Manifest.toml` copied in and the whole site
  built in its `docs/build`. Its outputs and figures matched the real
  tree's on all nine chapters, at the start and after each move. It moves by
  `git checkout --detach` and a rebuild after each chapter, and it goes by
  `git worktree remove` when the pass ends. It also moves when another
  unit's code lands on master, as it did to `5f12b4d6` on 2026-12-09, so
  that a chapter's diff shows the pass's edits alone.
- **The baseline's server.** `python3 -m http.server`, bound to
  `127.0.0.1`, serves that `docs/build` on port 8001, since a browser
  extension may not run on a page opened from disk. It reads the folder
  at each request, so it outlives a rebuild.
- **The watcher.** In the real tree the agent starts one Julia session
  under `--project=docs` as a background task, and it runs
  `LiveServer.servedocs`, which the docs environment does not list. With
  the chapter's name pushed to `ARGS`, it builds that page into
  `docs/build_pages`, serves it on port 8000 and rebuilds it on each save,
  in 2 s against 30 s for a fresh process. The call is
  `servedocs(; buildfoldername = "build_pages", skip_files, port = 8000)`,
  where `skip_files` names `index.md`, `glossary.md` and `descriptor.json`
  under `docs/src`, since `make.jl` rewrites them on every build and the
  watcher would take them for edits.
- **The watcher's log.** Its output goes through a pipe to
  `../Redstone.jl-worktrees/tutorial_watcher.log`, since Julia holds a
  stream redirected to a file until the process ends. Makie's
  `Error while freeing scene` there is the cleanup of an earlier build's
  figure, not a failed block.
- **Stale code.** The session keeps the packages it loaded at its start,
  so an edit under `src/` or `examples/` takes a restart, and so does a
  change of chapter.
- **The checks of an edit** are three: the two built pages side by side in
  a browser, `design/tools/page_outputs.jl` run on both with its texts
  diffed, and `git diff` of the chapter's source against the baseline's
  commit. A page build only warns on a failing block and leaves the
  glossary's, the API's and the other chapters' links unresolved, so the
  whole site's build runs before each commit, by rule 25 of
  `../roadmap_tutorial.md`.

- **A chapter's image.** By R41 of `../roadmap_tutorial.md` a page shows
  the inspector's hosted image, linked to its hosted example. An image is
  drawn at an inspector release only, so a chapter that wants one of
  another level notes the wish as it closes and carries the link meanwhile,
  which opens any level of a hosted example by its hash, as in
  `?example=autopilot_deployment#level=cascade`. One inspector release
  then draws the gathered images, and each page takes its image line when
  that release is out.

## 2. Rulings, by chapter

### Chapter 1, the aircraft, 2026-12-09

1. **`x_deriv` unpacks the component's parameters and its inputs.** The
   equations read cleaner without a `plant.` or a `u.` before each name.
   The chapter and `examples/src/longitudinal.jl` change together, since
   the chapter says the examples package ships its component. The
   arithmetic is the same, and no output or figure of any chapter moved.
   Chapter 2 reads `plant.ρ` and others at top level, on an object it
   builds itself, and stays. Landed as `c8d601c5`.
2. **`UninitializedInputs`'s message loses its explanatory clause.** The
   user found it verbose and odd to read. The clause paraphrased the spec
   on why a root input has no default, and the chapter's prose gives that
   reason right after the block. The message keeps the shortfall, the
   list of inputs and "nothing was written". Landed as `4c1a8c06`. The
   wider habit is F31 of `../roadmap_api_audit.md`.
3. **The message keeps `(s)`.** The user asked for "root input" or "root
   inputs" by the count. Eleven sites write a plural that way, and some
   need their verb to agree, so a helper for the noun alone does not
   cover them. The user ruled that this one then waits with the others,
   which went to the pending pass over diagnostic messages as `398573d4`
   and are now F44 of `../roadmap_api_audit.md`.
4. **Chapter 1 says nothing on the status line's two writers.** The run's
   summary prints `FrameworkStatus(2 writers, no occurrences, unpaced)`
   and the chapter does not explain it. The user ruled that the prose
   stays and that the naming is recorded as friction. It is F35 of
   `../roadmap_api_audit.md`.

The user closed the chapter the same day, and the baseline moved to
`fa93ee0d`.

The chapter was reopened on 2026-12-10 by R39 to R42 of
`../roadmap_tutorial.md`, which bring the inspector and the deployment
into it. Its rulings from 5 on are the reopening's.

#### The reopening's state, 2026-12-10

Neither page is edited. The user takes the Introduction's change and
chapter 1's passage to a fresh session, to be written there with the user
and not from a draft.

What the pages can rely on:

- The inspector's v0.1.8 hosts chapter 1's image at
  `https://e271828e.github.io/RedstoneInspector.jl/img/longitudinal.png`
  and its example at
  `https://e271828e.github.io/RedstoneInspector.jl/?example=longitudinal_deployment`.
  The user approved the six images that day. The example's label reads
  `Longitudinal`, as a reader's own `inspect(deployment)` labels it.
- The install block's lines, with the inspector's, were run in a fresh
  environment on 2026-12-10, at the inspector's v0.1.6
  (`../../reports/20261210_inspector_in_docs/report.md`, section 3.6).
- `Deployment(build(Longitudinal()); Δt_frame = 1//100)` prints the frame,
  `h_max = 1//100`, `RK4()`, four budgets and tolerances that no chapter
  sets, `steps per frame: 1`, the build's line, `schedule: no rows` and
  `warnings: none`.

Three facts for the user to weigh when the passage is written:

- The deployment's first line carries four budgets and tolerances that no
  chapter explains.
- The image's type reads `RedstoneExamples.Longitudinal`, where the
  reader's own tab reads `Main.Longitudinal`.
- The image folds the tree, and a reader's first tab shows it open.

#### The reopening's rulings, 2026-12-11

The passage and the Introduction's change were written with the user on
the page, and the user ran every block in an environment made from the
Introduction's lines.

5. **`Deployment` takes a root, and the chapter names no `build`.** It is
   R43 of `../roadmap_tutorial.md`, and the method landed as `b180d421`.
   The page writes `Deployment(Longitudinal(); Δt_frame = 1//100)`. It
   keeps R40's phrase for the deployment, the built model placed on its
   time grid, which names no function.
6. **The passage takes three headings.** "The root and the frame" ends at
   the deployment's print, "The diagram" holds the call and the image,
   and "The simulation" holds `Simulation(deployment)` and the direct
   form. In one section it would hold three blocks and an image, where
   the page's other sections hold one or two. R39 asks for a section, and
   R40's order stands.
7. **The page spends one sentence on the four entries after the
   semicolon.** The deployment's print is the passage's subject, so its
   first line is not left unexplained, as ruling 4 left the status line.
   The page says nothing on `schedule: no rows` or on the `build` line,
   since it has no word yet for a discrete component. The line's length
   is F47 of `../roadmap_api_audit.md`.
8. **The call comes before the image.** By R42 the reader has the
   inspector installed, so the image stands where the call's output
   would. Chapter 5 shows the image first, from when the package was
   optional, and its order is that chapter's to rule.
9. **The section teaches that the picture is the declarations read
   back.** It names the box with the inputs of `u_types` and the outputs
   of `y_types`, the root inputs' tags, the circles of the model's
   outputs, and the detail pane with the parameters and the types. The
   coloring, the tabs below and the tree wait for the chapters that need
   them. The user's own first tab opens with the detail pane filled, as
   the image shows it.
10. **The page says nothing on the two differences from the reader's
    tab.** The remark on `RedstoneExamples.Longitudinal` against
    `Main.Longitudinal` was written and dropped: the user found it true
    and not essential. The folded tree has one row here. The page says
    once that the picture links to the same page on the web, drawn from
    the examples package's copy of the component.
11. **The direct form's sentence names "the next chapters".** Naming
    chapters 2 to 4 would oblige a link at each one's first mention, by
    R34.
12. **The opening paragraph gains "look at it as a diagram".**
13. **The Introduction names RedstoneInspector in one sentence, with its
    link.** R42 rules the block's line alone. The line is the only one
    from a second repository, so the page says what it is for.
14. **The Introduction says nothing on `Pkg.update()`.** An environment
    made before a push lacks what the page then shows, as the user's
    lacked `b180d421`. The user ruled the sentence out, since the package
    is not announced until it registers.

The pages landed as `33ca3330`. The user closed the chapter the same day,
and the baseline moved to that commit.

#### The second reopening, 2026-12-11

After the agent's reviews of chapters 3 and 2 the user asked for the same
on chapter 1, and ruled that all of it is applied.

15. **The inspector's call "opens the page pictured below".** The page
    said "this page" before the picture, which can read as the tutorial's
    own page.
16. **The deployment's sentence names `RK4` and `h_max`.** It said that
    the first line shows one integration step per frame, where that line
    shows `h_max = 1//100` and the second line holds the count. Chapter 3
    now speaks of the `RK4` that chapter 1's deployment showed and of
    `h_max`, so the page names both, with `RK4` linked, and says that a
    longest step equal to the frame makes each frame one step.
17. **The default state is called that.** The opening promises a flight
    from "a state that is not an equilibrium", the one 5 m/s fast, and the
    component's section said "this state is not an equilibrium" of the
    default state at half throttle, which is never flown.
18. **The page says that the altitude does not come back.** The plot
    swings about 1025 m and not about 1000 m, and a run of 1200 s rests at
    1024.5 m. The excess kinetic energy, `(55² - 50²) / 2g`, is 26.8 m of
    height, less what the drag takes. The sentence carries no number,
    since the page's output shows none of these.
19. **`UninitializedInputs` names a condition that was not given.** It is
    a further instance under F31 of `../roadmap_api_audit.md`. Two source
    paragraphs were also rewrapped, with no change on the built page.

Checked and left: the derivative at the default state, recomputed by hand;
that no chapter sets the four entries after the semicolon; that the next
chapters write the direct form; and the elevator's sign. The agent could
not open the hosted image and read the diagram's paragraph as text alone.

The edits landed as `d1050b7d`, and the user closed the chapter again the
same day.

### Chapter 2, trim, 2026-12-11

1. **The page closes on its own end.** It is R44 of
   `../roadmap_tutorial.md`, which the user ruled for chapters 1 to 3
   together. The page closes on `import RedstoneExamples: level_flight`.
   Chapter 1's sentence and chapter 3's closing changed in the same
   commit, chapter 3's ahead of its own pass.
2. **The page does not name `Model`.** R40 left that to the chapter.
   `trim!` takes a `Model` too, but "The commit" runs the simulation the
   page trimmed.
3. **The direct form stays.** Chapter 1 now says the next chapters write
   `Simulation(Longitudinal(); Δt_frame = 1//100)`, and the page does.
4. **`baseline = set()` raises no new item.** It is F3 of
   `../roadmap_api_audit.md`.
5. **The fourth bullet says why the residuals return the reads
   unchanged.** The page calls the residuals a function of what was read
   and of the decisions, and its function ignores the decisions and passes
   the three derivatives through. The bullet gains one sentence: level
   flight wants the three derivatives themselves at zero. A sentence on a
   problem with a target other than zero was left out, since the page
   builds none.
6. **The page says that the altitude does not move the trim.**
   `level_flight` takes an altitude, and a reader who changes it gets the
   same solution, since the model's density is constant. Chapters 1 and 3
   say so, and chapter 2 did not. The paragraph after the problem's block
   gains one sentence. Also rejected: `level_flight` without its `h`,
   which would leave the altitude to the baseline, where the page says the
   problem leaves nothing alone.
7. **`Longitudinal` keeps its constant density.** The user weighed a
   density law, `ρ0 * exp(-h / H)`, as the other answer to ruling 6's
   question, and asked whether it would obscure a lesson on the framework.
   `probe_density.jl`, beside this file, ran it with `H` at 10 km. It
   loses no such lesson, and it gains one: the trim moves with the
   altitude, `θ` from 0.0199 at the ground to 0.0283 at 1000 m, so chapter
   2's second keyword means something. Three explanations grow and turn to
   flight mechanics. Chapter 3's `h` column of `A` is no longer zero. `A`
   keeps a zero eigenvalue, printed as 3.6e-15, and its reason becomes a
   family of equilibria: with the controls fixed the aircraft rests at any
   altitude, at the airspeed of the same dynamic pressure. Chapter 4's tap
   set without the altitude becomes an approximation, 0.6% on the
   phugoid's period. The law was rejected for what it adds and where it
   leads. It adds domain weight and no framework feature. It leaves the
   model half realistic: the trim throttle falls with the altitude, since
   the thrust ignores the density. A thrust that follows the density mends
   that and moves the zero eigenvalue to −4.4e-4, so chapter 9's `A` turns
   from singular to badly conditioned. The law would also move every
   number of the nine chapters, the examples' pins, the companion's tables
   and the inspector's hosted models.

The user closed the chapter the same day, and the baseline moved to
`dc7f14be`, which also holds the selector family's code.

The chapter was reopened the same day. After the agent's review of chapter
3 the user asked for the same on chapter 2, and ruled that what it found
is applied. Its rulings from 8 on are the reopening's.

8. **"The commit" explains the report's `committed` column.** A converged
   report prints the residuals under `value` and again under `committed`,
   and the page explained the word in the verdict alone. The column holds
   the residuals read again on the committed simulation (`src/show.jl`),
   and the page says so.
9. **The last section says what the bound prevents.** The page ended on
   "has no stall" and left the reader to finish the thought. The same
   trim with the pitch bound at 1 rad converges in four iterations at
   0.413 rad. The page says "beyond 0.4 rad", since its output shows the
   hand's 0.44 and not the solver's figure.
10. **The opening announces the failed trim**, which is a fifth of the
    page, by rule 6.
11. **Two small wordings.** A `TrimProblem` "states" a condition with
    unknowns in it, where the page said it "is" one and the glossary's
    entry says it is not. The baseline's `set` takes its link, since rule
    19 is applied per page.
12. **Two points of the report are friction**, F51 and F52 of
    `../roadmap_api_audit.md`: the word "backend", and the `committed`
    column that repeats `value`.
13. **"The problem has as many residuals as decisions" stays.** The agent
    proposed "must have", taking the trim for a square root-find, and
    withdrew it on a test: a problem of three decisions and two residuals
    converges. The spec's §14.7 says that non-squareness degrades
    gracefully (D-069). The sentence is a remark on this problem, and it
    is true.

Checked and left: the thrust's tilt accounts for the 0.75% gap on `θ`, by
arithmetic; a failed trim leaves a built simulation built and an
initialized one at its state, by a run; and the title "A trim with no
solution" stands, since the problem has none inside its bounds.

The user closed the chapter again the same day, at `a18c4acc`. The
baseline stays at `dc7f14be` until chapter 3 closes, since a move would
fold chapter 3's open edits into it.

### Chapter 3, linearize, 2026-12-11

The user asked the agent to read the chapter critically before giving
their own notes. The agent's list covered them, and the user ruled that
all of it is applied. Every number of the prose was checked against the
built page, and none moved.

1. **`fly` names its splat `keywords`.** It was `deployment...`, and since
   the reopening chapter 1 binds `deployment` to a `Deployment`. The prose
   says that the function passes its keywords to `Simulation`.
   `fly_open_loop` in `examples/test/test_longitudinal.jl` keeps
   `deployment...`, as the test's other helpers keep `loop_deployment`.
2. **The page names the default method.** Chapter 1 says its deployment
   shows two defaults, a fourth-order Runge–Kutta method and one step per
   frame, and that chapter 3 changes both. The page wrote "the method"
   with none named. It now names `RK4` where `h_max` enters, linked, and
   links `BS3`, by rule 19.
3. **The framework divides a frame, not the method.** A fixed-step method
   proposes nothing and the framework takes the fewest equal steps under
   `h_max`. Under an adaptive method it asks before each step and divides
   what is left of the frame into equal steps no longer than the proposal
   (`src/stepper.jl`, `src/model.jl`). The page said that the method fits
   a whole number of equal steps into each frame, which the plot's first
   three frames contradict.
4. **The plot is read as it is drawn.** The steps start at 2 ms, are
   hundredths of a second in the first second and about a tenth in the
   second, and from 3 s each frame takes three, four or five. The page
   said hundredths while the oscillation lasts. The same flight started on
   the trim takes steps of 1 s from the start, so the short steps are the
   short period's and not the method's start. The user then found the
   corrected paragraph too long, and it was cut from seven sentences to
   five. The account by second and the count of steps to a frame went,
   since the plot shows both, and the dividing rule shrank to a clause
   that no longer says the equal steps are none longer than the method's
   proposal.
5. **One sentence names the root's path for the three selectors.** The
   selector family had put the clause on the `u` bullet alone, and its
   ruling 4 left the wording to this pass. Chapter 1 teaches the empty
   path, and the sentence keeps that ruling's wish to name it here.
6. **The page says why the outputs are the altitude and the airspeed.**
   The chapter reads `A` alone, and `B`, `C` and `D` serve chapters 4 and
   9, to which the page now points with their links. Rule 15 keeps a block
   free of what only a later chapter uses. The tap set stays whole all the
   same, since the package ships it under one name.
7. **The period's comparison states its result**, one part in a thousand.
   The 10 ms between samples does not explain a gap of 20 ms.
8. **Three small wordings.** "Part of `A`" replaces "Two entries of `A`",
   which introduced one entry and a column. "It runs the code" loses
   "once", since `linearize` makes a pass per eight directions and this
   tap set has seven. The `y` bullet says "each selected", as the others
   do. The finite-difference check still relies on the tap set's order
   matching the component's, with no remark.
9. **Two messages are friction, and no page edit.** The step error's
   "boundary 3 (t = 4.0)" was already F30 of `../roadmap_api_audit.md`,
   which takes the pass as a second source. The floor's refusal is F50.
10. **The page names ForwardDiff's `Dual` type.** "Numbers that carry
    their derivatives with them" left a reader who knows automatic
    differentiation to guess its kind, and rule 5 allows a familiar name
    once. The name also tells that reader what a component's code must
    accept. The page does not explain a dual number, and it says nothing
    on a component written for `Float64` alone, whose refusal it would
    not show. The sentence stands in chapter 3 and not in chapter 2, which
    first claims an exact Jacobian: the arc gives the feature to row 3,
    and chapter 3 demonstrates what chapter 2 only uses. One sentence
    points back, since `trim!` seeds its decisions the same way
    (`src/trim.jl`). The user first asked for "the `Dual` types", and
    the page says "numbers of ForwardDiff's `Dual` type", the user's
    second wording, since a number is not a type.
11. **A third-party package is linked at its first mention in a page's
    prose**, to its repository, as the Introduction links
    RedstoneInspector. Rule 19 of `../roadmap_tutorial.md` is amended in
    place. ForwardDiff needs the link most, since the reader never
    installs it, and the rule keeps ComponentArrays from standing unlinked
    beside it. Chapter 9 takes its two links, ControlSystemsBase and
    StaticArrays, in the same commit and ahead of its pass. CairoMakie is
    named in no prose. The addresses are the General registry's.

The user closed the chapter the same day, with chapters 1 and 2. The
baseline moved to `d1050b7d`, the last commit of the three chapters'
pages.

### Chapters 5 and 6, ahead of their review, 2026-12-29

The cascade's pitch-rate loop has positive gains, and its command is negated on
its way to the elevator, by the user's ruling. With negative gains its saturation
code had the wrong sign for the attitude loop. The flights are bit-identical.
The inspector's hosted cascade lags until its next pin bump, as R41 accepts.

### Chapter 4, ahead of its review, 2026-12-30

The pitch hold has positive gains, and `to_elevator` negates its command, as in
the cascade, by the user's ruling. The loop built by hand takes the elevator's
column with its sign changed. The page introduces `Fn`, and chapter 5 refers to
it. The hosted `pitch_hold_deployment` lags as the cascade does.

### Chapters 4 and 5, the critical reading, 2027-01-01

The session `chapter-4-opus` read both chapters at the user's request,
discussed them with the user and then with the session `chapter-4-fable`,
and handed over before any edit. Nothing under `docs/`, `examples/` or the
companions has changed. This subsection is the handover.

#### The rulings

The user answered "Yes" to the first four and to starting with the examples
package. Each replaces an earlier ruling, which its own record still states.

1. **The cascade's pitch-rate row is retuned**, `Kp`, `Ki` from 0.2, 0.4 to
   0.4, 1.2. The other rows stay. It replaces B2 of
   `../20261127_tutorial_rates/notes_tutorial_rates.md`. Chapter 5 and the
   companion say that each loop is several times slower than the one inside
   it, and with the old gains that is false. Rejected: dropping the claim
   and explaining the wobble, which moves no pin; attitude gains of 2.5,
   0.5, by the trap below; and 0.3, 0.8, whose slow mode is damped 0.35.
2. **Chapter 4 passes `Δt_base = 1//50` and declares no `sample_times`.** It
   amends R25, which kept `pitch_hold`'s `Absolute(1//50)`, and row 4 of the
   arc. Two entries of one period are the pattern R25 itself rejects. The
   refusal for a missing base tick moves from chapter 5 to chapter 4.
   `Absolute` then leaves the tutorial. The quick start still uses it, and
   the user guide takes an item on it.
3. **The inspector's hosted `pitch_hold_deployment` becomes the continuous
   loop**, `Deployment(build(pitch_hold()); h_max = 1//200)`. It is that
   repository's change, `scripts/fixtures.jl`, with a pin bump and a release.
4. **C6, C26 and C27 of
   `../20261130_tutorial_chapters/notes_tutorial_chapters.md` go**: the Padé
   check, the wording of the step's end, and `yf` in `cruise`.

The user asked for these three themselves, on chapter 4:

5. The pitch damper is the first loop, and chapter 5 preserves it "so the
   tutorial's sense of progression is not broken". The two sessions propose
   the pair, `q_ctl` inside and `θ_ctl` around it, and not the damper alone.
   Its closed `A` is singular, since the controller integrates `q` as `θ`
   does, and a held rate reference settles nowhere.
6. The closed loop assembled by hand moves to "The closed loop's modes" and
   comes from the general formulas of Stevens, Lewis and Johnson, §3.9. They
   are (3.9-2) to chain two systems and (3.9-7) to close the loop, on the
   book's pages 215 and 216. `probe7.jl` has both as functions. `chain` is
   the name, since `series` is Redstone's and `cascade` chapter 5's.
7. Where the gains are given, the page says that they usually come from
   chapter 3's linear model by a design technique, and points to
   ControlSystems.jl.

#### The plan the user was shown

It stood in the report the user said yes to, and the user raised nothing
against it. No item was ruled one by one.

Chapter 4:

- The page builds `Deployment(model; h_max = 1//200)`, shows the `inspect`
  call and the diagram right after the first `Group`, then
  `Simulation(deployment)`, as chapter 1 does.
- The margins use what `chain` returns, one cut per loop.
- In place of the Padé block, one model flown at base ticks of 20, 50 and
  100 ms. The figure stays the one comparison at 50 Hz. The gap grows with
  the period, a little faster than in proportion. The page does not lay it
  to the hold's delay alone, since the forward Euler integral term adds more.
- The chapter is not split. A second page would rebuild the trim, the group
  and the condition.
- The falling airspeed under a fixed throttle closes the chapter and leads
  to chapter 5's airspeed loop.

Chapter 5:

- It opens with the root diagram, hosted as `img/hero.png`, as a map. The
  call and the cascade's image go after the deployment's print.
- `Deployment(autopilot(solution); …)` with no `build`, which R43 left to
  this chapter.
- The text that introduces the inspector and the deployment as new goes.
- "Every gain is positive, so" has cause and effect reversed. The saturation
  paragraph runs hazard, code, keyword. Distinct seeds make the noises
  independent, and fixed seeds make the runs repeat.
- Chapter 4 says that a discrete component does not respond within an
  instant, and chapter 5 that one does, at a tick. One of them changes.

Small points, both chapters: `Fn{Float64}(-)` takes a clause on its type;
the slowest real eigenvalue reads better as a time constant of 19 s;
`get_output("to_elevator")` leaves out the name `y` before chapter 5 explains
it; and "boundary", for a group's faces, is another glossary term.

#### The figures

The linear ones are of continuous loops at the trim. The cascade's hold the
actuators' lags and the airspeed loop, and the pitch hold's neither.

| | 0.2, 0.4 | 0.4, 1.2 |
|---|---|---|
| cascade's crossovers, rate, attitude, altitude (rad/s) | 1.1, 1.1, 0.61 | 10.1, 1.5, 0.54 |
| damping of the cascade's slow mode, period 6.7 s, then 6.5 s | 0.19 | 0.45 |
| climb: altitude lost after a rise | 2.41 m | 0.08 m |
| climb: airspeed excursion, last time off by 1 m | 3.92 m/s, 24.33 s | 3.44 m/s, 25.77 s |
| largest late step of the elevator command | 0.0031 rad | 0.0063 rad |
| ticks the rate limiter clips, of 9001 | 0 | 5 |
| chapter 6: elevator's jump at the engage | 0.00063 rad | 0.00126 rad |
| pitch hold: short period's damping, bare, rate closed, both | 0.57, 0.78, 0.71 | 0.57, 0.91, 0.82 |
| pitch hold: crossovers and phase margins, rate, attitude | 1.07, 1.12 rad/s | 11.1 at 98°, 1.5 at 65° |
| pitch hold: step's overshoot | 26% | 16% |
| pitch hold: gap at 20, 50, 100 ms (rad) | 0.00033, 0.00083, 0.0017 | 0.00047, 0.0012, 0.0027 |

With both loops the step is still 1.2% of itself above the reference at 9 s,
and the airspeed is at 46.5 m/s. What was told the user, that the pitch angle
ends below its reference, is true of today's loop alone. The sentence is
written from the new figure.

The probes are `probes_chapters_4_5/`, kept as run: `probe.jl` for today's
step and the climb, `probe4.jl` for the crossovers, `probe5.jl` for the pitch
hold, `probe7.jl` for the formulas, `probe8.jl` and `probe9.jl` for the
climbs, the limiter, the periods and the trap. The last two need the copy
that `make_ex_param.sh` makes, outside the repository.

#### Not done, and not known

- Eighteen of the 358 examples' checks move under the retune, in chapters 5
  to 9. No one has read what the prose of chapters 5 to 9, the testsets'
  names and the companion's section 4 must then say. Chapter 6's opening
  quotes the engage's jump.
- The docs site was not built with any change.
- The chapters were not run as pages with the new `pitch_hold`.

#### The state, 2027-01-01

Steps 1 and 2 below are done, and chapter 4's page is written for the user to
read. The arc's rulings are R45 to R48 of `../roadmap_tutorial.md`.

- The examples package, its tests, the companion, the inventory and the numbers
  of chapters 5 to 9 landed as `c78ec824`. The testset has 370 checks.
  `mutants_chapters_4_5/` has seven faults on the new pins, all caught.
- `probes_chapters_4_5/figures.jl` recomputes, under the pitch-rate gains it is
  given, every figure that the testset's comments, the companion and the pages
  quote for chapters 5 to 9. Its two outputs are the old gains and the new. On
  the old ones it gave the figures as they were quoted, but for two that were
  stale before the retune, the drift at rest and the companion's times on the
  limit under the hold. `hold.jl` does the same for the pitch hold.
- Beside the pins, the retune changed three sentences of chapter 9, on the dip of
  the airspeed, the bend in the climb and the noise under each controller, and it
  opened a second standby gap. The cascade answers the step at the altitude loop's
  next tick, where its command leaves the standby tracker's by 0.18 rad for 20 ms.
  The testset pins it.
- Chapter 4's page shows the `inspect` call and no image. The hosted
  `pitch_hold_deployment` is still the loop of one PID, so the page takes the
  image and its link once the inspector's release with ruling 3 is out.
- In chapter 5 only the numbers, `cruise` and the sentence on chapter 4's base
  tick have changed. Its rewrite by the plan above is next, after the user has
  read chapter 4.
- The baseline stands at `5bdf20be`, the commit before the examples package's.

#### The next step

1. The examples package: the retune, `pitch_hold` as the pair, `yf` out of
   `cruise`, their docstrings and tests. With it, in the same commit or the
   next, the companion, `examples_inventory.md` and the numbers the retune
   moves in the pages, since each page states what its build prints. The
   examples' tests and the whole site's build are the checks. Chapter 4's
   page breaks with its function, so it is rewritten next.
2. The roadmap: the arc's rulings above appended, with R25, row 4 and row 5.
   R28 still rejects the `map` that `9eff5f36` gave the sensing's entries.
3. Chapter 4, then chapter 5, each shown to the user before it closes. The
   user reads each closely and runs every block. The baseline and the watcher
   are section 1's. Neither server runs now.
4. The friction list takes one item: a `RateLimiter` and a `FirstOrderLag`
   take their initial state as a parameter, a controller through a condition.

#### The traps

- **An attitude gain of 2.5.** The 50 m step then puts the attitude loop on
  its limit. In the standby cascade the altitude PID follows `v`, the
  measured pitch, while the code is nonzero. The same climb strays 2.82 m/s
  in chapter 5 and 1.47 in chapter 9, and one handover jumps 0.012 rad. Any
  gain that limits the attitude loop on that step does this.
- The rate loop closed on this plant has repeated eigenvalues at zero, so
  frequency responses go by a direct solve, never by an eigendecomposition.
- `v0.1.11` of the inspector redrew `hero.png` and `cascade.png` with
  `to_elevator`, so the remark above that they lag is out of date. Only
  `pitch_hold` lags.
