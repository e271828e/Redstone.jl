# Notes: the input mark

The increment that adds `NoFeedthrough{V}`, a mark on an input that no
output stage reads. The item is the first bullet of `../../pending.md`'s
work order. The design, the analysis behind it and the rulings R1 to R10
are `../roadmap_input_feedthrough.md`. This file holds the rulings of the
readings round with their reasons, the state of the prototype, and what
the increment still owes. When the prototype settles it becomes the
increment's record.

## 1. The state on 2026-12-02

- The two renames that precede the mark are landed, D-495 and the
  integral term's, so the stage is `y_feedthrough` and the controllers'
  state is `u_int`.
- The prototype is built and verified, and it is the implementation. Two
  high-tier agents built it in the scratch worktree
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/input_mark`, cut at
  `a1f8656a`, with its changes uncommitted. The first stopped at its
  context limit with the scope built. The second finished the
  verification and applied the rulings of section 2.
- Its patch is `input_mark_tip.patch` in this folder, taken against
  `a1f8656a`: 24 files, 652 lines added and 373 removed. It carries the
  `code_map.md` entries.
- **The patch no longer applies as it stands.** Master moved past
  `a1f8656a` while the prototype ran, to `56eabf62` and beyond, and
  another session holds uncommitted work in `src/build.jl`,
  `src/model.jl` and `src/show.jl`, which the patch touches. `git apply
  --check` fails first on `design/code_map.md`. The landing rebases it,
  and reruns the gate on the result.
- The two agents' reports are `prototype/report_1.md` and
  `prototype/report_2.md`, and their notes `prototype/agents_notes.md`.
  `probes/` holds their probe scripts, the mutants' driver and results,
  the pages' outputs and the tails of the last gate and examples runs.
  The scratch beside the worktree still holds the full logs, in
  `input_mark_probes/`.
- Both agents have reported, and none is running. They answered the
  session `input-mark`, which closes here at its context limit. Section 6
  is its handover.
- Nothing of the increment's code or docs is in the real tree.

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

## 3. What the verification measured

All figures are on the final worktree, after every ruling.

- **The gate:** 11257 of 11257, in 12m51s. The `Dual` sweep covers 149,
  skips 63, its pinned count unchanged, and refuses 115.
- **The examples:** 337 of 337.
- **The mutants:** 23 run, each alone on its routed runner, and all 23
  killed. `probes/mutants/results.tsv` lists them. One survived at first,
  the runtime reason for a bare marked contract read whole, and a fixture
  was added that kills it.
- **Two weak pins, accepted by the agent and not yet by the user.** The
  mutants that drop the trackers' mark on `z`, or on a scheduled `K_int`
  or `Tt`, die only on the `u_types` equalities. No test builds a loop
  through those faces. The cold review should weigh a build test.
- **The roadmap's probes**, each answered:
  - The standby loop with no delay builds for all four controllers under
    `(Float64, LinearizeDual)`. A wrapper that strips a PID's marks
    brings the refusal back.
  - A read of a marked face on a branch the probe does not run surfaces
    as a `StepError` carrying a `BundleFieldError` with the reason
    `:no_feedthrough`.
  - The narrowed stage steps at 0 B.
  - Four places read a raw `u_types` entry: the tier's classification,
    the descriptor's faces, the new `withheld_faces`, and the refusal of
    an unseedable tap, which R13 covers.
- **The docs build** of the engage and tracker pages passes. Every number
  in `engage.md` holds. Two in `tracker.md` moved and are corrected, the
  elevator's jumps from 0.0025 and 0.0028 rad to 0.0026 and 0.0027.
  `longitudinal_aircraft.md` quotes the old pair and owes the same. The
  whole-site build, which alone checks the docstrings' links, was not
  run.
- **A side effect to know.** One probe ran the README's `Pkg.add(url = …)`
  block in the worktree's test environment. Pkg fetched the public
  repository into the depot and failed before it wrote anything. The
  worktree's `Manifest.toml` is identical to the real tree's.

## 4. Two findings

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
third shape, which neither the mark nor `y_state` cures. This is the first
candidate found in `src/`, and it belongs beside the roadmap's section 5.

Three fixtures have the library's shape, an input the output stage does
not read, and none needs a mark: `Motor` and `ThrowingFeedthrough` are fed
from the root, and `DerivativeFed` is the deliberate unmarked case of the
cycle tests, whose comment predates the mark.

## 5. What is open

- **The rebase of the patch**, section 1.
- **The docs commit**, which lands before the code. The roadmap's section
  10 lists it. The first report adds the sentences the patch contradicts:
  §5.2, §5.3, §5.4's last paragraph, §8.2's "two pieces of framework
  vocabulary", §13.8's exits, §13.9's format and face fields, Appendix B
  for the new name and Appendix C for the two diagnostics' reasons. The
  companions it names are `pid_anti_windup.md`, sections 3, 9, 10 and 11,
  `lqr_tracker.md`, sections 4, 6 and 7, `longitudinal_aircraft.md` and
  `examples_inventory.md` for the `_prev` faces and `selection(solution)`,
  and the four controllers' inventory rows. The log's next free number is
  past D-497.
- **The roadmap.** Its section 12 is answered by section 3 here, and its
  section 5 takes the controllers' latent third shape.
- **The tutorial's section for R10.** The patch leaves a heading, "The
  tracking wires", in `engage.md` with a comment in place of the text, and
  `roadmap_tutorial.md` takes the amendments the roadmap's section 8
  lists.
- **The whole-site docs build**, for the four controllers' links to
  `NoFeedthrough`.
- **The weak pins** of section 3.
- **The inspector.** Its page must skip a face with `no_feedthrough` when
  it derives the edges, and take format 3.0. It gets a bullet when the
  core's change lands.
- **R4's question**, the stored `saturated` code, after the mark lands.
- **The record's remaining sections**, the cold review, the fixes, the
  push and the scratch's clearing, by `increment_rules.md`.

## 6. The handover

The session `input-mark` ran the design discussion, the readings round
and both agents, and stops at about 370k tokens of context. A fresh
session lands the increment. It reads this file, the roadmap, the bullet
and the rules, and never the old transcript.

- Every ruling is in the roadmap's section 11, R1 to R10, or in section 2
  here, R11 to R13 and the readings accepted as built. None lives in the
  transcript alone.
- The order from here: write the docs commit and show it to the user;
  rebase the patch in a fresh scratch worktree at the tip and rerun the
  gate; complete this file as the record and show it to the user; apply
  the patch; then the cold review.
- The scratch to clear at the end, by explicit path:
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/input_mark`, a worktree
  with no branch of its own, and beside it `input_mark_notes.md`,
  `input_mark_report_1.md`, `input_mark_report_2.md` and
  `input_mark_probes/`.
