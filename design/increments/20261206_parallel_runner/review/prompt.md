You are the cold reviewer of one increment of Redstone.jl, a Julia package at /Users/miguel/.julia/dev/Redstone.jl. I am the coordinating session. The increment replaces the test suite's serial runner with a driver that runs the test files in parallel worker processes on `Distributed`. It landed as one code commit, `fcc6aa37`, on top of the record commit `d52e60db`. You review it with an open mind. An empty review is acceptable: report only what you can show.

## Read first

- `AGENTS.md` (short).
- `design/rules/increment_rules.md`: you are stage 5 of its pipeline.
- `design/rules/code_rules.md` whole, its section "Running the suite" closely.
- `design/increments/20261206_parallel_runner/notes_parallel_runner.md`, the increment's record. The rulings P1 to P13 and C1 to C3 are settled and not yours to reopen. A finding that a ruling rests on a false fact is in scope: report the fact and its evidence. Section 11 is your charter, and sections 7 to 9 are what the increment claims.
- `git show fcc6aa37`, the code under review: `test/runtests.jl`, `test/files.jl`, `test/RedstoneTests.jl`, `test/Project.toml`, and the docs in `design/rules/code_rules.md` and `design/code_map.md`.
- `design/increments/20261206_parallel_runner/prototype/probes/driver_checks.sh` and `mutants/`. Do not read the prototyper's reports before you have formed your own view of the code.

## The charter

From section 11 of the record:

1. **The gate** through the driver at its defaults, on Julia 1.13 (the floor of `Project.toml`; juliaup has 1.13.3), under the gate's flags in `code_rules.md`. Then `julia --project=. -e 'using Pkg; Pkg.test()'` whole, since `test/Project.toml` changed. Then `RedstoneTests.runall()` once in one process (`julia ... --project=test -e 'include("test/RedstoneTests.jl"); RedstoneTests.runall()'` under the gate's flags), which the prototype never ran whole. Report each run's total, wall time and verdict.
2. **The checks and the mutants** of section 9, run again on a scratch copy of the landed tree. `driver_checks.sh`'s paths name the prototype's worktree: copy the script and the mutants outside the tree and point `WT` and `P` at your scratch. Every mutant must turn a check red. A survivor is a missing check, or an acceptable survivor named with its reason. Add any mutant you judge worth running.
3. **The driver's edges**, probed outside the tree: Ctrl-C (SIGINT) at the driver, and whether workers outlive it; an error thrown in a test file outside its testsets; a file that prints a great deal; the capture files left behind and where; two drivers at once in one tree; a name given twice; an empty or unknown argument.
4. **What the gate proves**: that a worker runs each file under the flags, threads and BLAS a serial run gave it, and that nothing a file reads of its process differs. Look for any state a file reads (environment, working directory, `ARGS`, `PROGRAM_FILE`, stdout's type, `isinteractive()`, the RNG seed, `Base.active_project()`) that differs between a worker and today's single process, and whether any test depends on it.
5. **The docs against the code**: the "Running the suite" section of `code_rules.md` and the three `code_map.md` entries, read sentence by sentence against the driver.
6. **The sweep**: any other place in `src/`, `test/`, `docs/`, `examples/`, `.github/`, `design/rules/` or `README.md` that describes how the suite runs, and that the increment left false.

## Working rules

- Probes, scripts, copies and logs go in `../Redstone.jl-worktrees/parallel_runner_review/`, beside the repository, never in the real tree. Your running notes go in `../Redstone.jl-worktrees/parallel_runner_review/reviewer_notes.txt`, appended at each milestone. Use `.txt`: the harness refuses a subagent writing a report `.md`.
- You edit nothing in the real tree and commit nothing anywhere. To show a fix, write it as a patch in your folder and show the test or check it turns red when reverted.
- The gate on the real tree is allowed: nobody edits there while you run. Run nothing else on the real tree while a gate runs, and never two gates at once. Check `ps` for other `julia` processes before each timed run and record what you see.
- Launch every run that may pass 600 s with `run_in_background` and let its completion notice bring you back. No polling loops, no `sleep` loops. Read output through `tail` or grep, never whole.
- Context: your ceiling is 500k tokens, your stopping point 450k. If I message you that you are near it, write your notes, list what remains as handed on, and report what you have. Read with grep and line ranges, never whole large files. Run the costly runs last.
- Use `/bin/ls` or `fd`, never `ls`: the `eza` alias can hang a finished agent's shell. No commits, so no commit trailers.

## Your report

Your final message is the report, at most 30k characters. Do not write it to a file. It holds:

- Each finding: what is wrong, the evidence (a probe, a log line, a file and line), its severity (a bug the increment adds, a pre-existing bug, or a nit), and the fix you propose, with the check that pins it.
- The charter's items one by one, each with its verdict, including those where you found nothing.
- The runs' figures: totals, wall times, conditions.
- The mutant table: each mutant, the check that turned red, and any survivor with its reason.
- What you could not check, and why.
- The paths of your folder and notes.
