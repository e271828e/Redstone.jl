## Revision round: report

All five items are done in the same worktree. The gate is green at 12285 assertions in 476 s. 12 of the 13 mutants turned a check red. The one survivor exposed a test that could never decide anything, and I removed it from the driver. That is the only change beyond your list. Nothing was committed and the real tree was not touched.

### What changed
- **Reading 8, reversed.** `start_workers` now calls `addprocs(n; exeflags = worker_flags(), enable_threaded_blas = true)`, with a one-line comment saying `Distributed` would otherwise pin a worker's BLAS to one thread.
  - `flags_probe.jl` now starts its worker through `start_workers(1)` and prints BLAS threads on both sides. Driver `blas=4`, worker `blas=4`, `OPENBLAS_NUM_THREADS` unset in the worker, threads (10,1) on both, run with `JULIA_NUM_THREADS` unset.
  - My drafts said nothing about BLAS, so I added one sentence to each:
    - In the gate paragraph of `code_rules.md`: "The driver keeps the workers' BLAS threaded, which `Distributed` would pin to one thread."
    - In the `start_workers` bullet of `code_map.md`.
- **`runonly`'s docstring** now says "about 55 s". I left the P13 sentence in `code_rules.md` alone.
- **Dead-worker test simplified, after the survivor.** The driver now replaces a worker on `pid ∉ workers()` alone, with a comment that `Distributed` drops a dead worker from `workers()` before its call throws.
  - In Distributed's source, `deregister_worker` removes the pid from `pg.workers` at `cluster.jl:1160`, before it closes the pending calls with `ProcessExitedException` at `cluster.jl:1203`.
  - So the old `result isa ProcessExitedException ||` clause could never decide anything; mutant M13 below confirms it.
- **Patch refreshed:** `parallel_runner_probes/parallel_runner.patch`, 6 files, +211 −61.

### The gate
- Defaults: 4 workers, threads 10,1 each, under the gate's flags.
- No other Julia process was running; load average was 3.22 before and 4.53 after.
- **12285 assertions, all passed, wall 476 s.** CPU (sampled) 1510 s, startup 62 s, `library` 412 s.
- Peak resident memory per worker reached 2.86 GiB at most, 5.43 GiB summed.

### The checks: `parallel_runner_probes/driver_checks.sh [mutant.patch]`
- It works on a scratch copy at a fixed path, `parallel_runner_probes/scratch_tree`, so Redstone's compile cache stays valid between runs.
- Before each check it restores `test/` from the worktree, applies the optional mutant, and plants one fault at the head of `test_declare`.
- Every driver run is bounded by a 420 s `perl alarm`, and runs with `JULIA_NUM_THREADS` unset, so a worker that lost the thread flag would differ from the driver.

On the final driver, all five pass (`mutants/final_checks.log`):

| check | asserts |
|---|---|
| failure | a planted `@test false`: exit 1, the line `Failed: declare`, total shows 1 failed and assertions = passed + 1 |
| crash | a planted `_exit(3)`, 1 worker, `declare leaves`: exit 1, `Failed: declare` alone, `leaves` summary present, 0 failed / 1 errored, no timeout |
| name | `leavs`: exit nonzero, no `Running` line, "no tests named leavs", done in about 1 s |
| flags | a line printed from inside the worker (check-bounds, depwarn, warn-overwrite, startup-file, threads default/interactive, BLAS threads, `LOAD_PATH`, project) equals the same line from a plain process under the gate's flags: `1 1 1 2 10 1 4 @ <scratch>/test/Project.toml` |
| clean | `declare leaves`: exit 0, `Running 2 files on 2 workers`, two summaries, total 283 = the sum of the two files' passes, 0 failed / 0 errored |

### Mutant sweep: `parallel_runner_probes/mutants/`
The sweep ran from 02:01 to 02:58 at load average 3.1. Each mutant was applied alone to the scratch copy, which was restored before every check. The patches are `M*.patch`, the log is `summary.log`, and per-run logs are in `logs/`.

| mutant | checks that went red |
|---|---|
| M01 drop `exit(1)` | failure, crash (exit 0) |
| M02 skip replacing a dead worker | crash (`leaves` also errored, 2 errored). Regenerated against the final driver and rerun: still red |
| M03 sum only the passes | failure, crash (0 failed / 0 errored in the total) |
| M04 drop the name check | name (workers started, 60 s) |
| M05 drop `--warn-overwrite` forwarding | flags |
| M06 drop `enable_threaded_blas` | flags (worker BLAS 1 against 4) |
| M07 drop thread forwarding | flags |
| M08 a crash counts as 0 errors | crash (exit 0) |
| M09 the failed list ignores errors | crash (exit 0) |
| M10 `run_file` drops the failure count on `TestSetException` | failure (exit 0, 0 failed) |
| M11 the driver never prints a file's output | crash, flags, clean |
| M12 no cap at the number of files | clean (4 workers for 2 files) |
| M13 dead worker detected by membership only | **survivor**: Distributed removes the worker from `workers()` before the call throws (`cluster.jl:1160` before `:1203`). The driver now uses exactly this, and the patch is kept as `retired_M13_death_by_membership_only.patch` |

### Not pinned
- The default worker-count formula, `min(Sys.CPU_THREADS, total_memory ÷ 4 GiB)`: its result depends on the hardware. The cap at the number of files is pinned by M12.
- The `Slowest` line.
- A hang inside a file: there is still no per-file timeout.
- CI and Windows, as before.

### Paths
- Worktree: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/parallel_runner`
- Probes: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/parallel_runner_probes/`
  - `driver_checks.sh`, `mutant_sweep.sh`, `final_checks.sh`, `flags_probe.jl`
  - `mutants/`, `final_round2.*`, `parallel_runner.patch`
- Notes: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/parallel_runner_probes/prototyper_notes.txt`
