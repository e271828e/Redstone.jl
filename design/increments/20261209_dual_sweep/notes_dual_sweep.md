# Notes: the `Dual` sweep's place

The record of one open decision of `../roadmap_test_suite.md`, and the
handover of its coordinating session, which passed its context ceiling.
Written on 2026-12-09 at `a88e45a3`, and ruled the same day: the last
section but one says how.

## The question

`build_dual_sweep()` in `test/test_build.jl` holds D-280's policy, that
every component gets a `Dual` activation built in CI (§9.4). It builds every
fixture with a zero-argument constructor at nominal, and each that builds
there again with `activations = (Float64, ProbeDual)`: 166 covered, 128
refused at nominal, 63 skipped, for five assertions. It takes 23 s in one
process and about 25 s in a worker of four, a third of `build`, the file a
routed row waits for.

The user leans to aiming the policy at the components the repository
ships, the library's and the examples', and asked what the fixtures add,
the assemblies above all. A prototype and a round of mutants were run to
find out, in a scratch worktree, by one high-tier agent whose stance was
that some of the dropped fixtures matter. Its prompt is `prompt.md` here,
and its own notes, which stand alone, are `notes.txt`.

## What the prototype is

**The cut**, `cut.patch`:

- `test/test_library.jl`: the library-wide testset that walks a hand-kept
  list of library component instances builds each with
  `activations = (Float64, ProbeDual)`. No instance refuses, and the file
  keeps its 411 assertions.
- `test/test_build.jl`: the sweep gives way to a testset over fixtures
  listed by name. The seven assemblies must build at `ProbeDual`:
  `GreekGains`, `KeyedGains`, `MultiRate`, `SampledLoop`, `TerrainRig`,
  `VectorWires` and `Vehicle`. The four of `DUAL_PINNED` must refuse it.
  The walk, the counts and `NOMINAL_PASSTHROUGH` go. `build` goes from 622
  to 628 assertions.

**The cut with leaves**, `cut_with_leaves.patch`, adds `TupleSource` and
`LateBareMarkedReader` to the named list, for 630. It is the whole diff over
`test/`, applied in place of `cut.patch`. `git apply --check` passes for it
at `a88e45a3`.

## What was measured

Times are indications: one run each, on a machine with other work.

| | before | with the cut |
|---|---|---|
| `build`, its testset | 64.8 s | 39.3 s |
| `library`, its testset | 12.2 s | 15.2 s |
| the routing table's first row, four workers | 129.2 s | 104.7 s |

**The census of activations.** A hook in `_activate` logged every
activation at a scalar other than `Float64` over one gate. Of the 166
covered fixtures, 94 get such an activation from the sweep and from nothing
else: four assemblies, which the cut keeps, and 90 leaves, 73 continuous
and 17 discrete. The cut leaves those 90 with no `Dual` activation at all.
Counting activations at `ProbeDual` alone, the figure is about 151. The
lists, grouped by what the fixtures declare, are `B_sweep_only.txt` and
`B_sweep_only_shapes.tsv`.

**The mutants.** Fourteen, each guarded to a scalar other than `Float64`,
each run through one gate with the cut in place. The patches are in
`mutants/` and the result lines in `D_summary.txt`.

| mutant | what it breaks | under the cut | the original sweep |
|---|---|---|---|
| M01 | a tuple nested in a tuple is not retyped | survives | catches it, through `TupleSource` alone |
| M02 | a tuple that is not plain bits is left whole | caught: `build`, `leaves` | |
| M03 | a named-tuple contract entry is not retyped | caught: `build`, `conditions`, `trim`, `library_junctions` | |
| M04 | no embedding inside a user struct at a store | caught: `build`, `conditions`, `leaves` | |
| M05 | the stop-request roster filled at nominal only | caught: `library`, by the cut's own keyword, `library_junctions`, `linearize` | |
| M06 | the layout advances by one, not by a leaf count | caught: 22 errors in nine files | catches nothing |
| M07 | a bare `NoFeedthrough` contract keeps its marker | survives | catches it, through `LateBareMarkedReader` alone |
| M08 | a root input's probe value synthesized at the walked type | caught: `build`, `conditions`, `linearize`, `trim` | |
| M09 | an author's `probe_value` not consulted at a `Dual` | caught: five files | |
| M10 | discrete consumers read as continuous in `pinning_consumers` | caught: `build`, `descriptor`, `linearize`, `show` | catches nothing |
| M11 | the stage probe runs in walk order | caught: the named testset and 15 others | |
| M12 | a bare `SArray` derivative must match exactly | caught: three library files | |
| M13 | an opaque type refused at a `Dual` though identical | caught: `build`, `leaves`, `linearize`, `store` | |
| M14 | a stop requester's slot is its index within the leaf | survives | survives too |

- Two of fourteen survive the cut and die under the original sweep, each
  through one leaf. With those two leaves named, both die again.
- M14 survives everything: no test builds two stop-requester leaves at a
  `Dual`. That is a missing test whatever is ruled.
- Four groups of sweep-only leaves had no mutant aimed at them:
  `x_projection`, `Bool` root inputs, frozen discrete leaves with unusual
  root inputs, and `Symbol`-valued mode ports beyond M13.

## The coordinator's reading, put to the user and not ruled

The evidence weakens the cut. The sweep is the only `Dual` activation for
more than half of its fixtures, and one mutant in seven found a protection
that a single leaf alone holds. Two leaves answer the two found, and the
rate says others guard faults nobody modelled.

The routed row gains the same 25 s with no loss if the sweep moves, whole,
to a test file of its own, since another worker then runs it beside
`build`. The library's keyword is a gain either way, as M05 shows. So the
options are:

1. **Move the sweep to its own file, and add the library's keyword.** No
   coverage lost, the row's gain kept, D-280 unchanged or widened to name
   the shipped components. The sweep's cost stays in the gate's total work.
2. **The cut with leaves.** Less work in every run, a hand-kept list, and
   88 fixtures with no `Dual` activation. D-280 and §9.4 change first.
3. **A list by shape**, one fixture or more for each group of the census.
   Between the two, and the list is a judgment that goes stale.

The coordinator recommends the first, with a test for M14's gap.

**What the move buys, probed after the above.** Parallel running and
nothing else. Alone in a fresh process the sweep takes 36 s, against about
25 s at the end of `build`, whose earlier testsets compile what it needs.
So the move adds about 11 s of work to every run that holds both files.
The gain shows only where `build` is the costliest file and a worker is
free, which is the routing table's first row: an estimated 105 s against
129 s, not measured. The gate gains nothing. No row of the table could run
`build` without the sweep, since every source file that routes to `build`
is on the path the sweep exercises. The reverse holds for one row: a new
fixture adds `build` for the sweep's count alone, and would add the sweep's
file in its place. Leaving the sweep where it is, with the library's
keyword and M14's test, is therefore a fourth option, and the simplest.

## Ruled, and landed

The user took the fourth option, as R29 of `../roadmap_test_suite.md`. The
sweep stays in `test_build.jl` as it is, and D-280 and §9.4 keep their
wording. `3dc16ee3` lands the two additions:

- `test/test_library.jl`'s library-wide testset builds each listed
  component with `activations = (Float64, ProbeDual)`. The file keeps its
  411 assertions.
- `test/test_build.jl`'s testset on the stop-request roster makes its
  assertions at `Float64` and at `ProbeDual`. `build` rises by five, to 627.
  Under M14 it goes red: the build at `ProbeDual` raises an
  `InternalInvariant`, a `StopFlag` offset with no requester.

`build` and `library` passed with both, at 1038. The gate has not run on
this tip and runs before the push. Neither patch of this folder was
applied, and the section below is kept for what it lists, since nothing
it names changed.

## What a ruling would have touched

- **Docs first, if the policy's wording moves**: §9.4 in `design/spec.md`
  and D-280 in `design/log.md`. Whether D-280 is rewritten in place, as
  test policy under `rules/log_rules.md` rule 9, or superseded by a new
  entry, is the user's call.
- **The code commit**: `test/test_build.jl` and `test/test_library.jl`,
  and for the first option a new test file, its include in
  `test/RedstoneTests.jl` and its name in `test/files.jl`.
- **Every sentence that names the sweep**, at `a88e45a3`:
  `rules/code_rules.md` 189 to 191 and the routing table's row at 324;
  `rules/brief_rules.md` 37; and comments at `test/fixtures.jl` 1269,
  `test/test_build.jl` 726 and 810, `test/test_conditions.jl` 796,
  `test/test_events.jl` 106, `test/test_linearize.jl` 68 and 84, and
  `test/test_readers.jl` 106.
- **The battery reaches the code** since `75f3f699`: `check_refs.jl` and
  `check_rows.jl` check every `§` and `D-nnn` citation in the `.jl` files,
  so a testset name that cites a new entry needs the entry first.
- **The commit states its change in the assertion total**, by R2.
- The gate was not run with `cut_with_leaves.patch`, only `build`.

## The state at the tip, for the successor

- Master is at `a88e45a3`, and nothing is pushed since the arc's last
  push. `git log origin/master..HEAD` lists it.
- The rulings are in `../roadmap_test_suite.md`, R1 to R28. R27 and R28
  were made on 2026-12-09 and landed as `e50ea3a9` and `8ec15882`. The
  next push's CI log shows what a fourth worker gains there.
- The code map is retired, as `b1a46949` and `75f3f699`, by the session
  `redstone-jl-ad`. That session agreed to leave the lines listed above
  alone until the sweep's commit lands. It reported itself done.
- **Scratch on this machine**, all under
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/`:
  - `dual_sweep`, the prototype's worktree, detached at `8ec15882`, with
    `cut_with_leaves.patch` applied and `src/` clean. It is no longer
    needed and goes once the arc is pushed;
  - `dual_sweep_probes/`, the agent's logs, of which this folder holds the
    patches, the mutants, the notes and the summaries;
  - `worker_count_probes/`, all committed in `../20261208_worker_count/`;
  - `allocation_trial_probes/`, all committed in
    `../20261207_allocation_checks/` but `Manifest.before.toml`, a backup
    of the untracked manifest. The user has not said whether it goes.
- The prototyping agent answered the old session alone. A check the ruling
  asks for goes to a fresh agent, started from `prompt.md` and `notes.txt`.
- After the sweep, the arc's next item is pruning, item 4 of the roadmap,
  whose open decisions are listed there.
