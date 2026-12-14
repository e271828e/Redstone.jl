# Prototype, second half: signals are bits types (D-518)

You continue a prototype another high-tier agent wrote and stopped at its
context ceiling. Its brief is `probes/prompt.md` beside this file. Read it
whole: it holds the task, the reading list, the evidence the record needs,
how to run and how to report. Everything there binds you, except where this
file says otherwise.

The worktree is
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/bits_only_signals/wt`,
detached at `4a7e0a23`. Its `git diff` (25 files, +725 −758) is the
prototype: the `src/` half and the test half of D-518, both written, and
**nothing run since the source edits**. Your predecessor's notes are
`probes/notes.txt`. Read them whole before anything else, and append to
them as you go, under a new heading for your half.

## Your job

The notes' "Handed on" list, in its order:

1. Run the routed files, fix what goes red, then the full gate and the
   examples. A fix that changes the shape the notes describe, beyond
   making a test or a fixture match it, is a reading: record it in the
   brief's form.
2. Finish the greps the notes list as not done.
3. Write and run the planned mutants, each on a scratch copy outside the
   worktree, scripts in `probes/`. Every new or changed pin names the
   mutant that turns it red. A pin that no mutant turns red is a finding.
4. The allocation readings.
5. Probe R10 and the §8.2 spec observation, and list dead code.
6. The assertion total after, by file, against the baseline 13404.

## Two readings still before the user

R5 (unwired `u_types` entries) and R8 (a self-referential immutable
struct) wait for rulings. Leave the worktree's shape on both as it is. The
coordinator will resume you with the rulings. Implement them then and run
what they route.

## Context

Your ceiling is 500k tokens and your stopping point 450k. The coordinator
sends you readings. At the stopping point, or when told, bring the notes up
to date and report.
