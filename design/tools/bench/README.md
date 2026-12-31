# Comparing the performance of two revisions

    python3 design/tools/bench/compare.py <old> <new> [first_run] [step] [lateness] [--smoke] [--anyway]

`<old>` and `<new>` are git revisions, or `.` for the working tree of this
checkout with its uncommitted changes. Without a part it runs all three.

| part | what it measures | time |
|---|---|---|
| `first_run` | seconds from `build` to the end of a first `run!`, each in a fresh process, for four models | 4 min |
| `step` | nanoseconds and bytes of a warm step, for the same models with their log, for `small` under `Rodas5P` too, and for the bare loop over 1 to 300 component types and 1 to 100 event units | 4 min |
| `lateness` | paced runs at 1 kHz that wait at every step: busy time a step, late steps, the worst delay, time spent compiling, collections and bytes a step | about 30 min |

`--smoke` runs each part once, in 20 to 40 seconds, to test the tool. It marks
nothing and never reuses a result.

The tool runs on a Mac. It supports revisions from `c961b321` on. A tree that
advances by frames runs frames of one step, so both sides take equal steps.
`older_trees.jl` holds the calls that the trees spell in two ways. The tool copies
this checkout's `Manifest.toml` into both trees. It refuses to start on battery, or
while another Julia process runs, an editor's language server included.
`--anyway` overrides both.

Julia 1.14 keeps the native code it compiles on disk and loads it in later processes. The
tool turns that off with `JULIA_OBJCACHE=0`, so every first run compiles what a first
session would. Set it by hand for any other timing of a first call.

`first_session.jl` is no part of the comparison. The section on it is below.

Leave the machine alone during a run. `lateness` turns the display off, waits
150 s, and turns it on again at its end. Stop a run with Ctrl-C. The same
command goes on from there and reuses what it has measured. Trees, compiled code
and results take 240 MB in `~/.cache/redstone-bench/<old>-<new>-<setup>/`, where
`<setup>` stands for the scripts, the manifest and the Julia version. A change to
any of them starts a new folder. Delete the folder, or a part's file in its
`results/`, to measure again.

A run that fails is left out of the table. The tool then prints how many failed
and exits with 1. The same command runs them again.

## The rows of `lateness`

| row | what it would show |
|---|---|
| `unwarmed` | the loop compiles in the first steps. The run is its process's first, with a staging device |
| `event` | the first firing of an event compiles in its step, a plain event at 5 s and a localized one at 10 s |
| `signal` | reading four signals at every boundary makes garbage |
| `staging` | staging, the drains, a whole log (1.6 GB) and the trace make steps late |
| `allocating` | a device's garbage, about 22 kB a step, delays the loop |
| `waiting` | waking two waiting devices, beside one that polls, delays the loop |

`busy_us` is the time of a step that the pacer did not spend waiting, compute
included. In most rows about 160 µs of each step stay free. A cost below that may
make few steps late or none, so read `busy_us` first.

A step is late when it starts more than 200 µs after its schedule. Its start is
stamped a quarter into its compute, and the earliest stamp of the run sets the
schedule, so a core that slows down can read as lateness too.
`compiled_ms` holds what compiles as the run opens too, so in `unwarmed` read
`worst_ms`.

A tree whose `run!` takes `lead` repays a delay of up to 100 ms, where an older one
forgives a delay past 5 ms at this rate. The steps start late until a delay is
repaid, at about 160 µs a step. One delay of 10 ms therefore makes about 60 late
steps in the newer tree and one in the older.

## Reading a table

`old` and `new` are medians over the runs. A spread is the largest run less the
smallest. The trees take turns to go first.

A `*` marks a difference that chance does not explain, for better or for worse. The
tool pairs every old run with every new one and counts how many pairs go each way,
which is the rank-sum test. Where nothing changed they split about evenly, and a
row is marked once in 400 comparisons at most. That is at most about one false mark in
eight full comparisons, as long as two compiled copies of one source run alike. On
`types_300` they do not, and there about one comparison in six marks falsely
(`design/reports/20261227_install_scatter/report.md`). A repeat from the same folder
times the same two copies again, so delete the folder first. The runs a tree set how
one-sided the pairs must be:

| part | runs a tree | pairs | the most that may go the other way |
|---|---|---|---|
| `first_run` | 10 | 100 | 11 |
| `step` | 8 | 64 | 4 |
| `lateness` | 6 | 36 | 0 |

With a failed run, a row of `lateness` cannot be marked until the same command has
run it again.

No mark does not mean no loss. A loss of the size of the scatter between runs often
passes, so look at the medians and the spreads too, and measure again where one
stands out.

As an example and not a limit, both trees at `8b190684` on an Apple M4 with Julia
1.13.5, on 2026-12-24, with the machine left alone. No row was marked.

| row | figure | median | largest spread |
|---|---|---|---|
| small, aircraft, repeated, distinct | first run, s | 0.32, 0.39, 0.65, 2.09 | 0.01, 0.02, 0.02, 0.05 |
| the same | step, µs | 0.87, 0.59, 8.2, 5.5 | 0.02, 0.02, 0.33, 0.24 |
| 1, 16, 64, 300 component types | step, ns | 127, 215, 749, 3 458 | 8, 18, 66, 149 |
| 1, 20, 100 event units | step, ns | 180, 763, 8 278 | 26, 81, 322 |
| the rows of `lateness` but `event` | busy time, µs | 823 to 844 | 21 |
| `event` | busy time, µs | 437 | 7 |

## What a first call compiles

    JULIA_OBJCACHE=0 julia -t 2 --startup-file=no --project=test design/tools/bench/first_session.jl

It runs from the repository root in a few seconds, on the working tree. It makes
each call a first session is likely to make on a model, then on a second model of
other types, sizes and labels, and prints the compile time of both. `shared` is the
difference, the code that the workload of `src/precompile.jl` could put into the
package image. A `*` marks a call past the 100 ms of `code_rules.md`. What reads
under `second` is paid for every new type, size or label, and no workload saves it.

The rows run in order in one process, so a row does not count what an earlier one
compiled. A larger size compiles for longer, and the second model has the larger, so
a row with a size in it reads low. A call that throws ends the script. To time a new call, add a row to
`CALLS`, with a `%` in each label and size a user chooses. The first error's display
has no row, since almost all it compiles is Julia's own.
