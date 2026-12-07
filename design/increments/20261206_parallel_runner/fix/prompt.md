You are the fixer of one increment of Redstone.jl, a Julia package at /Users/miguel/.julia/dev/Redstone.jl. I am the coordinating session. The increment replaced the test suite's serial runner with a driver, `test/runtests.jl`, that runs the test files in parallel worker processes on `Distributed`. It landed as `fcc6aa37`. A cold review found one bug and a few holes, and I have ruled on each. You land the fixes on the real tree as one commit.

## Read first

- `AGENTS.md` (short).
- `design/rules/code_rules.md`, its section "Running the suite" whole, and its "Every file" and "Tests" sections.
- `design/increments/20261206_parallel_runner/notes_parallel_runner.md`, sections 7, 9, 13 and 14. Section 14 is your work order: the rulings C4 to C9.
- `design/increments/20261206_parallel_runner/review/report_1.md`, the review, findings F1 to F5.
- `test/runtests.jl` whole (it is short), and the hunks of `fcc6aa37` in `design/rules/code_rules.md` and `design/code_map.md`.
- The reviewer's folder, `/Users/miguel/.julia/dev/Redstone.jl-worktrees/parallel_runner_review/`: `probes/fix/sigint_fix.patch`, `probes/fix/sigint_check.sh`, `probes/fix/check7_zero_workers.sh`, `probes/driver_checks.sh` (with its check 6), `probes/mutants/` and `probes/sweep.sh`. Read; do not edit there.

## The work

1. **F1 (C4).** Apply the reviewer's `sigint_fix.patch` to `test/runtests.jl` on the real tree, or its equivalent if the comment can say it in fewer words. Probe SIGTERM against the fixed driver, as the reviewer probed it on the landed one. Report whether the hook covers it. If it does not, record that as a limit and do not work around it.
2. **F5 (C8).** Fix the nits:
   - the header comment's "so the costliest files start first", which holds only for a full run;
   - `crashed`'s "after the output above";
   - "1 files on 1 workers", singular for one;
   - an unknown name printed unquoted, so an empty name reads as blank;
   - in `code_rules.md`, "a named set takes that minute and its costliest file", which holds only when the set has no more files than workers, and "`REDSTONE_TEST_WORKERS` sets the count", which is still capped by the files named and floored at one.
   Keep every wording change short and in the style of the surrounding text. If `code_map.md`'s `runtests.jl` entry needs a word for the hook, add it.
3. **The kept checks (C6, C7).** Write the authoritative script as `design/increments/20261206_parallel_runner/fix/driver_checks.sh`. Base it on the reviewer's `probes/driver_checks.sh`, with check 6, and add check 7 (`check7_zero_workers.sh`) and check 8 (`sigint_check.sh`). Its tree, probe-folder and scratch paths come from environment variables, with defaults that name a scratch folder under `/Users/miguel/.julia/dev/Redstone.jl-worktrees/`, so a later run needs no edit. Copy the review's mutant set into `fix/mutants/`: the regenerated M11, M01 to M12, and M14 to M24 as the reviewer has them. Add one mutant that reverts the F1 fix. Mutants that no longer apply to the fixed driver are regenerated against it. Keep `sweep.sh` beside the script if you use it, its paths settable the same way.
4. **Run the checks** on a scratch copy of the fixed tree, under `/Users/miguel/.julia/dev/Redstone.jl-worktrees/parallel_runner_fix/`. All eight must pass on the fixed driver. Then run the full mutant sweep. Every mutant must turn a check red except M15, the accepted survivor (C7). The F1-revert mutant must turn check 8 red, and M20 must turn check 7 red. Keep the summary log in `fix/mutants/summary.log` and the per-check logs of the fixed driver's run in `fix/checks.log`. Copy only logs and scripts into the increment folder, never a tree.
5. **Run the gate** on the real tree through the driver at its defaults, under the gate's flags in `code_rules.md`, after checking `ps` for other `julia` processes. Save its output as `fix/gate.log`. Run the design battery from `design/`: `linkify.jl`, `check_refs.jl`, `check_rows.jl`, `check_glossary.jl --strict`, `check_bold.jl`. Each must exit 0.
6. **Commit** with explicit paths only, never `git add -A`: `test/runtests.jl`, `design/rules/code_rules.md`, `design/code_map.md` if you changed it, and the files you added under `design/increments/20261206_parallel_runner/fix/`. Check `git status` first: if anything else is modified in the tree, leave it alone and say so. The message is exactly `Fix the parallel runner's review findings`, one line, no body, no trailers of any kind.

## Working rules

- The real tree is yours to edit within the paths above. Nobody else edits it while you run. Run nothing else on it while the gate runs.
- Mutant sweeps and check runs go on the scratch copy, never on the real tree.
- Launch every run that may pass 600 s with `run_in_background` and let its completion notice bring you back. No polling loops, no `sleep` loops. Read output through `tail` or grep, never whole.
- Context: your ceiling is 500k tokens, your stopping point 450k. If I message you that you are near it, write your notes, list what remains as handed on, and report what you have. Your running notes go in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/parallel_runner_fix/fixer_notes.txt`.
- Use `/bin/ls` or `fd`, never `ls`: the `eza` alias can hang a finished agent's shell.
- If a fix conflicts with a ruling, or a check cannot be made to pass without a change beyond section 14, stop and report with your recommendation. Do not commit in that case.

## Your report

Your final message is the report, at most 10k characters. Do not write it to a file. It holds: the commit hash and its files; each ruling C4 to C9 and what you did; the SIGTERM verdict; the checks' results on the fixed driver; the mutant table with any survivor; the gate's total, wall time and conditions; the battery's verdict; anything left undone.
