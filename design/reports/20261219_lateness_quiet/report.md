# Lateness on a quiet machine, 2026-12-19

Step 2 of `../../increments/roadmap_publication_garbage.md`, publication into
pooled snapshots (D-540), left one reading open. Its paced matrix of 2026-12-18
ran on a loaded machine, and its lateness was judged unreadable
(`../../increments/20261217_pooled_snapshots/notes_pooled_snapshots.md`,
section 4). This report records the same matrix run again on a quiet machine,
and what it took to make the machine quiet.

Pinned: the base at `a9d566fd`, the tree before D-539, D-540 and D-541. The tip
at `5669da7a`, whose `src/` and `test/` last changed at `c5f24d53`. Julia
1.13.5 with `-t auto`, 10 threads and 10 collector threads. macOS 27.0.1 on an
Apple M4 with 4 performance and 6 efficiency cores and 16 GB, on AC power,
with one 5K display. Nothing was run on Linux.

## Summary

**With quiet devices the tip meets the 200 µs tolerance with room.** In the
nine runs whose devices are none or the GUI stand-in, no frame of 180 000
started more than 63 µs late. Lateness at the 99.9th percentile was 16 to
25 µs. No collection ran, and no frame overran.

**The stalls of 2026-12-18 followed the machine.** That matrix showed stalls of
5.3 and 31.7 ms in runs with no collection. Here no frame of any of the 30 runs
started more than 405 µs late.

**With an allocating device the tip overruns far less, and its worst frame is
later.** The tip runs a quarter of the base's collections and 1 to 5 overruns
where the base has 94 to 157. Its worst frame is 300 to 405 µs late, about
100 µs later than the base's in each configuration. The cause is not
established. Section 3 gives a reading.

**A working session is the machine's largest load.** The terminal's redraw of
an agent's progress line cost about 60% of a core. The matrix ran with the
session waiting and the display asleep.

## 1. Method

The harness is step 2's, in
`../../increments/20261217_pooled_snapshots/probes/harness/`. `rt.jl`, `rt.sh`,
`summ.py` and `tabulate.py` ran unchanged. Two scripts differ, and both are in
`harness/` here.

- `matrix.sh` gained one line. Before each run it records WindowServer's and
  Ghostty's CPU and the seconds since the last key press, as an `ENV` line.
- `quiet_run.sh` is new. It puts the display to sleep, waits two minutes, and
  runs the matrix under `caffeinate -i`.

The matrix is the same 30 runs: five configurations, the two trees interleaved,
three repeats, 20 s a run at 10 240 cells and 1 kHz. Each tree ran one run of
3 s beforehand, so no measured run paid for precompilation. The matrix took
about 13 minutes and ended at 11:59. The raw output is `results/matrix.txt`,
and `results/tables.md` holds the five full tables. The matrix labels the tip
`wt`.

Lateness is a frame's start against the schedule, as the harness defines it.
An overrun and a re-anchor are the pacer's own counts.

## 2. The machine's state

What disturbed the first attempt to read the machine, in the order found:

- **The session's own drawing.** While the agent's session worked, WindowServer
  took 45 to 47% of a core and Ghostty 11 to 12%. With the session still they
  took 1.1 to 1.8% and at most 1%, on the same screen with the display awake.
  Ghostty redraws the session's progress line, and WindowServer composites the
  window at 5K each time. Every reading taken by a working session therefore
  carries this load.
- **The screensaver.** It starts after 10 minutes without input and plays an
  aerial video. WindowServer then took 20 to 24%, beside the video's decoder
  and the wallpaper extension. A display put to sleep with
  `pmset displaysleepnow` avoids it, and WindowServer took under 2%.
- **`runningboardd`.** With the screen locked and the session working it took
  9 to 22%. Its log showed Ghostty taking an "AppNap adapter assertion" about
  96 times a second. It stopped with the session's drawing.

What the matrix ran under:

- The display was asleep and the session waited on the run, with no timer.
- Nobody touched the keyboard. The idle time before each run rises from 237 s
  to 960 s in steps of 25 s.
- Before each run WindowServer read at most 2.0% and Ghostty at most 0.3%.
- Firefox was closed. TIDAL, Podcasts and Raycast were open and read 0%.
- The load average before each run was 1.68 to 2.35. The runs themselves
  follow one another without a pause, and their share of it was not separated.
- The system's own daemons were not controlled. In a sample taken before the
  matrix, `launchd` read 11% once and `spotlightknowledged` 3.5% once, each in
  one sample of ten.

## 3. Results

Each cell is the minimum, the median and the maximum over the three repeats.

**Quiet devices.**

| configuration | tree | B a frame | collections | lateness p99.9, µs | worst lateness, µs | frames over 200 µs | overruns |
|---|---|---|---|---|---|---|---|
| `log=off device=none busy=0.5` | base | 99 248 | 307/309/310 | 16/16/17 | 38/44/350 | 0/0/1 | 0/0/1 |
| | tip | 0 | 0/0/0 | 16/20/20 | 40/47/63 | 0/0/0 | 0/0/0 |
| `log=on device=gui busy=0.5` | base | 100 165 | 302/303/307 | 15/16/18 | 36/38/40 | 0/0/0 | 0/0/0 |
| | tip | 644 | 0/0/0 | 16/16/17 | 27/40/44 | 0/0/0 | 0/0/0 |
| `log=small device=gui busy=0.8` | base | 100 166 | 303/304/310 | 39/43/46 | 149/161/177 | 0/0/0 | 126/142/143 |
| | tip | 644 | 0/0/0 | 16/25/25 | 33/52/62 | 0/0/0 | 0/0/0 |

**An allocating device**, the churn device at 20 MB/s.

| configuration | tree | B a frame | collections | longest pause, ms | lateness p99.9, µs | worst lateness, µs | frames over 200 µs | overruns |
|---|---|---|---|---|---|---|---|---|
| `log=off device=gui+churn busy=0.8` | base | 133 298 | 384/390/393 | 0.27/0.34/0.37 | 88/90/92 | 124/210/251 | 0/1/1 | 94/116/118 |
| | tip | 33 506 | 92/93/94 | 0.33/0.33/0.36 | 101/103/107 | 300/304/324 | 1/1/1 | 1/1/1 |
| `log=small device=gui+churn busy=0.8` | base | 133 140 | 382/387/387 | 0.28/0.30/0.41 | 98/98/101 | 242/263/280 | 1/1/2 | 153/156/157 |
| | tip | 33 506 | 92/92/94 | 0.37/0.42/0.43 | 116/124/127 | 335/391/405 | 3/3/5 | 3/5/5 |

Neither tree ran a full collection or re-anchored in any run. No run printed a
`LATE` line, which the harness writes for a frame more than 1 ms late.

**Readings.**

- **Quiet devices.** The tip meets the tolerance in all nine runs. Its worst
  frame is 63 µs late, against 350 µs on the base. At 80% load the base
  overruns 126 to 143 times in 20 s, since a young pause of 0.3 ms does not fit
  the frame's wait, and the tip never does.
- **The base's one late frame.** One deviceless run on the base had a frame
  350 µs late with one overrun. Its longest pause was 0.29 ms. The cause was
  not sought.
- **An allocating device.** The tip's collections fall from about 390 to about
  93 and its overruns from over 90 to at most 5. Its worst frame is later in
  all six runs, and so is its 99.9th percentile, by 10 to 30 µs. The report of
  2026-12-11 measured the same pattern in its second and fifth tables
  (`../20261211_publication_garbage/report.md`, section 5).
- **A reading of that pattern, not verified.** On the base most collections
  start at the loop's own allocation, at the end of a frame's work, where the
  wait begins (that report, section 3.1). Such a pause makes the frame overrun
  by part of its length. On the tip only the device allocates, so a pause
  starts anywhere in a frame. One that falls in the wait's last stretch delays
  the next frame's start by its whole length, 0.3 to 0.4 ms, and counts as no
  overrun. A stamp of each collection's start against the frame's phase would
  test it.

## 4. Not checked

- Linux, and any real-time scheduling class there.
- The reading of section 3. No run stamped a collection against the frame.
- A device that stages at every frame. No configuration has one, so staging's
  garbage has no figure (`_normalize` in `src/dataplane.jl`).
- More than three repeats, and any rate but 1 kHz.
- The real inspector bridge in place of the GUI stand-in.
- What the system's daemons did during the runs.
