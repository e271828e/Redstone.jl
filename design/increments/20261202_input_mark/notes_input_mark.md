# Notes: the input mark

The record of the increment that adds `NoFeedthrough{V}`, a mark on an input
that no output stage reads. The item is the first bullet of
`../../pending.md`'s work order. The design is D-500 with §5.2, §5.3, §5.4
and §8.2. The analysis behind it and the rulings R1 to R10 are
`../roadmap_input_feedthrough.md`. The prototype is the implementation, so
no brief was written, and this file holds what the spec, the log and the
roadmap do not: the rulings of the readings round, the shape built, the
measurements, what the tests pin, the bookkeeping, what is out of scope and
the cold review's charter.

## 1. The state on 2026-12-02

- The two renames that precede the mark are landed, D-495 and the integral
  term's, so the stage is `y_feedthrough` and the controllers' state is
  `u_int`.
- The docs are landed, before the code. `508be433` holds the spec, D-500
  with its annotations, the companion `../../companions/feedthrough_table.md`
  and the five companions swept. `2377e1fa` holds R38 of
  `../roadmap_tutorial.md`. `f3bf90fd` corrects eight figures of
  `../../companions/longitudinal_aircraft.md`, section 3 below.
- The prototype is built, rebased and verified. Two high-tier agents built
  it in the scratch worktree `../Redstone.jl-worktrees/input_mark`, cut at
  `a1f8656a`. A third rebased it onto `508be433` in
  `../Redstone.jl-worktrees/input_mark_land` and ran the whole verification
  again there.
- Its patch is `input_mark_tip.patch` in this folder, taken against
  `508be433`. Section 4 gives its size. It carries the `code_map.md`
  entries and the tutorial's section of R10.
- The code is landed as `bde15d9b`, the patch applied with `git apply` on
  top of the record's commit `2f8ba635`. The gate on the real tree read
  11274 of 11274 in 13m08s, and the examples 337 of 337. Nothing is
  pushed.
- The reports are `prototype/report_1.md` and `prototype/report_2.md` for
  the build and `prototype/report_3.md` for the rebase. `probes/` holds the
  probe scripts, the mutants' driver and both runs' results, the pages'
  outputs and the tails of the gate and examples runs.

## 2. The readings round

The coordinator put the first report's readings to the user on 2026-12-02.

Ruled by the user:

- **R11. The descriptor's format moves to 3.0.** The prototype had 2.1,
  since the change adds one field, `no_feedthrough` on each input face of
  a primitive. A released page derives the feedthrough edges from the
  stage lists (§13.9). Given a 2.1 file it would accept it and draw edges
  into marked faces, so it could show a loop in a model that builds. That
  is D-483's test of a breaking change, a file the page accepts and
  misreads. At 3.0 the page refuses the file in words.
- **R12. The cycle message's last clause**, ruled twice. The final text:
  "If a member's `y_feedthrough` does not read its input on the loop, mark
  that input `NoFeedthrough` in `u_types`. If it reads that input only for
  an output off the loop, split or refactor that member (§5.4, §8.2)".
  The clause has one condition and two cases. An output on the loop that
  does not depend on the input on the loop is true where no output reads
  the input, and where another output does. The mark applies to the first
  alone. The user's first wording joined the two remedies by "Otherwise",
  which negates the shared condition and cannot tell the cases apart. The
  final text gives each sentence its own condition, stated as what the
  author checks in one function. The third case needs no words: a stage
  that reads the input for the output on the loop makes the loop real,
  which the message's sentence before covers.
- **R13. The refusal of an unseedable tap strips the mark** before it
  prints the `u_types` entry, since that message is about pinning.

Accepted as built. The coordinator recommended each, and the user agreed
to all of them:

- A mark on a component with no `y_feedthrough` is legal and has no
  effect. A refusal would hit a generic type whose stage depends on a
  type parameter, as the linear systems' does.
- A read of a marked face is a `BundleFieldError` with the new reason
  `:no_feedthrough`, at the probe and at run time. It is the bundle law's
  own error, so it needs no new kind (§5.2).
- `y_feedthrough`'s bundle has no `u` when every face of a named contract
  is marked, as for a marked bare contract. The bundle law's fields are
  absent, never empty.
- The marks are read off the declaration by a helper, `withheld_faces`.
  They do not depend on the activation's scalar, so `Decls` gains no
  field.
- Each controller family has a `direct_parameters` function for its
  `y_feedthrough`. The form that took the roster as an argument allocated
  832 to 2208 B per sweep, measured, and this one reads 0 B.
- The mark is legal on both tiers, outermost over `Pinned` (R8).
- `selection()` and `mode_selection()` lose their `solution` argument,
  their two delays and the faces `δe_prev` and `δt_prev`.
- `show` gains nothing. Its `feedthrough:` line loses the edge.

Ruled by the user later the same day, on the tutorial's section for R10:

- **R14. The section "The tracking wires" shows the mark in a code block**,
  a PID's `u_types` printed, and does not ask the reader to take it on
  faith.
- **R15. The section's last paragraph stays**, worded so that the framework
  enforces the commitment a mark makes and does not trust it.
- **R16. `roadmap_tutorial.md` takes the amendments** of the roadmap's
  section 8 as its R38: R5's clause, R33's sentence and row 6 of the arc.

## 3. What the verification measured

All figures are on the rebased tree at `508be433`, after every ruling.
The figures at the cut are in `prototype/report_2.md`.

- **The gate:** 11274 of 11274. The cut read 11257, and the 17 more are
  master's own new tests. The `Dual` sweep covers 149, skips 63 and
  refuses 115, as at the cut. The run took 18m43s on a machine that other
  sessions were loading, against 12m51s at the cut.
- **The examples:** 337 of 337.
- **The mutants:** 23 run, each alone on its routed runner, and all 23
  killed, with the failure counts of the cut. Section 5 lists them.
- **The docs builds:** the pages build of `engage` and `tracker` passes,
  and every output equals the cut's, the new block of R10 and master's
  D-497 status line apart. So every number in both pages holds. The
  whole-site build passes too, with no warning but the deployment's skip,
  so the four controllers' links to `NoFeedthrough` resolve.
- **The docstring roster:** 201 entries and 221 docstrings, against the
  base's 200 and 220, with every check empty.
- **The roadmap's probes**, each answered at the cut and pinned by tests
  that pass on the rebased tree:
  - The standby loop with no delay builds for all four controllers under
    `(Float64, LinearizeDual)`. A wrapper that strips a PID's marks
    brings the refusal back.
  - A read of a marked face on a branch the probe does not run surfaces
    as a `StepError` carrying a `BundleFieldError` with the reason
    `:no_feedthrough`.
  - The narrowed stage steps at 0 B.
  - Four places read a raw `u_types` entry: the tier's classification,
    the descriptor's faces, the new `withheld_faces`, and the refusal of
    an unseedable tap, which R13 covers. The rebase swept again and found
    the same four.
- **The companion's unpinned figures.** `longitudinal_aircraft.md`,
  section 4, quotes twenty figures of the handovers that no test pins.
  `probes/p_companion.jl` reproduces all twenty on the tree with the
  delays, which validates its methods, and reads eight of them moved on
  the rebased tree. They are the standby cascade's gaps and the jumps of
  a handover into the cascade, which is where the delays' removal changes
  what the tracking reads. `f3bf90fd` corrects the eight. The examples'
  bounds on the gaps still hold.
- **A side effect to know.** One probe at the cut ran the README's
  `Pkg.add(url = …)` block in the worktree's test environment. Pkg
  fetched the public repository into the depot and failed before it wrote
  anything.

## 4. The shape built

The patch touches 24 files, with 698 lines added and 378 removed against
`508be433`.

- **`src/leaves.jl`.** `NoFeedthrough{P}` beside `Pinned`. `_withholds`
  tests for the mark at the top of an entry and `_unmarked` strips it
  there. `_holds_marker` finds either marker below the top.
  `retype_entry` reads through the mark.
- **`src/declare.jl`.** The docstring of `NoFeedthrough` and a paragraph
  in `u_types`'. `contract_at` strips the mark on both tiers.
  `withheld_faces` lists the marked faces off the declaration as written,
  and `feedthrough_faces` is the declared faces less those. `bundle_names`
  gives `y_feedthrough` a `u` only if some face is received.
  `bundle_read_reason` is shared by the probe and the runtime catch site.
  `invoke_probed` gains the arm for a `FieldError` against the type of the
  bundle's `u`.
- **`src/model.jl`.** `_species` gains the same two arms at run time,
  matched by names.
- **`src/assembly.jl`.** `classify_tier` refuses a mark in `y_types` as
  `:mark_on_port`, strips the top mark, and refuses either marker below
  the top as `:nested_marker`.
- **`src/build.jl`.** `_outputs` loops over `feedthrough_faces`.
  `probe_stage2` hands `y_feedthrough` the received faces, and the stage-2
  entry of `compile` gathers them alone. Kahn's sort and the cycle
  decomposition are unchanged.
- **`src/show.jl`.** `_feedthrough(structure, outputs)` loops over
  `feedthrough_faces` and no longer takes the activation's `Decls`.
- **`src/descriptor.jl` and `src/descriptor.json`.** Each primitive input
  face carries `no_feedthrough`, and the format is 3.0 (R11).
- **`src/diagnostics.jl`.** `BundleFieldError`'s reason `:no_feedthrough`,
  `IllegalPortType`'s `:mark_on_port` and its `:nested_marker` over both
  markers, and the cycle message of R12.
- **`src/linearize.jl`.** `_seeded_tap` names the pinning entry through
  `_unmarked` (R13).
- **`src/library.jl`.** The marks of the roadmap's section 7, all of them
  (R9). `axis_ports` marks `saturation`, `engaged` and `v`. The PIDs mark
  a scheduled `Ki` and `Tt`. The trackers mark `z` and a scheduled `K_int`
  and `Tt`. Each family has `direct_parameters` beside `parameters`. The
  four docstrings and two `# Design:` comments are rewritten.
- **The examples.** `selection()` and `mode_selection()` without their
  delays, and the models' tracking wires straight from the switches.
- **The pages.** `engage.md` loses its two sections on the loop and gains
  "The tracking wires" (R10, R14, R15). Its block prints the marks as
  `Redstone.NoFeedthrough{…}`, since the module exports nothing, and the
  prose quotes no spelled type. `tracker.md` loses its two delays.
  The README's quick start prints the new cycle message.
- **`docs/src/api.md` and `test/imports.jl`** take the new names.

## 5. What the tests pin

Each line is a mutant, the runner that kills it, and so the pin it shows.
`probes/mutants/driver.jl` holds them as run at the cut, and
`driver_rebased.jl` as run on the rebased tree, with each run's results
beside it.

| Mutant | Runner |
|---|---|
| M01 `_outputs` iterates every declared face | build |
| M02 `bundle_names` gives `y_feedthrough` the full `u` | build |
| M03 `compile` gathers the full `u` group | build |
| M04 `invoke_probed` loses the face arm | build |
| M05 `invoke_probed` classifies with `classify_bundle_field` | build |
| M06 `_species` loses its withheld-face arm | build |
| M07 `classify_tier` loses the `y_types` arm | build |
| M08 `_holds_marker` no longer finds `NoFeedthrough` | build |
| M09 `probe_stage2` hands `y_feedthrough` every face | build |
| M10 `show`'s feedthrough line iterates every declared face | build |
| M11 `retype_entry` loses its `NoFeedthrough` method | build |
| M12 `_species`' first arm classifies with `classify_bundle_field` | build |
| M13 the descriptor writes `no_feedthrough` false | descriptor |
| M14 the descriptor reads a marked face's type unstripped | descriptor |
| M15 the cycle message drops the mark | diagnostics |
| M16 `axis_ports` drops the mark on `v` | library |
| M17 `axis_ports` drops the marks on `saturation` and `engaged` | library |
| M18 the PID drops its integral parameters' marks | library |
| M19 the trackers drop the mark on `z` | library |
| M20 the trackers drop their integral parameters' marks | library |
| M21 the PIDs fetch the direct roster through an argument | library |
| M22 `contract_at` keeps the mark on the discrete tier | library |
| M23 the unseedable refusal names the entry with its mark | linearize |

The pins behind them:

- **`test/test_build.jl`, `build_input_mark()`.** A loop through a marked
  face builds and its unmarked twin is refused, with the feedthrough line,
  the cycle's wires and the message. The bundles' names, `withheld_faces`
  and `feedthrough_faces`. A run against the closed form
  `x = 4(e^{t/2} − 1)` at `atol = 1e-8`, which shows the update reads this
  instant's value. The probe's and the runtime's reasons, for a face read
  and for a bare marked contract read whole. The misplaced marks.
- **`test/test_library.jl`.** The cured refusals build under
  `(Float64, LinearizeDual)`: the clamp loop and the standby siblings on
  both tiers, a scheduled `Ki`, the trackers' `v` and the tracker cascade.
  The refusals that stay: a scheduled `Kp`, each tracker's `z_ref`, and a
  PID with its marks stripped. The `u_types` equalities. The sweeps at
  0 B.
- **`test/test_diagnostics.jl`.** The three messages' texts.
- **`test/test_descriptor.jl`.** Format 3.0 and the `no_feedthrough`
  values.
- **`test/test_linearize.jl`.** The pinning entry printed without its
  mark.
- **`examples/test/test_longitudinal.jl`.** Chapters 6 and 9 hold the
  direct tracking wires and no feedthrough edge into a controller's `v`.

**Two weak pins.** M19 and M20, with the part of M18 on `Tt`, die only on
the `u_types` equalities. No test builds a loop through the trackers' `z`
or through a scheduled `K_int` or `Tt`. The cold review weighs a build
test for each.

## 6. Two findings

**The throttle's jump at the hand-back.** The examples' pin at 120.2 s
moved from 7.07e-3 to 8.155e-3 when the command delays went. It is not a
fault in the patch. The airspeed controller's step on its fresh sample is
−8.199e-3 in both models, and it is the bulk of the jump. With the delay,
the controller had followed a command one base tick old, from before the
tracker's own step of −1.112e-3 at the last air-data sample. That stale
target lay on the far side of the tracker's step, and cancelled 1.1e-3 of
the jump by chance. Without the delay the cascade follows the command in
force, and the jump is its own reaction to the new sample, which tracking
cannot remove. `probes/p04_handback.jl` flies both models and reproduces
both figures.

**The third loop shape.** No tree shows it. The sweep read 24 refusals in
the tests, and each is a real loop or the mark's case. Two latent
candidates exist, wired into no loop. One is the fixture `GearReader`.
The other is the library's four controllers: `u` reads `u_min` and `u_max`
through its clamp, and `u_raw` reads neither. With a limit given as a
port, a wire from `u_raw` through a neighbor into that limit would be the
third shape, which neither the mark nor `y_state` cures. D-500's Rationale
and the roadmap's section 5 record it.

Three fixtures have the library's shape, an input the output stage does
not read, and none needs a mark: `Motor` and `ThrowingFeedthrough` are fed
from the root, and `DerivativeFed` is the deliberate unmarked case of the
cycle tests, whose comment predates the mark.

## 7. The bookkeeping

- `design/code_map.md` takes the entries of the nine source files the
  patch touches, each citing D-500. The entry of `src/linearize.jl` gains
  R13's sentence.
- The inventory rows and the companions landed with the docs, in
  `508be433`.
- The `pending.md` bullet retires with the push. A bullet for the
  inspector takes its place in the list, since its page must skip a face
  with `no_feedthrough` when it derives the edges, and take format 3.0.
- §13.8 calls the last exits "a narrowed contract or a split", and the
  message of R12 says "split or refactor". Both name the same two
  remedies, and neither text changes.

## 8. Out of scope

- **R4's question**, the stored `saturated` code of the discrete
  controllers. The user rules it once the mark has landed. The companions
  say only what is true now: the stored code closes no cycle, a consumer
  that marks `saturation` would close none with a fresh code either, and a
  memoryless consumer that feeds the inner reference still would.
- **The inspector's change**, which is its own repo's work after the
  core's push.
- **The controllers' latent third shape** of section 6.
- **`library_inventory.md`'s paragraph on `DiscreteIntegrator`**, which
  says that reading the reset flag in an output stage makes every input a
  feedthrough edge. A mark on the integrand would narrow that. No one has
  asked for it.
- **The tutorial's closing**, the next bullet of the work order.

## 9. The cold review's charter

One independent high-tier agent reviews the whole increment at its code
commit, with an open mind, and "empty is acceptable". Its probes stay
outside the tree. It runs the gate on the Julia floor `Project.toml`
declares, and reverts each fix alone on a scratch copy to show a test goes
red. Beyond what it finds by itself, it weighs:

- The two weak pins of section 5, and whether each earns a build test.
- A wrong mark on a branch the probe does not run, on both tiers and
  inside an event round, since D-499 changed when the cursor names a
  component.
- The marks of the library against each controller's law, face by face: a
  face marked that an output reads, and a face unmarked that none reads.
- The page's section "The tracking wires" against the built model, and
  against the rules for the pages in `../roadmap_tutorial.md`.
- The descriptor at 3.0 against its schema, for a marked bare contract and
  for a root input.
- The landed docs against the code: §5.2 to §5.4, §8.2, §13.2, §13.8,
  §13.9, Appendix C and D-500.

## 10. What is left

- The cold review of `bde15d9b` by section 9's charter, the fixes as one
  commit, and the delta check.
- The user's diff-verification of the arc, and the push. The arc is
  `508be433`, `2377e1fa`, `f3bf90fd`, `2f8ba635`, `bde15d9b` and the
  commits that follow.
- The `pending.md` bullet's retirement and the inspector's bullet, of
  section 7.
- The scratch to clear after the push, by explicit path:
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/input_mark` and
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/input_mark_land`, both
  worktrees with no branch of their own, and beside them
  `input_mark_notes.md`, `input_mark_report_1.md`,
  `input_mark_report_2.md`, `input_mark_probes/`,
  `input_mark_land_notes.md` and `input_mark_land_probes/`. The second
  worktree holds the patch uncommitted on `508be433`, which the code
  commit now carries. `input_mark_land_probes/` holds five scratch trees
  among its files, `mutA/`, `mutB/`, `base508/`, `fresh508/` and
  `freshf3b/`. What the record rests on is already in this folder.

## 11. The handover

The session `input-mark`, the second coordinator, landed the docs, ran the
rebase, wrote this record and landed the code. It stops at about 370k
tokens of context, between the code commit and the cold review, so that no
agent is resumed across the handover. The session `input-mark-handover`
takes over. It reads this file, the roadmap, the bullet and the rules, and
never the old transcript.

- Every ruling is in the roadmap's section 11, R1 to R10, in section 2
  here, R11 to R16 and the readings accepted as built, or in D-500. None
  lives in the transcript alone.
- No agent of this increment is running, and none can be resumed by the
  successor. The reviewer is a fresh high-tier agent that the successor
  launches, so that the same session resumes it for the delta check.
- **Two other increments queue behind this one's code commit**, and both
  touch its files. The successor lists the peers first.
  - The session `redstone-jl-98` lands the `probe_value` increment's code
    next: `src/declare.jl`, `src/build.jl`, `src/diagnostics.jl`, six test
    files, `design/code_map.md` and its `pending.md` bullet. Its log entry
    is D-501.
  - The session `fixes-handover` then lands the cursor item's follow-up,
    with D-502, which supersedes D-499 and clears the cursor as each
    dispatch returns. It changes `compile` in `src/build.jl` and three
    lines of `_species` in `src/model.jl`, where this increment's two
    runtime arms live, and turns the cursor's function field into an enum.
    It rebases over this increment and checks the arms against
    `LateMarkedReader`.
- So the review reads `bde15d9b`, and its probes run against the tip it
  finds. If D-502 has landed, the charter's second item reads D-502 for
  D-499, and the reviewer looks at the two `_species` arms on the tip as
  well. A fix lands on the tip, after a message to both sessions, with
  explicit paths.
- The rebase's two looseness notes on the tutorial's section stand as
  ruled: the switch passes the cascade's command while the autopilot is
  engaged, which the text says, and the airspeed PID's update reads the
  selected command at its own 10 Hz ticks, which "in the same way" leaves
  unsaid.

## 12. The successor's log

The session `input-mark-handover` took over at `e2302de4` on 2026-12-02.
The user delegated the pipeline from the reviewer's launch on, so this
section takes the coordinator's own rulings, C1 onward, each with its
reason, for the user to review.

**The base.** Both queued increments landed before the review started:
`0c21ac35` for `probe_value` (D-501), then `8056fec4` and `be9acc18` for
D-502, then `8ae278ee`, the report of the cursor's investigation. The
rebase of `0c21ac35` over this increment kept both sides of two conflicts,
in `src/declare.jl` below `bundle_read_reason` and in `design/code_map.md`.
After `0c21ac35` the gate read 11345 of 11345 and the examples 337 of 337,
by its session's report.

**The review.** One high-tier agent, launched on 2026-12-03 at the tip
`8ae278ee`. Its scratch joins section 10's list to clear:
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/input_mark_review`, a
worktree with no branch, and beside it `input_mark_review_probes/` and
`input_mark_review_notes.md`.

- **C1. The review's worktree is cut at the tip, not at `bde15d9b`.** The
  reviewer reads `bde15d9b` as the diff under review, and its gate, probes
  and mutants run on `8ae278ee`. Section 11 asks for probes against the tip
  found, a fix lands on the tip, and the two later increments rewrote code
  beside this one's.
- **C2. The reviewer does not rerun all 23 mutants.** It reruns those whose
  sites the three later commits moved or rewrote, M03, M06 and M12 at
  least, samples the rest, and writes the mutants it finds missing. All 23
  died at `508be433`, and a mutant whose site and runner did not change
  would show nothing new for a routed runner's cost.
- The charter's second item reads D-502 for D-499, as section 11 foresaw,
  and the reviewer checks the two `_species` arms on the tip.

**The review's verdict.** No defect in the behavior. The gate read 11355
of 11355 on Julia 1.13.3 at `8ae278ee`, in 16m07s, and the examples 337 of
337. The report is `review/report_review.md`, and `probes/review/` holds
the probes `p01` to `p07`, the mutants' driver with its results, and the
tails of both runs. M03, M06 and M12 died again on the tip. Of the
reviewer's seven mutants, N13a died, N04 is equivalent, and N01, N02, N03,
N07 and N13b survived, which F1 to F3 below answer. All six items of the
charter hold, apart from the findings.

The coordinator's rulings on the findings:

- **C3. F1 to F4, the missing tests, are accepted.**
  - F1 is a build sweep over each marked face of the four controllers,
    with the integral parameters scheduled. It is the build test the two
    weak pins of section 5 lacked. It must kill N13b, a
    `DiscreteLQRTracker` that fetches the whole roster in `y_feedthrough`,
    which a user would meet as a refusal of any scheduled `K_int` or `Tt`.
  - F2 pins the refusal of a doubled mark, `NoFeedthrough{NoFeedthrough{P}}`.
  - F3 pins three guards that keep the reason `:no_feedthrough` off a read
    that no mark explains.
  - F4 pins a wrong mark past the probe in two more places, inside an
    event round and on the discrete tier, each with the cursor's frame,
    since D-502 changed when the cursor names a component. The reads under
    `Dual` stay unpinned: they go through the same two arms, which M06 and
    M12 kill, and the reviewer's `p02` and `p03` show them classified.
- **C4. F5 is accepted: the schema splits `PrimitiveFace`** into an input
  face that requires `no_feedthrough` and an output face that does not
  admit it. §13.9 already says so, and the schema calls itself strict
  about the writer's output, so this conforms the code to the spec. The
  writer's output does not change, so the format stays 3.0. The inspector
  has not taken 3.0 yet, which makes this the cheapest time.
- **C5. F6 and F7 are accepted.** `engage.md` regains its glossary link to
  the algebraic loop, by rule 19 of the pages. `code_map.md` and the
  comment over `withheld_faces` stop calling it the mark's one reader.
- **C6. F8 is declined.** Under `:not_a_type` the diagnostic prints the
  value under the mark, so `NoFeedthrough{3}` reads "declares 3, which is
  no type". The reviewer asked for the entry as written, as the other two
  reasons print it. But `NoFeedthrough{3}` is a type in Julia, and `3` is
  the thing that is none. The message's remedy, "a value such as `1.0` is
  written as its type", fits the stripped value. The field's comment in
  `IllegalPortType` says "the value itself under `:not_a_type`". The user
  may overturn this: it is one word in `classify_tier`.
- **C7. N04 is an acceptable survivor.** The bundle is gathered by its
  field names alone, so the input group's address that `compile` stores
  for a bundle with no `u` goes unread.
- **C8. The fixer is a fresh high-tier agent in a scratch worktree**,
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/input_mark_fix`, cut at
  `42165be4`, with `input_mark_fix_probes/` and `input_mark_fix_notes.md`
  beside it, which join the scratch to clear. It commits nothing. It runs
  the routed runners and shows each new test red under its mutant. The
  coordinator applies its patch on the tip, since three sessions land
  commits on the real tree tonight, and the reviewer runs the gate on the
  landed commit at the delta check.

Left for the user, with no action taken:

- A bare `NoFeedthrough`, written with no parameter, is refused as
  `AbstractAtRoot` or `WireTypeMismatch`, never in the mark's own words.
  A bare `Pinned` behaves the same way and did before this increment. A
  refusal in words would cover both markers.
- A stage that tests `haskey(u, :v)` on a marked face takes the branch for
  an absent field, and nothing throws. The guarantee of D-500 is about a
  read, and this is no read. The reviewer judged it the author's own
  defensive code.
- The reviewer did not run the docs builds, the allocation sweeps or the
  record's other 20 mutants on the tip, by C2. The gate covers the 0 B
  tests, and the fixer runs the page's build for F6.

**The fix.** `7d3dbbf0`, "Fix the input mark's review findings", on the
tip `98154159`. A fresh high-tier agent built it in its scratch worktree
and committed nothing. The coordinator applied its patch to the real tree,
rewrapped one line of `code_map.md`, ran the routed runners there and
committed the seven paths. On the real tree `build` read 508 of 508,
`descriptor` 932 of 932, `diagnostics` 1139 of 1139 and `library` 3712 of
3712. The whole-site docs build passed in the fixer's worktree, and the
page's link resolves to the glossary's entry.

What the fix pins, each with the mutant that turns it red, run alone on its
routed runner:

| Finding | Pin | Mutant | Runner |
|---|---|---|---|
| F1 | a loop from a controller's own `u` into each of its marked faces builds under `(Float64, LinearizeDual)`, and with the marks stripped is refused with the loop's two wires, for 22 faces of the four controllers | N13b, M18's `Tt` half, M19, M20 | library |
| F2 | `NoFeedthrough{NoFeedthrough{Float64}}` is `IllegalPortType` `:nested_marker` | N07 | build |
| F3 | a read of `u` where no input is declared is `:undeclared` | N01 | build |
| F3 | a read off the author's own tuple, on the probed path, is `UserCodeFraming` | N03 | build |
| F3 | the same read past the probe is a `StepError` carrying the `FieldError` | N02 | build |
| F4 | a marked face read past the probe, on the discrete tier and in the sweep after a handler, is a `StepError` carrying `BundleFieldError` `:no_feedthrough`, with the cursor frames `("", :y_feedthrough, :round, 1)` and `("", :y_feedthrough, :round, 2)` | M06 | build |
| F5 | the schema refuses an input face without `no_feedthrough` and an output face with it | the schema reverted | descriptor |

So the two weak pins of section 5 are closed: M19, M20 and the `Tt` half
of M18 now die by behavior, not on the `u_types` equalities alone.

The fixer's choices, which the coordinator accepted:

- **C9. F1 reuses the tests' wrapper `MarksStripped`**, widened to the
  trackers, and adds no wrapper that strips one mark. In the helper
  `face_loop` only the looped face is on the loop, and every other face is
  a root input. So a build with every mark stripped is refused exactly
  when that face carries an edge. The faces are listed by hand, since a
  mutant that drops a mark would also drop the face from `withheld_faces`.
- **C10. The schema keeps the name `PrimitiveFace` for the output face**
  and adds `PrimitiveInputFace`. The inspector's frontend generates its
  types from the schema's definition names, and its code uses
  `PrimitiveFace`, so its sync to 3.0 changes less. The inspector's bullet
  of section 7 gains this: its `descriptor_design.md` names
  `PrimitiveFace`, and the page must learn `PrimitiveInputFace`.

**One incident.** The fixer ran `git stash` in its worktree to probe the
clean tip. Every worktree of a repository shares one stash list, so the
entry showed on the real tree, where other sessions work, and for some
minutes the fixes lived in it alone. The coordinator had it popped and
warned the peers. The pop was clean, and every runner count above was
taken after it. A prompt for an agent in a scratch worktree should forbid
the stash and name the scratch copy as the way to a clean tip.

**What is left**, which replaces section 10's list:

- The reviewer's delta check of `7d3dbbf0`, with the gate and the
  examples on it. The reviewer is resumed, and its verdict enters this
  section.
- The user's review of the rulings C1 to C10, C6 above all, and of the
  three items left for the user.
- The user's diff-verification of the arc and the push. The arc is
  `508be433`, `2377e1fa`, `f3bf90fd`, `2f8ba635`, `bde15d9b`, `e2302de4`,
  `841c68d8`, `3b49047d`, `7d3dbbf0` and this record's commits. Other
  sessions' commits sit between them on `master`.
- The `pending.md` bullet's retirement and the inspector's bullet, with
  the push.
- The scratch to clear after the push: section 10's paths, and
  `input_mark_review`, `input_mark_fix`, their `_probes/` folders and
  their `_notes.md` files, all under
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/`.

**The delta check.** The reviewer, resumed with its context intact, found
`7d3dbbf0` clean: it honors F1 to F7 and holds nothing else. On Julia
1.13.3 at `7d3dbbf0` the gate read 11528 of 11528 in 12m03s, and the
examples 337 of 337. The count is above the review's 11355 by this fix's
tests and by the other increments' that landed between. The report is
`review/report_delta.md`, the two runs' tails are in `probes/review/`, and
`probes/fix/` holds the fixer's mutant driver with its results.

- The reviewer judged both of the fixer's choices sound, C9 and C10.
- It reran no mutant on the fix. Its verdicts on the kills rest on the
  fixer's logs, where it read each failing line, and on its own probes
  `p06` and `p07`. The coordinator accepted that: each kill fails at the
  new test's own line, and the fixer ran each mutant alone on its routed
  runner.

The increment is clean to push from the reviewer's side. The pipeline now
stops for the user: the review of C1 to C10 and of the three items left
open, the diff-verification of the arc, and the push. Of "what is left"
above, the first item is done.

**The user's review**, on 2026-12-03. The user ratified every ruling, C1
to C10, C6's decline of F8 among them. The user also accepted that the
reviewer did not rerun the docs builds, the allocation sweeps or the
record's other 20 mutants on the tip. The other two items left for the
user, the bare marker and the `haskey` test, are under discussion.
The user then ruled both, to be done after the push:

- **The bare marker is fixed**, as a loose local fix of its own and not as
  part of this increment, since a bare `Pinned` predates it. A marker
  written with no parameter, or with an open one such as
  `NoFeedthrough{<:Real}`, is today read as an abstract entry and refused
  as `AbstractAtRoot` or `WireTypeMismatch`, whose advice points away from
  the slip. `classify_tier` gains an arm that refuses it as
  `IllegalPortType` with a reason of its own, for both markers, with the
  reason in Appendix C.
- **D-500's Rationale gains one sentence** among its limits: the guarantee
  covers a read, so a stage that tests for a marked face's presence, with
  `haskey` or `get`, takes the absent branch and nothing throws. No code
  changes, since the mark stays truthful and the bundle law has the same
  gap for every field it omits.

**The push.** The user pushed `master` on 2026-12-03, with `origin` at
`30f8c25a`. The push carried the whole arc, and other sessions' commits
with it. After it:

- The `pending.md` bullet is retired, and the inspector's bullet stands at
  the head of the work order, as section 7 asked. It names the format,
  the face to skip and `PrimitiveInputFace`.
- D-500 has its annotation on a test for a face's presence. The log's
  first standing rule asks for an annotation, not a sentence added to the
  Rationale.
- The marker fix is built in the scratch worktree
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/open_marker`, with
  `open_marker_probes/` beside it, as its own loose fix with the reason
  `:marker_without_type`. It lands as its own commit, and its scratch goes
  then.
- The increment's scratch of section 10 and of this section is cleared.

**The marker fix**, `c7c8ae28`, a loose fix outside the increment. A
marker written without its type, `Pinned` or `NoFeedthrough` alone,
`NoFeedthrough{<:Real}` or `NoFeedthrough{Pinned}`, is `IllegalPortType`
with the reason `:marker_without_type`. The reason avoids "bare", which
names an unnamed contract here. `classify_tier` tests the entry under its
top mark with `_marker_without_type` of `leaves.jl`. §8.2 states the
refusal in one unbolded sentence and Appendix C lists the reason, with no
log entry, as for `:not_a_type`. The gate read 11573 of 11573 on Julia
1.13.3 with the patch on `30f8c25a`, and the examples 337 of 337. No
mutant was run: the test's four cases each reach a different clause, by
reading. A marker without its type inside another type's parameter, as in
`Pinned{NoFeedthrough}`, is left out. Its scratch is cleared with the
rest, so no scratch of this unit is left.

**The inspector's bullet retired.** The inspector took format 3.0 at its
`838c796` on 2026-12-04, with the core pinned at `956242b`: its
feedthrough edges skip a face marked `no_feedthrough` and equal
`_feedthrough` on every model its fixture script builds, and its detail
pane shows the mark. Its v0.1.5 released it the same day, so the hosted
page and the installed bundle read 3.0. The record is
`RedstoneInspector.jl/design/increments/20261204_pin_956242b/notes_pin_956242b.md`.
The work order's bullet "The inspector takes the descriptor's format 3.0"
is retired.
