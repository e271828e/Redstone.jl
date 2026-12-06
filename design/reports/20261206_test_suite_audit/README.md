# The test suite's time and what line coverage says of it, 2026-12-06

The suite stands at 12283 assertions in 840 top-level testsets, and the gate
takes about 16 minutes. This audit asks two questions. Where does the time
go? Can line coverage tell a redundant test from a needed one? A probe ran
the gate twice, once for time and once under coverage, and recorded both per
testset. The probe, the analysis script, each run's log and the per-testset
tables are in `probes/`. The per-line coverage data, 12 MB, is not kept.

The findings, in the order of their weight:

- **Compilation is 78% of the gate.** It takes 754 s of the 960 s. Section 2.
- **A fifth of the gate runs outside any testset.** Each test file is one
  function, and 216 s of compilation is charged to those functions' bodies.
  Section 3.
- **The allocation checks take another fifth, and most of it is sampling.**
  The 24 testsets that assert on allocation take 218 s, 174 s of it outside
  compilation. `@ballocated` runs at its default budget. Section 4.
- **The rest is flat.** The other 815 testsets share 501 s, 0.6 s each on
  average. Section 2.
- **The gate uses one core.** The timing run held 112% of a CPU on a machine
  of ten. Section 2.
- **Line coverage does not discriminate.** The suite runs 99.4% of the
  instrumented lines, and 753 of the 840 testsets run no line of their own.
  Section 5.
- **`library` is 38% of the gate**, and its time splits three ways: the
  allocation checks, the file body, and 112 behavior testsets that are cheap
  and evenly spread. Section 6.

Section 7 records the order of work and the bar for pruning that these
figures led to. Section 8 lists what was not measured. Nothing in `src/`,
`test/`, the spec or the log changed.

Every figure is from Julia 1.13.3 on an Apple M4 under macOS 27.0.1, under
the gate's flags, on `707c60f3` with a clean tree at the timing run's
start. Each run is one run. No other Julia process ran during the timing
run. Another session worked on the machine during the coverage run and
committed `1425e97c`; the two runs' assertion counts are equal file by file.

| File in `probes/` | What it holds |
|---|---|
| `probe.jl` | the probe: a testset type that times every testset and, under coverage, records the lines each one runs |
| `analyze.py` | the coverage figures of section 5, from the probe's two output folders |
| `timing.tsv` | one row per testset at any depth: wall, compile and GC time, assertions |
| `units.tsv` | one row per top-level testset: time, assertions, lines run, lines of its own |
| `analysis.out` | `analyze.py`'s output |
| `timing.log`, `cover.log` | each run's summary |

## 1. The probe

A testset nested in another takes its parent's type. The probe defines one
type, `ProbeSet`, wraps the suite's thirty file functions in a root testset
of that type, and so sees every testset with no edit to `test/`. `ProbeSet`
holds a `DefaultTestSet` and forwards to it, so the results and the totals
are the suite's own. At a testset's end it records the wall time, the
compile time from `Base.cumulative_compile_time_ns` and the GC time.

Under coverage it also calls the runtime's `jl_write_coverage_data` at each
testset's start and end. Julia's counters are cumulative, so the lines whose
count rose since the last snapshot ran in between. Those lines go to the
innermost testset open during the interval, and the analysis rolls them up
to the top-level testset, the one directly under a file's function.

    JULIA_LOAD_PATH="@" julia <gate flags> --project=test probe.jl <out>/timing
    JULIA_LOAD_PATH="@" julia <gate flags> --code-coverage=@. --code-coverage=<out>/final.info \
        --project=test probe.jl <out>/cover
    python3 analyze.py <out> --dump

Three limits apply.

- **A line goes to the first testset that runs it in a way the counter
  sees.** Code that runs once per type, such as a generated function's body,
  counts for the testset that came first and for no later one. This makes a
  line look unique more often than it is. It never hides a unique line.
- **Compile time goes to the first testset that needs a specialization.**
  Removing that testset moves the cost to the next one. The per-file and
  whole-suite totals do not have this problem.
- **Times come from the timing run alone.** The coverage run took 48m29s,
  three times as long.

## 2. Where the time goes

| part | time, s | share | nature |
|---|---|---|---|
| file bodies, outside any testset | 216 | 22% | all compilation |
| 24 allocation testsets | 218 | 23% | 43 s compilation, 174 s sampling |
| the `Dual` activation sweep in `build` | 25 | 3% | compilation |
| the other 815 testsets | 501 | 52% | nearly all compilation |
| the gate | 960 | | 754 s compilation, 18 s GC |

The ten costliest testsets hold 225 s, 23% of the gate. The eighty costliest
hold 45%. The remaining 760 share 313 s, a third of the gate.

The run used 1145 s of CPU over 1017 s of wall time, startup included. That
is 112% of one core.

By file, in the order of their time. A file's body is its time less its
top-level testsets'. The last three columns are section 5's.

| file | assertions | time, s | compiling | file body, s | testsets | with no line of their own | lines only this file runs |
|---|---|---|---|---|---|---|---|
| `library` | 3712 | 362.3 | 65% | 59.2 | 121 | 115 | 466 |
| `build` | 605 | 70.5 | 99% | 10.2 | 80 | 76 | 51 |
| `trim` | 341 | 43.2 | 95% | 11.7 | 42 | 38 | 25 |
| `linearize` | 225 | 38.5 | 97% | 8.1 | 34 | 27 | 37 |
| `executor` | 132 | 37.9 | 38% | 1.9 | 8 | 7 | 8 |
| `conditions` | 485 | 33.5 | 94% | 10.0 | 44 | 38 | 28 |
| `failures` | 331 | 32.3 | 99% | 5.1 | 41 | 41 | 1 |
| `trace` | 611 | 31.9 | 97% | 7.8 | 42 | 34 | 53 |
| `stepper` | 117 | 28.6 | 77% | 2.2 | 19 | 19 | 16 |
| `readers` | 482 | 26.0 | 96% | 7.8 | 23 | 14 | 68 |
| `show` | 244 | 25.4 | 98% | 23.1 | 24 | 19 | 108 |
| `adaptive` | 131 | 23.8 | 74% | 2.8 | 17 | 15 | 57 |
| `assembly` | 419 | 22.5 | 99% | 9.2 | 38 | 31 | 52 |
| `discrete` | 317 | 21.7 | 95% | 7.9 | 35 | 29 | 25 |
| `localization` | 91 | 21.7 | 56% | 2.2 | 16 | 16 | 0 |
| `devices` | 334 | 19.8 | 79% | 9.2 | 48 | 43 | 95 |
| `descriptor` | 933 | 17.3 | 96% | 5.2 | 23 | 20 | 74 |
| `log` | 105 | 16.2 | 33% | 2.5 | 23 | 22 | 1 |
| `lattices` | 228 | 15.5 | 99% | 4.8 | 24 | 23 | 2 |
| `events` | 117 | 14.8 | 96% | 2.2 | 21 | 20 | 1 |
| `lifecycle` | 465 | 13.9 | 98% | 7.1 | 36 | 33 | 10 |
| `store` | 114 | 11.6 | 95% | 1.1 | 11 | 11 | 0 |
| `diagnostics` | 1219 | 7.6 | 98% | 5.6 | 12 | 10 | 315 |
| `dataplane` | 51 | 5.9 | 87% | 1.1 | 12 | 12 | 0 |
| `roster` | 99 | 4.9 | 64% | 1.8 | 15 | 13 | 10 |
| `continuous` | 25 | 3.8 | 78% | 0.4 | 6 | 6 | 1 |
| `bindings` | 66 | 3.6 | 93% | 2.0 | 11 | 9 | 36 |
| `leaves` | 219 | 3.4 | 100% | 2.5 | 8 | 8 | 0 |
| `precompile` | 1 | 1.5 | 5% | 0.1 | 1 | 1 | 0 |
| `declare` | 64 | 0.9 | 100% | 0.8 | 5 | 3 | 5 |
| all | 12283 | 960 | 78% | 216 | 840 | 753 | 1545 |

Time does not follow the assertion count. `diagnostics` holds a tenth of the
assertions in under 1% of the time, and `library` costs 98 ms an assertion.

## 3. The file bodies

Every second of the 216 s is compile time. `library` accounts for 59 s and
`show` for 23 s of its 25 s. The probe cannot tell the two possible causes
apart. One is the compilation of the file's function itself, which is 3000
lines in `library`. The other is compilation of what the body calls outside
its testsets, such as models built once for several testsets.

## 4. The allocation checks

The 24 testsets whose names speak of allocation take 218 s. The twelve
costliest:

| file | testset | time, s | compiling, s | assertions |
|---|---|---|---|---|
| `library` | the discrete tier's phase bodies allocate nothing | 79.4 | 20.3 | 462 |
| `library` | the loops' phase bodies and their quiet boundaries allocate nothing | 27.9 | 1.8 | 220 |
| `library` | the reset model's phase bodies and its quiet boundary allocate nothing | 22.9 | 3.4 | 120 |
| `executor` | the chunk walk is allocation-free at any width | 21.3 | 3.6 | 42 |
| `library` | the stateless components' phase bodies and their quiet boundaries allocate nothing | 14.6 | 4.7 | 230 |
| `log` | the log allocates nothing beyond publication | 9.9 | 0.0 | 1 |
| `adaptive` | the attempt loop allocates nothing, rejections included, at Float64 and at LinearizeDual | 8.1 | 2.0 | 10 |
| `localization` | gate 3: localized frames do not allocate | 8.0 | 0.3 | 4 |
| `library` | the linear systems' phase bodies and their quiet boundaries allocate nothing | 5.8 | 2.4 | 88 |
| `library` | the comparator models' phase bodies and their quiet boundaries allocate nothing | 4.0 | 0.2 | 40 |
| `library` | the sequence model's phase bodies and its quiet boundary allocate nothing | 3.4 | 0.9 | 40 |
| `library` | the step model's phase bodies and its quiet boundary allocate nothing | 3.2 | 0.9 | 40 |

The suite has 121 `@ballocated` sites, 34 of them in `test_library.jl`
inside loops over models. All but three run at BenchmarkTools' defaults: a
tuning pass, then up to 10000 samples within 5 s. The discrete tier's
testset makes 420 such measurements over 42 models, at 0.14 s each beyond
compilation.

A trial keeps the least memory any sample used (`Base.push!(::Trial, …)` in
BenchmarkTools' `trials.jl`). For a deterministic body the least over
thousands of samples equals one sample taken after a warm-up call. An
allocation that occurs only in some calls is hidden by the minimum. Three
sites in `test_stepper.jl` already pass `evals = 1`.

## 5. What line coverage says

Julia instruments 6649 lines of `src/` and `ext/`. The suite runs 6611 of
them, 99.4%. Five run at load, before any test.

| top-level testsets | count | time, s | assertions |
|---|---|---|---|
| that run at least one line no other testset runs | 87 | 60 | 2610 |
| that run no line of their own | 753 | 685 | 9672 |

Of the 87, 72 own one to five lines, twelve own six to twenty, and three
own more. The lines run by exactly one testset number 423.

A greedy cover that takes the testset with the most new lines first reaches
every line the suite runs with 144 testsets, in 222 s. Taking the most new
lines per second first, it needs 217 testsets and 94 s.

So as a filter on removals, line coverage protects 87 testsets and passes
753. It also misjudges what a test is worth. All 41 testsets of `failures`
run no line of their own, as do all 19 of `stepper` and all 16 of
`localization`. Coverage is saturated here, and it says nothing of what a
test asserts. Julia offers no branch coverage to refine it.

Section 1's first limit errs toward protecting a testset, so the 753 is a
lower bound.

## 6. The library

`library` took 362 s:

| part | time, s | nature |
|---|---|---|
| 9 allocation testsets | 161 | mostly sampling |
| the other 112 testsets | 142 | nearly all compilation |
| the body of `test_library()` | 59 | compilation |

The behavior testsets, grouped as section 7's split of the library groups
its components:

| group | testsets | assertions | time, s |
|---|---|---|---|
| structure | 21 | 227 | 17.7 |
| sources | 12 | 96 | 11.1 |
| continuous | 23 | 451 | 40.7 |
| linear | 12 | 157 | 11.3 |
| discontinuities | 6 | 70 | 10.6 |
| discrete | 9 | 170 | 15.9 |
| controllers | 25 | 882 | 30.6 |
| library-wide sweeps | 4 | 411 | 3.7 |
| allocation checks | 9 | 1248 | 161.5 |

No group is costly, so test time gives no reason to prefer one grouping of
the components over another.

## 7. What follows

The user settled these on 2026-12-06, on the figures above. The state of
each item belongs on its `pending.md` bullet, not here.

**Time comes from mechanics, not from pruning.** Four levers lose no
thoroughness: running the files in parallel, one sample per allocation
check, the file bodies, and the `Dual` sweep.

**Pruning serves maintenance weight alone.** The bar:

- The 87 testsets with lines of their own are never candidates.
- Candidates come from reading, with the testsets grouped by the section and
  decision their names cite. The files that change most per source change
  are read first.
- Each removal the reading proposes is checked by one mutant: with the
  candidate gone, another test still goes red.
- A pruned file is its own commit, and the commit states the expected drop
  in the assertion total.

A mutant for each testset that coverage passes would mean 753 checks, which
is why coverage is dropped as the filter.

**The order of work:**

1. **A parallel runner.** Worker processes each load `RedstoneTests` and
   take file names from a queue, the longest first. The driver prints each
   file's summary as it completes and sums the assertion totals. Every
   scripted run goes through it. The threads per worker and the worker count
   are open, and to be measured.
2. **The split of `src/library.jl`**, with `test_library.jl` cut to match.
   One module, `Redstone.Library`, as now. `src/library.jl` stays as the
   shell: the import list, the shared helpers and the includes. The files
   follow the inventory's groups, with the controllers in one file:

   | file under `src/library/` | members | lines, about |
   |---|---|---|
   | `structure.jl` | `Junction` and its aliases, `Fn`, `Unpack`, `Fields`, `Switch`, `Select`, `StopRequest`, `Freeze` | 395 |
   | `sources.jl` | `Constant`, `Source`, `Step`, `Sequence`, `GaussianWhiteNoise` | 315 |
   | `continuous.jl` | `Integrator`, `FirstOrderLag`, `LimitedIntegrator`, `LimitedDoubleIntegrator` | 515 |
   | `linear.jl` | `StateSpace`, `TransferFunction` and the four discrete systems | 570 |
   | `discontinuities.jl` | `Relay`, `Comparator` | 150 |
   | `discrete.jl` | `UnitDelay`, `Delay`, `DiscreteIntegrator`, `DiscreteLimitedIntegrator`, `RateLimiter`, `Backlash` | 325 |
   | `controllers.jl` | the anti-windup parent, `PID`, `DiscretePID`, both LQR trackers | 800 |
   | `library.jl`, the shell | imports, the keyword shape, the reset form, the limit and saturation helpers | 100 |

   Two members leave their inventory group. The discrete linear systems sit
   in `linear.jl`, since the discretized pair is built from the continuous
   pair and all six share `realization`. `Freeze` joins `structure.jl`, its
   group having one member. The move is pure and is checked by an equal
   assertion total. The allocation testsets that cross groups and the
   library-wide sweeps stay in `test_library.jl` through the move.
3. **The allocation checks' rework.**
4. **Pruning**, file by file, to the bar above.

## 8. What was not measured

- **What a file body's time is made of**, the function's own compilation or
  its callees'. Section 3.
- **What workers cost each other.** Each worker compiles the shared code for
  itself. That adds CPU time, and its effect on wall time is unknown.
- **Run-to-run spread.** Each figure is one run. A gate recorded on
  2026-12-03, on other code and under other load, summed to 903 s with
  `library` at 419 s.
- **Linux and Windows.** CI runs the gate on both, on four virtual cores.
- **Churn.** Which test files change most per source change was not
  computed.
- **A mutant check's cost** after the runner and the split.
