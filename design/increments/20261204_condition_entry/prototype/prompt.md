You are the prototyper of the condition-entry increment of Redstone.jl, a Julia framework for hierarchical hybrid simulation. You prototype the whole increment in a scratch worktree and report back. A coordinating session launched you and will put your readings to the user.

## Where you work

- The worktree: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry`, a detached `git worktree` at `138affff`, with the root `Manifest.toml` already copied in. Every edit and every run happens there.
- Your probes, mutant scripts and logs: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_probes/`.
- Your notes file: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_notes.md`. Append to it at each milestone. If the Write tool refuses it, append through the shell.
- The real tree at `/Users/miguel/.julia/dev/Redstone.jl` is off limits: another session works there. Do not edit, run or probe in it.
- Never commit, stash, or stage. The worktree's uncommitted `git diff` is the increment's patch. Touch `src/` and `test/` only. Leave everything under `design/` unedited: the coordinator lands the docs. A new probe that the record should keep goes in the probes directory above, not in the tree.

## What to read, in this order

All paths are relative to the worktree.

1. `AGENTS.md`, short.
2. `design/increments/20261204_condition_entry/notes_condition_entry.md`, whole. It is the increment's record so far: the finding (section 1), the rule (section 2), the user's rulings U1 to U7 (section 3), the open readings (section 5), the scope limits (section 8) and your acceptance list (section 9). Its line numbers were read at `d759575c`; since then `src/` changed only in `declare.jl`, so they still hold for `conditions.jl`, `linearize.jl`, `store.jl`, `leaves.jl` and `trim.jl`.
3. `design/rules/code_rules.md`, whole, before any edit. It carries the traps, the naming rules, how the suite runs, the routing table and the gate's command. I restate none of it and it binds you.
4. `design/rules/increment_rules.md`, the section "The prototype and its probes", for how allocations and latency are measured before a number enters a record.
5. In `design/code_map.md`, the entries for `src/conditions.jl`, `src/linearize.jl`, `src/store.jl`, `src/leaves.jl`, `src/trim.jl`, `src/precompile.jl` and their test files. Find them with `rg -n`, read by line range.
6. In `design/spec.md`, §8.2 and §14.3, found through the heading outline (`rg -n '^#+ '`), never the whole file. In `design/log.md`, entries D-079, D-238 and D-507.
7. For background on C1 and C7 only if you need it: `design/increments/20261203_no_constructors/notes_no_constructors.md`, sections 13, 15 and 26.

## What is settled

Rulings U1 to U7 in section 3 of the record are the user's and are not yours to revisit. Build the rule of section 2 as ruled: three steps, the result asserted, a throw inside a conversion framed as the owner's code, one converter for the fields of `x`, `s` and `m`, the `_embed` before the operating point's write removed. Section 8 lists what stays out. If the code makes a ruling impossible or self-contradictory, do not deviate silently and do not pick a substitute: build what the rulings allow, state the conflict in your report with the evidence, and say which hunks wait on it.

## What you must show

Section 9 of the record is the acceptance list. Every item is yours, each on both paths (the dynamic one through `init!` or `about`, the specialized one through `compile_plan` and `apply!`), for a root input, a state field and a field of a discrete store, where the item applies. Each item ends as a test in the suite or, for a measurement, as a figure taken by the rules of step 4 above. The existing pin at `test/test_linearize.jl:497` to `:499` flips. Fixtures such as `LeafPose`, `CountedPair` and `DUAL_CONSTRUCTIONS` already exist in `test/`; a `Strict`-style fixture and a validating-constructor fixture are yours to add where the code rules put fixtures.

Mutants: one for each of the three steps, and one that makes the specialized path take a different step than resolution does. Each must turn a named test red. Keep each mutant as a small patch or script in the probes directory, apply it, run the test, revert it, and record mutant, test and the failure seen. A mutant that survives is a missing test: add the test.

Also update the `Authored` docstring, which today says "Both of §14.3's cases are this one call", and any other docstring or comment your change makes false. `design/rules/docstring_rules.md` applies only to exported names.

## The readings

Section 5 of the record names three seams the rulings leave open: where the hot path's framing sits, the test for a `Dual` leaf, and the diagnostics. Take a reading on each, backed by a probe, and on any other unruled seam you meet. For the framing, measure both placements (inside `apply!` around the conversion, and at trim's hosting boundary) against the 0 B pin and inlining, as section 5 asks. Report every reading in this one form:

- the seam;
- the reading taken;
- the alternative rejected, with its reason;
- the probe behind the choice, by path, with its figure;
- the hunks that change under the alternative.

## Running things

- Iterate on the routed subset from the routing table in `code_rules.md`. Expect at least `readers conditions trim linearize`, plus `build` if you add an `AbstractComponent` fixture and `precompile` for the workload. A change in `store.jl` or `leaves.jl` routes to the whole suite.
- Before you report, run the gate once in the worktree, with the exact command `code_rules.md` gives under "The gate". Record the suite's assertion total and compare it with the total at the untouched tip, which you take before your first edit or from a second scratch run. Your report states both totals.
- Any run that may pass 600 s, the gate among them, is launched in the background with its output redirected to a log in the probes directory. End your turn's wait and let the completion notice bring you back. Never write a polling loop. Read test output through `tail` or `rg`, never whole.
- Use `/bin/ls` or `fd`, never bare `ls`. Use `rg`, not `grep`. Julia is 1.13.3 through juliaup; run with `--startup-file=no`.
- The `examples/test` environment needs one `Pkg.instantiate()` if you run it; the gate itself does not.

## Your context

This is a long run. Your context ceiling is 500k tokens and your stopping point is 450k. You cannot see your own usage; the coordinator watches it and will message you as you near the stop. Keep it low yourself: read with `rg` and line ranges, never whole files, `code_rules.md` and the increment's record excepted; keep test output behind `tail`; append to the notes file at each milestone, so that a successor could continue from the worktree and the notes; run the costly probes last. If you are told to stop, or you judge you are near the stop, write the notes, list what remains as handed on, and report.

## Your report

Your final message is the report. Do not write it to a file. Keep it under 30,000 characters. It carries, in this order:

1. The state: done, or what is handed on.
2. The acceptance list, item by item: verdict, the test's name with `file:line`, or the figure with the probe's path.
3. The readings, in the five-part form above.
4. Any conflict with a ruling, with evidence.
5. The shape built: each function added, changed or removed, by file, in a sentence each, and how the step is baked into `Authored`.
6. The measurements: the specialized `apply!` allocation with the framing in place, the seeded write at the default operating point against master, the precompile workload's result, each with how it was measured.
7. The mutants: mutant, test turned red, failure seen, and the patch's path.
8. The gate: the command, pass or fail, the two assertion totals, the log's path.
9. Bookkeeping facts for the coordinator: what the code map's entries for `_convert`, `Authored` and the operating point's write must now say, new diagnostics or fixtures, and anything the record's section 6 misses.
10. What you found out of scope and left alone, and what you could not show.

State failures plainly. A red test, a figure that missed its pin, or an item you could not show goes in the report as such, with the output's last lines.
