You are the prototyper of one increment of Redstone.jl, a Julia package at /Users/miguel/.julia/dev/Redstone.jl. I am the coordinating session. The increment is item 1 of `design/increments/roadmap_test_suite.md`: the test gate runs its files in parallel processes. You build it whole in a scratch worktree, measure it, and report back. You never edit, commit in, or run tests in the real tree.

## Read first

- `AGENTS.md` (short).
- `design/rules/increment_rules.md` whole: you are stage 1 of its pipeline. Its sections "The prototype and its probes" and "Running agents" bind you.
- `design/rules/code_rules.md` whole, its section "Running the suite" closely.
- `design/increments/roadmap_test_suite.md`: the section "Item 1: the parallel runner", the rulings R1 to R4, the open decisions and the risks.
- `design/increments/20261206_parallel_runner/notes_parallel_runner.md`, the increment's rulings so far (P1, P2). Read it, do not edit it.
- `design/reports/20261206_test_suite_audit/README.md`, by its heading outline, for the per-file times. Read only the sections you need.
- `design/code_map.md`: only the entries for `test/runtests.jl`, `test/RedstoneTests.jl`, `test/repl.jl`, `test/utils.jl`, `test/Project.toml` and anything they point to. Find them by grep.
- `test/runtests.jl`, `test/RedstoneTests.jl`, `test/Project.toml`, `.github/workflows/CI.yml`, `.github/workflows/Coverage.yml`.

## Ruled

- P1: the item runs the pipeline.
- P2: the runner is a driver of the suite's own on the `Distributed` standard library. `ParallelTestRunner.jl` is rejected (the notes give the reasons). You may borrow two of its ideas if your measurements call for them: a default worker count bounded by free memory (it assumes 2 GiB per worker), and replacing a worker whose resident memory passes a limit.
- R4 of the roadmap: processes, not threads in one process.

Everything else in the roadmap's item 1 is proposed, not ruled. Where you depart from it, that is a reading to report.

## Setup

- `git worktree add ../Redstone.jl-worktrees/parallel_runner -b proto-parallel-runner 6639595c` from the real tree. Copy the root `Manifest.toml` in. Adding `Distributed` to `test/Project.toml` needs `Pkg.resolve()` under `--project=test` *in the worktree*, never in the real tree.
- Probes, logs and scripts go in `../Redstone.jl-worktrees/parallel_runner_probes/`. Your running notes go in `../Redstone.jl-worktrees/parallel_runner_probes/prototyper_notes.txt`, appended at each milestone. Use `.txt`: the harness refuses a subagent writing a report `.md`.
- Do not commit in the worktree. Its `git diff` is the patch.

## What to build

- `test/runtests.jl` becomes the driver. It never loads Redstone. It starts the workers, keeps a queue of file names with the longest first (the audit's per-file times, or a fixed order you justify), hands the next name to whichever worker is free, prints each file's summary as it completes, sums the counts (pass, fail, error, broken) into the suite's assertion total, prints that total, and exits nonzero if any file failed or errored. A file that crashes its worker is a failure that names the file. It does not hang the run.
- `test/RedstoneTests.jl` gains `run_file(name)`: today's `live`, with the output captured and the counts returned as plain data. The suite's assertion total must equal today's. `code_rules.md` reads that total to detect test loss, so measure today's total at `6639595c` and report both. `runall`, `runonly` and the per-file functions such as `test_trace()` stay usable from a REPL, and `test/repl.jl` keeps working.
- Every scripted run goes through the driver, a named subset included (`julia --project=test test/runtests.jl roster devices trace`). This is the runner's reach. It is a proposal, so report it as a reading with its cost.
- **Flag forwarding.** The gate's command and the CI workflows should stay as they are. The driver gives each worker its own flags (from `Base.julia_cmd()` or equivalent) and its environment (`JULIA_LOAD_PATH="@"`). The gate command is in `code_rules.md`. Confirm from inside a worker that it runs with `--check-bounds=yes`, `--depwarn=yes`, `--warn-overwrite=yes`, `--startup-file=no`, the test project, the `@` load path and the intended thread count. Under `--code-coverage=@.` the workers must be instrumented too.
- The default worker count derives from the hardware: CI runs Linux and Windows on 4 virtual cores, and this machine has 10 cores and 16 GB. An override, by environment variable or argument, is fine if you need one for the measurements. Say whether it should stay.
- Draft the matching changes to `design/rules/code_rules.md`'s "Running the suite" and to `design/code_map.md`'s entries in the worktree, in the style of the surrounding text. They are part of the patch. Do not run the design battery. I will.

## What to measure

Timing runs must not overlap each other. Before each one, check `ps` for other `julia` processes on the machine (other sessions may run gates) and record the load you see. All runs use the gate's flags unless a measurement says otherwise.

1. A baseline: today's gate at `6639595c`, run serially in the worktree before your changes (or from a second clean worktree): its wall time and assertion total.
2. The gate's wall time at 2, 4 and 6 workers.
3. Threads: each worker at `-t auto` against the threads split among the workers (for example `-t 2` each at four workers). The device tests (`devices`, `trace`, `lifecycle`) are where strain would show first. Report any failure or flake.
4. Order dependence: run the queue in at least two orders (longest first and a reversed or shuffled order), and report any file that passes only after another.
5. **Reuse against a fresh process per file.** With reuse, one worker runs several files in turn: shared compilation is paid once per worker, but order dependence stays possible. With a fresh process per file, order dependence is gone and each file recompiles the shared paths. Measure both at your best worker count: wall time and total CPU time.
6. The CPU time the workers' shared compilation adds: total CPU across all processes against the baseline's.
7. Peak resident memory per worker, and the machine's free memory during the run, at four and six workers.
8. A single named file (`leaves` or another short one) through the driver against today's `runonly`: wall time.
9. Coverage: a short run over two or three files under `--code-coverage=@.`. Check that each worker writes its own `.cov` files and that CoverageTools (what `julia-processcoverage` uses) merges them into one count per line, summed across processes. Use a temporary environment for CoverageTools and keep it out of the project files. Windows and CI cannot be checked here. Say what remains for CI.

The full gate takes about 16 minutes serially. Launch every run that may pass 600 s with `run_in_background` and let its completion notice bring you back. No polling loops, no `sleep` loops. Read test output through `tail` or grep, never whole. Run the costly measurements last, once the driver is right.

## Your report

Your final message is the report, at most 30k characters. Do not write it to a file. It holds:

- The shape built: the files changed and the patch's size, the driver's structure in a few lines, and what a run prints.
- Every reading on a seam the roadmap or this prompt left open. Give each in one form: the seam, the reading taken, the alternative rejected, the probe behind the choice, and the hunks that change under the alternative. Expect at least these seams: reuse or a fresh process per file; the default worker count and threads per worker; the runner's reach; the queue's order; how a crashed worker is reported; whether to borrow memory-based recycling.
- The measurements as a table, each with its run's conditions (worker count, threads, load seen). Give figures, not logs.
- The assertion totals, before and after.
- Anything that failed, flaked, or passed only in one order, and what you did about it.
- What remains unchecked: CI, Windows, and anything else.
- The paths of the worktree, the probes and your notes.

## Working rules

- Context: your ceiling is 500k tokens, your stopping point 450k. If I message you that you are near it, write your notes, list what remains as handed on, and report what you have. Read with grep and line ranges, never whole large files.
- Use `/bin/ls` or `fd`, never `ls`: the `eza` alias can hang a finished agent's shell.
- No git commits anywhere, so no commit trailers either. Never touch the real tree's files, index or branches beyond `git worktree add`.
- If a design question blocks you, stop and report it with your recommendation rather than guessing. A question you can settle by measurement is not blocking: measure it and report the reading.
