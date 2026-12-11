# Publication's garbage, 2026-12-11

`pending.md`'s bullet "Publication's garbage" asks for an analysis on a
model of real size before any ruling (§9.8, §10.7, §11.2, D-269). The
requirement behind it is a paced run in which no collection pause breaks a
frame deadline. This report measures the untouched tree at 10 000 cells and
1 kHz, finds where the pauses come from, prototypes three changes and their
combination, and measures each. The user widened the brief on 2026-12-11:
the goal is Redstone's use as a soft real-time platform, radical changes
are in scope, logging must stay available, and no capability may be lost.

## Summary

**The log is the problem, not publication's short-lived garbage.** With the
log off, the untouched tree meets a 200 µs tolerance at 1 kHz when the
model uses half of each frame. A young collection there costs 0.15 to
0.35 ms and fits the slack. With the log on, retained snapshots are
promoted to the old generation, and full collections of 10 to 14 ms cost
three to six forgiven re-anchors in 20 s, at any slack.

**A young pause is about as long as the tolerance.** It costs the same
whether 81 kB or 8 MB is pending. So no schedule can make it fit a frame
with 20% of slack. At that load, with an allocating device attached, the
untouched tree overruns 28 to 78 times in 20 s with the log off.

**Two changes together remove every collection from a quiet paced run.**
Prototype B stores the log in rows of bits types and lets `log` take a read
set. Prototype C publishes into pooled snapshots that a reader holds
through one hazard slot per handle. With both, a paced run that logs the
whole table allocates 0 B per frame. With the GUI stand-in attached, at 80%
load and a thinning log, the worst frame of three runs was 130 µs late.
The untouched tree's was 13.6 ms.

**Each alone leaves the other's cost.** B alone ends the full collections
and keeps publication's 99 kB per frame. C alone ends that garbage with the
log off and changes nothing with the log on.

**Scheduling collections does not help.** Prototype A collects in the
pacer's wait and can hold collection off while a frame computes. It places
pauses and cannot shorten them. With the log on it made more full sweeps,
7 to 12 where the baseline had 3 to 6. Holding collection off also pins
the loop's task to its thread and silences other tasks' `GC.gc()`.

**What remains is the devices' own garbage.** With a device that allocates
20 MB/s at phases unrelated to the frame, B and C together still take
about one young collection a second, and 4 to 18 frames in 20 s run past
200 µs, the worst 0.65 ms late. The untouched tree's figures there are 95
to 132 frames and 12.8 ms.

**Nothing is lost, by the suite.** The combined tree passes the full gate,
13471 assertions, and the examples' 344. It changes three contracts: a
snapshot a device takes is lent until that handle's next take, `logged`
builds its snapshots on call, and `latest(sim)` returns an owned copy.

**This machine stalls for milliseconds with no collection.** Several runs
show stalls of 2 to 36 ms while the collector ran nothing. Every final
figure is therefore given over three interleaved repeats. Nothing here was
measured on Linux, the likely host.

## 1. Scope and method

**The tree.** Everything was measured at `327a54d9`. The untouched tree is
the baseline. Each prototype is a detached worktree of that commit with one
patch from `patches/`.

**The machine.** Apple M4, 10 cores, macOS, Julia 1.13.5, `-t auto`, which
gives 10 threads and 10 collector threads.

**The target.** 1 kHz frames, about 10 000 `Float64` cells, no frame more
than 200 µs late. The user set it as a starting point and said a lower rate
and a looser tolerance may do in practice.

**The harness.** `harness/rt.jl` runs one paced run and prints one result
line. `harness/rt.sh` wraps it and parses the collector's own log.

- *The model.* 160 components, each with one state and one output of 64
  `Float64`s, so 10 240 cells in one store, plus one stamping component.
- *The load.* The stamping component spins a calibrated count of
  iterations at each derivative call, so the model computes a set fraction
  of each frame, `busy`. The spin polls the safepoint. A count is used and
  not a time span, since a time span absorbs a pause that lands inside it.
- *Lateness.* The stamping component records wall time at every stage. A
  frame's start is its first stamp strictly inside the frame's span, which
  is the integrator's second stage. The evaluations at the frame's top time
  run before the pacer's wait. Lateness is that start against the schedule,
  the anchor estimated as the tightest start and re-anchored past five
  frames as the pacer does.
- *The GUI stand-in.* A device that wakes at 60 Hz, holds the latest
  snapshot and encodes 256 of its values as JSON.
- *The churn device.* A device that allocates 20 MB/s in 64 kB pieces,
  every millisecond, at phases unrelated to the frame.
- *The log.* `log=off`, `log=on` at the defaults, or `log=small`, which is
  `log_max = 4096`, so that a 20 s run thins the log several times.

**What is exact and what is not.** Bytes per frame and collection counts
are exact. Pause lengths are the collector's own log lines. Lateness
depends on the machine's load, so the final matrix ran alone on the
machine, serially, with the six variants interleaved inside each repeat.

**Who measured what.** I took sections 2 and 5. Four high-tier agents
built the prototypes, one each, and took the figures in sections 3 and 4
while sharing the machine. Their reports are in `prototypes/`, and where
this report quotes one it says so.

## 2. The baseline

### 2.1 A first look at 2048 cells

The first probe, `probes/first_baseline.jl`, ran 20 s at 1 kHz with a model
that computes almost nothing. Publication allocates 17.3 kB per frame
there. Its output was printed and not kept.

| configuration | collections | full | median pause | longest pause | overruns | forgiven re-anchors |
|---|---|---|---|---|---|---|
| `log = false`, no device | 51 | 0 | 0.18 ms | 0.44 ms | 0 | 0 |
| `log = false`, one waiting device | 50 | 0 | 0.20 ms | 0.50 ms | 0 | 0 |
| log at the defaults | 5 | 2 | 2.27 ms | 10.05 ms | 4 | 2 |
| `log_max = 4096` | 20 | 3 | 0.41 ms | 10.37 ms | 7 | 3 |

With the log off no pause made a frame late, though a 0.44 ms pause in a
1 ms frame should straddle a deadline about half the time. The reason is
in section 3.1.

### 2.2 The target size

The baseline rows of section 5 are the measurement of record. Three
readings from them:

- Publication allocates 99 184 B per frame at 10 240 cells, 99 MB/s at
  1 kHz. That is about 16 young collections a second.
- With the log off and half a frame of slack, the worst frame of two runs
  was 44 and 74 µs late. The third run had a 36 ms stall, which no
  collection explains.
- With the log on, every run had 3 or 4 full collections and as many
  forgiven re-anchors, the longest pause 13.8 ms.

### 2.3 The machine's own stalls

Two runs of one configuration, `log=off device=gui+churn busy=0.5`,
disagree. The one in `results/baseline_churn.txt` had 119 frames past
tolerance, the worst 5.8 ms, and two forgiven re-anchors, while its longest
collection was 0.42 ms. The `-t auto` row of
`results/baseline_threads.txt` is the same run again, and its worst frame
was 60 µs late. Thread layout does not explain it: that file also runs
`--gcthreads=1`, `-t 4` and `-t 3,1`, and none shows such a stall. In the
final matrix four runs show stalls, one of them in a run with no collection
at all.
I did not find the cause. It may be the scheduler's handling of the
machine's two kinds of core.

## 3. Where the pauses come from

### 3.1 The loop's own collections place themselves

In a deviceless run the only allocation is `publish!`, at the end of the
frame's work. The collector's trigger is an allocation, so every collection
starts there, where the slack begins. It delays the next frame only when it
outlasts the slack. This is why the 2048-cell runs of section 2.1 showed
pauses and no late frame. A collection that another task's allocation
triggers can start anywhere in the frame.

### 3.2 A young collection's cost is flat in the garbage

Agent A timed `GC.gc(false)` on the harness model (`probes/a/p2_young.jl`).
It takes 0.09 ms whether it runs every frame with 81 kB pending, every 10
frames or every 100 frames with 8 MB pending. A 512 MB flat array live
changes nothing. 256 MB of small old objects live doubles it to 0.19 ms.
From the paced loop, with devices and 10 collector threads, it measured
0.15 to 0.3 ms. The cost follows the count of live old objects, which is
what a log of retained snapshots is.

### 3.3 The log's snapshots make collections full

Agent A read `Base.full_sweep_reasons()` after a logged run
(`probes/a/p3_full.jl`). The collector names a large promotion rate and a
large heap growth. Retained snapshots are promoted, and thinned ones die
in the old generation, where only a full sweep frees them. While nothing
has been thinned, the full sweeps reclaim nothing.

### 3.4 The collector's switch is per thread

Agent A read `jl_gc_enable` at the `v1.13.5` tag and confirmed it by
experiment (`probes/a/p1_enable.jl`). `GC.enable(false)` sets a flag on the
calling thread behind a process-wide counter. A task that disables on one
thread, migrates and enables on another leaves collection off for the
process. It reproduced the leak in 5 of 5 trials. A gate therefore has to
pin the loop's task while a frame computes, and `publish!`'s lock is a
yield point inside that span.

### 3.5 Compiled code has no safepoint at a back edge

Agent A requested a collection from another thread while a body ran
(`probes/a/p4_safepoint.jl`). A call-free 40 ms loop held it for 31 to
35 ms, and so did a loop of `ccall`s. A loop that calls a function not
inlined reached a safepoint in 0.05 ms, and a real frame of the harness
model in 1.3 to 5.5 µs. So a model made of many stage calls stops at once.
A long inlined kernel or a long C call holds every thread for its length
when a collection is pending.

## 4. The prototypes

Each agent's report, in `prototypes/`, gives the build per file, the tests
and the hazards. This section gives what each does and what it costs.

### 4.1 A: the pacer owns collection

`patches/a_gc_pacing.patch`, 10 files, +286 −14. The wait collects young
when enough has been allocated and the slack covers 1.25 times the recent
pauses. A second variant, the gate, also holds collection off from the
wait's end to the frame's last publication, and collects at the frame's end
when the trigger fired meanwhile. With the gate no collection ran while a
frame computed in any run the agent measured.

Its costs: 2 to 2.5 times more young collections; the loop's task pinned
to its thread during each frame, against §12.2's "there is no pinning and
there are no sticky tasks"; collection held off process-wide for the busy
part of every frame, so that another task's `GC.gc()` returns without
collecting, 72 to 99 of 200 calls in the agent's probe; and a dependence
on three internals of the collector.

### 4.2 B: a log the collector does not trace

`patches/b_flat_log.patch`, 7 files, +661 −128. The log copies each
retained boundary's table and status into rows of bits types, reserved
when the run opens, and never holds a published snapshot.

- `log = true` logs the whole table, `log = false` nothing, and
  `log = reads(...)` only the read set's entries.
- §11.2's three guarantees hold: the bound continuously, global coverage
  at the effective stride, the endpoints outside the bound. Thinning moves
  slot numbers and never rows, a constant amount of work per retained
  append. A test checks it against an independent model of §11.2's sketch.
- `logged(sim)` builds its snapshots on call. They equal the published ones
  in value and are no longer the same objects. Under a selection `logged`
  is refused.
- `series` is unchanged on a whole-table log. On a selection it answers
  the cells the selection logged and refuses the rest.

Its costs, by the agent's figures: the whole-table copy adds 2.4 to 5 µs
per publication at 10 240 cells, and a selection nothing measurable.
`logged` on 20 001 rows takes 70 ms and allocates 1.9 GB, against 0.65 ms.
A finite `log_max` reserves all its rows at the door, 5.4 GB at the default
for this model, which Julia counts as live heap. The untouched log reaches
the same size once it fills. A selected log keeps no status.

### 4.3 C: publication that allocates nothing

`patches/c_leased.patch`, 10 files, +281 −115. `publish!` rewrites a pooled
snapshot that neither `latest` nor any reader's hazard slot names.

- Each device handle owns one slot. A take loads `latest`, stores it in
  the slot and loads `latest` again, retrying while the two differ. The
  loop skips the record `latest` names and every record a slot names. The
  four accesses are sequentially consistent. The pool never passes the
  slot count plus two, and the loop never waits.
- A snapshot from `latest(handle)` or `wait_next_snapshot(handle)` is lent
  until that handle's next take. `copy(snapshot)` keeps one. There is no
  release call. `gather(handle, s)` and `peek` refuse a snapshot past its
  lease as `DeviceContractMismatch`.
- `latest(sim)` returns an owned copy, the same object until the next
  publication.
- `Snapshot` becomes a mutable struct.

The agent's stress probe, `probes/c/race.jl`, made about 200 000 takes with
no torn or moved snapshot, and a mutant that stores no slot was caught at
once. I read the take, the pick and `publish!` and found no hole. The
argument rests on sequentially consistent atomics forming one total order,
which is reasoned and not proven.

Its costs: a crashed or wedged device pins one table of memory; a slot is
never removed after `detach!`; several tasks sharing one handle end each
other's leases; `latest(sim)` polled beside a running loop copies the table
once per new boundary.

### 4.4 D: the three combined

`patches/d_combined.patch`, 20 files, +1230 −234. The log is B's verbatim,
and everything in C that existed so that the log could hold a snapshot is
gone. `publish!` keeps the baseline's order, the log behind the store of
`latest`: the log now only reads the record `latest` names, which the loop
never rewrites. A is carried behind `ENV["REDSTONE_GC_PACING"]` and off by
default.

On this tree the full gate passes, 13471 assertions in 37 files, and the
examples' 344. About a dozen tests changed where the new contracts make
their old form wrong. The race probe, also run with a thinning log under
it, found nothing. Per run the loop still allocates 688 B of set-up and
tail, and nothing per frame.

## 5. The final measurement

Six variants, five configurations, three repeats, 20 s a run, 10 240 cells
at 1 kHz, alone on the machine. The command is
`harness/measure.sh results/final_matrix.txt 20 3`, and
`harness/tabulate.py` makes the tables. Counts and lateness read
min/median/max over the three repeats. The longest pause is the longest of
the three runs.

**`log=off device=none busy=0.5`**

| variant | B per frame | collections | full | longest pause, ms | lateness p99.9, µs | worst lateness, µs | frames over 200 µs | overruns | re-anchors | heap, MB |
|---|---|---|---|---|---|---|---|---|---|---|
| baseline | 99184 | 324/325/326 | 0/0/0 | 0.26 | 24/26/30 | 44/74/36462 | 0/0/6 | 0/0/4 | 0/0/1 | 31 |
| A, gate | 99232 | 740/740/740 | 0/0/0 | 0.24 | 21/26/35 | 43/43/46 | 0/0/0 | 0/0/0 | 0/0/0 | 47 |
| B | 99184 | 324/325/326 | 0/0/0 | 0.27 | 23/24/25 | 39/40/40 | 0/0/0 | 0/0/0 | 0/0/0 | 39 |
| C | 0 | 0/0/0 | 0/0/0 | none | 25/27/33 | 41/42/45 | 0/0/0 | 0/0/0 | 0/0/0 | 45 |
| B + C | 0 | 0/0/0 | 0/0/0 | none | 23/32/1695 | 59/195/5295 | 0/0/3469 | 0/0/4 | 0/0/1 | 47 |
| B + C + A, gate | 0 | 0/0/0 | 0/0/0 | none | 18/23/27 | 39/40/46 | 0/0/0 | 0/0/0 | 0/0/0 | 47 |

**`log=off device=gui+churn busy=0.8`**

| variant | B per frame | collections | full | longest pause, ms | lateness p99.9, µs | worst lateness, µs | frames over 200 µs | overruns | re-anchors | heap, MB |
|---|---|---|---|---|---|---|---|---|---|---|
| baseline | 133199 | 402/412/416 | 0/0/0 | 0.36 | 73/82/125 | 206/216/444 | 1/2/6 | 28/36/78 | 0/0/0 | 42 |
| A, gate | 133258 | 62/166/219 | 0/0/0 | 0.34 | 58/71/72 | 181/210/258 | 0/2/2 | 60/82/120 | 0/0/0 | 46 |
| B | 133206 | 409/410/413 | 0/0/0 | 0.33 | 103/109/2544 | 218/328/3496 | 1/2/63 | 87/90/145 | 0/0/0 | 42 |
| C | 33514 | 103/104/104 | 0/0/0 | 0.56 | 117/122/134 | 286/378/517 | 2/3/6 | 3/5/5 | 0/0/0 | 42 |
| B + C | 33514 | 103/103/104 | 0/0/0 | 0.40 | 112/120/3394 | 322/332/6342 | 1/2/106 | 1/3/55 | 0/0/4 | 42 |
| B + C + A, gate | 33514 | 104/104/105 | 0/0/0 | 0.50 | 127/127/138 | 283/656/803 | 4/10/11 | 5/8/9 | 0/0/0 | 42 |

**`log=on device=gui busy=0.5`**

| variant | B per frame | collections | full | longest pause, ms | lateness p99.9, µs | worst lateness, µs | frames over 200 µs | overruns | re-anchors | heap, MB |
|---|---|---|---|---|---|---|---|---|---|---|
| baseline | 100081 | 10/10/10 | 3/3/3 | 13.79 | 1042/1138/1942 | 11255/12240/13370 | 27/27/35 | 8/8/9 | 3/3/4 | 1944 |
| A, gate | 100130 | 55/100/101 | 9/11/12 | 16.40 | 1777/2081/6207 | 12628/12680/51096 | 47/48/5623 | 27/32/236 | 11/12/29 | 1946 |
| B | 100076 | 1/4/4 | 0/0/0 | 2.43 | 33/39/52 | 1302/1668/2006 | 4/6/9 | 1/5/5 | 0/0/0 | 5253 |
| C | 100094 | 10/10/10 | 3/3/3 | 12.76 | 618/1324/2004 | 10916/12158/12324 | 24/32/36 | 8/8/8 | 3/3/3 | 1946 |
| B + C | 659 | 0/0/0 | 0/0/0 | none | 16/23/26 | 33/38/77 | 0/0/0 | 0/0/0 | 0/0/0 | 5241 |
| B + C + A, gate | 658 | 1/1/4 | 0/0/0 | 0.67 | 20/20/21 | 36/158/243 | 0/0/1 | 0/0/0 | 0/0/0 | 5238 |

**`log=small device=gui busy=0.8`**

| variant | B per frame | collections | full | longest pause, ms | lateness p99.9, µs | worst lateness, µs | frames over 200 µs | overruns | re-anchors | heap, MB |
|---|---|---|---|---|---|---|---|---|---|---|
| baseline | 100093 | 52/54/54 | 4/4/4 | 13.74 | 2262/2324/2860 | 12121/13461/13591 | 80/81/87 | 53/53/55 | 4/4/4 | 526 |
| A, gate | 100145 | 49/92/99 | 7/7/8 | 14.07 | 1944/2168/2734 | 12586/13650/13960 | 98/110/130 | 47/51/52 | 7/7/8 | 512 |
| B | 100080 | 68/69/69 | 0/0/0 | 0.56 | 88/96/119 | 311/438/450 | 2/5/9 | 53/58/69 | 0/0/0 | 427 |
| C | 43641 | 9/12/12 | 3/3/3 | 16.01 | 1355/2001/2472 | 13981/14526/15918 | 47/67/74 | 12/13/46 | 2/3/3 | 521 |
| B + C | 652 | 0/0/0 | 0/0/0 | none | 24/30/39 | 66/70/130 | 0/0/0 | 0/0/3 | 0/0/0 | 443 |
| B + C + A, gate | 652 | 1/1/1 | 0/0/0 | 0.63 | 33/46/56 | 407/519/534 | 3/4/13 | 1/4/7 | 0/0/0 | 440 |

**`log=small device=gui+churn busy=0.8`**

| variant | B per frame | collections | full | longest pause, ms | lateness p99.9, µs | worst lateness, µs | frames over 200 µs | overruns | re-anchors | heap, MB |
|---|---|---|---|---|---|---|---|---|---|---|
| baseline | 133141 | 78/79/80 | 6/6/6 | 12.96 | 2158/2482/2683 | 12604/12820/12825 | 95/96/132 | 71/77/80 | 6/6/6 | 522 |
| A, gate | 133047 | 110/121/126 | 7/8/8 | 13.30 | 2422/2821/3032 | 11976/12862/13126 | 153/162/174 | 72/92/97 | 7/8/8 | 479 |
| B | 133148 | 93/94/94 | 0/0/0 | 0.58 | 137/173/174 | 498/747/873 | 8/12/14 | 52/56/82 | 0/0/0 | 430 |
| C | 76586 | 42/42/42 | 6/6/6 | 14.35 | 2344/3017/3192 | 13312/14228/14263 | 128/130/135 | 37/38/42 | 6/6/6 | 492 |
| B + C | 33488 | 18/18/18 | 0/0/0 | 0.70 | 85/92/197 | 502/578/653 | 4/8/18 | 3/5/19 | 0/0/0 | 440 |
| B + C + A, gate | 33510 | 19/19/19 | 0/0/0 | 0.71 | 134/152/156 | 433/613/742 | 9/13/18 | 6/6/17 | 0/0/0 | 417 |

### 5.1 Readings

- **Quiet devices.** In the third and fourth tables B + C runs no
  collection, and no frame passes 200 µs. The 650 B per frame are the GUI
  stand-in's own.
- **B alone.** The full collections are gone. At the default bound its few
  young collections are long, 2.4 ms, since the reservation stretches the
  collector's interval and each one then sweeps a great deal of dead
  snapshots. Under `log=small` they stay under 0.6 ms.
- **C alone.** With the log off it runs no collection in a deviceless run.
  With the log on it equals the baseline, as its design says.
- **A.** The gate changes little with the log off. With the log on it runs
  more full sweeps than the baseline and re-anchors more often. On top of
  B + C it removes no late frame and adds some.
- **An allocating device.** In the second and fifth tables the churn
  device's collections remain, about 5 a second with the log off and one a
  second with it thinning, each up to 0.7 ms. B + C cuts the overruns from
  28-78 to 1-55 with the log off and from 71-80 to 3-19 with it on. It
  does not bring every frame under 200 µs.
- **Stalls.** The baseline's 36 ms stall in the first table fell in a run
  whose longest collection was at most 0.26 ms. B + C's 5.3 ms stall in the
  same table fell in a run with no collection at all. B's 3.5 ms and
  B + C's 6.3 ms in the second table fell in runs whose longest collection
  was at most 0.40 ms.

## 6. The roadmap's bullets, answered

- **Sharing status records.** Not worth building. The status is 0.8 kB of
  the 99 kB a frame costs at this size. C recycles the status vector with
  the snapshot, which ends the question.
- **A scheduled young collection.** Measured, and it does not help
  (sections 4.1 and 5.1). §9.8's sentence that a scheduled `GC.gc(false)`
  "moves collection out of the critical path" does not hold at this
  tolerance: the pause is as long as the slack it would have to fit.
- **What limits a scheduled collection.** All three limits the roadmap
  names are real. The trigger is process-wide, and holding it off costs a
  pinned task and silenced collections. Thinned snapshots do die old. The
  fixed cost does grow with the count of old objects.
- **Device-side garbage.** It is what remains once B and C land. The
  framework's share is small and known: staging rebuilds every batch
  (`_normalize`), and a device's gather boxes through an abstract field
  (`../20261002_tuple_walks/report.md`, sections 5.1 and 5.3). The larger
  share is the device's own work, such as a bridge's encoding.
- **Diagnostic records.** Unchanged by the prototypes. A frame whose drain
  takes a diagnostic allocates its `recent` vector, and under B one more
  entry per noisy row. A run held at the step floor still allocates a
  record a frame.

## 7. What a ruling would decide

My recommendation is B and C together, B first, and A not at all.

**B, the log.** It is the larger gain and changes less. The rulings it
needs:

1. D-023's "log = retained snapshot references" and D-137's mechanism
   sketch give way: the log copies rows, and `logged` builds on call.
2. `log` takes a read set. What `logged` does under a selection, whether
   `series` matches exact cells only or also leaves of a logged port, and
   whether a selected log keeps any status.
3. The memory policy. The prototype reserves every row at the door, inside
   Julia's accounting. The alternatives are a reservation outside it, by
   `Mmap`, or committing in pieces.
4. Whether `logged` may cost a full copy of the log, or becomes lazy or
   windowed.

**C, publication.** It removes the last per-frame garbage of a quiet run.
The rulings it needs:

1. The lease: a snapshot taken through a handle is lent until that
   handle's next take, `copy` keeps one, no release call.
2. D-023's binding rule rewritten: a published snapshot is never written
   while a reader holds it. The compiler no longer enforces it, and the
   hazard protocol does.
3. `latest(sim)` returns an owned copy. `Snapshot` turns mutable.
4. Whether a slot outlives `detach!`, and what a dead handle's pinned
   table is worth.

**A.** I would not land the gate or the schedule. Two of its findings are
worth keeping in the spec whatever is ruled: §9.8's scheduled collection
does not do what its sentence says, and the collector's switch is per
thread.

**After both.** The remaining pauses belong to devices. The levers are
the two framework sites of section 6, a guide note for device authors on
allocating nothing in a rate-matched loop, and, for a bridge, doing its
encoding in another process. A process split of the loop itself stays a
paper idea, beside D-400.

## 8. Not checked

- Linux, the likely host, and any real-time scheduling class there.
- 250 Hz in the final matrix. The first baseline matrix ran it, with a
  load that hid pauses, and it showed the same full collections.
- A model with several store eltypes, with reference cells, or with
  events that publish several boundaries a frame.
- A's schedule variant in the final matrix. Only its gate ran there.
- B's reservation against a memory limit or against Linux overcommit, and
  an unbounded log in a paced run.
- C's atomics on x86. The race probe ran on aarch64 alone.
- The real inspector bridge in place of the stand-in. It does not exist
  yet.
- The cause of the machine's stalls.
- The prototypes' docstrings, which are stale by the agents' own account,
  and the inspector's reading of `PacerStatus`, which only A widens.
