# Roadmap: the test suite's time and weight

What the first bullet of `pending.md`'s work order covers: the rulings, each
item's design as far as it is settled, and the open decisions. `pending.md`'s
bullet carries the state. The figures are in
`../reports/20261206_test_suite_audit/README.md`, cited below as the report,
and this file repeats only the ones a sentence needs. The report is frozen.
Where its section 7 and this file differ, this file is the live one.

## What the arc is for

The suite stands at 12283 assertions in 840 top-level testsets, and the gate
takes about 16 minutes. The source is pruned and refactored constantly and
the suite is not, so the arc has two aims: a shorter gate, and a suite that
weighs less on each refactor. Neither may cost thoroughness.

The audit measured both. Compilation is 78% of the gate, which runs on one
core. A fifth of it is compilation charged to the test files' function
bodies, and another fifth is the allocation checks' sampling. The remaining
815 testsets cost 0.6 s each on average. Line coverage is saturated at 99.4%
and cannot tell a redundant test from a needed one.

No target for the gate's time is set.

## Ruled on 2026-12-06

The user's rulings, made on the report's figures.

**R1. Time comes from mechanics, and pruning serves maintenance weight
alone.** With the time in compilation and the testsets' tail flat, removing
tests buys little. Four levers lose no thoroughness: running the files in
parallel, one sample per allocation check, the file bodies, and the `Dual`
sweep. Rejected: pruning as the route to a shorter gate.

**R2. The bar for a removal.**

- The 87 testsets that run a line no other testset runs are never
  candidates.
- Candidates come from reading, with the testsets grouped by the section
  and decision their names cite. The files that change most per source
  change are read first.
- Each removal the reading proposes is checked by one mutant: with the
  candidate gone, another test still goes red.
- A pruned file is its own commit, and the commit states the expected drop
  in the assertion total, since `rules/code_rules.md` reads that total to
  detect test loss.

Rejected: line coverage as the filter, since it passes 753 of the 840
testsets, among them every testset of `failures`, `stepper` and
`localization`; a mutant for each testset coverage passes, at 753 checks; a
mutation sweep over all of `src/` with a minimal covering set, at a subset
run per mutant and thousands of mutants; minimizing on coverage alone,
which keeps a test that runs a line over one that checks its result.

**R3. The order of work** is the runner, the library's split, the
allocation checks' rework, then pruning. The runner comes first because
every later item runs gates. The split precedes pruning because `library`
is 38% of the gate, and each check on it then runs one group's file in
place of `library build`. The split precedes the rework because an equal
assertion total proves a pure move only while the tests' content is frozen.

**R4. The gate runs its files in parallel processes.** Rejected: threads in
one process. Code generation takes a global lock, so with the time in
compilation threads would gain little, and the tests share process-wide
state such as the thread layout.

**R5. `src/library.jl` splits into files under `src/library/`, by the
inventory's groups.** The module stays one, `Redstone.Library`, and
`src/library.jl` stays as its shell: the import list, the shared helpers
and the includes. D-453's clause, that the library is in `src/library.jl`,
holds of the shell. The header's claim that the import list is the
library's whole reach into the parent holds too. The table of files and
members is in the report's section 7. Two members leave their inventory
group: the discrete linear systems sit in `linear.jl`, since the
discretized pair is built from the continuous pair and all six share
`realization`, and `Freeze` joins `structure.jl`, its group having one
member. Rejected: a submodule per group, which changes the public names and
the descriptor's aliases such as `Redstone.Library.SumJunction`; the file's
own banners as the grouping, a second scheme beside the inventory's, which
`docs/src/api.md` already follows.

**R6. The controllers are one file for now.** The PID and the tracker share
the anti-windup parent, and the file comes to about 800 lines. The question
returns if the family grows.

**R7. The split is a pure move**, checked by an equal assertion total. The
allocation testsets that cross groups and the library-wide sweeps stay in
`test_library.jl` through the move. The rework divides them after.

## Item 1: the parallel runner

Beyond R4 nothing here is ruled. This is the design as proposed.

**The mechanism.** The `Distributed` standard library, as Julia's own test
runner uses it. A driver starts the workers and keeps a queue of file
names, the longest first. A worker that finishes a file takes the next
name, so no table of expected times has to stay current.

    # test/runtests.jl, the driver. It never loads Redstone.
    using Distributed
    names = isempty(ARGS) ? ALL_FILES : ARGS
    addprocs(min(length(names), n_workers); exeflags = GATE_FLAGS)
    @everywhere include($(joinpath(@__DIR__, "RedstoneTests.jl")))

    queue = copy(names)
    @sync for w in workers()
        @async while !isempty(queue)
            name = popfirst!(queue)
            r = remotecall_fetch(RedstoneTests.run_file, w, name)
            print(r.output)          # the file's summary, as it completes
            push!(results, r)        # (; name, pass, fail, error, broken, seconds)
        end
    end
    # print the summed assertion total; exit nonzero if any file failed

`run_file` is today's `live` with its output captured and its counts
returned as plain data. The driver sums the counts, so the suite's
assertion total survives.

**One mechanism.** Every scripted run goes through the driver, a named
subset included: three named files start three workers and finish in the
time of the slowest. The REPL loop, `RedstoneTests.test_trace()`, stays.

**What it touches.**

- `test/runtests.jl` and `test/RedstoneTests.jl`, for the driver and
  `run_file`.
- `test/Project.toml`, which must declare `Distributed`. It is a standard
  library, but the gate's load path of `@` hides an undeclared one.
- `rules/code_rules.md`'s section on running the suite, and `code_map.md`.
- The CI workflows keep their command. Under coverage each worker writes
  `.cov` files of its own. `.gitignore` covers them already. Whether the
  processing step merges them has to be checked on CI.

**What the suite already allows.** Each file is one function, and `runonly`
runs files apart from one another. No test opens a fixed port or a shared
temporary file. `test_linearize.jl` and `test_precompile.jl` each start a
Julia process of their own. `test_devices.jl`, `test_trace.jl` and
`test_lifecycle.jl` read `Threads.nthreads()`.

**The estimate.** A file is the smallest unit a worker takes, so `library`
at 362 s sets a floor. With four workers the gate should take about 7.5
minutes with `library` whole and about 5 after the split. Both figures
assume that workers compiling the same shared code cost CPU time and little
wall time, which is unmeasured.

**The first step** is a prototype in a scratch worktree under
`../Redstone.jl-worktrees/`, by `rules/increment_rules.md`. It measures:

- the gate's wall time at two, four and six workers;
- each worker at `-t auto` against the threads divided among the workers.
  Four workers at `-t auto` put 40 threads on this machine's ten cores, and
  the device tests are where a strain would show first;
- whether any file passes only after another, by running the queue in more
  than one order;
- the CPU time the workers' shared compilation adds.

**Set aside.** `ParallelTestRunner.jl` exists. As recalled, and unverified,
it runs each file as a standalone script in a sandbox module of its own,
while this suite is one module with shared fixtures and one import list.
It would also be a dependency outside the standard library.

## Item 2: the split of the library

R5 to R7 rule the shape. The report's section 7 holds the table. What
follows is the detail the move needs, read off `src/library.jl` at
`707c60f3`.

**Where the shared helpers go.**

| helper | used by | home |
|---|---|---|
| `as_static`, `shape_zero`, `broadcast_keywords`, `STATIC_WARN_LENGTH` | every component whose keywords share `V` | the shell |
| `reset_ports`, `data_input`, `reset_guard` | both discrete integrators, `Integrator`, `LimitedIntegrator` | the shell |
| `saturation_code`, `saturation_type`, `check_limits` | the limited integrators of both tiers, the PID, the tracker | the shell |
| `check_ports`, `resolve_names` | `Junction`, `Unpack` | `structure.jl` |
| `first_nonzero`, `limit_events` | the two continuous limited integrators | `continuous.jl` |
| `realization`, `as_vector`, `as_port`, `port_type`, `static_system` | the six linear systems; `static_system` also the tracker | `linear.jl` |
| `AsPort`, `shape_type`, `axis_ports`, `gated_error`, `correction_reference` | the PID and the tracker | `controllers.jl` |
| `splitmix`, `gaussian` | `GaussianWhiteNoise`, and `test_library.jl` by qualified name | `sources.jl` |

`linear.jl` is included before `controllers.jl`, since the tracker calls
`static_system`. The shell's helpers come before every file.

**Members that leave their banner.** `UnitDelay` sits under the leaf
components' banner and goes to `discrete.jl`. `Constant` goes to
`sources.jl`. `Freeze` and `StopRequest` go to `structure.jl`.

**Names.** `src/library/structure.jl` shares its base name with
`src/structure.jl`. `test_continuous.jl` and `test_discrete.jl` exist and
test the executor's tiers, so the library's test files are
`test_library_<group>.jl`.

**The test side.** The tests already run in nearly the files' order, and
most testsets move whole. Three kinds do not:

- the allocation testsets, which cross groups. The discrete tier's one
  loops over 42 models that include the discrete PID, the discrete tracker,
  the noise and the discretized systems;
- the library-wide sweeps: the keyword constructors, the shadowing check
  and the rig;
- the 72 definitions above `test_library()`, model helpers that serve
  several groups and need one shared file.

By R7 the first two stay in `test_library.jl` through the move.

**The records.** `code_map.md`'s entry splits by file. The routing table in
`rules/code_rules.md` takes the new rows. `AGENTS.md` takes a line on the
split, as it has for `assembly.jl`. `docs/src/api.md` names the module and
not the file, and `src/precompile.jl` reaches the components by name, so
neither should change.

**What it gains.** A change to one group runs that group's file and the
sweeps, in place of `library build` at about seven minutes. The 59 s spent
on the body of `test_library()` may shrink once it is several functions,
which is unmeasured. The source split changes nothing at run time, since
Julia precompiles by package.

## Item 3: the allocation checks

Nothing is ruled. The facts are in the report's section 4. The 24
allocation testsets take 218 s, and 174 s of that is `@ballocated`
sampling at its default budget. A trial keeps the least memory over up to
10000 samples, which for a deterministic body equals one sample taken after
a warm-up call.

The candidate forms are `@ballocated` at one sample and one evaluation
after a warm-up call, and plain `@allocated` behind a function barrier,
which would drop BenchmarkTools from those sites. `rules/increment_rules.md`
names a trap for the second: `@allocated` can read 0 on a dynamic call
whose result goes unused.

Without the minimum, an allocation that occurs only in some calls fails the
check. That is stricter, and it may also be flaky. A trial run decides.

`pending.md`'s unordered bullet on `Dual` allocation coverage for the
library (§9.8, §13.7) extends the same testsets.

## Item 4: pruning

R2 rules the bar. The classes of candidate, as proposed and not ruled:

- **Duplicate.** Two testsets pin one property through one code path.
- **Subsumed.** A broad test's assertions imply a narrow one's. The narrow
  one still locates a failure faster.
- **Superseded.** The test pins a mechanism a refactor has since moved, and
  another test now checks it directly.
- **Over-sampled.** A loop runs many parameter values where two separate
  the branches.
- **Misplaced.** A framework property tested through a costly library
  model. A possible case is the library's testset "a selector wired from a
  memoryless function of the switch's own output closes an algebraic
  cycle", which cites §5.3 and §5.5, as `test_assembly.jl`'s testsets do.
  It may still earn its place by pinning the switch's declared stage.

The mutant for a candidate is the one its increment recorded, found by
`git blame` on the testset and the increment's folder, or a new one where
none applies.

The per-line coverage data answers which testsets run a given line. It is
not in the tree. The report's section 1 gives the two commands that rebuild
it, in about 65 minutes.

## Two levers with no place yet

- **The file bodies**, 216 s of compilation outside any testset. The probe
  cannot say whether a body's time is the function's own compilation or
  its callees'. The split reshapes the largest body, so a look after it
  costs least.
- **The `Dual` activation sweep** in `test_build.jl`, one testset of 25 s.

## Open decisions

Each names the item that needs it ruled.

- **A target for the gate's time.** The arc as a whole.
- **Which items run the pipeline** of `rules/increment_rules.md`. The
  runner and the allocation rework change what the gate proves and read as
  increments. The split is a pure move with a mechanical check, and pruning
  is many small commits. Each item, before it starts.
- **Where the two unplaced levers go** in the order. After item 2.
- **The runner's base**, a driver on `Distributed` or
  `ParallelTestRunner.jl`. Item 1.
- **The runner's reach**, whether a named subset goes through workers too.
  Item 1.
- **The worker count and the threads per worker.** Item 1, by measurement.
- **The name `src/library/structure.jl`.** Item 2.
- **The home of the shared model helpers**, a new file or `fixtures.jl`.
  Item 2.
- **The routing table's rows**, one per library file or fewer, and what a
  change to the shell runs. Item 2.
- **The allocation check's form**, and whether the stricter reading stays.
  Item 3.
- **The rework's scope**, the library's 34 sites or all 121. Item 3.
- **Whether the `Dual` allocation bullet folds in.** Item 3.
- **The churn measure.** Item 4.
- **Who rules on a removal**, one at a time or by file. Item 4.
- **A cheap subsumed test.** Whether it goes, or only a costly one does.
  Item 4.

## Risks

- **Hidden order dependence.** A file may pass only because an earlier one
  ran in its process. The runner exposes this, and so does the split.
- **Load.** The rules forbid a test that passes by timing, but the device
  tests have not run beside three other workers.
- **Figures from one run.** Each of the report's figures is one run on one
  machine. CI runs Linux and Windows on four virtual cores.
- **Shared working tree.** Other sessions commit here. A gate run beside
  another session's gate slows both, and the runner and the split both
  touch `test/RedstoneTests.jl` and the routing table.
