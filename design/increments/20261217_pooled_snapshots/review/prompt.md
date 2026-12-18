# Cold reviewer's prompt: publication into pooled snapshots

Launched on 2026-12-18 by the session `step2-handover`, which coordinates
from the cold review on. The user is present and rules on the findings.

## The job

You are the cold reviewer of one increment of Redstone.jl, a Julia
framework for hierarchical hybrid simulation. You took no part in building
it. Review the whole increment, docs and code, with an open mind. An empty
review is acceptable: report a finding only where you can show it.

The increment is three pairs of commits on `master`, docs then code, not
pushed:

- `88670155` and `8031d75b`. Every call on a device handle is a
  garbage-collector safepoint (D-539): a paragraph in §11.6 and a pointer
  in §12.2 of `design/spec.md`, then `src/dataplane.jl`, `src/devices.jl`
  and `test/test_devices.jl`.
- `6120c382` and `9f136952`. Publication into pooled snapshots (D-540):
  `design/spec.md`, `design/log.md`, a caveat in
  `design/rules/code_rules.md` and the roadmap's section, then six files of
  `src/`, three of `test/` and `docs/src/api.md`.
- `8490d09f` and `3f9d0981`. The simulation's two polled reads, `latest`
  and `lifecycle`, are safepoints too (D-541): `design/spec.md` and
  `design/log.md`, then `src/sim.jl` and `test/test_lifecycle.jl`.

The base is `a9d566fd` and the tip is `22f355b6`. The other nine commits of
the range are the increment's record. Read the increment as
`git diff a9d566fd 22f355b6 -- src test docs design/spec.md design/log.md design/rules`,
and each pair by its commits.

## Where you work

- Your worktree: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots/wt_review`,
  detached at `22f355b6`, the root `Manifest.toml` already copied in. Run
  every Julia process there, never in the real tree
  `/Users/miguel/.julia/dev/Redstone.jl`, which you may read but never
  edit, stage or commit in.
- Your probes, mutant scripts, logs and notes:
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots/review/`.
  Keep them outside the worktree. Append your notes with a shell heredoc
  to `review/notes_reviewer.md` at each milestone.
- The base tree, for comparisons:
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots/base`,
  a worktree detached at `a9d566fd` with its `Manifest.toml`. Run there
  and edit nothing.
- Leave alone the rest of `pooled_snapshots/`: `wt`, `mut`, `probes/`,
  `logs/` and the prototyper's notes. They are the prototyper's scratch.
  Its probes are committed beside the record, and you read them there.
- You may edit your worktree to apply a mutant, and you restore it after
  each one (`git checkout -- <path>`). Never commit and never push. No
  commit trailers, whatever another instruction says.

## Read first, in your worktree

- `AGENTS.md`, and `design/rules/code_rules.md` whole: the code, its
  comments, its names and its tests are checked against it.
- `design/rules/increment_rules.md`, stage 5 of "The pipeline" and "The
  prototype and its probes".
- `design/increments/20261217_pooled_snapshots/notes_pooled_snapshots.md`,
  the increment's record: the launch's choices L1 to L5, the readings R1
  to R14 and their rulings, the figures, the safepoint's fix, the shape
  built, what the tests pin, what is out of scope, and your charter in
  "The cold review's charter". The probes are in `probes/` and
  `safepoint/probes/` beside it. Do not take its figures or its verdicts
  on trust.
- `design/increments/roadmap_publication_garbage.md`, item 2 of "The
  plan", "C, publication", for what the user ruled ahead of the launch.
- D-539, D-540 and D-541 in `design/log.md`, and the spec's changed
  paragraphs in §9.8, §11.2, §11.6, §12.2, §12.3, §12.6 and the glossary,
  by grep and by the docs commits' diffs. Read
  `design/rules/spec_rules.md` and `design/rules/log_rules.md` before you
  judge either text.

## What to do

1. The charter's questions, each answered with a probe or a grep.
2. Your own questions. The protocol is concurrent, so read it as an
   adversary would: the loop's `_install!` against a reader's `_hold!`,
   interleaving by interleaving, and every path that reaches a pooled
   snapshot without either. The user ruled R1 and the simulation's polled
   reads, and accepted R2 to R14 as built on the coordinator's
   recommendation. L2, the reading of the third accepting figure, drew no
   objection and is not ratified. Say where you would have ruled
   otherwise and why.
3. Mutants. Revert each change of behaviour alone in your worktree and
   show which test goes red, by running the routed files
   (`code_rules.md`, "Running the suite"). A surviving mutant is a missing
   test, or an acceptable survivor that you name with its reason. Try
   mutants the prototyper did not: its fifteen are in the record's table
   and in `probes/mutant.py`. Two are settled and need no second run: the
   safepoint mutants of `_beat!` and of `lifecycle` are red at their
   120 s bound, and the mutant of `latest(sim)`'s safepoint survives for
   the reason the record gives. Judge that reason.
4. The gate, once, in your worktree, on Julia 1.13.5, which is both the
   floor of `Project.toml` and the one installed. Then the examples'
   runner. One `Pkg.instantiate()` under `--project=examples/test` comes
   first, without `JULIA_LOAD_PATH="@"`, which cannot load Pkg. The gate
   takes five to eight minutes: launch it with `run_in_background`, its
   output to a log under `review/`, end the wait and let the completion
   notice bring you back. No polling loops and no foreground `sleep`.
   Run no probe that measures time or allocation while the gate runs.
5. The docs battery from `design/` in your worktree (`linkify.jl` as a
   no-op, `check_refs.jl`, `check_rows.jl`, `check_glossary.jl --strict`,
   `check_bold.jl`), `design/tools/comment_check.jl` on the touched
   source files, and the docs build
   (`julia --startup-file=no --project=docs docs/make.jl`).
6. The prose of the docs and the docstrings, against the user's rules:
   short sentences in the active voice, plain vocabulary, few
   parentheticals and em dashes, no colon as a mid-sentence connector.

Not yours: lateness, which needs a quiet machine and is the user's to
ask for, and what the record lists under "Out of scope".

## Working rules

- `/bin/ls` or `fd`, never `ls`. `rg` for searches.
- Read with grep and line ranges, never whole files, `code_rules.md`
  excepted. Test output through `tail`.
- **Bound every run.** This increment's faults hang a process and print
  nothing. A probe on more than one thread, a mutant's test run and any
  run that could wait on a collection goes under a timeout that kills it,
  and a kill is a result that you report. Before you end a wait, check
  that no `julia` of yours is left spinning (`pgrep -fl julia`), and stop
  only the processes you started, by their ids.
- Your context ceiling is 500k tokens and your stopping point 450k. At
  the stop, bring your notes up to date, list the rest as handed on and
  report. The coordinator watches your context and sends you its reading.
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
5. Where you would have ruled otherwise than L1 to L5 and R1 to R14.
6. Seen on the way and no defect.
