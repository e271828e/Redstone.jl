# The cursor's clear per dispatch: the forced interrupt, the chain's loss and a model of real size, 2026-12-03

D-502 left one pending item, the loss of the landed walk on a chain of 64
one-multiply components, with its cause unknown and three things unmeasured:
the chain on x86, a model of real size, and an interrupt forced into a stage
that cannot throw. This report records what was measured on each. It follows
`20261202_cursor_dispatch_clear/report.md`, called the first report below,
and uses its names: `v0` is the code before D-499, `v1` the clear per pass, A
or `vA` the enum with the cursor held by each entry, B or `v5` the landed
code.

The findings, in the order of their weight:

- **A forced interrupt can name a stage that has returned.** §13.4 says it
  may find no component. Under the landed code it may also find an earlier
  stage of the same chunk. A real forced SIGINT shows it, and the examples'
  aircraft has the window. Section 1.
- **The chain's loss is the processor's, not the cursor's.** On this M4 the
  time a value takes to pass through a cell depends on how many instructions
  separate the cell's store from the load that reads it. The landed walk
  leaves none. Section 2.
- **On the aircraft the landed code is the fastest.** It runs one aircraft
  at 0.88 to 0.90 of `v0` and a fleet of ten at 0.78. Section 3.
- **The chain on x86 is still unmeasured.** This machine cannot run it.

Section 4 measures a candidate, C, that keeps the landed walk and makes its
stores ones the compiler keeps. Section 5 lists what each candidate gives
and costs. Nothing in `src/`, `test/`, the spec or the log changed.

Every figure is from Julia 1.13.3 on an Apple M4 under macOS, with
`--startup-file=no -t 1`. Times are nanoseconds per `frame!` under `RK4`
unless a table says otherwise. Other sessions ran test gates on the machine
throughout, with a load average of 9 to 13 on ten cores. The first report's
method was kept, with every variant in one process and the rounds
interleaved, and its chain figures came out again within 1%: 849, 845 and
947 here for `v0`, `vA` and `v5`, against 846, 852 and 942.

## 1. The forced interrupt

### What the compiler leaves

The landed walk writes the cursor as a dispatch starts and clears it as the
dispatch returns. The compiler removes any of those stores that a later
store overwrites before a call can read the cursor. It does so one store at
a time, and the result is not always "no component".

`probes/stale_map.jl` builds one chunk per pattern and prints, in the order
of the compiled code, the cursor stores that survive. A pattern is one
letter per component after the plant: `c` a gain whose stage sits behind a
call, `g` a gain inlined, `s` an inlined loop, `l` 4000 inlined
multiply-adds in a straight line, `p` a loop that polls the safepoint, `a` a
loop that allocates. `W3` is the dispatch store of the third component,
`CLR` a clear, `CALL` a stage's call, `mul` an inlined stage, `LOOP` a
loop. The first `mul` is the plant's own stage. From
`probes/logs/stale_map_head.log`:

| Pattern | Stores in the compiled chunk | What a call-free stage runs under |
|---|---|---|
| `cg` | `mul W2 CALL W3 mul CLR` | its own name |
| `cs` | `mul W2 CALL W3 LOOP CLR` | its own name |
| `csc` | `mul W2 CALL CLR LOOP W4 CALL CLR` | no component |
| `csgc` | `mul W2 CALL CLR LOOP mul W5 CALL CLR` | no component, both |
| `cgsc` | `mul W2 CALL W3 mul CLR LOOP W5 CALL CLR` | its own name, then no component |
| `cgc` | `mul W2 CALL mul W4 CALL CLR` | **component 2, which has returned** |
| `cggc` | `mul W2 CALL mul mul W5 CALL CLR` | **component 2, both** |
| `cgs` | `mul W2 CALL mul W4 LOOP CLR` | **component 2**, then its own name |
| `clc` | `mul W2 CALL mul×4000 W4 CALL CLR` | **component 2** |
| `cpc` | `mul W2 CALL W3 LOOP poll LOOP W4 CALL CLR` | its own name |
| `cac` | `mul W2 CALL W3 alloc W4 CALL CLR` | its own name |

Three outcomes exist for a stage with no call in it: its own name, no
component, or the name of the last stage before it that sits behind a call.
Which one a stage gets depends on its neighbours in the chunk and on the
order the compiler's passes ran in. The pattern `csc` and the pattern `cgc`
differ in one loop.

The stores survive across a safepoint poll and across an allocation, the
last two rows. So an interrupt that Julia delivers at a safepoint finds the
right name. Only a throw at an arbitrary instruction can meet the third
outcome, and the forced interrupt of §12.4 is one.

### What a forced interrupt reads

`probes/force_sigint.jl` runs `frame!` in a loop under the mask `run!`
holds, `Base.sigatomic_begin`. `probes/run_force.sh` sends twelve SIGINTs 30
ms apart, and Julia forces the throw at about the fifth. The script prints
the frame of the `StepError` and the top of the backtrace. The components
are `plant`, `g1`, `g2`, `g3`. Under `clc` the long stage is `g2` and takes
nearly all of the frame, so the throw lands in it. From
`probes/logs/force_clc.log`, `force_loop.log` and `force_C.log`:

| Variant | Pattern | The backtrace's top | The frame names |
|---|---|---|---|
| HEAD, twice | `clc` | `g2`'s body | **`g1`** |
| B, `be9acc18` | `clc` | `g2`'s body | **`g1`** |
| A | `clc` | `g2`'s body | `g2` |
| `v0` | `clc` | `g2`'s body | `g2` |
| `v1` | `clc` | `g2`'s body | `g2` |
| C, section 4 | `clc` | `g2`'s body | `g2` |
| HEAD | `csc` | `g2`'s loop | no component |
| HEAD | `cs` | `g2`'s loop | `g2` |

Under the landed code the message reads "in `g1` y_feedthrough", and `g1`
had returned.

### Where a real model has it

`probes/stale_scan.jl` lists, for each interior chunk of the examples'
`flight_modes` aircraft, the entries in order and the cursor stores that
survive (`probes/logs/stale_scan_head.log`). Of 18 entries, 4 keep a
dispatch store. The derivative walk reads:

    order  plant, actuators/δe_lag, actuators/δt_lag
    stores W:plant call W:actuators/δt_lag CLR

The elevator lag's `x_deriv` runs while the cursor names `plant`. The window
is a few instructions wide. The boundary chunks, where the discrete
controllers run, were not scanned.

### What the record says

§13.4 states that the cursor names no component outside a dispatch, that the
compiler "drops both stores around a stage that cannot throw", and that "an
interrupt forced into such a stage may therefore find no component". D-502
adds "which says less and nothing wrong". Both describe the pattern `csc`.
The patterns `cgc`, `cggc`, `cgs` and `clc` are outside them. D-502 rejected
the cursor as it was before D-499 because "the message names a stage that
has returned", and counted as a gap of D-499 that between two dispatches
"the cursor still named the stage that had returned".

The test D-502 landed cannot see this. It reads the cursor after a walk
returns, and every chunk ends with a clear that survives.

A and `v0` name the running stage in every case tried. In A no clear can go,
since the compiler cannot tell that two entries hold one cursor. That rests
on what the compiler cannot prove, as B's shape rests on what it can.

## 2. The one-multiply chain

### The loss does not come from walks that overlap

The first report read the chain as successive walks that are independent and
overlap in the processor's window. Three measurements say otherwise.

- **A frame walks the chain five times**, four RK stages and the arrival
  sweep (`probes/count_walks.jl`). At 849 ns per frame `v0` spends 2.65 ns
  per link, which is what a chain of dependent links costs, below.
- **A ring keeps the loss.** The fixture `ring` closes the chain on the
  plant's input, so the derivative reads the last gain and each walk waits
  on the one before it. Nothing can overlap. From `c_ring_64`, four
  instances each: `v0` 789, `vA` 807 (1.02), `v5` 920 (1.17).
- **The loss grows with the chain.** One process, two instances each
  (`c_gain_*`, `c_ring_*`):

| Links | `v0` | `vA` | `v5` | `v5` on the ring |
|---|---|---|---|---|
| 16 | 230 | 209 (0.91) | 184 (0.80) | 0.89 |
| 32 | 459 | 427 (0.93) | 424 (0.92) | 0.96 |
| 64 | 849 | 845 (1.00) | 947 (1.12) | 1.17 |
| 128 | 1587 | 1684 (1.06) | 1921 (1.21) | 1.26 |
| 256 | 3033 | 3395 (1.12) | 3909 (1.29) | 1.30 |

  A short chain shows the fixed cost per chunk, which B cut. A long one
  shows the cost per link, where B is the slowest. From 128 to 256 links the
  slope is 2.26 ns per link for `v0`, 2.67 for `vA` and 3.11 for `v5`.

### The chunks alone

`probes/chunk_ring.jl` takes three all-gain chunks out of the built model,
rewires the first gain to read the last one's cell, and calls the three in a
loop. No frame runs, and the 48 links form one dependency chain. In
nanoseconds per link, two compiled instances each
(`probes/logs/chunk_ring_1.log`):

| Variant | Ring | Instructions between a cell's store and the next link's load |
|---|---|---|
| `v0` | 2.43, 2.43 | 5 |
| `vA` | 2.63, 2.49 | 4 or 5 |
| C | 2.81, 2.81 | 3 |
| `v5` | 3.06, 3.06 | 0 |

The six rounds of an instance agree to 0.01 ns, but for `vA`'s first
instance, which ran from 2.54 to 2.65. The last column is read off
the machine code (`probes/native.jl`). Every variant compiles a link to the
same three instructions, a load of the cell, the multiply and a store of the
cell. What differs is what sits between one link's store and the next
link's load: the cursor's stores and the reloads of spilled offsets in `v0`,
`vA` and C, and nothing in `v5`.

Left open, with the first gain on a cell the loop never writes, the same
chunks take 2.02 for `v0`, 2.01 for `vA`, 2.32 for C, and 2.69 and 1.68 for
the two instances of `v5`. That spread between two placements of one variant
is the kind the first report measured on the chain.

### The spacing, outside Redstone

`probes/nop_micro.jl` is a ring of 16 links with no Redstone in it. Each
link loads two offsets, loads a cell, multiplies and stores a cell, and `K`
`nop` instructions follow the store. Two offset loads always sit between a
store and the load that reads it, so `K + 2` instructions separate them. In
nanoseconds per link, the same in two runs to 0.01
(`probes/logs/nop_micro_1.log`, `nop_micro_2.log`):

| `K` | 0 | 1 | 2 | 3 | 4 | 6 | 8 | 12 | 16 | 24 |
|---|---|---|---|---|---|---|---|---|---|---|
| Separation | 2 | 3 | 4 | 5 | 6 | 8 | 10 | 14 | 18 | 26 |
| Ring | 2.97 | 2.57 | 2.14 | 2.26 | 0.82 | 1.04 | 0.84 | 0.81 | 0.80 | 0.80 |
| Fan | 0.26 | 0.42 | 0.41 | 0.42 | 0.43 | 0.42 | 0.40 | 0.50 | 0.60 | 0.80 |

Four `nop`s per link make the ring 3.6 times faster. With a pair store to an
unrelated object after each link, the cursor's shape in A, the drop comes at
`K = 3`: 2.67, 2.49, 2.12, 0.97.

So on this processor a value passes from a store to the load that reads it
in two ways. Where six or more instructions separate them the pass costs
almost nothing, and the link costs its multiply. Where fewer do, it costs
about 2 ns more, and more the closer they sit. All four Redstone variants
are on the slow side, at separations of 0 to 5, and their order is the order
of their separations. B is slowest because it removed everything between a
link's store and the next link's load. The cursor's stores in `v0`, A and C
do not cost the chain anything. They space it.

The fan has no such chain, and there the same code runs in the order of its
instruction counts, which is why B wins it.

### What follows for the item

- The chain of one-multiply stages measures this processor's path from a
  store to a load. A stage a few operations deep hides it: on `poly` every
  variant is within 4% (section 4).
- The mechanism inside the M4 was not identified, and no counter was read.
  The separation is the control that moves the figure.
- An x86 processor forwards a store to a load by its own rules, so the chain
  there may rank the variants in any order. It was not run.
- The cause of the clear per pass costing 7% on forty loops, which the first
  report also left open, was not looked into. One aircraft shows the same
  sign for it, 1.03.

## 3. A model of real size

`probes/ab_aircraft.jl` loads the examples' `longitudinal.jl` against each
variant and steps `flight_modes` under the cascade, trimmed and linearized
as the examples' tests do, at a frame of 2.5 ms and a base tick of 5 ms. One
aircraft has 33 components. The fleet is ten of them under one root, 330
components, 14 boundary chunks in the second sweep.

The examples need the code of `0c21ac35`, so the variants are rebuilt on
`8056fec4`, whose `src/` is that commit's. `v1h` is that tree, `v0h` is it
with `3c347ebb` reverted, `Ah` is it with `vA.patch`, which applies clean,
and `head` is HEAD.

Means over compiled instances, with the ratio to the batch's `v0h`:

| Model | Batch | `v0h` | `v1h` | `Ah` | `head` |
|---|---|---|---|---|---|
| One aircraft | `c_air_1`, 4 instances | 452 | 465 (1.03) | 451 (1.00) | 406 (0.90) |
| One aircraft | `d_air_1`, 6 instances | 447 | | 446 (1.00) | 396 (0.88) |
| Fleet of ten | `c_air_10`, 4 instances | 4263 | 4184 (0.98) | 3961 (0.93) | 3337 (0.78) |
| Fleet of ten | `d_air_10`, 4 instances | 4317 | | 3999 (0.93) | 3352 (0.78) |

The standard deviation over instances is 1 to 21 ns on one aircraft and 15
to 101 ns on the fleet. B's gain is clear of it on both. A is level with
`v0` on one aircraft and 7% under it on the fleet.

## 4. A candidate that keeps its stores

C is B with one change. The cursor holds the component and the function in
one word, and each dispatch writes it and clears it with a monotonic atomic
store. That store compiles to the plain store instruction, with no barrier,
and the compiler removed none in the patterns tried
(`probes/logs/stale_map_C.log`):

    cgc   W mul CLR W CALL CLR W mul CLR W CALL CLR
    clc   W mul CLR W CALL CLR W mul×4000 CLR W CALL CLR

Every stage runs under its own name, a stage that cannot throw included, and
a forced interrupt into `clc` names `g2` (section 1). The patch is
`variants/C.patch`, against `be9acc18`.

Means over compiled instances and ratios to `v0` or `v0h`, from the second
batch, where all four ran in one process:

| Model | Instances | A | B | C |
|---|---|---|---|---|
| Fan of 64 (`d_fan_64`) | 4 | 0.87 | 0.63 | 0.80 |
| Chain of 64 (`d_gain_64`) | 4 | 1.01 | 1.07 | 1.06 |
| Chain with a few operations per link (`d_poly_64`) | 2 | 0.98 | 0.97 | 0.96 |
| Chain behind a call (`d_call_64`) | 2 | 0.96 | 0.90 | 0.90 |
| One aircraft (`d_air_1`) | 6 | 1.00 | 0.88 | 0.96 |
| Fleet of ten (`d_air_10`) | 4 | 0.93 | 0.78 | 0.86 |

C sits between A and B wherever they differ. It keeps about half of B's
gain over A on the fleet, and a third on the fan and on one aircraft. The
chain's B is at 1.07 in this batch and 1.12 in the first, two sets of
placements.

C was built to be measured. Its tests were not adapted and the gate was not
run on it.

## 5. The candidates

| | Names the running stage | Never names a returned stage | Fleet | Fan | Rests on |
|---|---|---|---|---|---|
| B, landed | in some patterns | **no** | 0.78 | 0.63 | which stores the compiler happens to merge |
| A | in every case tried | yes | 0.93 | 0.87 | the compiler not proving two entries hold one cursor |
| C | yes | yes | 0.86 | 0.80 | the compiler not removing an atomic store |
| `v0` | yes | no, between dispatches | 1.00 | 1.00 | an atomic store of a reference |

- **B with the spec's sentence corrected** costs nothing and keeps the
  speed. The frame of a forced interrupt may then name a stage that has
  returned, which is the defect D-502 gave for rejecting `v0`.
- **A** is the first report's way back. It keeps a field on every entry.
- **C** keeps B's walk and D-502's four rulings. Its guarantee is the
  strongest of the three as built, and it is still the compiler's habit, not
  its contract. A volatile store through `llvmcall` is the form the compiler
  must keep. It was not tried.
- A test can pin whichever is chosen by counting the cursor stores in a
  mixed chunk's IR, as `probes/stale_map.jl` does.

## 6. Not verified

- Any platform but this one. The chain on x86 above all.
- The forced interrupt through `run!` itself. The probe holds `run!`'s mask
  around `frame!`. One attempt through `run!` ended with the burst's later
  signals cutting the script's own printing, and was dropped.
- That an interrupt Julia does not force lands only at a safepoint. The
  stores survive across a poll and an allocation in the IR, and no such
  interrupt was sent.
- The aircraft's boundary chunks in the scan of section 1, and any model
  with events.
- The mechanism inside the processor behind section 2's two ways.
- C beyond the timings: its tests, the gate, compile time, and whether the
  compiler keeps its stores in chunks other than the three patterns printed.
- Timing on a quiet machine. Every batch ran beside other sessions' gates.

## 7. Files

- `probes/mixed_fixtures.jl`: the stages of section 1's patterns.
- `probes/stale_map.jl`, `stale_ir.jl`, `stale_scan.jl`: the surviving
  stores per pattern, one chunk's IR, and the aircraft's chunks.
- `probes/force_sigint.jl`, `run_force.sh`: the forced interrupt.
- `probes/ab.jl`, `ab_fixtures.jl`, `run_ab.sh`, `summarize.py`: the first
  report's harness, with the `ring` fixture added and the script to run as
  `run_ab.sh`'s first argument.
- `probes/ab_aircraft.jl`: the harness on the aircraft and the fleet.
- `probes/batch1.sh`, `batch2.sh`: the runs behind the `c_` and `d_` logs.
- `probes/chunk_ring.jl`, `nop_micro.jl`, `count_walks.jl`, `native.jl`:
  section 2. `nop_micro.jl` needs no Redstone.
- `probes/logs/`: every log the tables cite, and
  `stale_ir_v5_cgcgg.ll`, the full IR of one mixed chunk.
- `variants/C.patch`: section 4's candidate. The other variants are the
  first report's, and `Ah` and `v0h` are built as section 3 says.

The scripts ran from one directory holding them and
`variants/<name>/src` per variant, with `JULIA_LOAD_PATH` set to the
repository, its `examples/` and `@stdlib`, and `EXAMPLES` to
`examples/src`.
