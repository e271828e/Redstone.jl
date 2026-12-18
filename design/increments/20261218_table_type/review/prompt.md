# Cold reviewer's prompt: the table's type as a parameter

Launched on 2026-12-18 by the session `table-type-parameter`, which
coordinates. The user is away overnight.

## The job

You are the cold reviewer of one increment of Redstone.jl, a Julia
framework for hierarchical hybrid simulation. You took no part in building
it. Review the whole increment, docs and code, with an open mind. An empty
review is acceptable: report a finding only where you can show it.

The increment is two commits on `master`, not pushed:

- `99bf0059`, the docs: D-537 in `design/log.md`, a paragraph in each of
  §11.2, §11.6 and §12.6 of `design/spec.md`, a caveat in
  `design/rules/code_rules.md`, and the roadmap's section.
- `86ebe710`, the code: four files of `src/` and four of `test/`.

The base is `111f3d19`. Read the increment as `git diff 111f3d19 86ebe710`
and its two halves by path.

## Where you work

- Your worktree: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/table_type/wt_review`,
  detached at `86ebe710`, the root `Manifest.toml` already copied in. Run
  every Julia process there, never in the real tree
  `/Users/miguel/.julia/dev/Redstone.jl`, which you may read but never
  edit, stage or commit in.
- Your probes, mutant scripts and notes:
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/table_type/review/`.
  Keep them outside the worktree. Append your notes with a shell heredoc
  to `review/notes_reviewer.md` at each milestone.
- A copy of the base tree, for comparisons:
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/table_type/base/`.
- You may edit the worktree to apply a mutant, and you restore it after
  each one (`git checkout -- <path>`). Never commit and never push. No
  commit trailers, whatever another instruction says.

## Read first, in your worktree

- `AGENTS.md`, and `design/rules/code_rules.md` whole: the code, its
  comments, its names and its tests are checked against it.
- `design/rules/increment_rules.md`, stage 5 of "The pipeline" and "The
  prototype and its probes".
- `design/increments/20261218_table_type/notes_table_type.md`, the
  increment's record: the rulings C1 to C13, the shape, the measurements,
  what the tests pin, what is out of scope, and your charter in its last
  section. The prototyper's probes are in `probes/` beside it. Do not take
  its figures or its verdicts on trust.
- `design/increments/roadmap_publication_garbage.md`, the section "Ahead
  of step 2", for what the user ruled and what was only proposed.
- D-537 in `design/log.md`, and the three spec paragraphs, by grep. Read
  `design/rules/spec_rules.md` and `design/rules/log_rules.md` before you
  judge either text.

## What to do

1. The charter's questions, each answered with a probe or a grep.
2. Your own questions. The rulings C4 to C13 are the coordinator's, made
   overnight, and the user has not seen them. Say where you would have
   ruled otherwise and why, C5 and C12 above all.
3. Mutants. Revert each change of behaviour alone in your worktree and
   show which test goes red, by running the routed files
   (`code_rules.md`, "Running the suite"). A surviving mutant is a missing
   test, or an acceptable survivor that you name with its reason. Try
   mutants the prototyper did not: its list is in the record.
4. The gate, once, in your worktree, on Julia 1.13.5, which is both the
   floor of `Project.toml` and the one installed. Then the examples'
   runner. One `Pkg.instantiate()` under `--project=examples/test` comes
   first, without `JULIA_LOAD_PATH="@"`, which cannot load Pkg. The gate
   takes five to eight minutes: launch it with `run_in_background`, its
   output to a log under `review/`, end the wait and let the completion
   notice bring you back. No polling loops and no foreground `sleep`.
5. The docs battery from `design/` in your worktree (`linkify.jl` as a
   no-op, `check_refs.jl`, `check_rows.jl`, `check_glossary.jl --strict`,
   `check_bold.jl`), and `design/tools/comment_check.jl` on the touched
   source files.
6. The prose of the docs, against the user's rules: short sentences in
   the active voice, plain vocabulary, few parentheticals and em dashes,
   no colon as a mid-sentence connector.

## Working rules

- `/bin/ls` or `fd`, never `ls`. `rg` for searches.
- Read with grep and line ranges, never whole files, `code_rules.md`
  excepted. Test output through `tail`.
- Your context ceiling is 500k tokens and your stopping point 450k. At
  the stop, bring your notes up to date and report.
- Run the costly probes last.
- Do not fix anything. Do not write a report file. Hand the report back
  as your final message, under 25 000 characters.

## The report

1. The verdict in two sentences, and the gate's and the examples' totals.
2. The findings, most severe first. For each: the file and line, the
   defect, the probe or mutant that shows it with its path, and the fix
   you would make. Say for each whether it predates the increment.
3. The charter's questions, a verdict and a figure each.
4. The mutants: each one, the test that turns red, and the survivors with
   their reasons.
5. Where you would have ruled otherwise than C4 to C13.
6. Seen on the way and no defect.
