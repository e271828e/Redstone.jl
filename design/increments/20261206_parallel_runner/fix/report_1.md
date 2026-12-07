## Report: the parallel runner's review fixes

All of section 14's rulings are done and committed as one commit. Nothing is pushed.

**Commit:** `27d236b1`, "Fix the parallel runner's review findings". One line, no trailers. I staged explicit paths only, and the tree is clean afterwards; nothing else was modified when I started.
- `test/runtests.jl`
- `design/rules/code_rules.md`
- `design/code_map.md`
- `design/increments/20261206_parallel_runner/fix/`:
  - scripts: `driver_checks.sh`, `sweep.sh`, `sigterm_probe.sh`
  - logs: `checks.log`, `gate.log`, `sigterm.log`
  - `mutants/` (21 patches plus `summary.log`)

### The rulings

- **C4 (F1), done.** I applied the reviewer's patch to `test/runtests.jl`: a `const BUSY = Dict{Int,Base.Process}()`, an `atexit` hook that SIGKILLs the processes in it, and `BUSY[pid] = Distributed.worker_from_id(pid).config.process` / `delete!(BUSY, pid)` around the remote call. The comment is reworded to two lines: "`addprocs` detaches the workers, so Ctrl-C reaches the driver alone; its exit kills a worker busy in a file, which would otherwise run on to the file's end." In `code_map.md`, the `runtests.jl` entry gains a bullet for `BUSY` and its hook.
- **C5, nothing to do.** No docs change, as ruled.
- **C6, done.** `fix/driver_checks.sh` holds checks 1–6 from the review, plus check 7 (zero override) and check 8 (SIGINT). Its paths come from `CHECKS_TREE`, `CHECKS_PROBES` and `CHECKS_SCRATCH`. The defaults are under `Redstone.jl-worktrees/parallel_runner_fix/`. Mutants are applied at fuzz 0.
  - The greps follow the new wording: `no tests named "leavs"`, `Running 2 files on 1 worker,`, `Running 1 file on 1 worker,`.
  - **Check 8 differs from the reviewer's draft.** The driver's stdout to a file flushes only at exit, so the log cannot be waited on. My first version waited on the `Running` line and failed for that reason alone (the first full run: checks 1–7 green, 8 red). Check 8 now sends SIGINT 90 s after launch, as the reviewer timed it. It records the driver's `--worker` children (`pgrep -P`), not a machine-wide pattern.
  - Check 8 asserts five things: status 130; at least one worker at the moment of the signal; none alive 5 s later; a `Running` line in the log, which proves startup ended before the signal; and no total line.
  - `sweep.sh` sits beside the script, with its paths settable the same way.
- **C7, done.** I copied the review's mutants into `fix/mutants/`: M01–M12 (M11 regenerated) and M14–M18, M20, M23, M24.
  - Seven no longer applied at fuzz 0 to the fixed driver, and I regenerated them against it: M03, M04, M08, M11, M15, M16 and M24.
  - The added mutant is `M25_busy_workers_not_killed`, a full revert of the F1 fix.
- **C8, done.** Each nit is fixed as follows:
  - **The header comment** now says the queue is "all of `FILES`, the costliest first, or the named files in the order given".
  - **`crashed`** no longer says "after the output above".
  - **Singular for one:** a helper `counted(n, noun)` handles it in the `Running` line and the total line, which had the same "1 files" problem.
  - **Unknown names** print through `repr`, so an empty name shows as `""`.
  - **`code_rules.md`** now says the worker count is "never more than the files named and never fewer than one; `REDSTONE_TEST_WORKERS` replaces the first two bounds". It also says "a named set no larger than the worker count takes that minute and its costliest file". The paragraph is rewrapped.
- **C9, nothing to do here.** It is an after-push item for the coverage job. It stays open on the record and needs no code.

### SIGTERM verdict: the hook covers it

I ran `fix/sigterm_probe.sh` (check 8's setup, with SIGTERM) on the fixed driver:
- The driver exits with 143.
- Both workers, the busy `library` one and the idle one, are gone at +5 s and still gone at +30 s.
- Julia runs the `atexit` hooks on SIGTERM. Our hook is registered after `Distributed`'s, so it runs first.
- `Distributed`'s own "Forcibly interrupting busy workers" warning still prints at exit. It comes from its own hook, as the reviewer noted.

The driver's own log for this probe was lost when I cleared the probe logs before the sweep. `fix/sigterm.log` keeps the probe's output, which includes the driver's `Running`, `signal 15` and warning lines.

### The checks on the fixed driver

All eight pass. This is the sweep's first run, whose verdicts and per-check logs are in `fix/checks.log`. The `clean` total is 283. Before that, I ran check 8 alone: green on the fixed driver, and red on M25 (status 130, the busy worker alive, the idle one gone).

### Mutant sweep

The sweep ran from 06:54 to 09:41, 9996 s, on the scratch copy. Its log is `fix/mutants/summary.log`.

| mutant | turns red |
|---|---|
| M01 | failure, crash |
| M02 | crash |
| M03 (regenerated) | failure, crash |
| M04 (regenerated) | name |
| M05, M06, M07 | flags, order |
| M08 (regenerated) | crash |
| M09 | crash |
| M10 | failure |
| M11 (regenerated) | crash, flags, clean, order |
| M12 | clean |
| M14 | order |
| **M15 (regenerated)** | **survives: the accepted survivor (C7)** |
| M16, M24 (both regenerated) | order |
| M17, M18 | order |
| M20 | zero (check 7) |
| M23 | clean, zero |
| M25 (F1 revert) | sigint (check 8) |

No patch failed to apply. No worker was left running after the sweep.

### Gate

The gate ran on the real tree through the driver at its defaults, under `code_rules.md`'s flags, at 06:46, with no other Julia process running.
- **Result:** 12285 of 12285 assertions passed, exit 0. Wall time 488 s; the driver's total is 487.4 s.
- **Setup:** 4 workers on `--threads=10,1 --warn-overwrite=yes`, with 63.1 s of startup. `JULIA_NUM_THREADS=auto` comes from the shell profile and `-t auto` overrides it.
- **Slowest files:** library 424 s, build 101 s, linearize 72 s, trim 66 s, executor 48 s.
- **Log:** `fix/gate.log`.

### Battery

Run from `design/` after the docs edits: `linkify.jl` (no change), `check_refs.jl`, `check_rows.jl`, `check_glossary.jl --strict` and `check_bold.jl` all exit 0.

### Left undone or open

- `notes_parallel_runner.md` and `pending.md` are untouched, since my brief did not list them. Section 9 of the notes still describes the prototype's five checks, so recording the fix's landing is yours.
- C9 is still an after-push item.
- On Windows, the hook's `kill(::Process, SIGKILL)` is untested, as in the review.
- Scratch, notes and the full per-mutant logs: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/parallel_runner_fix/`, notes in `fixer_notes.txt` there.
