# Real-time behaviour of the streamlined core, 2026-12-23

The user asked whether the campaign of `../20261223_streamlining/report.md`
relaxed the no-allocation policy only where a paced run cannot feel it, and
asked for the lateness campaign again on its tip.

**It did not.** At `141cd280` the streamlined core was worse than the original
for paced runs, in two ways. The loop compiled inside frames, and a device that
read `signal` made garbage whose collections made frames late. Both are fixed
since, in `a105a758` and `765187e8`. The loop's own allocation never changed.

Pinned: `base` is `4d330e95`, `new` is `141cd280`, and `fix` is `new` with
`remedy.patch`. Julia 1.13.5, `-t auto`, on the Apple M4 of
`../20261222_lateness_campaign/`.

## 1. The quiet campaign

Block A, 60 runs of 5 to 60 s at 1 kHz with 10 240 cells, one at a time, the
trees interleaved, three runs a row. The display was off and no other Julia
process ran. A frame is late when it starts more than 200 µs after its
schedule. `results/tables.md` holds every column.

| row | frames a tree | base: late, worst | new | fix |
|---|---|---|---|---|
| no device | 60 000 | 0, 0.1 ms | 0, 0.04 ms | not run |
| GUI stand-in, whole log | 60 000 | 5, 0.8 ms | 0, 0.04 ms | not run |
| GUI stand-in, small log, 80 % load | 60 000 | 2, 0.2 ms | 0, 0.07 ms | not run |
| staging device, 80 % load | 180 000 | 8, 0.7 ms | 0, 0.07 ms | not run |
| four `signal` reads a frame | 180 000 | 0, 0.07 ms | **16, 28 ms** | 0, 0.07 ms |
| an event fires mid-run | 60 000 | 0, 0.07 ms | **54, 11.6 ms** | 26, 1.1 ms |
| a localized event fires mid-run | 60 000 | 24, 0.5 ms | **44, 11.9 ms** | 0, 0.06 ms |
| no warm-up run, the peak debt | 15 000 | 0 ms | **86 ms** | 0 ms |

- **The rows of the old campaign are as good as before.** In these runs `new`
  had no late frame in 360 000 and `base` had 15. That is chance, not a gain.
- **The first firing of an event was late in all six runs of `new`**, by 11.4 to
  11.9 ms, and every one of them compiled for 11.6 to 11.9 ms. No run of `base`
  or `fix` compiled.
- **Every unwarmed run of `new` started 86 ms behind.** The pacer gives up debt
  past its limit, so the per-frame figures hide it.
- **`signal` cost 266 collections in 180 s**, the longest 1.4 ms, against none.
  All three runs had late frames. The 28 ms frame had lost its core for 25 ms,
  which no collection explains.
- **The other late frames are strays.** They fall in single runs, one a tree and
  row, with no compiling and no collection: 24 on `base`, 51 and 41 on `new`, 26
  on `fix`. The 2026-12-22 report saw the same on `base`. Three runs a row
  cannot tell the trees apart by them.

Blocks B to F ran the following night, on the fixed tree. Section 6 has them.

## 2. Why the loop compiles

Commit 34 of the campaign holds the chunks of the loop's walks untyped, so that
one compiled loop serves every model. That is what cut the time to a first run.
A chunk is now reached by a dynamic call, and Julia compiles it when it is first
reached. `4d330e95` compiled everything on entry to `run!`.

| unwarmed start, ms late at the first frame | base | new | fix |
|---|---|---|---|
| 3 components | 0 to 0.1 | 12 to 13 | 0 to 5 |
| 41 components | 0 to 0.6 | 41 to 45 | 0.5 to 2 |
| 10 240 cells | 0.3 to 4.9 | 131 to 143 | 0 to 0.7 |
| 300 inputs and a device that stages them | 7 to 10 | 610 to 639 | 15 |

These were taken on a busy machine, two runs each. The few milliseconds on
`base` and `fix` came with no compiling in the frame.

A warm-up run of the same types hides the first frame. It does not help an
event that the warm-up never reaches.

No compiling was found in the loop for late ticks, first drains, a second
device, thinning, new log and trace pages, rejected steps, the step floor, run
diagnostics, pause, `pace!`, a stop or replay.

## 3. Allocation

**The loop.** Equal on both trees, at zero or about 1 B a frame, over 4 000 to
300 000 frames: RK4, Heun and BS3, several tick rates, projections, events in
every frame, localized events, the log whole, selected, thinned and unbounded,
the trace, replay, and devices staging 1 to 40 faces.

**A device's task.** `signal(snapshot, path, name)` goes through the general
resolver since commit 5. It makes about 2.7 kB a call against 0.13 kB. §11.6
sends a GUI front end to it. A device's `gather` through its binding still
allocates nothing. `gather` of a `get_*` selector on a snapshot makes 2.9 kB, and
made 4.1 on `base`.

**The tests that went.** Sixteen zero-allocation checks were removed, on
conditions, trim's evaluation and reads over an executor. None of those paths
runs in a paced run. Two tests that a door compiles all that a drain and a replay
need were narrowed, and those paths do. No test covered the dynamic call to a
chunk, and none had covered `signal` on a snapshot.

## 4. The remedies

`remedy.patch`, about 35 lines, committed as `a105a758` and `765187e8`. The `fix`
columns above were measured on the patch before it was committed.

- **Compile every chunk's call as a run opens**, 14 lines, as D-544 does for the
  drains. No frame compiled in any scenario above. The time to a first run stays
  level: small 0.41 s against 0.40, aircraft 0.54 against 0.56, distinct 2.59
  against 2.63. A model with 100 types of event that never fire takes 8.0 s
  against 7.5, and took 15.7 on `base`.
- **Look a whole port up directly in `signal`.** 80 to 96 B a call, less than on
  `base`. Leaf steps still take the resolver.

Each has a test that fails on `new`. With both in, the suite passes at 14 260
assertions, under the gate's flags and under Julia's defaults.

## 5. A crash of Julia's compiler

Found on the way, and no fault of the package. On `new` the test files
`linearize` and `trim`, run in one process under Julia's default flags, crashed in
LLVM 5 times of 5, and on `base` 0 of 3.

- **The cause** is llvm-project issue 138208, fixed in May 2025. In a function of
  more than 10 000 basic blocks, LLVM can read a register before it is written.
  Julia 1.13.5 ships LLVM 20.1.8 without the fix. 1.14.0-rc1 uses LLVM 23.
- **The trigger** was the test function `test_trim`, one function of 1 034 lines.
  It had 9 647 blocks on `base` and 10 334 on `new`. `test_devices` and
  `test_lifecycle` were past the limit on `base` too.
- **Users.** The largest function in models of up to 100 component types had 219
  blocks, and the largest in the package 3 741. A user who writes one function or
  one top-level test set past the limit is exposed, with or without Redstone.
- **The remedy** splits the three test functions, in `545f0a99`. The two files then ran
  clean in one process, twice of twice.
- **Still exposed:** the examples' test file, one test set of 28 213 blocks. It
  passes. `test_log` stands at 8 737.
- **The gate cannot see this**, since `--check-bounds=yes` changes the code that is
  compiled, and it never compiles the code that users run. A second run at
  default flags takes about five minutes. That is for the user to rule.

## 6. Blocks B to F, on the fixed tree

Run on the night of 2026-12-23 to 24, 288 runs and three sets of repeats. `new` is
`8a91641b`, which holds both remedies and the ports, and `base` is `4d330e95` as before.
The conditions are those of section 1. No run failed. **No comparison of the two trees
speaks against `new`.**

| row | runs a tree | base: late, worst | new |
|---|---|---|---|
| 40 staged faces, 80 % load | 3 | 0, 0.07 ms | 0, 0.07 ms |
| 600 small components | 3 | 0, 0.06 ms | 0, 0.09 ms |
| 40 events in every frame | 3 | 0, 0.06 ms | 0, 0.07 ms |
| a log past `log_max` | 3 | 6, 0.8 ms | 0, 0.06 ms |
| BS3 | 3 + 10 | 0, 0.07 ms | 33, 1.7 ms |
| a device that stages without pause | 10 | 30, 15.6 ms | 15, 0.8 ms |
| the same load with no device | 10 | 0, 0.2 ms | 0, 0.09 ms |
| a device that makes 33 kB a frame, 80 % load | 10 + 10 | 186, 5.3 ms | 250, 2.0 ms |
| waiting devices, no other process | 3 | 0, 0.04 ms | 0, 0.04 ms |
| waiting devices, 6 busy processes | 3 + 5 + 10 | 1 256, 159 ms | 3 490, 136 ms |
| waiting devices, 20 busy processes | 3 | 27 326 of 30 000 | 27 357 of 30 000 |

**Corrected on 2026-12-24: beside 6 processes `new` had about 1 081 late frames, not
3 490, against 1 256 on `base`.** `rt4.jl` guesses when the pacer moves its schedule. A
wrong guess makes every frame up to the next move read late by one constant amount. In
one run of block E about 1 440 frames read 2.55 ms late while the loop kept its period.
`harness/rescore.py` finds such stretches in the per-frame dumps and takes the error off.

| block E, waiting devices, 6 busy processes | counted | rescored |
|---|---|---|
| `new`, from the root task | 2 924 | 515 |
| `new`, on a spawned task | 7 576 | 7 293 |
| `base`, on a spawned task | 5 451 | 5 440 |

Of the rows above, no other changes, and one run of block D loses 26 late frames. The
figures above and below are left as first counted. `results/rescored.txt` has every row
of blocks B to I. Block A kept no dumps.

`rt3.jl` of `../20261222_lateness_campaign/` guesses the same way. Rescored, three of its
rows change, all with the loop on a spawned task beside 6 busy processes, and none of its
conclusions does: 3 114 to 3 074 late frames in r1, 1 024 to 965 in r2, and 7 050 to
6 489 in r3. The dumps of both campaigns were deleted afterwards, so neither count can be
repeated.

- **The cost is 0.6 to 0.8 µs a frame**, read from the median compute of the rows on a
  quiet machine, small components and events included. Beside 6 processes it is 1.3 µs. Under the hot stager `new` is 6 µs faster.
- **No frame compiled on either tree**, and neither loop made garbage on a quiet machine.
- **Three rows leaned against `new` at first**, so ten more runs a tree were made of each,
  with the trees taking turns to go first. The rule to judge them by was set
  before they ran. None of the leanings came back.
  - BS3's 33 late frames fell in one run. The ten repeats had none on either tree.
  - The allocating device had 158 against 222. The repeats had 28 and 28.
  - Beside 6 processes, block D had 76 against 213 and block E 369 against 2 924. The
    repeats had 811 against 353. Over all 18 runs a tree the odds of chance are 0.4. A run
    holds from 1 to 1 593 late frames, so a small difference would not show.
- **`new` collects 23 % more often beside an allocating device**, 98 times a run against
  80, in every set. Each collection is shorter, by 13 % at the median in block C, and the
  total time was 9 % up there and level in the repeats. Both trees make the same bytes a
  frame. The cause is not known.
- **Waking the waiting devices costs frames beside 6 processes**, on both trees. Waking
  nobody left 4 late frames in 30 000 where the present way left 213. Taking the lock
  only if free never found it taken and still left 94, so the lock is not the cause. A
  polled count left 32, but its devices saw every other boundary alone.
- **A loop on a spawned task fares far worse there**, 7 576 late frames in 50 000 on `new`
  and 5 451 on `base`, against 2 924 and 369 from the root task.

The user's messages reached the session during block E. No row was dropped or rerun for it.
`results/tables.md` holds every column, and `B.txt` to `I.txt` the rows. G, H and I are the
repeats.

## 7. Left

Nothing of the campaign. The cause of the extra collections is open.
