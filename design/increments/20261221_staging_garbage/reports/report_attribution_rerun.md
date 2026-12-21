## The hot stall's attribution rerun

The rerun narrows the cause but does not find it. The stalls cluster on the rows with the counting drain: 2 of 5 runs here and 4 of 8 with phase B. The baseline has none in 8. Two causes are excluded: the hot stager landing on the loop's thread, and a skip at the stalled frame's top. Five runs a row do not separate the counting drain from the ruled cell.

**The clean run**
- The output is `probes/phase_b3.out`; the stopped first try is `probes/phase_b2_disturbed.out`, not tabulated.
- Before starting, `ps` showed no `julia` process.
- The run started at 16:23:44 and ended at 16:40:07 (`probes/phase_b3_times.txt`).
- `pmset -g log`: "Display is turned off" at 16:23:44, and the next "Display is turned on" at 16:40:07, which was my wake at the end. The display never turned on during the run, so all 15 runs are clean.
- Settings as before: cells=10240, hz=1000, busy=0.8, 60 s, log off, `-t auto` (10 threads). No run had a collection or any bytes a frame.

**What I added, in `probes/harness/rt2.jl` alone** (the earlier copy is `rt2_before_attribution.jl`):
- **The loop's thread:** its id and whether its task is sticky, noted at each stamp on the loop's task, plus a count of moves.
- **The hot device's thread:** `Threads.threadid()` read on every pass, counting the passes on the loop's thread and the changes of thread.
- **The worst frame:** its index, its time since the run's start, its lateness and its compute time.
- **With `count=on` only:** whether the worst frame's top skipped the hot writer, and the skips within 2 frames of it.
  - The counting `_drain!` records each skip's frame top in a buffer reserved before the run.
  - The frame top is read as (tries + 1) ÷ 2, since two writers drain at each top.
  - The figure cannot be had without that counting drain, so the `count=off` rows read "na".
- The smoke of each row (6 s) ran clean.

**Per run.** Worst lateness, peak debt and the worst frame's compute are in µs. In every run the loop was on thread 1, sticky, with 0 moves.

| row | rep | worst | > 200 µs | overruns | peak debt | collections | worst frame | at, s | its compute | passes on loop's thread | thread changes | skipped |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| ruled, counted | 1 | 1069.3 | 12 | 3 | 1040.9 | 0 | 6615 | 6.615 | 449.6 | 0 | 0 | 861 |
| ruled, uncounted | 1 | 218.5 | 1 | 1 | 192.3 | 0 | 51123 | 51.122 | 428.4 | 0 | 0 | – |
| baseline | 1 | 67.0 | 0 | 0 | 0 | 0 | 8808 | 8.807 | 432.2 | 0 | 0 | – |
| ruled, counted | 2 | 51.2 | 0 | 0 | 0 | 0 | 12050 | 12.049 | 432.0 | 0 | 0 | 3889 |
| ruled, uncounted | 2 | 41.3 | 0 | 0 | 0 | 0 | 50418 | 50.417 | 419.5 | 0 | 0 | – |
| baseline | 2 | 81.4 | 0 | 0 | 0 | 0 | 7170 | 7.169 | 432.2 | 0 | 0 | – |
| ruled, counted | 3 | 50.7 | 0 | 0 | 0 | 0 | 14570 | 14.569 | 460.6 | 0 | 0 | 725 |
| ruled, uncounted | 3 | 77.9 | 0 | 0 | 0 | 0 | 25243 | 25.242 | 449.8 | 0 | 0 | – |
| baseline | 3 | 62.4 | 0 | 0 | 0 | 0 | 9422 | 9.421 | 442.0 | 0 | 0 | – |
| ruled, counted | 4 | 886.2 | 9 | 4 | 838.8 | 0 | 7117 | 7.117 | 437.0 | 0 | 0 | 4125 |
| ruled, uncounted | 4 | 44.1 | 0 | 0 | 0 | 0 | 55886 | 55.885 | 431.1 | 0 | 0 | – |
| baseline | 4 | 57.7 | 0 | 0 | 0 | 0 | 28468 | 28.467 | 434.4 | 0 | 0 | – |
| ruled, counted | 5 | 51.1 | 0 | 0 | 0 | 0 | 7546 | 7.545 | 436.9 | 0 | 0 | 3858 |
| ruled, uncounted | 5 | 62.1 | 0 | 0 | 0 | 0 | 16436 | 16.435 | 431.0 | 0 | 0 | – |
| baseline | 5 | 50.3 | 0 | 0 | 0 | 0 | 30599 | 30.598 | 467.5 | 0 | 0 | – |

- In the counted rows, the worst frame's top did not skip the hot writer in any run, and no skip fell within 2 frames of it.
- The runs that stalled had one frame computing 648–654 µs, or 615 µs for the uncounted stall, against a median near 445. The worst frame itself computed normally.

**Min/median/max per row**

| row | worst, µs | > 200 µs | overruns | peak debt, µs | skipped | longest compute, µs | p99.9, µs |
|---|---|---|---|---|---|---|---|
| ruled, counted | 50.7/51.2/1069.3 | 0/0/12 | 0/0/4 | 0/0/1040.9 | 725/3858/4125 | 459/476/654 | 30.8/32.4/32.8 |
| ruled, uncounted | 41.3/62.1/218.5 | 0/0/1 | 0/0/1 | 0/0/192.3 | – | 459/479/615 | 31.5/32.7/34.0 |
| baseline | 50.3/62.4/81.4 | 0/0/0 | 0/0/0 | 0/0/0 | – | 462/476/495 | 31.2/31.5/34.5 |

**What the figures show**
- **Not the hot stager on the loop's thread.** The loop's task stays on thread 1, sticky, with no move. The hot device never ran a pass on thread 1 and never changed thread in any run.
- **Not a collection.** There were none.
- **Not the skip at the stalled frame's top.** None of the four stalled frames' tops skipped, and no skip fell within 2 frames of them.
- **Each stall has the same shape:** one frame computes about 200 µs longer than usual, then one frame starts about 0.9–1.07 ms late with a normal compute, and the debt drains over 8–11 frames.
- **It clusters on the counting drain:**
  - ruled with the counting `_drain!`: stalled in 2 of 5 here and 2 of 3 in phase B, so 4 of 8, both stalls here at 6.6–7.1 s;
  - ruled without it: one small event, 218 µs and 1 late frame, in 5 runs;
  - baseline: 0 of 5 here and 0 of 3 in phase B.
- **The skip count varies widely** between counted runs, 725 to 4125 a minute, so the stager and the drain interleave differently from run to run.

**What they do not show**
- They do not separate the counting `_drain!` from the ruled cell. 4 of 8 against 0 of 8 is suggestive, not decisive (Fisher's exact test, two-sided, p ≈ 0.08).
- The one small uncounted event could be the machine or the cell.
- They do not say what lengthens the one frame's compute, or what delays the next frame's start by about a period.
- More repeats of the counted and uncounted rows, or a counter that writes nothing on the loop's path, would be needed to settle it. I did not rerun.

**Files:** harness `probes/harness/rt2.jl`, script `probes/harness/phase_b2.sh`, milestones in `notes_prototype.md`. No change to `src/` or `test/`.
