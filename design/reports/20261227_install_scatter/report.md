# How much compiled copies of one source differ, 2026-12-27

`design/tools/bench` compiles each revision once and times that one copy, an
*install*, many times. The notes of the clock's limit
(`../../increments/20261227_clock_limit/notes_clock_limit.md`, "Performance") found
that two installs of one source can differ by more than the losses the tool marks.
This report measures how much, on which rows, and how often the tool then marks
falsely.

Pinned: master at `47f29232`, Julia 1.13.5, one thread, macOS on an Apple M4, on AC
power with the display off. Only `frame.jl` was run.

## Summary

- **`types_300` varies by install,** by 3.6% (standard deviation), beside 3.3%
  between runs of one install.
- **No other row passed the bar on all six rounds.** For the four whole simulations the estimate is 0.4%
  at most, and for the rest 1.2% at most.
- **The tool marks falsely on `types_300` about once in six comparisons.** On the other
  ten rows together it does so about once in 240.
- **The rule changed, the tool did not.** A repeat now runs on fresh installs. Eight
  installs a tree would cure the one row, but cost code, about 2 GB a comparison and
  2 to 3 minutes of compiling.

## What was run

`harness/scatter.py` made 16 installs of the one source, each in its own folder with its
own depot, and ran `frame.jl` 3 times on each, in a new random order each round. One run
at a time, 48 runs, 13 minutes. `harness/repeat.py` timed the same 16 installs again, 3
rounds more, about 3 minutes after the first ended.

For each row, a shuffle test asks whether installs differ by more than their runs
explain. It shuffles the 16 values within each round 20 000 times and counts how often
the installs' means spread as widely as they did. The bar is the tool's own, 1 in 400,
and was set before the numbers arrived.

## What it showed

| Row | Chance, test | Chance, repeat | Chance, both | Run scatter, both | Install scatter, both |
|---|---|---|---|---|---|
| `small` | 0.35 | 0.63 | 0.56 | 1.5% | 0.0% |
| `aircraft` | 0.0023 | 0.93 | 0.15 | 1.5% | 0.4% |
| `repeated` | 0.16 | 0.12 | 0.16 | 0.8% | 0.2% |
| `distinct` | 0.33 | 0.28 | 0.88 | 2.7% | 0.0% |
| `types_1` | 0.032 | 0.79 | 0.11 | 3.8% | 0.9% |
| `types_16` | 0.39 | 0.015 | 0.033 | 3.0% | 1.2% |
| `types_64` | 0.34 | 0.34 | 0.22 | 3.2% | 0.7% |
| `types_300` | below 0.0001 | 0.0031 | below 0.0001 | 3.3% | 3.6% |
| `events_1` | 0.91 | 0.53 | 0.28 | 4.0% | 0.8% |
| `events_20` | 0.58 | 0.028 | 0.023 | 2.6% | 1.1% |
| `events_100` | 0.97 | 0.13 | 0.64 | 1.9% | 0.0% |

- **By the bar, the repeat alone marks no row.** `types_300` misses it narrowly, at
  0.0031 over 400 000 shuffles, against 0.0025.
- **The same installs were slow again.** After the test, `i04`, `i15` and `i16` were named
  as the slow ones of `types_300`. In the repeat they were the three slowest of the 16,
  which chance does once in 560. Their medians there were 3622, 3802 and 3752 ns, and
  the other 13 lay between 3329 and 3491.
- **`aircraft` was marked in the test and not in the repeat.**
- **`types_1` may vary too, by about 1%.** Its installs ranked alike in the two sessions,
  which chance does about once in 480. That check was made on all eleven rows after the
  numbers were in, so it is a hint and no more.

The repeat was run because the test's verdict on both marked rows changed without its
first round, which another session's light file work may have overlapped. The rule for
that was also set beforehand. The load average gives no sign of a disturbance.

## How often the tool marks falsely

`harness/both.py` applies the tool's `differs` to every pair of the 16 installs, 6 runs
each. The source is the same, so every mark is false.

| Rows | Marked |
|---|---|
| `types_300` | 19 of 120 pairs |
| `small` | 2 of 120 |
| `types_64`, `events_1`, `events_20` | 1 of 120 each |
| the other six | 0 of 120 each |

The tool runs 8 a tree and not 6, so its own rate may differ somewhat. Two repeats on
independent installs would both mark `types_300` falsely, and in one direction, about
once in 80.

## What it does not show

- **That the other rows do not vary by install.** A scatter of about 1% could hide in
  them.
- **Why `types_300` does.** Nobody looked at the machine code.
- **That compiling again in the same folder gives a copy that times differently.** Each
  install here had its own folder, while the rule deletes one folder and lets the tool
  fill it again.
- **Anything about the first run or the lateness.**

## A limit of Julia's to know

Julia keeps at most 10 compiled copies of a package in one depot and deletes the oldest
(`MAX_NUM_PRECOMPILE_FILES` in `base/loading.jl`). More installs than that need several
depots.

## Files

`results/runs.jsonl` and `results/repeat.jsonl` hold every run, and the `.txt` files the
tables printed from them. `harness/without_first_round.py` repeats the test's analysis
without its first round. The scripts ran from a scratch folder, and only their paths and
header comments have changed since.
