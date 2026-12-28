# Which pool serves a spawned paced run, 2026-12-28

The campaign that D-592 left open. A paced run is best called from the root task. A run
spawned to keep the prompt free can go to Julia's default pool or to its interactive one,
and this reads which serves it better, and whether `lead = 0` keeps the pace there.

Pinned: `ad4e70a4`. Julia 1.13.5. macOS 27.0.1 on an Apple M4 with 4 performance and 6
efficiency cores, on AC power, display off. Nothing was run on Linux or Windows.

## Summary

- **Two interactive threads serve a spawned run better than the default pool, beside 6 busy
  processes.** They had 11% of the steps late against 40% with the root task idle, and 44%
  against 76% with it computing. Beside 0 and 3 no difference was seen.
- **`lead = 0` keeps the pace of a spawned run beside up to 3 busy processes**, also while the
  root task computes. Beside 6 no placement kept it, the root task included.
- **The root task stays the first choice.** At `lead = 0` beside 6 busy processes it had 1.4%.
- **The default pool is not by itself what hurts.** A loop held on one thread of that pool had
  3.3%, at `lead = 0` with the root task idle. Why the spawned one does worse was not found.

## 1. Method

`harness/place3.jl` makes one paced run at 1 kHz in a fresh process. It builds on
`design/tools/bench/lateness.jl`. The model publishes 10 240 cells and computes for about half
of each step. Two devices wait for each boundary and one reads `latest` in a hot loop, as in
section 6 of `../20261222_lateness_campaign/report.md`. No log is kept.

A step is stamped at its first derivative evaluation, which follows the pacer's wait, against its
own deadline as the pacer has it. It is **late** when it starts more than 200 µs after that. The
debt given up at a step counts as that step's.

| factor | values |
|---|---|
| the loop | the root task, the default pool, `:interactive` with one thread and with two, a sticky task held on one thread of the default pool |
| the root task | idle, or 200 ms of compute and a `sleep` of 50 ms in turn |
| `lead` | 0 and 10 ms |
| busy processes | 0, 3 and 6, one thread each that never sleeps |

Julia ran under `-t auto`, 10 default threads and 1 interactive, or `-t auto,2`. Three sets of rows
were left out. A computing root task stalls a loop at `lead = 10 ms`, and one that shares its
thread, by the probe of section 4. The sticky task ran at `lead = 0` alone.

Each of the 33 rows had 6 runs of 10 s of wall time, one at a time, with the rows of each repeat
shuffled. All 198 finished, and no other Julia process ran at the start or the end of any. The
rules that judge them, `harness/rules.md`, were written before the first run. Two rows differ
when at most 2 of the 36 pairs of runs go the other way.

## 2. The figures

The median share of late steps over the 6 runs, in percent. `results/tables.md` holds every run,
and `results/campaign.txt` the raw lines.

| the loop | root task | `lead` | 0 busy | 3 busy | 6 busy |
|---|---|---|---|---|---|
| root task | | 0 | 0 | 0.01 | 1.44 |
| default pool | idle | 0 | 0 | 0.31 | 39.54 |
| `:interactive`, 1 thread | idle | 0 | 0 | 0.00 | 3.11 |
| `:interactive`, 2 threads | idle | 0 | 0 | 0.30 | 11.18 |
| sticky, default pool | idle | 0 | 0 | 0.31 | 3.33 |
| default pool | computing | 0 | 0 | 0.36 | 75.88 |
| `:interactive`, 2 threads | computing | 0 | 0 | 0.16 | 44.35 |
| root task | | 10 ms | 0 | 0 | 1.11 |
| default pool | idle | 10 ms | 0 | 0 | 12.22 |
| `:interactive`, 1 thread | idle | 10 ms | 0 | 0 | 2.50 |
| `:interactive`, 2 threads | idle | 10 ms | 0 | 0 | 3.06 |

## 3. What they say

- **The pool.** At `lead = 0` two interactive threads were better in both cells beside 6 busy
  processes, in all 36 pairs of each, and worse in none of the six cells. By the rule they are the
  form to advise.
- **`lead = 0`.** Beside 0 and 3 busy processes every row had a median under 1%, and no run gave
  up debt. On the quiet machine no step was late. Beside 6 every row had a median over 1%, and
  runs of every row gave up debt.
- **`lead = 10 ms` beside 6 busy processes** made fewer steps late than `lead = 0` for a spawned
  loop with the root task idle, in the default pool and under two interactive threads. The root
  task's loop showed no difference.
- **One interactive thread** did about as the root task did, whose thread it shares. A computing
  root task stalls it.
- **The sticky task.** It was better than the spawned loop of the same pool in all 36 pairs, and
  than two interactive threads in 35. The older report could not tell whether its held task did
  well for being sticky or for being on thread 2. This one was on another thread, so thread 2 is
  not the reason.
- **macOS lowered the priority of the default pool's loop** beside 6 busy processes. It was at its
  usual 31 in 28% of the steps, against 89% for the sticky task and 100% for the root task.
  Whether this is a cause or an effect was not found.
- **The shares are not to be set beside the older report's** 14% and 0.4%. The tree and the test
  differ, and one row varied thirtyfold between two passes there.

## 4. The probe behind D-592

`probe/` holds the two scripts and the outputs of the probe whose figures D-592 records. The
output of its first row was not kept. `row1.txt` is a repeat, which read 217 ms and 82 times where
the entry has 208 ms and 82. `lead0.txt` holds the two repeats of the fourth row and the device's
passes at `lead = 0`. The probe ran on a machine with other work.

## 5. To run it again

`harness/campaign.py` runs the campaign. It expects beside it `wt`, a checkout of the tree with
its manifest, `spin`, compiled from `spin.c`, and an empty folder `out`. It repeats a run that
failed or had company. `analyse.py` prints the tables from the raw lines.

## 6. Not checked

- Why a spawned loop does worse than one held on its thread. Most spawned loops stayed on one
  thread all the same.
- A load between 3 and 6 busy processes, another share of compute, and another rate.
- A real prompt. The root task that computes stands for it.
- Two interactive threads where other tasks use that pool.
- Linux and Windows.
