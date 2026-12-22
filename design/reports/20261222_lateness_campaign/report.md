# The lateness campaign on macOS, 2026-12-22

Item 3 under "Open after both" in
`../../increments/roadmap_publication_garbage.md`. It reads the paced loop's
lateness on the code after D-548 and answers three questions: what waking the
devices costs, what the stall beside a hot stager is, and whether a scheduled
collection helps. It also found that a loop run through `Threads.@spawn` loses
far more frames on a busy machine than one run from the root task.

Pinned: `4d330e95`. Julia 1.13.5 with `-t auto`, which gives 10 threads in the
default pool, 1 in the interactive pool and 10 collector threads. macOS 27.0.1 on an
Apple M4 with 4 performance and 6 efficiency cores, on AC power. Nothing was run
on Linux.

A frame is **late** here when it started more than 200 µs after its schedule.
Every run is at 1 kHz with 10 240 cells.

## Summary

- **Quiet machine.** Twelve runs of four configurations had no late frame and
  none worse than 171 µs. Rare stalls remain. In the last pass 3 of 10 runs from
  the root task had 5 to 10 late frames each, up to 0.9 ms, with no collection.
- **Waking the devices costs deadlines beside busy processes, and none on a
  quiet machine.** Beside 6 of them the loop had 190 late frames in 50 000, none
  when the devices polled and 4 when nobody was woken. Polling is no cure. On a
  1 ms sleep a device sees half of the boundaries.
- **The hot stager's stall was the loop on a slow core.** It came in 1 run of 10
  with the stager and in none of 20 without, which does not implicate the
  stager.
- **A scheduled collection does not help.** At 80% load it had 99 late frames in
  200 000 against 79 without it. D-542 stands.
- **`Threads.@spawn run!(sim; pace = 1)` had 7050 late frames in 50 000 beside
  6 busy processes**, where the root task had 190. On a quiet machine the two
  did not differ clearly.

## 1. Method

`harness/rt3.jl` is `rt2.jl` of
`../../increments/20261221_staging_garbage/probes/harness/` with the options its
header lists. The variants replace methods of the package inside the probe, and
no source file was changed.

- **The core and the time off it.** Each stamp records the loop thread's CPU time
  and its core. The thread computes and then spins, so it is on a core for the
  whole period unless it parks or loses the core. A gap between wall time and CPU
  time is time off the core.
- **Slow cores.** Cores 0 to 5 took 1.44 times as long as cores 6 to 9 for the
  same compute, a median of 365 µs against 253 µs beside 6 busy processes. They
  are taken to be the six efficiency cores.
- **Busy processes** are copies of `spin.c`, one thread each that never sleeps.
  They start after the warm-up and end with the run.
- **`spawn`** says where the loop runs: on the root task, on a task from
  `Threads.@spawn`, or on a sticky task held on thread 2.

| pass | runs | what | script |
|---|---|---|---|
| r1 | 120 | the tip, the hot stager, the schedule, the wake | `campaign.sh` |
| r2 | 35 | where the loop runs, the schedule at 80% load | `campaign2.sh` |
| r3 | 35 | where the loop runs and the wake, 6 busy processes | `campaign3.sh` |
| r4 | 20 | where the loop runs, quiet machine | `campaign4.sh` |

Each pass ran one run at a time with its rows interleaved. In the wake rows of r1
the loads followed one another and only the ways were interleaved. All 210 runs
finished. The display was off, the last key press was over two hours old and no
other Julia process ran. The sample ahead of each run caught `corespotlightd` at
125 to 147% of a core ahead of three runs of r2, one each of `l6_root`,
`l6_spawn` and `l6_pin_none`. The reading of WindowServer alone failed, so only
its place among the four largest processes is known.

**Compare rows of one pass only.** The same row, today's wake from the root task
beside 6 busy processes, had 23 late frames in 30 000 in r1 and 741 in r2.

`results/tables.md` holds every row, `results/per_run.csv` one line a run, and the
other files the raw output. The per-frame dumps behind the per-run file, 100 MB,
are not kept.

## 2. The current code on a quiet machine

Three repeats each, from r1.

| row | load, length | late | worst of each run, µs | B a frame | collections |
|---|---|---|---|---|---|
| no device, log off | 50%, 20 s | 0 | 37/40/43 | 0 | 0 |
| GUI stand-in, whole log | 50%, 20 s | 0 | 38/42/43 | 642 to 651 | 0 |
| GUI stand-in, small log | 80%, 20 s | 0 | 49/54/171 | 644 to 650 | 0 |
| staging device, log off | 80%, 60 s | 0 | 70/72/83 | 0 | 0 |

## 3. Waking the devices

Two devices wait for each boundary and one reads `latest` in a hot loop, at 50%
load for 10 s. The loop runs from the root task.

- **today**: the loop takes the lock and notifies.
- **try**: it tries the lock and skips the wake when the try fails.
- **poll**: it bumps an atomic count, and a device reads it on a 1 ms sleep.
- **none**: it wakes nobody.

| busy processes | pass | frames a way | today | try | poll | none |
|---|---|---|---|---|---|---|
| 0 | r1 | 30 000 | 0 | 0 | 0 | 0 |
| 6 | r1 | 30 000 | 23 | 180 | 32 | 21 |
| 6 | r3 | 50 000 | 190 | not run | 0 | 4 |
| 20 | r1 | 30 000 | 27 452 | 27 380 | 26 536 | 27 298 |

- **The standalone loop's effect is there, smaller.** Beside 6 busy processes the
  thread was off its core more than 100 µs in 2.7% of r1's periods under today's
  wake, 0.15% under polling and 0.07% with nobody woken.
- **Most of that fits the wait.** Half of those gaps are under 112 µs. In r1 they
  cost no more late frames than the other ways had, and in r3 they did, in each
  of the five runs.
- **Beside 6 busy processes the loop runs on slow cores**, for more than 99% of
  its frames from the root task, whichever the way.
- **Fewer threads changed little.** With `-t 4` today's wake had 36 late frames
  and no wake 19, in r1.
- **Polling halves what a device sees.** The devices saw about 5000 of 10 000
  boundaries, since a sleep of 1 ms outlasts a period. The process allocated
  124 B a frame.
- **`try` gained nothing.** D-548 rejected skipping the wake for another reason.

## 4. The stall beside a hot stager

At 80% load, ten runs of 60 s each, from r1.

| row | runs with a late frame | late frames | worst, µs |
|---|---|---|---|
| the hot stager | 1 | 9 | 1196 |
| the same model, no device | 0 | 0 | 67 |
| a device that spins and stages nothing | 0 | 0 | 86 |

The one stall, frame by frame:

| frame | lateness, µs | compute, µs | off core, µs | core |
|---|---|---|---|---|
| 31 032 | 24 | 402 | 17 | 9 |
| 31 033 | 116 | 566 | 13 | 0 |
| 31 034 | 289 | 572 | 11 | 0 |
| 31 035 | 464 | 572 | 485 | 0 |
| 31 036 | 1114 | 564 | 17 | 0 |
| 31 037 | 1197 | 405 | 11 | 9 |

- **macOS moved the loop to a slow core.** At 80% load a frame there takes longer
  than its period, so the debt grows until the loop moves back. It was the only
  such move in the 1.8 million frames of these rows.
- **The shape is the one recorded before.** The review of 2026-12-21 saw one frame
  compute for 600 to 750 µs in place of about 470, and then late frames. It
  recorded no core, so that its stalls were the same is an inference.
- **One run of ten against none does not implicate the stager.** Nor did the row
  without it stall, which was the roadmap's condition for closing the entry.
- **Stalls of up to 0.9 ms come without a stager too**, in three root runs of r4
  (section 6). There the loop lost its core and never moved to a slow one.

## 5. A scheduled collection

The probe asks for `GC.gc(false)` at the head of the pacer's wait, once the
process has allocated a given amount since the last request and the wait covers
1.25 times the longest of the last eight pauses. It runs beside the churn device
and the GUI stand-in, for 20 s.

| load | pass | runs a row | late, today | late, every 4 MB | late, every 1 MB |
|---|---|---|---|---|---|
| 50% | r1 | 3 | 0 | 0 | 0 |
| 65% | r1 | 3 | 1 | 0 | 0 |
| 80% | r1 | 3 | 5 | 3 | 1 |
| 80% | r2 | 10 | 79 | not run | 99 |

- **The gain of r1 at 80% did not hold.** Over ten runs the schedule had 23
  episodes of lateness against 28, and 129 overruns against 140. Its median worst
  frame was 628 µs late against 483.
- **Its pauses are shorter and there are more of them.** The median pause fell
  from 246 to 198 µs, and the pause in all rose from 20 to 43 ms a run.
- **Without the condition on the wait**, every 1 MB at 80% load had 7 late frames
  in r1, all in one run.
- D-542 rested on the tree before D-528 and D-540. It now holds on the current one.

## 6. Where the loop runs

Julia 1.13 runs the root task on the one thread of its interactive pool.
`Threads.@spawn` puts a task in the default pool, where the framework puts the
device tasks. So a run called from the root task has a thread that no device
shares, and a spawned one does not.

Beside 6 busy processes, 50% load, five runs of 10 s each, from r3:

| wake | loop runs on | late, of 50 000 | worst, ms |
|---|---|---|---|
| today | the root task | 190 | 118 |
| today | `Threads.@spawn` | 7050 | 135 |
| today | a sticky task on thread 2, default pool | 358 | 74 |
| poll | the root task | 0 | 0.2 |
| poll | `Threads.@spawn` | 3105 | 169 |
| none | the root task | 4 | 0.4 |
| none | `Threads.@spawn` | 40 | 2.1 |

On a quiet machine, today's wake, five runs of 10 s each, from r4:

| load | loop runs on | late, of 50 000 | worst, µs |
|---|---|---|---|
| 50% | the root task | 5 | 903 |
| 50% | `Threads.@spawn` | 6 | 792 |
| 80% | the root task | 19 | 474 |
| 80% | `Threads.@spawn` | 50 | 1148 |

- **The loss beside busy processes is large and repeats.** r1 had 3114 late frames
  in 30 000 spawned against 23 from the root task, and every spawned run of r1 and
  r3 under today's wake had 819 or more late frames in 10 000.
- **It needs active devices.** With the waiting devices parked for the run it is
  40 frames. Polling devices bring it as woken ones do, so the wake itself is not
  the cause.
- **It needs a task that is not sticky, or a thread other than 2.** The held task
  is in the same pool and lost far less. The probe does not separate the two.
- **The loop did not move between Julia's threads** in any run.
- **macOS lowered the thread's priority.** Under `Threads.@spawn` with today's
  wake it was at its usual 31 in 10 to 39% of the samples, and the next three
  commonest values of each run were between 14 and 19. From the root task it was at 31 in 97% or more. Whether this is a cause
  or an effect was not found.
- **A spawned loop in the interactive pool did as the root task's did**, 1024
  against 741 late frames in 30 000 in r2. That task was built with `Task` and
  stayed on the root's thread. It was meant to stand for `Threads.@spawn`, and its
  label in r2, `l6_spawn`, misleads. `rt3.jl` has since been corrected.
- **On a quiet machine no clear difference was seen.** Six of the ten
  spawned runs of r4 and three of the ten root runs had a late frame, too few to
  tell the two apart.

§12.6's example calls `Threads.@spawn run!(sim; pace = 1)`.

## 7. Not checked

- `Threads.@spawn :interactive run!(sim; pace = 1)` itself, with one interactive
  thread or two, and what it does to a REPL on the same pool.
- Why a spawned loop loses its core so often.
- A load between 0 and 6 busy processes.
- The wake at a load above 50% beside busy processes.
- The cause of the stalls on a quiet machine.
- Linux.
