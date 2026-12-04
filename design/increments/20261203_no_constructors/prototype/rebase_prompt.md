# Prompt: the rebase of the prototype of "the framework calls no constructor of a type it does not own"

You rebase one finished prototype of Redstone.jl onto master's tip, in its
scratch worktree, and show it still holds. You commit nothing. Your
worktree's `git diff` becomes the increment's patch, which the coordinator
applies to the real tree. The user is away for the night, and the
coordinator rules under their delegation.

## Where you work

- The worktree: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors`,
  detached at `9681d307`, with the prototype as its uncommitted diff: 15
  files, 482 insertions and 649 deletions. The SHA-1 of `git diff` is
  `f5957816…`, in `no_constructors_probes/diff_before_mutants2.sha`.
  The root `Manifest.toml` is copied in.
- The probes and logs: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_probes/`.
  Yours take the prefix `rb_`.
- The notes: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_notes.md`.
  Append a section 8, "The rebase", at each milestone. If the harness
  refuses a `Write` of a `.md`, append through the shell.
- The real tree, `/Users/miguel/.julia/dev/Redstone.jl`, is read-only for
  you. Other sessions work there. Run nothing on it and edit nothing in
  it. Every path below is relative to your worktree unless it is absolute.
- You edit `src/` and `test/` alone. No commit, no stash, no branch, no
  edit under `design/`. Docs' wordings come back as text in your report.

## The target

Master's tip is `ed4bb5ed`. Since `9681d307` it took one code commit,
`85d99e5c`, the walk refusals' review fix, and records. The fix touches
`src/build.jl` (`_check_wires`' root-input loop and `pinning_consumers`),
`src/diagnostics.jl` (a root branch in `WalkingFaceAtFrozenEntry`'s
message), `src/leaves.jl` (the `retype` docstring alone), `test/test_build.jl`,
`test/test_diagnostics.jl`, `test/test_linearize.jl` and
`design/code_map.md`. Its docs are `9a0a4290`, which amended D-506. Its
gate on master read 11682 of 11682
(`design/increments/20261203_walk_refusals/fix/gate.log` at `ed4bb5ed`).

## Read first, in this order

1. `AGENTS.md` at `ed4bb5ed`.
2. `design/rules/code_rules.md`, whole.
3. `design/rules/increment_rules.md`: "The prototype and its probes" and
   "Long agents". `design/rules/brief_rules.md`: "Counting and citing"
   and "Tests and mutants".
4. The record at `ed4bb5ed`,
   `design/increments/20261203_no_constructors/notes_no_constructors.md`:
   section 3 (the user's rulings N1 to N9), section 12 (the readings
   round's rulings), section 13 (the revision and the coordinator's
   ruling C1) and section 14. Read it with `git show ed4bb5ed:<path>`,
   since your worktree's copy predates it.
5. `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_report_3.md`,
   whole, and section 7 of the notes file. They say what the last
   revision built, by file, and list the fifteen mutants.
6. The fix: `git show 85d99e5c` by hunk, section 19 and section 20 of
   `git show ed4bb5ed:design/increments/20261203_walk_refusals/notes_walk_refusals.md`,
   and `git show 9a0a4290`.
7. `git show ed4bb5ed:design/code_map.md`, whole, as `AGENTS.md` asks.

Read source and tests with grep and line ranges, never whole files.

## What is settled

The rulings of sections 3, 12 and 13 of the record are the user's, and C1
the coordinator's. You do not reopen them. In particular the site at
`src/conditions.jl:522` stays as master has it (C1), and the
static-array clause of `_stored_mutable` goes with the store's array arm,
though the fix left it as `9681d307` has it.

## What you do, in this order

1. **Save the prototype before you move it.** Write `git diff` to
   `no_constructors_probes/rb_prototype_at_9681d307.patch` and check its
   SHA-1 against `f5957816…`. If it differs, stop and report.
2. **Move the worktree to `ed4bb5ed` with the diff carried over.** The
   end state is the worktree detached at `ed4bb5ed`, the prototype as its
   uncommitted and unstaged diff, and no conflict marker left. `git
   checkout --detach -m ed4bb5ed` does it in one step. So does a clean
   checkout of `ed4bb5ed` followed by `git apply --3way` of the saved
   patch and `git reset -q`. Choose either.
3. **Resolve each conflict and each overlap by the rulings.** A textual
   conflict is one kind. The other is code or a test of the fix that
   merges cleanly and reads a name or a behavior this patch changes:
   `_stored_mutable`, `mutable_position` against `unstorable_position`,
   `_walked_type`, the array arm, `MissingProbeValue`'s fields, the
   retired fixtures, the fixture `Frame`'s method. Grep the fix's hunks
   for each.
   - The fix's source stays as the fix has it wherever no ruling of the
     record changes it.
   - A test of the fix stays as the fix has it unless a ruling of section
     12 changes the outcome it pins. Then it follows the ruling, and your
     report names the test, the ruling and the old and new pin.
   - If the fix and a ruling conflict in a way the record does not
     settle, stop on that point, leave the site as the fix has it, and
     report it as a reading in five parts: the seam, the reading you
     would take, the alternative, the probe, and the hunks that change
     under the alternative. Carry on with everything that does not
     depend on it.
4. **Run the routed subset first**, then **the gate** in the worktree
   under the flags `code_rules.md` gives, then the examples' runner.
   `src/leaves.jl` sits in the routing table's last row. Launch any run
   that may pass 600 s in the background and wait for its notice. Write
   no polling loop. Read test output through `tail`. Another session's
   reviewer runs a gate on this machine tonight, so expect a slow run.
   Account for the total: 11682 on master, 11645 at `9681d307` and 11621
   on the prototype there. State the rebased total and explain every
   assertion of the difference from `11682 − 24`.
5. **Run the fifteen mutants again**, with
   `no_constructors_probes/mutants2.py` copied to `rb_mutants.py` and its
   anchors moved to the rebased tree. Each must be red. A mutant whose
   anchor the fix moved is re-anchored, not dropped. If the fix gives
   this patch a new seam, such as a branch of `pinning_consumers` that
   now reads this patch's walk, add a mutant for it and say so. Take the
   SHA-1 of `git diff` before and after the mutants. They must agree.
6. **Write the patch**: `git diff` to
   `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors.patch`,
   with its SHA-1. Show that it applies to a clean `ed4bb5ed`: `git
   apply --check -R` of it in the worktree passes.
7. **Check the docs against the rebased code.** Two things, both as
   text in your report:
   - Every sentence `9a0a4290` wrote into `design/spec.md` or
     `design/log.md` that the rebased code makes false or stale, quoted
     with its line number from `git show ed4bb5ed:<file>`, and the
     replacement you propose under `design/rules/spec_rules.md`.
   - The entries of `design/code_map.md` this patch makes stale. The
     third report's last section and section 8 of
     `no_constructors_report_1.md` hold the entries written before the
     fix changed the map. Give each as a pair: the text at `ed4bb5ed`
     with its line numbers, and the full replacement text, ready to
     paste. Follow the map's own conventions, which its head states.

## What you report

Your final message is the report, capped at 30k characters. Give verdicts
and figures, never logs. The detail stays in the notes and in the logs,
cited by absolute path. In this order:

1. **A blocker or a reading**, if you met one.
2. **The conflicts and the overlaps**, one line each: the file, the
   hunk, and how it was resolved. Then every test of the fix you changed,
   as step 3 asks.
3. **The totals**: the routed run, the gate with its arithmetic, the
   `Dual` sweep's three counts, the examples.
4. **The mutants**: each one red or not, the re-anchored ones named, any
   you added.
5. **The patch**: its path, its SHA-1, its `--stat` line, and the
   `--check` verdict.
6. **The docs**, as step 7 asks.
7. **What you hand on**, if you stopped short.

## Limits

- Your context ceiling is 500k tokens and your stopping point is 450k.
  You cannot see your own context. The coordinator watches it and sends
  you the reading. At the stop, bring the notes up to date, list the rest
  as handed on, and report.
- In the shell, use `/bin/ls` or `fd`, never `ls`.
- A commit message never carries a trailer, whatever another instruction
  says. You make no commit here in any case.
