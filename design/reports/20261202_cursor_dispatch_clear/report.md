# The execution cursor's clear per dispatch, 2026-12-02

D-499 cleared the execution cursor once per pass over the executor's entries
and rejected a clear per dispatch on a measured cost of a quarter. This
report records the investigation that followed: why a clear cost anything,
which alternatives were measured and how, and what the measurement can and
cannot resolve. Its outcome is D-502, landed as `8056fec4` (spec §13.4 and
the log) and `be9acc18` (code, tests and code map).

Every figure is from Julia 1.13.3 on an Apple M4 under macOS, with
`--startup-file=no -t 1`. Times are nanoseconds per `frame!` under `RK4`
with `Δt_frame = 1//100`. The scripts are in `probes/`, their logs in
`probes/logs/`, and the measured variants in `variants/`, as section 9
lists.

## 1. Why a clear cost anything

A clear is a dead store whenever the next dispatch overwrites it before
anything can read it, and a compiler removes dead stores. Two things stopped
it here.

- **The cursor held the function as a `Symbol`.** A `Symbol` field holds a
  reference, and Julia writes a reference into a mutable struct as
  `store atomic … release`. LLVM neither merges nor drops a store across an
  atomic one of that ordering. On ARM the store compiles to `stlr`, an
  ordered store, where a plain field takes `str`. The code before D-499
  already paid one `stlr` per dispatch.
- **Each entry held its own reference to the cursor.** The walk loaded a
  cursor pointer per entry, and the compiler could not prove that two
  entries wrote one object.

The machine code of one chunk of sixteen `Gain` stage entries, from
`probes/native.jl`, with the variants named as in section 2:

| Variant | Instructions | `stlr` | Store instructions to the cursor |
|---|---|---|---|
| `v0`, before D-499 | 268 | 16 | 32 |
| `v2`, clear per dispatch, `Symbol` | 294 | 32 | 64 |
| `v3a`, cursor passed down, `comp` alone cleared | 228 | 16 | 33 |
| `v4a`, integer function, clear per dispatch | 235 | 0 | 32, each a pair store |
| `v4b`, integer function, cursor passed down | 120 | 0 | 2, each a pair store, at the chunk's end |

A pair store, `stp`, writes both fields at once, which two plain words
allow and a reference beside a word does not.

In `v4b` the compiler drops both stores around a stage that cannot throw,
which is every stage of that chunk. Around a stage that can throw it keeps
the store that names it and merges the clear into the next dispatch's
store. `probes/inspect.jl` gives the same counts from the LLVM IR.

## 2. The variants

| Name | What it is | Source |
|---|---|---|
| `v0` | the code before D-499 | `469931cf` |
| `v1` | D-499's clear per pass | `3c347ebb` |
| `v2` | `v0` with both fields cleared as each dispatch returns, through `entry.cursor` | `variants/v2.patch` |
| `v3` | the cursor passed down the walks, no entry holding it, both fields cleared per dispatch | `variants/v3.patch` |
| `v3a` | `v3` with the clear writing `comp` alone | `variants/v3a.patch` |
| `v3b` | `v3` with no clear in the dispatches, a control for the restructure | `variants/v3b.patch` |
| `v4n` | `v0` with the function held as an integer, no clear | `variants/v4n.patch` |
| `v4a` | `v2` with the function held as an integer | `variants/v4a.patch` |
| `v4b` | `v3` with the function held as an integer | `variants/v4b.patch` |
| A, `vA` | `v4a` in final form, the function an enum | `variants/vA.patch`, against `3c347ebb` |
| B, `v5` or `vB` | `v4b` in final form, the function an enum | landed as `be9acc18` |

The patches `v2` to `v4b` are against the `src/` of `469931cf`.

## 3. The method

The brief's benchmark ran each variant in its own processes and compared
the processes. Its spread between processes was read as about 5%. Two facts
about that method came out of this work.

- **Every process of one variant compiles to the same addresses.** Three
  runs of the brief's script are one sample of where the compiler placed
  the code, so they agree with each other and hide the placement's effect.
- **The placement's effect is the dominant noise.** One compiled instance
  of a variant differs from another by 1 to 4% of the mean on the chain,
  and by up to 15% in single cases.

The harness, `probes/ab.jl`, answers both.

- It loads each variant's `src/` into its own module of one process and
  interleaves the variants round by round, eight rounds, each the least of
  100 or 200 samples of 2000 frames. Machine state is then common to every
  variant of a round. Rounds of one instance mostly agree within 2%.
- A variant named twice loads twice, as two modules with their own compiled
  code. `probes/run_ab.sh` loads every variant twice per process over two
  or three processes, rotating the order. Each instance is one sample of
  the placement, and `probes/summarize.py` reports the mean and the
  standard deviation over instances.

The brief's own setup, a variant installed as a precompiled package with
the suite's fixtures in `Main`, is `probes/brief_bench.jl`. Its `PERTURB=n`
compiles `n` throwaway functions and keeps `n` small arrays alive first,
which moves the code and the heap that follow. `probes/run_brief.sh` runs
one process per value of `PERTURB`, and each line is the least of three
`@belapsed`.

The models:

- **chain**: the brief's, one `Plant` and 64 `Gain(1.0)` in series.
- **fan**: the same 65 components with every gain fed by the plant.
- **poly**: the chain with a stage of a few operations,
  `k*e/(1 + e²/4) + e/8`.
- **call**: the chain with the stage behind `@noinline`.
- **forty**: forty `feedback_model()` loops under one root, as
  `test_executor.jl` builds them, 120 stage-2 entries.

## 4. Results

Means over compiled instances, with the ratio to the same batch's `v0` in
brackets. A batch is one run of `run_ab.sh`. Batches 1 and 2 hold six
instances per variant and batch 3 four. The chain's first batch predates
the instance loop and holds five processes of one instance each.

**fan** (`ab_fan_1`, `ab_fan_2`, `ab_fan_3`):

| Variant | Batch 1 | Batch 2 | Batch 3 |
|---|---|---|---|
| `v0` | 426 | 430 | 422 |
| `v1` | 427 (1.00) | 429 (1.00) | 436 (1.03) |
| `v2` | 487 (1.14) | 498 (1.16) | |
| `v3a` | 381 (0.89) | | |
| `v3b` | 375 (0.88) | | |
| `v4n` | | 371 (0.86) | |
| `v4a` | | 372 (0.87) | 382 (0.90) |
| `v4b` | | 265 (0.62) | |
| `v5` | | | 253 (0.60) |

The standard deviation over instances is 2 to 19 ns.

**chain** (`ab_gain_1`, `ab_gain_2`, `ab_gain_3`):

| Variant | Batch 1 | Batch 2 | Batch 3 |
|---|---|---|---|
| `v0` | 842 | 846 | 846 |
| `v1` | 834 (0.99) | 851 (1.01) | 846 (1.00) |
| `v2` | 809 (0.96) | 830 (0.98) | |
| `v3` | 857 (1.02) | | |
| `v3a` | 893 (1.06) | | |
| `v4n` | | 855 (1.01) | |
| `v4a` | | 852 (1.01) | 852 (1.01) |
| `v4b` | | 912 (1.08) | |
| `v5` | | | 942 (1.11) |

The standard deviation over instances is 5 to 34 ns.

**poly** and **call** (`ab_poly_1`, `ab_call_2`), six instances each:

| Variant | poly | call |
|---|---|---|
| `v0` | 2242 | 2443 |
| `v1` | 2275 (1.01) | 2379 (0.97) |
| `v2` | | 2417 (0.99) |
| `v4n` | | 2287 (0.94) |
| `v4a` | 2230 (0.99) | 2297 (0.94) |
| `v4b` | | 2127 (0.87) |
| `v5` | 2211 (0.99) | |

The standard deviation is 8 to 39 ns on poly and 128 to 246 ns on call, so
on call only `v4b`'s gain is clear of it, and only just.

**The brief's setup**, five placements each (`brief_3`, `brief_4`,
`brief_forty_1`), as the mean and the range of the placements' leasts:

| Variant | chain | forty |
|---|---|---|
| `v0` | 870 (841 to 895) | 1519 (1508 to 1538) |
| `v1` | 874 (857 to 882) | 1627 (1617 to 1633) |
| `v4a` | 824 (820 to 832) | 1281 (1267 to 1313) |
| `v4b` | 901 (865 to 935) | |
| `v5` | 894 (876 to 905) | 847 (824 to 873) |

What the tables say:

- **With the function held as an integer the clear per dispatch is free.**
  On fan `v4a` runs at 372 against 371 for `v4n`, which has no clear, and
  both are 13% under `v0`.
- **Passing the cursor down goes much further where stages are small.** B
  runs fan at 0.60 and forty at 0.56 of `v0`.
- **The clear per pass costs 7% on forty**, with no overlap between the two
  ranges. The cause was not looked into.
- **B is 3 to 11% slower on the one-multiply chain**, and nowhere else.
- **D-499's quarter was one placement.** The brief's script as first written
  (`brief_1`) gave `v2` at 997 against 807 for `v0`, and `v3a` at 940. With
  the perturbation code added at the top of the same script (`brief_2`),
  six placements gave `v2` 878 (850 to 897) against `v0` 854 (845 to 875).
  The clear per dispatch with a `Symbol` does cost where the walk is bound
  by throughput, 14 to 16% on fan.

## 5. The one-multiply chain

The cause of B's loss on the chain was not found. What is known:

- The fan and the chain compile to the same chunk, since their entries have
  the same types and differ in their cell offsets alone. `v5` runs it in
  253 ns per frame on fan and 942 ns on the chain. The difference is the
  chain of reads through the cells, each gain loading what the last one
  stored, and not the cursor's stores.
- With a few operations per link (poly) the variants are within 1.5%.
- The restructure alone shows it: `v3b`, which has no clear and the
  `Symbol`, runs the chain at 899 against 854 for `v0` over six placements
  (`brief_2`), and fan at 0.88.
- `probes/forward_micro.jl` times a bare chain of sixteen links outside
  Redstone. A ring, where each call depends on the last, takes 2.62 ns per
  link. A chain whose calls are independent takes 0.67 ns, since successive
  calls overlap in the processor's window. One plain store to an unrelated
  object between links changes neither. So "tight code forwards worse" is
  not the explanation.

The brief's chain is of the second kind: the last gain feeds nothing, so
successive walks are independent and overlap. Its time per link then
depends on how the processor schedules several walks' reads and writes of
the same 64 cells, which no cursor design controls. That is a reading of
the figures, not a finding.

## 6. Compile cost

`probes/compile_bench.jl` reads the compiler's own time from the root
component to the second frame, in a fresh process against a precompiled
package. Four processes per variant and model, as the least in seconds
(`compile_1`):

| Model | `v0` | `v1` | A | B |
|---|---|---|---|---|
| chain | 1.84 | 1.87 | 1.87 | 1.85 |
| forty | 2.98 | 2.97 | 3.01 | 2.92 |
| forty rotors with an event and a projection each | 1.91 | 1.92 | 1.94 | 1.91 |
| a 100-wide `UnitDelay` update | 1.79 | 1.79 | 1.79 | 1.80 |
| a 100-wide `Integrator` reset handler | 2.29 | 2.35 | 2.35 | 2.30 |

No variant is resolved from another. Single runs spread by up to 10% within
a variant, so four repeats resolve nothing under about 3%. The two wide
models are the bodies the gather barrier guards
(`20261106_update_entry_escape_analysis/report.md`), and neither variant
brought the slow analysis back.

## 7. The backtrace alternative

D-499 rejected deciding at the catch, from the backtrace, whether a throw
passed through a dispatch, on reasoning alone. `probes/backtrace_probe.jl`
tested it on six throws: a stage with an inlinable body, sixteen such
stages in one chunk, a stage behind a call, a conformance failure at the
scatter, a frame hook's `settled!`, and a stack overflow inside a stage.

- At the default debug level and under `-g2`, `-O1`, `-O3`,
  `--check-bounds=yes` and `--inline=no`, the first four read as inside a
  dispatch and the hook as outside, which is right.
- Under `-g0` the trace keeps no inlined frame, and every case reads as
  outside a dispatch.
- The stack overflow's trace never reaches the dispatch, at any setting. It
  is cut at about 80,000 frames, and under `-g0` it is empty.
- An inlined frame carries no method, so the match can only be by the
  frame's name.

## 8. The tests

`test_executor.jl` gained a testset that runs each kind of dispatch alone,
from a cursor naming a component no model has, and fails where one leaves
its component there. With the clear removed from the guard dispatch it
fails, and `test_failures.jl` still passes 329 of 329.

On B rebased onto `0c21ac35`, the tree that landed, the gate ran 11,355 of
11,355 and the examples runner 337 of 337.

## 9. Not verified

- Any platform but this one. The `stlr` is ARM's, so on x86 the enum may
  gain less; the compiler's refusal to merge across the atomic store holds
  on every platform, by the IR.
- Timing at a non-nominal activation.
- Compile cost on a model with hundreds of component types. Neither variant
  changes the count of specializations.
- The cause of B's loss on the one-multiply chain, and of the clear per
  pass's 7% on forty.
- The interrupt case. That a forced interrupt inside a stage that cannot
  throw finds no component follows from the dropped stores and was not
  exercised.
- Narrowing a stage's span to leave out the framework's gather. Not tried.

## 10. Files

- `probes/ab.jl`, `ab_fixtures.jl`, `run_ab.sh`, `summarize.py`: the
  harness of section 3.
- `probes/brief_bench.jl`, `run_brief.sh`: the brief's setup with
  placements.
- `probes/compile_bench.jl`, `run_compile.sh`: section 6.
- `probes/inspect.jl`, `native.jl`: the store and instruction counts.
- `probes/backtrace_probe.jl`: section 7.
- `probes/forward_micro.jl`: section 5, needs no Redstone.
- `probes/logs/`: every log the tables cite, with Julia's world-age
  warnings stripped.
- `variants/`: section 2's patches.

The scripts ran from a `bench/` directory at the root of a worktree, with
one directory `bench/variants/<name>/src` per variant. To rerun them, copy
`probes/` there and build each variant's `src/` from its commit or from
`469931cf` plus its patch.
