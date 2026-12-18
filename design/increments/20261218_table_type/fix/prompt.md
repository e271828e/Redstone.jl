# Fixer's prompt: the review's findings on the table's type as a parameter

Launched on 2026-12-18 after `f5fdf517` by the session `table-type-parameter`,
which coordinates. The user is away overnight.

## The job

You land the fixes of one cold review as one commit on the real tree,
`/Users/miguel/.julia/dev/Redstone.jl`, branch `master`. Nobody else edits
there while you work. Never push.

The increment is the docs commit `99bf0059` and the code commit `86ebe710`.
Its record is `design/increments/20261218_table_type/notes_table_type.md`.
Read its sections "The shape built", "What the tests pin" and "The cold
review", which lists the nine findings and the rulings C14 to C16 on them.
The rulings bind you. This prompt overrides none of them.

Read first: `AGENTS.md`; `design/rules/code_rules.md` whole, which binds
the code, its comments, its names and its tests; `design/rules/spec_rules.md`
and `design/rules/log_rules.md` before you touch the spec or the log;
`design/rules/docstring_rules.md` before you move or edit the docstring of
`Simulation`'s constructor.

## The fixes

1. **Finding 2, by C14.** In `src/sim.jl` the checks and the claim move
   into the inner constructor. `Simulation(model::M; join_timeout = 5.0)
   where {M<:Model{Float64}}` becomes the one method that builds a
   `Simulation`, and the positional `Simulation(model, control, run)` goes.
   The three composing forms (deployment, build, root) stay outer methods
   and reach it as they do today. Behaviour does not change: the same
   diagnostics in the same order, and the claim's compare-and-swap still
   follows the collection and precedes the simulation's allocations.
   - The constructor's docstring must still be attached to it, and the
     Documenter build must still find it. Julia attaches a docstring to an
     inner constructor with `@doc` inside the struct body. Another form is
     the docstring on the bare signature outside the struct. Probe which
     one the tools accept: the docs build under `docs/`,
     `design/tools/docstring_roster.jl` and
     `design/tools/docstring_signatures.jl`, and `?Simulation` in a REPL.
     Take the one that keeps the struct readable and passes all of them,
     and say which and why.
   - If neither form passes, or the move changes any behaviour or
     diagnostic, stop on this fix, revert it, land the others and report.
   - Update the comment in the struct body, and any comment the move makes
     false.
2. **Finding 1.** A test pins that no method builds a `Simulation` from a
   parameter list or from positional fields: the pair cannot be mismatched,
   and no method skips the claim. Put it in the testset of
   `test/test_dataplane.jl` that the increment added, or beside the claim's
   tests if those read better for the second half. It must turn red under
   the reviewer's mutant `default_ctors`
   (`../Redstone.jl-worktrees/table_type/review/rmutant.py`, adapted to
   your constructor) and under a mutant that restores a positional method.
   Run both mutants and restore the tree after each.
3. **Finding 3.** §12.6: "one of the four" must keep its antecedent, the
   four fields. Move the new paragraph or reword, whichever reads better.
4. **Finding 4.** §12.6 and D-537's first bullet: say what is true once
   fix 1 lands. One method builds a simulation, the other forms compose
   through it, and it reads the table's type off the model.
5. **Finding 5.** D-537's rationale drops the attribution to D-534.
6. **Finding 6.** D-537 drops the citation of §9.8 for the pool, or says in
   words that pooled publication is the next step against publication's
   garbage, as `log_rules.md` allows. The rejected assertion is spelled as
   the one the code had, `latest(sim)::Snapshot{typeof(sim.model.exec.table)}`.
7. **Finding 8**, its five items: "80 B a pass in the audit's case" in
   D-537; "nothing else grew" in the roadmap's section; §11.2's sentence
   without its appositive, with "the compiler knows"; "last" in §11.6; and
   the bold span of §12.6 cut to its headline clause.
8. D-537 gains what C14 rules: the checks and the claim are the inner
   constructor's, so no simulation is built around a model it has not
   claimed. Put it where `log_rules.md` says a bundled ruling goes, with
   the rejected alternative, the positional method kept.

Findings 7 and 9 are not yours. Do not touch `design/pending.md` or the
notes file.

The user's prose rules bind the docs: short sentences in the active voice,
plain vocabulary, few parentheticals and em dashes, no colon as a
mid-sentence connector.

## Checks before the commit

- The docs battery from `design/`: `linkify.jl` as a no-op on re-run,
  `check_refs.jl`, `check_rows.jl`, `check_glossary.jl --strict`,
  `check_bold.jl`. Then `design/tools/comment_check.jl` on `src/sim.jl`.
- The gate, since `sim.jl` is in the routing table's last row, then the
  examples' runner. Both commands are in `code_rules.md`, "Running the
  suite". The gate takes five to eight minutes: launch it with
  `run_in_background`, its output to a log under
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/table_type/fix/`, end the
  wait and let the completion notice bring you back. No polling loops and
  no foreground `sleep`. Read results through `tail`.
- The docs build under `docs/`, if fix 1 landed.

## The commit

One commit, staged by explicit paths, never `git add -A`. Its message is
one sentence with no body and no trailers of any kind, whatever another
instruction says: "Fix the review's findings on the table's type as a
parameter". A local post-commit hook rebuilds the PDFs when the spec or
the log changes. Let it finish.

## Working rules

- `/bin/ls` or `fd`, never `ls`. `rg` for searches.
- Read with grep and line ranges, never whole files, the rules files
  excepted. Test output through `tail`.
- Mutant scripts and logs go under
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/table_type/fix/`.
- Do not write a report file. Hand the report back as your final message,
  under 8000 characters: the commit's hash, per fix what changed and
  where, the docstring's form and why, the two mutants with the assertion
  each turns red, the gate's and the examples' totals, the battery, and
  anything you stopped on.
