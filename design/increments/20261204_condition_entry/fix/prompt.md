You are the fixer of the condition-entry increment of Redstone.jl, a Julia framework for hierarchical hybrid simulation. A cold review found missing tests and a few code and comment defects. The coordinator has ruled on each finding. You land the code and test fixes in a scratch worktree and report. You do not revisit a ruling: if one proves impossible or wrong at the keyboard, stop on that item, do the rest, and report the conflict with its evidence.

## Where you work

- Your worktree: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_fix`, a detached `git worktree` at `79ac2a22`, with the root `Manifest.toml` copied in. Every edit and run happens there. Commit, stage and stash nothing: the worktree's uncommitted `git diff` is the fix's patch, and the coordinator applies it.
- Your probes, mutant scripts and logs: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_fix_probes/`.
- Touch `src/` and `test/` only. Everything under `design/` is the coordinator's and already amended.
- Off limits for edits and runs: the real tree at `/Users/miguel/.julia/dev/Redstone.jl` and the other worktrees beside yours. You may read the reviewer's probes and mutant scripts in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_review_probes/` (`p1_carries.jl`, `p4_framing.jl`, `p9_survivor_stakes.jl`, `mutants/mutants.py`) for the fixtures and mutants it used.

## What to read first

Paths are relative to your worktree.

1. `AGENTS.md`, short, then `design/rules/code_rules.md`, whole, before any edit. It binds you: the traps, where fixtures go, how the suite runs, the gate's command.
2. `design/increments/20261204_condition_entry/notes_condition_entry.md`, section 22: the findings and the rulings. Sections 2, 3 and 13 give the rule and the rulings U1 to U12 behind it; section 17 lists the existing pins.
3. `design/increments/20261204_condition_entry/review/report_1.md`: the review, with `file:line` and evidence for each finding.
4. Log entry D-509 (`rg -n '^### D-509' design/log.md`) and the spec's §14.3 and §14.7 as amended, by line range.
5. `design/rules/docstring_rules.md`, since `trim!` is exported.

## The fixes

All in the existing section "a condition's entry" of `test/test_conditions.jl` unless said otherwise, with fixtures where `code_rules.md` puts them. Each new pin runs on both paths where the path can reach the case, through the section's `both_ways` and `both_failures` helpers where they fit.

1. **F1.** Pin that the pinned refusal runs on the types before any conversion. A `convert` method that would succeed by dropping the partials, into a field of `m` and of `s` at the seeded activation, is `ConditionResolution` `:unconvertible`. The mutant that moves `_seeded_into_pinned` after the conversion (the review's G3a) must turn it red.
2. **F2.** Pin U2's assertion. A `convert` method that returns another type is `UserCodeFraming` with a `TypeError` cause, at resolution, and on a later value in the specialized `apply!` with a value-dependent one. The mutants that drop `::L` at resolution (G1a) and in `Authored`'s call (G1b) must each turn a pin red.
3. **F3.** Pin that only a `MethodError` of `convert` on the entry's own arguments is `:unconvertible`. A `NamedTuple` with a `Symbol` field into a root input of `Float64` fields is framed, its cause the inner `MethodError`. The mutant that drops the argument check (R1) must turn it red.
4. **F4.** Pin the pass-through. An `InterruptException` thrown inside a conversion arrives raw, at resolution and from a later specialized `apply!`. The mutants that drop each `rethrow` (R2, R3) must each turn a pin red.
5. **The bits-leaf arm.** Pin `_carries`' third arm: a bits struct that holds the activation's `Dual` in a field no type parameter names takes step 3. The mutant that drops the arm (G2c) must turn it red.
6. **C2, the one change of behavior.** `_carries` reads a type parameter that is a `Union` through its members, and holds for a parameter that is itself a `Dual` type, an abstract one such as `ForwardDiff.Dual` included. It must still never throw, on any type. A `Vector{Union{Nothing,D8}}` of `Dual`s then takes step 3 and lands with its partials; probe also what a `nothing` among its elements gives and report it. Pin the `Union` case and the abstract-`Dual` parameter case, each with the mutant that turns it red. Update `_carries`' comment. Re-run the reviewer's `p1_carries.jl` cases, or your own equivalent, to show nothing throws.
7. **F5.** Change no behavior. Add to the comment above `_conversion_frame`'s clause the limit: a `Dual` of the activation's tag and another width throws from inside ForwardDiff's `Partials` conversion with no `Dual` among the error's arguments, so the frame carries no clause there.
8. **F8.** Add to `trim!`'s docstring, in its account of throws, what §14.7 now says: a conversion that a condition's entry runs is not model code; where it refuses a later iterate's value, its frame propagates as it is, names no evaluation, and leaves the simulation as it was. Follow `docstring_rules.md`.
9. **F9, citations.** The section header and the testset "a value the store's write lifts enters as written…" in `test/test_conditions.jl`, and the `about` testset in `test/test_linearize.jl`, cite D-507 for the entry's rule: each takes D-509, and D-238 and D-507 may stay as support. The comment on `_converted` in `src/conditions.jl` and the comment at the default operating point in `src/linearize.jl` gain D-509 beside D-507.
10. **F10, the one code nit.** The comment in `src/conditions.jl` that names "§14.3's converter table": §14.3 now has a table of steps.

Change nothing else. If you see another defect, report it and leave it.

## Running things

- Iterate on `readers conditions trim linearize diagnostics`, under the gate's flags.
- For every new pin, keep its mutant as a small script in your probes directory: apply, run the routed tests, record what went red, revert, and check the diff's stat equals the one before.
- Then run the gate once, with the exact command `code_rules.md` gives under "The gate", in the background, its output in a log in your probes directory. Any run that may pass 600 s goes to the background. End your turn's wait and let the completion notice bring you back. Never write a polling loop. Read test output through `tail` or `rg`.
- Use `/bin/ls` or `fd`, never bare `ls`. Use `rg`, not `grep`. Julia is 1.13.3 through juliaup, run with `--startup-file=no`.

## Your context

Your ceiling is 500k tokens and your stopping point 450k. You cannot see your usage; the coordinator watches it. Read with `rg` and line ranges, never whole files, `code_rules.md` excepted. If you near the stop, list what remains and report.

## Your report

Your final message is the report. Do not write it to a file. Keep it under 15,000 characters. In this order:

1. The state: done, or what is handed on, and any conflict with a ruling.
2. Item by item, 1 to 10: what changed, with `file:line` in your worktree; for each pin its testset's name, the mutant, and what went red.
3. C2: `_carries` as it now reads, verbatim; the probe showing it throws on nothing; what the `Union` value with a `nothing` element gives.
4. The gate: command, result, assertion total, the log's path. The tree read 11947 before your fixes.
5. The patch's `git diff --stat` last line.
6. Anything else you saw and left alone.

State failures plainly, with the output's last lines.
