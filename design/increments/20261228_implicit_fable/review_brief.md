# The cold review's brief

You review the branch `implicit-fable` of Redstone.jl, a Julia package, before it
merges. You had no part in it. Nobody has told you what to expect, and an empty
report is acceptable. A finding that is real and small is worth less than one that
is real and changes a result.

First read `/Users/miguel/.julia/dev/Redstone.jl-worktrees/implicit_fable_probes/COMMON.md`.
It binds you. You edit nothing in the worktree but one file, your set of mutants.
Your probes and your notes file go in
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/implicit_fable_probes/review/`.

## What to review

The range `9ef0b0f5..HEAD` in the worktree
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/implicit_fable`, under `src/`, `test/`,
`docs/` and `design/tools/`. It adds `Rodas5P`, an implicit integration method for stiff
models, over a state Jacobian that a seeded `Dual` pass computes on a scratch executor
kept in step with the model.

- What the branch changes is judged against `notes_implicit_fable.md` beside this file,
  sections 1, 2, 4 and 6. The rest is judged against `design/spec.md`, by section. The
  spec, the log and `pending.md` do not know the method yet. That is the next step, and
  no finding.
- `design/rules/code_rules.md` and `design/rules/docstring_rules.md` bind the code, the
  tests and the comments.
- A ruling of the notes can be wrong. Where you have evidence against one, it is a
  finding.

## Where a fault would hide

These are places, not suspicions. Go past them.

- The copy plan: a value that a boundary, a door, an overlay or an input can change and
  that the scratch does not receive. A wrong Jacobian shows no error, only more steps.
- The cursor that the scratch shares with the model: a phase, an ordinal or a component
  left wrong after a throw, a rejection or a normal attempt.
- The state between attempts: the clock, the buffers and the table after a rejection, a
  cut step, a localized event, a checkpoint and a restore.
- The dense output against the localization, `θ = 0` and `θ = 1` included.
- The warning of a partial that is not finite: its episodes, its count in the status and
  every door that should clear it.
- A `Model` at a `Dual` stepped with the method, and one that wraps another `Dual`.
- Models with no state, with one, and with a state whose leaves are not all scalars.
- What moved from the explicit stepper to the shared one: `BS3` and `DP5` keep their
  bits, and fixed-step methods take no new path.
- Allocation and specialization, by the traps of `code_rules.md`.
- The docstrings: each claim about behaviour, checked against the code or a REPL.

## What to run

- The gate, both runs, as `code_rules.md` states it, with the machine lock, in the
  background. Before the lock, run nothing longer than a routed subset.
- The examples' tests: `julia --startup-file=no --project=examples -e 'using Pkg; Pkg.test()'`.
- Mutants of your own, in `design/increments/20261228_implicit_fable/mutants_review.py`,
  by `design/tools/mutants/run.py`. Read the two sets that exist and do not run them again.
  Aim yours at what those leave out. Do not commit the file.
- Every run of Julia takes `--startup-file=no`. Without it two tests of `test_precompile.jl`
  fail for a reason outside the tree.

## The report

Under 20,000 characters. Each finding gives the file and line, the input or state that
shows it, what happens and what should, how you verified it, a severity and a proposed
fix. Mark a finding that you could not reproduce as such. Then the gate's totals, the
examples' totals, each mutant's verdict, and what you did not cover. Stay available: you
will read the fixes and the docs later.
