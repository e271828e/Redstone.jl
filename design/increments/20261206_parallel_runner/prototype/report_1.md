## The parallel runner: prototyper's report

The prototype is complete and was measured in its scratch worktree. The final gate, at the driver's defaults, finished green with 12285 assertions in 496 s, against 1014 s serially. Nothing was committed and the real tree was not touched. The design battery has not been run.

## 1. What was built

The patch adds 206 lines and removes 59 across six files (`git diff`, with `test/files.jl` marked intent-to-add in the worktree's index). A copy is at `parallel_runner_probes/parallel_runner.patch`.

- `test/runtests.jl` is now the driver, on `Distributed`, and never loads Redstone:
  - `worker_flags()` gives each worker `--threads=<default>,<interactive>`, copied from the driver's own thread layout, plus `--warn-overwrite=yes` when the driver has it. `Base.julia_cmd()` drops exactly these two. It carries the others: check-bounds, depwarn, startup-file, coverage.
  - `Distributed` itself passes on `JULIA_LOAD_PATH`, built from `LOAD_PATH` so `@` survives, and `JULIA_PROJECT`.
  - `worker_count(n)` is `min(Sys.CPU_THREADS, total_memory ÷ 4 GiB)`, capped by the number of files. `REDSTONE_TEST_WORKERS` overrides it.
  - `start_workers(n)` runs `addprocs` and then `@everywhere pids include(RedstoneTests.jl)`, which excludes process 1.
  - `main(names)` first checks the names against `FILES`, so a typo costs no run. It keeps a queue: one `@async` loop per worker pops the next name and calls `remotecall_eval(Main, pid, :(RedstoneTests.run_file(name, path)))`. When the call returns, the driver prints the file's captured output whole.
  - If the call throws, the file becomes `crashed(...)`: one error, named. If the worker died (`ProcessExitedException`, or no longer in `workers()`), a fresh worker takes the rest of the queue.
  - `total()` prints the summed counts and the five slowest files, and the script calls `exit(1)` if any file failed or errored.
- `test/files.jl` is new: `const FILES`, the 30 file names, costliest first by the audit's times. Both `RedstoneTests.jl` and the driver include it, so the list lives in one place.
- `test/RedstoneTests.jl`:
  - `test_function(name)` resolves a name to its test function, shared by all three runners.
  - `runall()` now loops over `FILES`, so it runs in cost order rather than source order.
  - `runonly` uses `test_function`, and its docstring now calls it the in-process loop.
  - `run_file(name, path)` runs the file as a root `@testset` with stdout and stderr redirected to `path`. It returns `(; name, pass, fail, error, broken, seconds)`, taken from `Test.get_test_counts`, or from the `TestSetException` that a root testset throws when it did not pass.
  - `live`, the `test_*()` functions and `test/repl.jl` are unchanged.
- `test/Project.toml` gains one line, `Distributed`, added by `Pkg.add` in the worktree. Pkg also re-sorted `Redstone`; I put it back by hand so the diff is one line.
- `design/rules/code_rules.md`, section "Running the suite", is drafted:
  - the driver paragraph;
  - the module paragraph, including that a new file must be named in `FILES`;
  - startup cost: about a minute per worker, and `library` sets the floor;
  - the assertion total is the driver's `Redstone:` line;
  - which flags workers inherit;
  - each worker writes its own `.cov` files and CoverageTools sums them;
  - each worker takes the driver's thread layout whole.
- `design/code_map.md` has three drafted entries: `test/files.jl`, `test/RedstoneTests.jl` and `test/runtests.jl`. Before this, none of the three had an entry.

A run prints:
```
Running 30 files on 4 workers, `--threads=10,1 --warn-overwrite=yes` each, after 66.1 s of startup
Test Summary: | Pass  Total  Time
trim          |  341    341  47.7s
...
Redstone: 12285 assertions, 12285 passed, 0 failed, 0 errored, 0 broken, in 30 files and 494.4 s
Slowest, from its call to its result: library 428 s, build 101 s, linearize 72 s, trim 67 s, executor 49 s
```
On a failure:
- the file's block holds the "Test Failed" and "Error During Test" reports, the expanded summary and Test's RNG line;
- the run ends with `Failed: declare` and exits 1.

The CI workflows and the gate command are unchanged.

## 2. Readings on the open seams

Each seam gives the reading taken, the alternative rejected, the probe behind it, and the hunk that would change.

**1. Reuse a worker, or start a fresh process per file.**
- Taken: reuse. Each worker loads the suite once and runs files one after another.
- Rejected: a fresh process per file.
- Probe, at 4 workers:
  - Reuse took about 480–500 s and about 1480–1560 s of CPU.
  - A fresh process per file took 876 s and 3320 s of CPU, because loading `RedstoneTests` costs 55 s of CPU in each process, and 33 processes paid it.
  - The fresh-process run passed every file, so no file depends on what ran before it in its process. That removes the reason for paying the cost.
- Hunk: in `main`'s loop, after each file, `rmprocs(pid)` and, if the queue is not empty, `pid = only(start_workers(1))`. The prototype had this behind `REDSTONE_TEST_FRESH`, which I removed.

**2. Default worker count.**
- Taken: `min(Sys.CPU_THREADS, total_memory ÷ 4 GiB)`. That gives 4 here (10 cores, 16 GB) and 4 on the CI runners, assuming 4 vCPU and 16 GB on both Linux and Windows.
- Rejected:
  - Sizing by free memory, as ParallelTestRunner does at 2 GiB per worker. On macOS `Sys.free_memory()` read 1.4 GiB out of 16, because it leaves out inactive pages, so it would starve the workers.
  - Counting cores alone. At 10 cores that means more workers, which only adds contention today.
- Probe, wall time: 2 workers 578 s, 4 workers 477 / 485 / 496 s, 6 workers 528 s. At 6, `library` slowed from 387 to 452 s and CPU rose to 1958 s.
- Floor: `library` alone is about 413–428 s in one worker, plus about 63 s of startup. So 3 or 4 workers already reach the floor until the library is split (item 2). The highest peak resident memory of any worker was 4.1 GiB, at 2 workers, which is where the 4 GiB per worker comes from.
- Hunk: the one-line default in `worker_count`.
- I recommend keeping `REDSTONE_TEST_WORKERS`. Peer sessions run gates on this machine, the memory rule cannot see them, and the count will want raising after the split.

**3. Threads per worker.**
- Taken: each worker gets the driver's whole layout, so 10,1 under `-t auto` here and 4,1 on CI.
- Rejected: dividing the threads among the workers.
- Probe, at 4 workers: `-t auto` each took 477 s; `2,1` each took 485 s with 1455 s of CPU. Both runs were green, and the device files took the same time (devices 15.1 vs 15.3 s, trace 35.7 vs 35.7, lifecycle 13.0 vs 13.2). Nothing flaked in any run.
- Reason: at `2,1` the device tests take their `nthreads() < 3` branch, so splitting would change which branches the gate exercises. With the whole layout, every file sees the same layout it saw in one process.
- `-t 1` through the driver gives `--threads=1,0`; `devices trace lifecycle` passed green (1410 assertions).
- Hunk: in `worker_flags`, `nthreads ÷ worker count`, which needs the count passed in.
- I removed the probe-only `REDSTONE_TEST_THREADS`. `julia -t N test/runtests.jl` already sets the workers' threads.

**4. The runner's reach.**
- Taken: every scripted run goes through the driver, a named subset included.
- Rejected: running a named subset in-process through `runonly`.
- Probe: `leaves` alone took 62.4 s wall and 65.9 s CPU through the driver, against 58.8 s and 60.7 s through `runonly` in one process. So a single file costs about 3.6 s more.
- Not measured: the gain on a routed subset. I estimate that a subset of N files takes roughly startup plus its slowest file, rather than startup plus the sum.
- Hunk, last line of `runtests.jl`: `isempty(ARGS) ? main(FILES) : (include("RedstoneTests.jl"); RedstoneTests.runonly(ARGS...))`. That gives two mechanisms, and subsets lose parallelism.

**5. Queue order.**
- Taken: the fixed list `FILES` in `test/files.jl`, costliest first by the audit. Named files run in the order given.
- Rejected:
  - Re-sorting named subsets by cost.
  - Storing the list inside `RedstoneTests` and fetching it from a worker. The driver could then neither check names nor size its worker count before starting workers.
- Probe: longest-first took 477 s, shuffled 566 s, reversed 604 s (`library` last). A stale order costs wall time and never a test.
- The new `Slowest` line shows when the order needs updating.
- A consequence to note: `runall()` now runs in cost order, since `FILES` is the only list.

**6. How a crashed worker is reported.**
- Taken: the file counts as one error, named, with the `ProcessExitedException`. A fresh worker takes the rest, and the run exits 1.
- Probe: I planted `_exit(3)` at the top of `test_declare`:
  - With 1 worker (`declare leaves`), the replacement ran `leaves`.
  - With 2 workers (`declare leaves bindings roster`), 384 passed and 1 errored, with `Failed: declare`.
  - The run did not hang either time.
- Known limit: whatever the dead file printed before dying is lost, because the capture goes to a buffered `IOStream` that `_exit` never flushes. `Distributed` also prints "Worker 2 terminated" and a short EOFError trace.
- Alternative: redirect into a `Pipe`, with a worker task that copies to the file and flushes each chunk. That is about six more lines in `run_file`. Not built.
- Departure from your prompt: `run_file` takes the capture path from the driver, `run_file(name, path)`, instead of `run_file(name)` returning the text. The driver can then print the output even when the call throws outside the tests.

**7. Memory-based recycling (replacing a worker past an RSS limit).**
- Taken: not borrowed.
- Probe:
  - The highest peak per worker was 4.1 GiB, at 2 workers; at 4 workers it was 2.6–3.3 GiB.
  - The summed resident memory of all Julia processes never passed 6.2 GiB.
  - Free plus inactive memory never fell below 2.4 GiB, and that low was at 6 workers.
- Hunk: in `main`'s loop, read the worker's `Sys.maxrss()` after each file and recycle it the same way a dead worker is replaced.

**8. BLAS threads in workers.**
- Taken: `Distributed`'s default, `OPENBLAS_NUM_THREADS=1`.
- Rejected: `enable_threaded_blas = true`.
- Probe: the full gate is green. Nothing in the suite reads the BLAS thread count, and its matrices are small.
- Hunk: add `enable_threaded_blas = true` to `addprocs`.

**9. Output colour.**
- Taken: the captured summaries print without colour.
- Rejected: wrapping the capture in an `IOContext` with colour on. `redirect_stdio` does not accept one.
- Probe: none. This only shows in a terminal; CI logs have no TTY.

## 3. Measurements

All runs were on an Apple M4 (10 cores, 16 GB) with Julia 1.13.3, the gate's flags and the worktree at `6639595c` plus the patch. No other Julia process ran during any of them. The background load came from Transmission, a macOS storage extension and WindowServer. "CPU" is the sum, over all Julia processes, of the last cumulative CPU time sampled every 5 s. I sampled because `/usr/bin/time` misses workers the driver never reaps; where both methods worked (the fresh run) they agree, 3320 against 3398 s. The baseline's CPU comes from `/usr/bin/time`.

| run | workers | threads each | load before | wall, s | CPU, s | peak RSS per worker, GiB | summed RSS, GiB | min free+inactive, GiB | assertions |
|---|---|---|---|---|---|---|---|---|---|
| baseline, serial, today's runner | 1 process | 10,1 | 2.66 | 1014 | 1155 | 5.23 (one process) | 5.23 | 3.82 | 12285 |
| longest first | 2 | 10,1 | 2.12 | 578 | 1253 | 4.10, 2.95 | 5.52 | 3.11 | 12285 |
| longest first | 4 | 10,1 | 2.02 | 477 | not sampled | 2.89, 2.24, 1.34, 1.32 | 5.29 | 3.38 | 12285 |
| longest first | 6 | 10,1 | 4.97 | 528 | 1958 | 2.10 … 0.82 | 4.77 | 2.39 | 12285 |
| threads split | 4 | 2,1 | 3.15 | 485 | 1455 | 3.26, 2.23, 1.60, 1.37 | 5.38 | 3.34 | 12285 |
| reversed order | 4 | 10,1 | 3.16 | 604 | 1476 | 2.62, 2.36, 1.61, 1.45 | 6.16 | 3.49 | 12285 |
| shuffled (Xoshiro(20261207)) | 4 | 10,1 | 2.37 | 566 | 1503 | 2.86, 2.38, 2.16, 1.72 | 5.72 | 3.39 | 12285 |
| fresh process per file | 4 | 10,1 | 2.68 | 876 | 3320 | 3.67 max, 33 processes | 5.97 | 4.39 | 12285 |
| final, defaults | 4 (derived) | 10,1 | 3.58 | 496 | 1559 | 2.89, 2.30, 1.38, 1.22 | 5.39 | 3.29 | 12285 |
| `leaves` via the driver | 1 | 10,1 | 3.0 | 62.4 | 65.9 | | | | 219 |
| `leaves` via `runonly` | 1 process | 10,1 | 3.0 | 58.8 | 60.7 | | | | 219 |
| coverage: `leaves declare store` | 3 | 10,1 | 3.2 | 81 | | | | | 397 |

Other figures:
- **Startup** (all workers loading `RedstoneTests` at once) takes 56–74 s. One process loading it alone takes 54.7 s; `using Redstone` takes 0.3 s.
- **CPU added by the workers' duplicated compilation**, against the baseline's 1155 s:
  - +98 s at 2 workers;
  - +320 to +400 s at 4 workers (+28–35%); of that, about 165 s is the three extra 55 s loads and the rest is compilation done twice;
  - +800 s at 6 workers;
  - +2165 s with a fresh process per file.
- **The roadmap's estimate** for 4 workers was about 7.5 minutes; measured, it is 8.0–8.3 minutes.
- **The baseline's 1014 s** splits into 743 s of testset time, the 55 s load, and about 216 s of file-body compilation. That compilation happens before `live`'s testset starts timing, because `live` is compiled for each file's function. The same happens in workers, which is why the summary showed `library` at 5m34s while the call took 413–428 s. The `Slowest` line reports the full call.
- **Coverage merge**:
  - Each worker wrote `.cov` files only for the source files it ran: 6, 6 and 23 files from 3 processes.
  - The count of `.cov` files right after the driver exited matched the final count, with no "Forcibly interrupting" warning, so `Distributed`'s shutdown at exit (5 s wait) was enough.
  - The check script (`parallel_runner_probes/cov_merge_check.jl`, CoverageTools 1.4.2 in the temporary environment `parallel_runner_probes/covenv`) compared CoverageTools' merged count with the sum of the per-process counts on 24194 lines, 147 of them run in more than one process. They differed on 0 lines. The CoverageTools source (`merge_coverage_counts`) also adds the counts.
  - Workers also write `test/*.cov`, and the driver writes `test/runtests.jl.<pid>.cov`; both are ignored by git and not uploaded.
- **Flags from inside a worker** (`parallel_runner_probes/flags_probe.jl`):
  - `check_bounds=1` (yes), `depwarn=1` (yes), `warn_overwrite=1` (yes), `startupfile=2` (no);
  - threads (10,1), `LOAD_PATH=["@"]`, `JULIA_LOAD_PATH="@"`, project `test/Project.toml`;
  - under `--code-coverage=@.`, `code_coverage=3` with the tracked path at the worktree root;
  - the same with `JULIA_NUM_THREADS` unset.
- **Pkg.test**: `Pkg.test(test_args=["leaves","declare"])` reported "Redstone tests passed" with 283 assertions, so the conventional entry point still works with the driver.

## 4. Assertion totals

- Before, the serial gate at `6639595c`: **12285** (Pass 12285, Total 12285). The roadmap's 12283 is an older figure.
- After, through the driver: **12285** in every full run. That covers 2, 4 and 6 workers, the thread split, the reversed and shuffled orders, a fresh process per file, and the final run.

## 5. Failures, flakes, order dependence

- No test failed or flaked in any run.
- No file passed only after another. Every file passed in three queue orders with reused workers, and alone in a fresh process.
- The only failures were the ones I planted to test the driver (the crash and failure probes), and I restored `test/test_declare.jl` after each. `git diff` shows no change to it.

## 6. Not checked

- CI on Linux and Windows. Process spawning and `--threads=4,1` forwarding on Windows, and `Sys.total_memory` on the runners, are taken from documentation, not tested.
- Codecov: `julia-processcoverage` merging on CI, and the upload.
- What 4 workers cost on 4 vCPU. All figures here come from 10 cores.
- A file that hangs. There is no per-file timeout; as today, only CI's 60-minute job timeout catches it.
- `runall()` whole in one process. Only its shared path (`test_function` plus `live` through `runonly`) was run.
- The design battery, left to you as asked.

Older figures in the tree that I left alone:
- `runonly`'s docstring still says a cold process costs "about 30 s"; I measured 55 s.
- `code_rules.md` says "the bare `julia`" gets an interactive thread on 1.13. I measured 1,0 for a bare `julia` with `JULIA_NUM_THREADS` unset; 10,1 only comes from this machine's `JULIA_NUM_THREADS=auto`.

## 7. Paths

- Worktree: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/parallel_runner`, branch `proto-parallel-runner` from `6639595c`, no commits. Its `Manifest.toml` now resolves `Distributed` as well.
- Probes and logs: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/parallel_runner_probes/`
  - `run_gate.sh`, the run harness with its memory and CPU sampler;
  - `summarize.py`;
  - `<label>.{log,err,cond,mem}` for each run in the table;
  - `orders.txt`, `flags_probe.jl`, `cov_merge_check.jl`, `covenv/`;
  - `leaves_probe.sh` and `leaves_probe.txt`;
  - `crash_probe*.log`, `fail_probe.log`, `t1_devices.log`, `pkg_test.log`;
  - `parallel_runner.patch`.
- Notes: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/parallel_runner_probes/prototyper_notes.txt`
