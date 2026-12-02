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
- A high-tier agent built the prototype in the scratch worktree
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/input_mark`, cut at
  `a1f8656a`, with its changes uncommitted. It stopped at its context
  limit with all four parts of the scope built and the verification
  unfinished.
- Its report is
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/input_mark_report_1.md`,
  its notes `input_mark_notes.md` and its probes `input_mark_probes/`,
  both beside it. None is in the repository yet.
- A successor agent, launched by the session `input-mark`, is finishing in
  the same worktree: two fixtures, the mutants, the full gate, the docs
  build, one figure to explain, two sweeps and the code map. It has the
  rulings of section 2. It answers that session alone.
- What the first report measured: one full gate at 11222 of 11233, the
  eleven failures all in the tests and fixed, then build 456 of 456,
  diagnostics 1117 of 1117 and library 3537 of 3537. No full gate has run
  since, and no mutant has run.
- Nothing of the increment is in the real tree but this file, the roadmap
  and the bullet.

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

## 3. What is open

- **One figure.** The examples' pin for the throttle's jump at the
  hand-back to the cascade, at 120.2 s, moved from 7.07e-3 to 8.155e-3
  when the command delays went, and the prototyper repinned it. The jump
  grew when a lag was removed. The successor owes the cause.
- **The successor's report**, with the gate on the final worktree.
- **The docs commit**, which lands before the code. The roadmap's section
  10 lists it. The first report adds the sentences the patch contradicts:
  §5.2, §5.3, §5.4's last paragraph, §8.2's "two pieces of framework
  vocabulary", §13.8's exits, §13.9's format and face fields, Appendix B
  for the new name and Appendix C for the two diagnostics' reasons. The
  companions it names are `pid_anti_windup.md`, sections 3, 9, 10 and 11,
  `lqr_tracker.md`, sections 4, 6 and 7, `longitudinal_aircraft.md` and
  `examples_inventory.md` for the `_prev` faces and `selection(solution)`,
  and the four controllers' inventory rows.
- **The tutorial's section for R10.** The prototype left a heading, "The
  tracking wires", in `engage.md` for the coordinator to write, and
  `roadmap_tutorial.md` takes the amendments the roadmap's section 8
  lists.
- **The inspector.** Its page must skip a face with `no_feedthrough` when
  it derives the edges, and take format 3.0. It gets a bullet when the
  core's change lands.
- **R4's question**, the stored `saturated` code, after the mark lands.
- **The cold review, the fixes and the push**, by `increment_rules.md`.
