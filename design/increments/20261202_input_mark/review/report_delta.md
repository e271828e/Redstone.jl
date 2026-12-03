# Delta check of `7d3dbbf0`: clean

The reviewer's report of 2026-12-03 on the fix commit, as it handed it
back, resumed with its context intact. The tails of its two runs are in
`../probes/review/`, as `gate_fix_tail.txt` and `examples_fix_tail.txt`,
and the fixer's mutant driver with its results in `../probes/fix/`. The
paths below are the scratch paths it worked in.

The fix commit honors F1 to F7, adds nothing else, and both suites pass. The increment is clean to push from my side.

## Gate and examples
- **Gate:** 11528 of 11528 passed in 12m02.9s, exit 0. Julia 1.13.3, the exact command from `code_rules.md`, run in my worktree detached at `7d3dbbf0`. Log: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/input_mark_review_probes/gate_fix.log`. The count differs from my 11355 because the base moved, as you said.
- **Examples:** 337 of 337 (`Longitudinal`, 45.0s), exit 0. Log: `.../input_mark_review_probes/examples_fix.log`.
- `git status` in the worktree is clean.

## Verdict per fix
- **F1, the controller sweep: accepted.**
  - The testset at `test/test_library.jl:3634` covers all four controllers. For each it loops through every marked face: `saturation`, `engaged`, `v`, and the scheduled `Ki`/`Tt`, or `z`, `K_int` and `Tt` for the trackers.
  - It asserts that each loop builds under `(Float64, LinearizeDual)`. With the marks stripped it asserts an `AlgebraicCycle` with the exact wires.
  - The fixer reused the tests' `MarksStripped` in place of my one-face wrapper. That choice is sound: in `face_loop` every other face is a root input, so it has no producer and adds no edge. Stripping every mark is therefore refused exactly when the looped face carries an edge, the same as stripping that face alone.
  - The faces are listed by hand, so a dropped mark makes the build half fail.
  - In the fixer's logs, M18's `Tt` half, M19, M20 and N13b each fail at the sweep's own `build(face_loop(...))` line. In the fixer's copy that is line 3554, at a pre-`b270bb90` base. So the sweep kills them, not only the old `u_types` equalities.
- **F2, the doubled mark: accepted.**
  - `DoubleMark` asserts `:nested_marker`.
  - N07 is killed, as an error at that testset's opening line. The error comes from `only(filter(...))` meeting no `IllegalPortType`, so it fires on the new assertion line.
- **F3, the reason's guards: accepted.**
  - Three fixtures, each the same case as my `p07_guards.jl`:
    - `InputlessReader` asserts `:undeclared`;
    - `OwnTupleReader` asserts `UserCodeFraming` at the probe;
    - `LateOwnTupleReader` asserts a `StepError` whose cause is a raw `FieldError`.
  - Under N01, N02 and N03 my probe printed `:no_feedthrough` for each case, so each assertion separates the mutant. The fixer reports all three killed.
- **F4, a wrong mark past the probe: accepted as ruled.**
  - The discrete-tier named contract and the event-round sweep each assert the reason, the field, `legal == [:a]` and the cursor frame: `(:y_feedthrough, :round, 1)` and `(:y_feedthrough, :round, 2)`.
  - These match what my `p01_branches.jl` printed. The reads under `Dual` stay unpinned, as ruled.
- **F5, the schema: accepted.**
  - Primitive inputs now reference `PrimitiveInputFace`, which requires `no_feedthrough`. The output face keeps the name `PrimitiveFace`, carries no flag, and closes with `additionalProperties: false`. That is defensible, since the name is not in the spec and nothing else in the schema references it.
  - The test forges both bad cases, an input face without the flag and an output face with it, and asserts that validation fails. The fixer's schema revert, S05, is killed at `test_descriptor.jl:625` and `:629`.
- **F6, the glossary link: accepted.** The first mention of "algebraic loop", in the page's opening, now links `g-algebraic-loop`. The word sits at line 13 after the line rewrap.
- **F7, the comments: accepted.**
  - `code_map.md` now says "the edges' and bundles' one reader of the mark".
  - The `declare.jl` comment names who reads the mark and who strips it: `withheld_faces`, `classify_tier`, the descriptor, `contract_at` and `_seeded_tap`. Both are accurate against the code.

## Anything new
- Nothing new is wrong. The diff touches the seven files named and nothing beyond F1 to F7.
- **Not rerun by me:** I reran no mutant. My verdicts on the kills rest on the fixer's logs, which I read to find the failing line of each, and on my own probes `p06` and `p07`.
- **Outside this repo:** the inspector's queued bullet may want to note that the schema now names `PrimitiveInputFace`, in case its page refers to schema definitions by name.
