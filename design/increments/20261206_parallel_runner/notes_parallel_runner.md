# Notes: the parallel runner

The record of item 1 of `../roadmap_test_suite.md`, the gate run as files
in parallel processes. The item is the first bullet of `../../pending.md`'s
work order. Opened on 2026-12-06 at `6639595c`.

## 1. Rulings before the prototype

Made by the user on 2026-12-06.

**P1. The item runs the pipeline of `../../rules/increment_rules.md`.**
The runner changes what the gate proves, through its process layout, its
threads and its output, so it takes the readings round and a cold review.

**P2. The runner is a driver of the suite's own on `Distributed`.**
Rejected: `ParallelTestRunner.jl`, read at v2.10.0. It runs each file by
`include` in a fresh module of its own, so the suite's one module, with its
import list and fixtures loaded once, would split into self-contained
files. It sets `JULIA_NUM_THREADS=1` on every worker, which changes the
gate's thread layout. It depends on Malt, IOCapture and Scratch. Two of its
ideas stay open to the prototype: a default worker count bounded by free
memory, and a worker replaced when its resident memory passes a limit.

## 2. The prototype's launch, 2026-12-06

One high-tier prototyper, launched from `6639595c`. Its worktree is
`../Redstone.jl-worktrees/parallel_runner`, on the branch
`proto-parallel-runner` with no commits, with the root `Manifest.toml`
copied in. Its probes, logs and notes are in
`../Redstone.jl-worktrees/parallel_runner_probes/`.

The prompt set P1 and P2 as ruled and took the rest of the roadmap's item 1
as a proposal. It asked for the roadmap's four measurements and five more:
reuse against a fresh process per file, the flags seen from inside a
worker, the workers' peak memory, a default worker count that holds on
CI's four virtual cores, and the coverage files' merge.

## 3. The prototype's return, 2026-12-07

The gate passes at 12285 of 12285 through the driver at its default of four
workers, in 496 s, against 1014 s for today's runner at `6639595c` with
the same total. The roadmap's 12283 was an older figure. The total held in
every full run: two, four and six workers, the threads split, three queue
orders and a fresh process per file. Nothing failed or flaked, and no file
passes only after another. The patch is about 200 lines over six files.
The prototyper's context stood at 210k tokens.

## 4. The readings round, 2026-12-07

The user took the coordinator's recommendation on every reading. The
numbers are the report's.

**P3. A worker runs several files in turn.** A fresh process per file took
876 s and 3320 s of CPU against about 490 s and 1500 s, since each process
pays 55 s to load the suite. Its run passed every file, which removes the
reason to pay for it.

**P4. The default worker count is the lesser of `Sys.CPU_THREADS` and
total memory over 4 GiB, capped by the number of files, and
`REDSTONE_TEST_WORKERS` overrides it.** Four workers here and, by the
runners' documented size, four on CI. The gate took 578 s at two workers,
477 to 496 s at four and 528 s at six, where the workers contend.
`library` alone is about 420 s plus startup, the floor until item 2. The
largest worker peaked at 4.1 GiB. Rejected: free memory as the bound,
since `Sys.free_memory()` reads 1.4 GiB of 16 on macOS; the cores alone.
The override stays because peer sessions run gates on this machine, which
the memory bound cannot see, and the count will want raising after the
split.

**P5. Each worker takes the driver's whole thread layout.** Splitting the
threads, two each at four workers, gave the same times, but under three
threads the device tests take their `nthreads() < 3` branch. So a split
would change which branches the gate runs.

**P6. Every scripted run goes through the driver, a named subset
included.** One file costs 3.6 s more than through `runonly`, and a routed
subset should take startup plus its slowest file in place of the sum.

**P7. The queue is the fixed list in `test/files.jl`, costliest first by
the audit's times, and named files run in the order given.** Longest first
took 477 s, shuffled 566 s and reversed 604 s. A stale order costs time
alone, and the run's closing line names the slowest files. `runall()`
reads the same list, so it now runs in cost order.

**P8. A crashed worker counts as one error that names its file.** A fresh
worker takes the rest of the queue. What the dead file printed is lost,
since the capture's buffer is never flushed. Rejected for now: a capture
through a pipe, about six lines. A crash names its file, and `runonly`
reproduces it in one process with its whole output.

**P9. No worker is replaced for its memory.** The workers' summed resident
memory stayed under 6.2 GiB, and free and inactive memory above 2.4 GiB.

**P10. The workers keep threaded BLAS (`enable_threaded_blas = true`).**
This reverses the prototype's reading. `Distributed` pins each worker's
BLAS to one thread, and the reason of P5 applies: the gate changes nothing
about what a file runs under that it need not. No test reads the count and
the matrices are small, so neither choice should cost time.

**P11. The captured summaries print without colour.** It shows only in a
terminal.

**P12. `runonly`'s docstring gives a cold process as about 55 s**, the
measured figure, where it said 30 s. The patch rewrites that docstring.

**P13. `code_rules.md`'s claim that a bare `julia` on 1.13 gives the main
task an interactive thread is a separate docs fix, after this increment.**
The prototyper measured `1,0` with `JULIA_NUM_THREADS` unset. The claim
holds up the rule on when a deviceless test may wait, so it is checked
before it is changed.

## 5. Delegated overnight on 2026-12-07

The user delegated the rest of the increment overnight
(`../../rules/increment_rules.md`). Every ruling the coordinator makes from
here is recorded below with its reason, for the user's review. Nothing is
pushed, and the coordinator reverses none of P1 to P13. A finding that
contradicts one stops the run at that stage.

**The coordinator's rulings.**

- **C1. The driver's behaviours are pinned by a script outside the
  suite.** The suite cannot test the driver that runs it, and a test that
  spawns a driver per fault would add minutes to every gate. The script,
  `driver_checks.sh`, plants a failing test, a crashed worker and a
  misspelled name, reads the flags from inside a worker, and runs a clean
  two-file subset. A mutant sweep on the driver shows which check turns
  red for each mutant. The script and the mutants are kept in this folder
  with the record, and the cold review runs them again.
- **C2. One revision round** to the prototyper, resumed: P10, P12, the
  script and its mutants of C1, and one gate at the defaults.

## 6. The revision round's return, 2026-12-07

The prototyper's report is `prototype/report_2.md`, its first one
`prototype/report_1.md`, and its prompts `prototype/prompt.md` and
`prototype/prompt_2.md`. Its context stood at 243k tokens at the end.

- P10 and P12 are built. A worker's BLAS runs 4 threads, as the driver's
  does.
- The gate passes at 12285 of 12285 at the defaults, in 476 s.
- The five checks of C1 pass on the final driver, and twelve of thirteen
  mutants each turn one red.

**C3. The driver detects a dead worker by its absence from `workers()`
alone.** The thirteenth mutant, which dropped the other half of the test,
survived. `Distributed` removes a dead worker from `workers()`
(`cluster.jl:1160`) before it fails the pending call with a
`ProcessExitedException` (`:1203`), so the clause on the exception could
never decide anything. The prototyper removed it and kept the mutant as
`retired_M13_death_by_membership_only.patch`. The coordinator accepts the
change: it leaves one test where there were two, and the crash check still
pins it through M02.

## 7. The shape built

The patch is `parallel_runner.patch` in this folder, 6 files, 211 lines
added and 61 removed.

- **`test/runtests.jl`**, the driver, on `Distributed`. It never loads
  Redstone.
  - `worker_flags` gives a worker the driver's thread layout and
    `--warn-overwrite`, the two flags `Base.julia_cmd()` drops.
    `Distributed` forwards the rest, the load path and the project.
  - `worker_count` is the lesser of `Sys.CPU_THREADS` and total memory over
    4 GiB, capped by the number of files. `REDSTONE_TEST_WORKERS`
    overrides it.
  - `start_workers` calls `addprocs` with `enable_threaded_blas = true` and
    includes `RedstoneTests.jl` in each worker.
  - `main` checks the names against `FILES` before any worker starts, then
    runs one task per worker over the shared queue. Each task calls
    `run_file` and prints the file's captured output whole when the call
    returns. A call that throws makes the file one error by name
    (`crashed`), and a worker gone from `workers()` is replaced.
  - `total` prints the summed counts as `Redstone: N assertions, …` and the
    five slowest files. The script exits 1 if any file failed or errored.
- **`test/files.jl`**, new: `FILES`, the 30 names, costliest first by the
  audit's times. The driver and `RedstoneTests.jl` both include it.
- **`test/RedstoneTests.jl`**: `test_function(name)` resolves a name for
  all three runners. `run_file(name, path)` runs one file as a root testset
  with its output redirected to `path` and returns its counts as a named
  tuple, read from `Test.get_test_counts` or from the `TestSetException` a
  failing root throws. `runall` loops over `FILES`. `runonly`'s docstring
  calls it the in-process loop. `live`, the file functions and
  `test/repl.jl` are unchanged.
- **`test/Project.toml`** declares `Distributed`.
- **`design/rules/code_rules.md`**, "Running the suite": the driver, the
  module's parts, that a new file is named in `FILES`, a worker's startup
  cost and `library`'s floor, the total as the driver's `Redstone:` line,
  the workers' flags and BLAS, their coverage files, and their thread
  layout.
- **`design/code_map.md`**: entries for `test/files.jl`,
  `test/RedstoneTests.jl` and `test/runtests.jl`, none of which had one.

The gate's command and the CI workflows are unchanged.

## 8. Measurements

On an Apple M4, 10 cores and 16 GB, with Julia 1.13.3 and the gate's
flags. No other Julia process ran during a timed run. The logs, with each
run's conditions and memory samples, are in `prototype/probes/`, named by
run. CPU is summed over every Julia process, from 5 s samples.

| run | workers | wall, s | CPU, s | peak per worker, GiB |
|---|---|---|---|---|
| today's runner, serial | 1 process | 1014 | 1155 | 5.23 |
| longest first | 2 | 578 | 1253 | 4.10 |
| longest first | 4 | 477 | | 2.89 |
| longest first | 6 | 528 | 1958 | 2.10 |
| threads split, `2,1` each | 4 | 485 | 1455 | 3.26 |
| reversed order | 4 | 604 | 1476 | 2.62 |
| shuffled order | 4 | 566 | 1503 | 2.86 |
| a fresh process per file | 4 | 876 | 3320 | 3.67 |
| final, defaults | 4 | 476 | 1510 | 2.86 |

- Each full run passed at 12285 of 12285.
- Loading the suite takes 55 s in one process, and 56 to 74 s with four
  loading at once.
- At four workers the duplicated compilation costs 320 to 400 s of CPU
  over the serial run, of which 165 s is the three extra loads.
- `library` takes 412 to 428 s in a worker, the floor until item 2.
- `leaves` alone takes 62.4 s through the driver and 58.8 s through
  `runonly`.
- The roadmap's estimate for four workers was 7.5 minutes. The measured
  figure is 8.0.
- The workers' summed resident memory stayed under 6.2 GiB, and free and
  inactive memory above 2.4 GiB, the low at six workers.
- Under `--code-coverage=@.` each worker writes `.cov` files of its own.
  CoverageTools 1.4.2 merged them to the sum of the per-process counts on
  all 24194 lines, 147 of them run in more than one process
  (`prototype/probes/cov_merge_check.jl`).
- `Pkg.test(test_args = ["leaves", "declare"])` passes through the driver.

## 9. What the checks pin

The suite cannot test its own driver (C1). `prototype/probes/driver_checks.sh`
plants each fault in a scratch copy of the tree and bounds every driver
run at 420 s. Its paths name the prototype's worktree and probes folder.

- **failure**: a planted `@test false` exits 1, prints `Failed: declare`,
  and the total counts one failure.
- **crash**: a planted `_exit(3)` with one worker over `declare leaves`
  exits 1, names `declare` alone, and still runs `leaves`.
- **name**: a misspelled name exits nonzero before any worker starts.
- **flags**: the line a worker prints of its bounds checks, depwarn,
  overwrite warning, startup file, thread layout, BLAS threads, load path
  and project equals the one a plain process prints under the gate's
  flags.
- **clean**: `declare leaves` exits 0 on two workers, with a total of 283,
  the two files' sum.

The mutants are in `prototype/probes/mutants/`, with `summary.log`. Each
turns at least one check red:

| mutant | red |
|---|---|
| M01, no `exit(1)` | failure, crash |
| M02, a dead worker is not replaced | crash |
| M03, the total sums the passes alone | failure, crash |
| M04, no name check | name |
| M05, no `--warn-overwrite` forwarded | flags |
| M06, no threaded BLAS | flags |
| M07, no thread layout forwarded | flags |
| M08, a crash counts no error | crash |
| M09, the failed list ignores errors | crash |
| M10, `run_file` drops the failures of a `TestSetException` | failure |
| M11, a file's output is never printed | crash, flags, clean |
| M12, no cap at the number of files | clean |

M13 is retired under C3. Not pinned: the default count's formula, whose
value depends on the machine, and the line of slowest files.

## 10. Bookkeeping and what is out of scope

- **`../../pending.md`**: the bullet names this file and the stage reached.
- **`../roadmap_test_suite.md`**: at the push, item 1 points here, and its
  four open decisions on the runner leave the list.
- **After the push**: CI on Linux and Windows, worker spawning and the
  thread flag on Windows, four workers on four virtual cores, and the
  coverage workflow's merge and upload. None can be checked before it.
- **Out of scope**: a per-file timeout, which the suite
  lacks today as well; a capture through a pipe, which P8 set aside; the
  split of the library, item 2.

## 11. The cold review's charter

One independent high-tier reviewer over the code commit, with an open
mind. An empty review is acceptable.

- **The gate** through the driver at its defaults, on Julia 1.13, the floor
  of `Project.toml`. `Pkg.test()` whole, since `test/Project.toml`
  changed. `runall()` once in one process, which the prototype never ran
  whole.
- **The checks and the mutants** of section 9, run again on a scratch copy
  of the landed tree, with the script's paths pointed there. A survivor is
  a missing check, or an accepted survivor named with its reason.
- **The driver's edges**, probed outside the tree: Ctrl-C at the driver
  and whether workers outlive it; an error thrown outside the tests'
  testset; a file that prints a great deal; the capture files left behind;
  two drivers at once in one tree; a name given twice.
- **What the gate proves**: that a worker runs each file under the flags,
  threads and BLAS a serial run gave it, and that nothing a file reads of
  its process differs.
- **The docs against the code**: `code_rules.md`'s section and the three
  `code_map.md` entries, read against the driver.
- **The sweep**: any other place in `src/`, `test/`, `docs/`,
  `examples/`, `.github/` or `README.md` that describes how the suite runs.

## 12. The landing and the cold review's launch, 2026-12-07

**The landing.** The coordinator applied `parallel_runner.patch` to the
real tree at `d52e60db`, dropped the blank line the patch left at the end
of `code_map.md`, and committed the code as `fcc6aa37`. `Pkg.resolve()`
under `--project=test` changed nothing in the root `Manifest.toml`, which
already held `Distributed`.

- The gate passes through the driver at 12285 of 12285 on Julia 1.13.3,
  four workers, in 480 s (`landing/gate.log`).
- The design battery is green.

**The review's launch.** One fresh high-tier reviewer, its prompt
`review/prompt.md`, with section 11 as its charter. Its probes and notes
go in `../Redstone.jl-worktrees/parallel_runner_review/`.

## 13. The cold review, 2026-12-07

The reviewer's report is `review/report_1.md`. Its context stood at 206k
tokens. Its probes, mutants and notes are in
`../Redstone.jl-worktrees/parallel_runner_review/`.

- The gate passes through the driver at 12285 of 12285 in 482 s,
  `Pkg.test()` at 12285 in 463 s, and `runall()` in one process at 12285
  in 993 s.
- The five checks pass on the landed tree. Every mutant of section 9
  turns one red, M11 once regenerated against the landed driver.
- A worker matches a serial process in everything a test reads. The
  differences it found (`ARGS`, `PROGRAM_FILE`, `stdin`, the test's task,
  the testset depth, `JULIA_PROJECT`, `exit_on_sigint` before
  `test_failures` runs) are read by no test.
- The docs hold against the code, and the sweep found nothing the
  increment left false.

**The findings.**

- **F1.** Ctrl-C or SIGTERM at the driver leaves a worker busy in a file
  running until the file ends, up to seven minutes for `library`.
  `addprocs` detaches the workers, so the signal reaches the driver alone,
  and a worker leaves only when its message loop runs, which a busy test
  task holds off. A bug the increment adds. The fix proposed kills the
  busy workers from an `atexit` hook.
- **F2.** The fact behind P13 is false. A bare `julia` with
  `JULIA_NUM_THREADS` unset gives `1,1` on 1.13.3, with the main task on
  the interactive thread. The prototyper's `1,0` is what an empty
  variable gives.
- **F3.** No check pins the override, the named order, the captured
  stderr or the interactive thread count, and none pins the floor of one
  worker. Under M20 a zero override gives a green run of no assertions.
  The reviewer wrote checks 6 and 7, which close both.
- **F4.** The kept M11 predates C3 and does not apply to the landed
  driver.
- **F5.** Nits: the header comment's "costliest first", which holds of a
  full run alone; `crashed`'s "after the output above"; "1 files on 1
  workers"; an empty name printed unquoted; two sentences of
  `code_rules.md` that hold only near enough.
- **Survivors.** M15, the capture file left unremoved, since `tempname()`
  removes it at exit anyway. M20, the floor, which check 7 pins.

## 14. The rulings on the review, 2026-12-07

The coordinator's, under section 5.

- **C4. F1 is fixed as proposed.** The driver records each busy worker's
  process and kills it from an `atexit` hook, so a normal end still leaves
  the workers to `Distributed`'s shutdown and their coverage files. It
  reads two internals of `Distributed`, `worker_from_id` and the
  process in its config. `Distributed` ships with Julia, the floor is 1.13,
  and check 8 pins the behaviour. Rejected: catching the interrupt and
  calling `rmprocs`, which waits on a busy worker until its file ends. The
  fixer probes SIGTERM too. If the hook does not cover it, the limit is
  recorded and not worked around, since CI's cancellation ends the
  runner's machine.
- **C5. P13's check is done, and no docs fix follows.** P13 asked for the
  claim to be checked before any change, and F2 shows it holds.
- **C6. Checks 6, 7 and 8 join the kept script**, whose paths become
  settable from the environment so that the next run needs no edit.
- **C7. The kept mutants become the review's set**, M11 regenerated and
  M14 to M24 added, with M15 an accepted survivor for the reason above.
- **C8. The nits of F5 are fixed**, the two sentences of `code_rules.md`
  among them.
- **C9. One more after-push item.** Under coverage, a worker that takes
  over 5 s to write its `.cov` files at exit is interrupted by
  `Distributed`. A "Forcibly interrupting busy workers" line in the
  coverage job's log would show it.

## 15. The fixer's return and the fix commit, 2026-12-07

One fresh high-tier fixer, its prompt `fix/prompt.md` and its report
`fix/report_1.md`, committed the fixes as `27d236b1`. Its context stood at
142k tokens.

- **C4.** The driver keeps each busy worker's process in `BUSY` and kills
  it from an `atexit` hook. The hook covers SIGTERM as well: Julia runs
  the hooks on it, and both workers were gone 5 s after the driver
  (`fix/sigterm_probe.sh`, `fix/sigterm.log`). `Distributed`'s own warning
  at exit still prints.
- **C6, C7.** `fix/driver_checks.sh` is the kept script, superseding
  `prototype/probes/driver_checks.sh`. Its eight checks are the five of
  section 9, the review's check 6 on the override, the named order, the
  captured stderr and the interactive threads, check 7 on the floor of one
  worker, and check 8 on SIGINT, sent 90 s in. Its paths come from
  `CHECKS_TREE`, `CHECKS_PROBES` and `CHECKS_SCRATCH`. The mutants in
  `fix/mutants/` supersede the prototype's: M01 to M12, M14 to M18, M20,
  M23, M24, and M25, which reverts C4. Seven were regenerated against the
  fixed driver.
- **C8.** The nits are fixed. A helper `counted` gives "1 file" and "1
  worker", in the total line too.

**The checks.** All eight pass on the fixed driver (`fix/checks.log`).
Every mutant turns one red but M15, the accepted survivor: M20 turns
check 7 red and M25 check 8 (`fix/mutants/summary.log`).

**The gate** passes at 12285 of 12285 in 488 s, four workers
(`fix/gate.log`). The battery is green.

**The delta check's launch.** The reviewer is resumed with its context
intact, over `27d236b1` alone. The fixer ran the gate, so the reviewer
does not run it again.

## 16. The delta check and the state at the tip, 2026-12-07

The reviewer, resumed over `27d236b1`, verified the delta. Its report is
`review/report_2.md`, and its context stood at 227k tokens.

- Each change of `27d236b1` does what its ruling says, and nothing else.
- The eight checks pass on a scratch copy of `27d236b1`. M25 turns check 8
  alone red, with the busy `library` worker still alive, and M20 turns
  check 7 alone red (`review/delta_summary.log`).
- The SIGTERM verdict holds, and no capture file is left after either
  signal.
- Nothing new was found.

**What is kept here.** The review's probes, mutants, edge logs, state
dumps and runs are in `review/probes/` and `review/runs/`, its notes in
`review/notes.txt`. The edge probe's loud log, 45 MB, is not kept. The
fixer's notes are `fix/notes.txt`.

**The state at the tip.** The increment is landed, reviewed and fixed, on
master at `27d236b1` and recorded through this section. Nothing is pushed.
The rulings P1 to P13 are the user's, and C1 to C9 the coordinator's under
section 5, none of them yet ratified by the user.

**What is open.**

- The user's review of C1 to C9 and diff check of the arc, from
  `d52e60db` to the tip; then the push.
- After the push, the items of section 10 and C9: CI on Linux and
  Windows, the hook's `kill` on Windows, four workers on four virtual
  cores, and the coverage workflow's merge and upload, with no "Forcibly
  interrupting busy workers" line in its log.
- At the push, `../roadmap_test_suite.md`'s item 1 points here and its
  four open decisions on the runner leave the list.
- The scratch, once the push is done:
  `../Redstone.jl-worktrees/parallel_runner` (a worktree, branch
  `proto-parallel-runner`), `parallel_runner_probes/`,
  `parallel_runner_review/` and `parallel_runner_fix/`.

## 17. The push, CI and the scratch, 2026-12-07

The user pushed the arc, `cc5a9f38..ecc8e52b`. The rulings C1 to C9 stand
as recorded, since the user made no change before the push.

**CI on `ecc8e52b`.** All four workflows pass, the gate at 12285 of 12285
on both systems.

| job | workers | startup, s | driver's total, s | job, min | before, min |
|---|---|---|---|---|---|
| CI, Linux | 3 | 207 | 1399 | 25 | about 44 |
| CI, Windows | 3 | 280 | 1319 | 26 | about 44 |
| Coverage, Linux | 3 | 97 | 1594 | 27 | about 56 |

- The runners start three workers, not the four section 4 expected:
  their memory reads just under 16 GiB, so the 4 GiB rule gives three.
  `library`, at 17 to 25 minutes, is the floor either way.
- On Windows the workers spawn and take `--threads=4,1`.
- The coverage log holds no "Forcibly interrupting busy workers" line
  (C9), and the upload to Codecov passed.
- Not shown: the hook's `kill` on Windows, which only a signal to the
  driver would exercise.

**The bookkeeping.** `../roadmap_test_suite.md`'s item 1 now points here.
Its three open decisions on the runner, the base, the reach and the
worker count, left the list, and the decision on the pipeline says the
runner ran it. Section 10 and section 16 said four. Its risks on order dependence and
load take what the runs showed. The `../../pending.md` bullet names the
push.

**The scratch.** The worktree `../Redstone.jl-worktrees/parallel_runner`
held only `parallel_runner.patch` uncommitted, checked by `cmp`, and went
by `git worktree remove`. The branch `proto-parallel-runner` and the
folders `parallel_runner_probes/`, `parallel_runner_review/` and
`parallel_runner_fix/` are deleted. What the record rests on is in this
folder. The unit is closed.
