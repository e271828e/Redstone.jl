# Lateness on a quiet machine, 2026-12-19

Step 2 of `../../increments/roadmap_publication_garbage.md`, publication into
pooled snapshots (D-540), left one reading open. Its paced matrix of 2026-12-18
ran on a loaded machine, and its lateness was judged unreadable
(`../../increments/20261217_pooled_snapshots/notes_pooled_snapshots.md`,
section 4). This report records the same matrix run again on a quiet machine,
and what it took to make the machine quiet. A second matrix the same day,
in section 5, tests the first one's reading and measures a staging device.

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

**Staging breaks deadlines.** A device that stages four inputs at every frame
makes the framework allocate 2.1 kB a frame. The collector then runs about
every 13 s, and each collection takes 3.8 to 6.8 ms. In 60 s at 80% load 41 to
115 frames started more than 200 µs late, the worst 4.7 to 6.8 ms. This is the
framework's own garbage on the path every hardware-in-the-loop run takes.

**The trace causes most of that pause.** It keeps 14 heap objects for every
drained batch, for the life of the run. With the trace off the same run's
median pause is 0.23 to 0.26 ms and its longest 1.2 ms. The staging call's own
garbage remains, 1.5 kB and 34 objects a call.

**The stalls of 2026-12-18 followed the machine, mostly.** That matrix showed
stalls of 5.3 and 31.7 ms in runs with no collection. In the first matrix here
no frame of 30 runs started more than 405 µs late. In the second, one run of 27
had a frame 3.6 ms late with no collection.

**With an allocating device the tip overruns far less, and its worst frame is
later.** The tip runs a quarter of the base's collections and 1 to 5 overruns
where the base has 94 to 157. Its worst frame is 300 to 405 µs late, about
100 µs later than the base's in each configuration. Its collections start at
the same point of the frame as the base's, just after the frame's work, and
its longest pauses are longer, 0.5 to 0.65 ms against 0.35 to 0.5 ms. Why they
are longer was not found.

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
- **A first reading of that pattern, since found wrong.** It held that on the
  tip only the device allocates, so a pause starts anywhere in a frame. Section
  5.3 stamps each collection and finds that every one starts just after the
  frame's work, on both trees.

## 4. The second matrix: method

The second matrix ran the same day under the same state, and ended at 12:44.
Before each run WindowServer read at most 2.3% and Ghostty at most 0.1%, the
keyboard had been idle for 148 s or more, and the load average was 1.83 to
2.88. All 27 runs finished. The raw output is `results/matrix2.txt`, and
`results/tables2.md` holds the full tables.

It asks three questions. What does a device that stages at every frame
allocate? Where in a frame does a collection start? Does the tip hold the
tolerance beside the churn device at a lighter load?

The scripts are in `harness/`. `rt2.jl` is `rt.jl` with three additions.

- **A staging device.** `Hil` waits for each boundary and stages four root
  inputs, three `Float64` and one `SVector{3,Float64}`. It allocates nothing of
  its own. A component `Sink` gives the model those inputs. The device `tail`
  on the same model waits and stages nothing, as the baseline.
- **A stamp on each collection.** `gcstamp.c` holds two functions that Julia's
  collector calls before and after each collection, and each records the clock
  `time_ns()` reads. They are written in C. A Julia function registered there
  hung the process at the first collection, since it waits at a safepoint for
  the collection it runs inside.
- **Each collection against the schedule.** The run reports the tenth of the
  frame's period in which each collection starts, counted from the frame's
  scheduled start. The frame's work fills the first `busy` of the period and
  the wait the rest. It also sorts each late frame by whether a pause lay over
  its scheduled start.

`matrix2.sh` runs six configurations, three repeats each: the churn device at
50%, 65% and 80% load on both trees, and on the tip alone `tail` and `hil` at
50% for 20 s and `hil` at 80% for 60 s. The log is off in all of them.

## 5. The second matrix: results

### 5.1 Staging

| device, load, length | B a frame | collections | median pause, ms | longest pause, ms | worst lateness, µs | frames over 200 µs |
|---|---|---|---|---|---|---|
| `tail`, 50%, 20 s | 0 | 0/0/0 | none | none | 34/40/3567 | 0/0/11 |
| `hil`, 50%, 20 s | 2114 | 0/0/0 | none | none | 48/49/56 | 0/0/0 |
| `hil`, 80%, 60 s | 2137 | 4/4/5 | 3.8/3.9/4.0 | 4.8/6.2/6.8 | 4738/6123/6759 | 41/45/115 |

- **Staging four inputs allocates 2.1 kB a frame**, 2.1 MB/s at 1 kHz. The same
  loop without the `stage!` call allocates 0 B, so the garbage is the
  framework's.
- **A collection follows every 26 to 32 MB**, about every 13 s. None was full.
  Each took 3.8 to 6.8 ms, where a collection of the churn device's garbage
  takes 0.2 ms at the median. That garbage is 64 kB pieces, and staging's is
  small objects. A pause follows the count of the objects it finds, as D-530's
  Rationale says. The count was not measured.
- **Each collection costs a run of late frames.** The worst starts 4.7 to
  6.8 ms late, and the debt is repaid over about twenty frames at 175 µs a
  frame.
- **The 20 s runs at 50% load prove nothing.** They end before the first
  collection, after 42 MB.
- **The sites** are measured in section 5.6.

### 5.2 The churn device at three loads

| load | tree | collections | median pause, µs | longest pause, µs | lateness p99.9, µs | worst lateness, µs | frames over 200 µs | overruns |
|---|---|---|---|---|---|---|---|---|
| 50% | base | 375/377/381 | 184/187/188 | 336/345/409 | 14/15/16 | 40/41/46 | 0/0/0 | 0/0/0 |
| | tip | 86/87/87 | 217/217/222 | 550/565/1411 | 17/19/20 | 156/164/997 | 0/0/2 | 0/0/1 |
| 65% | base | 370/378/378 | 185/187/188 | 352/466/506 | 23/25/30 | 62/262/283 | 0/1/1 | 0/1/2 |
| | tip | 85/88/89 | 216/216/223 | 489/515/594 | 18/22/28 | 248/276/327 | 1/1/1 | 0/0/0 |
| 80% | base | 376/377/378 | 189/189/189 | 342/350/386 | 101/115/119 | 185/353/1010 | 0/1/8 | 148/156/161 |
| | tip | 85/86/89 | 207/218/230 | 498/627/656 | 131/132/166 | 418/552/685 | 5/6/12 | 4/5/11 |

- **At 50% load the tip holds the tolerance in two runs of three.** Its worst
  frames are 156 and 164 µs late. The third run had one pause of 1.4 ms and a
  frame 997 µs late.
- **At 65% the tip has one frame past 200 µs in every run**, and the base in
  two of three.
- **The tip's pauses are longer.** The median is 217 µs against 187 µs, and the
  longest of a run 0.5 to 0.65 ms against 0.35 to 0.5 ms. Each collection
  frees about as much on both trees, 7.5 to 7.9 MB against 7.0 to 7.1 MB. The
  tip collects every 230 ms and the base every 53 ms. The cause of the longer
  pause was not found.

### 5.3 Where a collection starts

Collections by the tenth of the period in which each starts, summed over the
three repeats. Tenths with none are left out.

| load | tree | tenths |
|---|---|---|
| 50% | base | 4th: 808, 5th: 325 |
| | tip | 5th: 260 |
| 65% | base | 5th: 740, 6th: 380, 7th: 5, 10th: 1 |
| | tip | 6th: 259, 7th: 3 |
| 80% | base | 3rd: 1, 7th: 1117, 8th: 13 |
| | tip | 7th: 242, 8th: 18 |

- **Section 3's reading is wrong.** On the tip a collection does not start
  anywhere in the frame. Every one starts where the frame's work ends, in the
  same tenth as the base's or the next.
- **Why the base overruns and the tip does not.** The base's collections start
  at publication's allocation, inside the frame's work, so the pacer counts an
  overrun. The tip's start once the frame's work is done, when a device
  allocates, and lengthen the wait instead.
- **Lateness is the pause less what the wait has left.** Both trees collect at
  the head of the wait. The tip's worst frame is later because its longest
  pauses are longer.
- **The churn device may flatter both trees.** It sleeps 1 ms on a timer and
  allocates when it wakes, and its wake follows the frame's work. Why was not
  sought. A device woken by its own input may start a collection at any point
  of a frame, and none was measured.
- **The late frames at 80% load on the tip**, 23 in three runs: 9 had a pause
  over their scheduled start, 2 a pause in the period before, 10 followed a
  late frame, and 2 had neither.

### 5.4 A stall with no collection

One `tail` run had a frame 3.6 ms late, with 11 frames past 200 µs and three
overruns. No collection ran in it, and WindowServer read 0.1% before it. One
run of the base at 80% load had a frame 1.0 ms late beside pauses of at most
0.39 ms. So a quiet machine still stalls now and then, twice in the 57 runs of
the two matrices. The cause was not sought.

### 5.5 What this leaves for a scheduled collection

D-542 rejects a young collection in the pacer's wait on measurements of the
tree before D-528 and D-540. On the tip the collections already start at the
head of the wait, so a schedule has no pause to move. It could still shorten
the pauses by collecting more often. The prototype's longest pause was 0.24 ms
at 499 collections against 0.29 ms at 202, on the old tree at 50% load
(`../20261211_publication_garbage/prototypes/a_gc_pacing.md`, section 4). A
pause of 0.25 ms fits the wait at 65% load, where the tip's 0.5 ms does not.
This was not measured.

### 5.6 Staging, site by site

`harness/stage_sites.jl` counts the bytes and the objects of one call, over
1000 calls, on a small model with the same four inputs. Its output is
`results/stage_sites.txt`.

| site | bytes | objects | kept |
|---|---|---|---|
| `stage!`'s own call, its four pairs | 256 | 6 | no |
| `_normalize` | 1184 | 27 | no |
| `stage_batch!`, the boxed batch | 64 | 1 | until the drain |
| the drain's write to the table | 0 | 0 | |
| the trace's record of the drained batch | 611 | 14 | for the run |
| a staged frame, in all | 2115 | 48 | |

- **The sum matches the paced run**, 2114 to 2137 B a frame.
- **`_normalize` is over half.** It builds an `Any` vector, a mask vector, a
  findings vector and a batch through a splat, and converts each value through
  a dynamic call. One pair staged in place of four costs 800 B.
- **The trace keeps what it records.** `_record!` in `src/trace.jl` allocates
  a `Vector{Pair{Int,Any}}` for each drained batch, boxes each value into it,
  and pushes it onto the trace. Nothing frees it before the next door.
- **The kept records are what makes the pauses long.** Two runs of `hil` at
  80% load for 60 s with `trace = false` allocated 1504 B a frame and ran 3
  collections each, 1.7 ms in all against 19 to 21 ms. The median pause was
  0.23 and 0.26 ms, and the longest 1.2 ms. They ran after the matrix with the
  machine not held quiet, so their lateness is not read.
- **It is the old log's fault again.** A record kept on the heap for every
  frame is promoted, and each collection pays for the ones kept since the
  last. The report of 2026-12-11 found it of the log of snapshots
  (`../20261211_publication_garbage/report.md`, section 3.3), and D-528 moved
  the log into storage the collector does not trace. The trace still grows on
  the heap, by 14 objects for each frame that drains a batch.
- **A long run was not measured.** No collection was full in 60 s. What the
  kept records cost after an hour, 50 million objects at 1 kHz, is not known.

## 6. Not checked

- Linux, and any real-time scheduling class there.
- Why the tip's pauses are longer than the base's.
- Why the churn device's collections follow the frame's work, and a device
  that allocates at a point of its own.
- A scheduled collection on the tip.
- The trace's kept records over a long run, and whether a full collection
  follows.
- Staging beside a trace that is off, on a quiet machine.
- Staging at 50% load for long enough to collect.
- More than three repeats, and any rate but 1 kHz.
- The real inspector bridge in place of the GUI stand-in.
- What the system's daemons did during the runs, and the cause of the two
  stalls.
