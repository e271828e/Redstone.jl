# Cold review of the parallel runner (`fcc6aa37`)

I edited nothing in the real tree and committed nothing. I found one bug that the increment adds: Ctrl-C leaves a busy worker running. One fact behind ruling P13 is false. I found two holes in the checks and a few nits. The gate, `Pkg.test()` and `runall()` are all green at 12285 of 12285.

## Findings

### F1. Ctrl-C or SIGTERM at the driver leaves the busy workers running. This is a bug the increment adds, moderate: a resource leak, not wrong results.

**Evidence.** The probe sent SIGINT to the driver of `library declare trim` about 5.5 minutes in, while `library` was running and two workers were idle (`probes/edge.sh sigint`, log `probes/edge_logs/sigint.log`).
- The driver exits with 130 within 1 s. It prints `signal 2: Interrupt` and a backtrace.
- Distributed's exit hook `terminate_all_workers` then fails. It prints "Forcibly interrupting busy workers / TypeError: non-boolean (Nothing)" and then "val already in a list" twice. The root task is parked in `@sync`'s wait when `_atexit` runs on it.
- The two idle workers exit.
- The busy worker lives on as an orphan: PPID 1, 100% CPU, 2.7 GB resident. It ran until `library` ended, about 1.5 to 2 minutes later here. Started early in a gate, it would run up to about 7 minutes.

SIGTERM, which is what CI cancellation and `timeout` send, gives the same result (`sigterm.log`). The driver exits with 143, both busy workers are orphaned, and one capture file stays in `$TMPDIR`. The orphaned `library` worker also ignored a later SIGTERM and needed `kill -9`.

SIGINT during startup (`sigint_load`): the driver exits with 130 in 5 s, and the loading workers live another 10 to 40 s.

**Cause.**
- `addprocs` starts the workers with `detach` (`Distributed/src/managers.jl:514`), so Ctrl-C reaches only the driver.
- A worker exits when its message loop sees the driver's connection close (`process_messages.jl:229-233`).
- That loop is a task on thread 1, the same thread as the test task, so it runs only when the test yields.
- With the old serial runner, Ctrl-C ended the one process at once.
- The orphan takes CPU and memory away from the next timed run, which matters when peer sessions share the machine.

**Fix proposed** (`probes/fix/sigint_fix.patch`, 7 lines in `test/runtests.jl`).
- A `const BUSY = Dict{Int,Base.Process}()` and `atexit(() -> foreach(proc -> kill(proc, Base.SIGKILL), values(BUSY)))`.
- In `main`, set `BUSY[pid] = Distributed.worker_from_id(pid).config.process` before `remotecall_eval` and `delete!(BUSY, pid)` after it.
- After a normal end no worker is busy, so the workers still leave through Distributed's normal shutdown and keep writing their `.cov` files.
- `kill(::Process, SIGKILL)` maps to TerminateProcess on Windows. I could not test that.
- It uses Distributed internals: `worker_from_id` and `config.process`.
- Results: with the fix, `FIX=1 edge.sh sigint` shows every worker gone 1 s after the driver exits (`sigint_fix.log`). A clean run on the fixed driver passes with no worker left behind. Distributed's error messages at exit stay. They come from Distributed's own hook.

**Check that pins it:** `probes/fix/sigint_check.sh`, written for `driver_checks.sh`. It sends SIGINT 90 s into `library declare` and asserts exit 130 and no worker alive 5 s later. I have not run the script itself; the same test as the probe pair above is red on `fcc6aa37` and green with the patch.

### F2. A fact behind ruling P13 is false. In scope, since a ruling rests on it.

P13 rests on the prototyper's measurement of `1,0` for a bare `julia` with `JULIA_NUM_THREADS` unset (`prototype/notes.txt:17`, `report_1.md:189`). I measured on 1.13.3:

| run as | default, interactive threads | main task's pool |
|---|---|---|
| bare `julia`, variable truly unset (`env -u JULIA_NUM_THREADS`) | 1, 1 | `:interactive` |
| `JULIA_NUM_THREADS=` (set but empty) | 1, 0 | `:default` |
| `JULIA_NUM_THREADS=1` | 1, 0 | `:default` |
| `-t 1` | 1, 0 | `:default` |
| `-t auto` | 10, 1 | `:interactive` |

So `code_rules.md`'s claim holds: the bare `julia` and `-t auto` give the main task an interactive thread on 1.13, and `-t 1` does not. The prototyper's figure matches an empty variable, not an unset one. I recommend dropping P13's planned docs fix. At most, add that an empty `JULIA_NUM_THREADS` acts as 1.

### F3. Two holes in the checks, both closed by checks I added.

- **The override, the given order and the interactive count.** No check in the record pins `REDSTONE_TEST_WORKERS` (the crash check passes without it), the named order (P7), the captured stderr, or forwarding the interactive thread count. That last one matters because `--threads=10` alone gives `10,1` under `-t auto`, so the flags check passes it. My check 6, appended to `probes/driver_checks.sh`, runs `declare leaves` with `REDSTONE_TEST_WORKERS=1` under `--threads=2,0`. It asserts one worker, `declare` first, worker flags equal to a plain process at `2,0`, a stderr line captured with no "From worker" prefix, and no capture file left. It turns M14, M16, M17, M18 and M24 red.
- **The floor of one worker.** Under M20 (`clamp` replaced by `min`), `REDSTONE_TEST_WORKERS=0` prints "Running 1 files on 0 workers" and "0 assertions", and exits 0: a green run that ran nothing. The landed `clamp` prevents it. Proposed check 7 is `probes/fix/check7_zero_workers.sh`.

**Fix:** add checks 6 and 7, and later the SIGINT check, to the copy of `driver_checks.sh` kept in the increment's folder.

### F4. The record's M11 mutant is stale (nit, record only).

`prototype/probes/mutants/M11_no_output_printed.patch` was written against the driver before ruling C3: it carries the `died = ...` line. It does not apply to `fcc6aa37`. Section 6 says the checks ran "on the final driver", but `summary.log` shows M11 ran against the older driver. I regenerated it (`probes/mutants/M11_no_output_printed.patch`), and it turns crash, flags, clean and order red.

### F5. Nits (wording and cosmetics)

- The header comment of `runtests.jl` says "so the costliest files start first". That holds only for the full run; named files run in the order given.
- `crashed` prints "after the output above". For a dead worker there is usually no output above, since P8 loses the buffer.
- "Running 1 files on 1 workers": plural for one.
- An empty argument gives "no tests named  (`test/files.jl` names them)". The names are not quoted, so the empty name reads as blank.
- `code_rules.md` says "a named set takes that minute and its costliest file". That holds only when the set has no more files than workers. It also says "`REDSTONE_TEST_WORKERS` sets the count", which is still capped by the files named and floored at 1. Both are near enough.

## The charter, item by item

**1. The runs: all green.** Figures are below.

**2. The checks and the mutants: all ran.** The five original checks pass on the landed tree, and so does my check 6. Every mutant in the record turns a check red. Two survivors are named below.

**3. The edges: F1 is the one finding.** Everything else holds (logs in `probes/edge_logs/`):
- **Ctrl-C:** F1.
- **An error thrown in the file function outside its nested testsets:** the root testset records 1 error, the run prints `Failed: declare` and exits 1, and `leaves` still runs.
- **An error while a test file is included:** exit 1 in 6 s with "On worker 2: LoadError … and 1 more exception", and no worker is left.
- **A loud file:** 400k lines (46 MB), plus 1000 lines on stderr and an `@warn`. Everything lands in the file's capture, contiguous, with no "From worker" lines. The run took 61 s with a peak resident size of 814 MB. A task the file leaked to print 3 s later never printed, because the driver had already exited. That is harmless.
- **The capture files:** they go to `tempname()` in the driver's `$TMPDIR`. They are removed per file, and `tempname`'s cleanup removes them at exit anyway, so none are left after normal, failing, crashing or SIGINT runs. One is left after SIGTERM.
- **Two drivers at once in one tree:** both 624/624, exit 0, no captures left.
- **A name given twice:** `declare declare` gives 2 workers and 128 assertions, the same double count the old `runonly` gave.
- **Odd arguments:** unknown, `--` and comma-joined names are refused with exit 1 within 2 s, before any worker starts. Worker counts of 0 and -2 give 1 worker. `abc` gives an ArgumentError and exit 1.

**4. What the gate proves: it holds; no test depends on any difference.** I planted `probes/state_probe.jl` in `test_declare` and compared the old serial runner from `d52e60db` with a worker.

These are the same in both:
- the working directory, `active_project`, `LOAD_PATH` and `DEPOT_PATH`;
- the thread layout `(10,1)`, thread 1 in the `:interactive` pool, a sticky task;
- 4 BLAS threads and the BLAS config;
- `isinteractive()`;
- every `JLOptions` field that affects the code (bounds checks, depwarn, warn-overwrite, startup file, optimisation, inlining);
- `Base.julia_cmd()`, the stdout type and colour, and the logger types.

These differ:

| state | serial | worker | read by a test? |
|---|---|---|---|
| `ARGS` | the names given | empty | no |
| `PROGRAM_FILE` | the script | `""` | no |
| `stdin` | a stream | `DevNull` | no |
| the test's task | the root task | not the root task, same thread and pool | no |
| testset depth | 2 | 1 | no |
| `rand()` | randomly seeded per process | randomly seeded per process | no test uses the global RNG |
| `ENV["JULIA_PROJECT"]` | as in the shell | the active project | children spawned by `test_precompile` and `test_linearize` pass `--project` explicitly |
| `ENV["JULIA_DEPOT_PATH"]` | unset | set, same value | no |

One more difference, which no test reads: a worker starts with `exit_on_sigint` false. The `exit_on_sigint(true)` call in `exec_options` (`client.jl:336-339`) never runs for `--worker`. The `sigint_raising` helper in `test_failures` then resets it to true. So files that run before `test_failures` on a worker do so with false, where serial is true throughout. The SIGINT tests set the flag themselves.

The Dual sweep reflects over the module's names at load, so every worker sees the same set. Log messages follow the redirect: `ConsoleLogger` falls back to the current stderr when its own stream is closed. Neither gate log has a "From worker" line.

**5. The docs against the code: they hold.** The "Running the suite" section of `code_rules.md` and the three `code_map.md` entries match the driver sentence by sentence. Two near-enough wordings are listed in F5. The flags claim is confirmed by the `JLOptions` diff above and by the flags check.

**6. The sweep: nothing false left.** README, `docs/`, `examples/` (its own runner), `src/`, `.github/` (`CI.yml` and `Coverage.yml` run the gate line unchanged) and the other files in `design/rules/` describe nothing of the old runner. `FILES` equals the 30 included test files. `test_gather_by_hand` and `test_seam_protocol` are helpers and stay out of `FILES`, as before.

## Run figures

All runs were on an Apple M4 (10 cores, 16 GB) with Julia 1.13.3. No other Julia process was running before or during any timed run. `JULIA_NUM_THREADS=auto` and `JULIA_PROJECT=@.` come from the shell profile and are overridden by the flags. `HEAD` was `e1e74756`, which is `fcc6aa37` plus docs, and the tree was clean before and after.

| run | total | wall | verdict |
|---|---|---|---|
| gate through the driver at its defaults | 12285/12285 | 482 s | exit 0 |
| `Pkg.test()` whole | 12285/12285 | 463 s | "Redstone tests passed" |
| `runall()` in one process | 12285/12285 | 993 s | exit 0 |

- **Gate:** 4 workers with `--threads=10,1 --warn-overwrite=yes`, startup 62.9 s, driver total 480.7 s. Slowest: library 417 s, build 99 s, linearize 71 s, trim 65 s, executor 48 s.
- **`Pkg.test()`:** 4 workers, driver total 442.2 s.
- **`runall()`:** under the gate's flags; the root testset took 15m36s, with a peak resident size of 5.9 GB.

The logs are in `runs/` (`*.cond`, `*.log`, `*.err`).

## Mutant table

The sweep ran from 03:59 to 05:44 on a scratch copy of `fcc6aa37` (`probes/mutants/review_summary.log`). Check 6 is mine.

| mutant | red |
|---|---|
| M01, no `exit(1)` | failure, crash |
| M02, a dead worker is not replaced | crash |
| M03, the total sums the passes alone | failure, crash |
| M04, no name check | name (the refusal took 59 s) |
| M05, no `--warn-overwrite` forwarded | flags, order |
| M06, no threaded BLAS | flags, order |
| M07, no thread layout forwarded | flags, order |
| M08, a crash counts no error | crash |
| M09, the failed list ignores errors | crash |
| M10, `run_file` drops the failures of a `TestSetException` | failure |
| M11 (regenerated), a file's output is never printed | crash, flags, clean, order |
| M12, no cap at the number of files | clean |
| M14, `REDSTONE_TEST_WORKERS` ignored | order |
| M16, queue reversed | order |
| M17, stderr not captured | order |
| M18, interactive thread count not forwarded | order |
| M23, nested testsets' passes dropped | clean |
| M24, named files sorted into `FILES` order | order |
| **M15, capture file not removed** | **survives.** Acceptable: `tempname()` deletes the files at the driver's exit anyway, so the `rm` only frees them during the run. |
| **M20, no floor of one worker** | **survives.** Unreachable at the defaults unless total memory is under 4 GiB, but a zero override gives a green run of 0 assertions. Proposed check 7 pins it (F3). |

## Not checked

- Windows: spawning workers, the thread flag, and `kill(Process, SIGKILL)` in the F1 fix.
- CI's four virtual cores, and the coverage workflow's merge and upload. These are after-push items in the record.
- A risk to watch, which I did not observe: with coverage on, if a worker takes more than 5 s to write its `.cov` files at exit, Distributed interrupts it and gives up after 5 s more. The `.cov` files could then be partial. A "Forcibly interrupting busy workers" line in the coverage job's log would be the sign.
- I did not run `sigint_check.sh` or check 7 as scripts. The probe pair behind the SIGINT check and the M20 zero-worker run each show red on the landed code; only the SIGINT test was also run green against the fix.

## Paths

- Folder: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/parallel_runner_review/`
- Notes: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/parallel_runner_review/reviewer_notes.txt`
- Copy of the landed tree: `tree/`. Probe tree: `probe_tree/`.
- Checks: `probes/driver_checks.sh`, repointed at this folder, with check 6 added. Sweep script: `probes/sweep.sh`.
- Mutants, including M11 regenerated and M14 to M24: `probes/mutants/`
- Edge probes: `probes/edge.sh`, logs in `probes/edge_logs/`
- Item 4 probe: `probes/state_probe.jl`, dumps in `probes/state/`
- Fix and proposed checks: `probes/fix/sigint_fix.patch`, `probes/fix/sigint_check.sh`, `probes/fix/check7_zero_workers.sh`
- Runs: `runs/`, and `probes/costly.sh`, which ran them
