# Roadmap: the test suite's time and weight

What the test suite's bullet of `pending.md`'s work order covered: the
rulings, each item's design as far as it was settled, and the decisions
left unruled. The arc ran from 2026-12-06 and closed on 2026-12-09, by R30,
and its bullet is retired. The figures are in
`../reports/20261206_test_suite_audit/README.md`, cited below as the report,
and this file repeats only the ones a sentence needs. The report is frozen.
Where its section 7 and this file differ, this file is the live one.

## What the arc is for

The suite stands at 12283 assertions in 840 top-level testsets, and the gate
takes about 16 minutes. Item 1 brought the gate to about 8, item 2 to
under 7, and item 3's first commit to under 6. At the close it takes 262 s
at four workers on an idle machine, by the runs of 2026-12-08. The source
is pruned and refactored constantly and the suite is not, so the arc had
two aims: a shorter gate, and a suite that weighs less on each refactor.
Neither may cost thoroughness. The first is met, and R30 drops the second.

The audit measured both. Compilation is 78% of the gate, which runs on one
core. A fifth of it is compilation charged to the test files' function
bodies, and another fifth is the allocation checks' sampling. The remaining
815 testsets cost 0.6 s each on average. Line coverage is saturated at 99.4%
and cannot tell a redundant test from a needed one.

No target for the gate's time was set.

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
`realization`, and `Freeze` joins the file R9 names `junctions.jl`, its
group having one member. Rejected: a submodule per group, which changes the public names and
the descriptor's aliases such as `Redstone.Library.SumJunction`; the file's
own banners as the grouping, a second scheme beside the inventory's, which
`docs/src/api.md` already follows.

**R6. The controllers are one file for now.** The PID and the tracker share
the anti-windup parent, and the file comes to about 800 lines. The question
returns if the family grows.

**R7. The split is a pure move**, checked by an equal assertion total. The
allocation testsets that cross groups and the library-wide sweeps stay in
`test_library.jl` through the move. The rework divides them after.

## Ruled on 2026-12-07

The user's rulings on item 2's open decisions.

**R8. The split does not run the pipeline.** It is a scripted move from a
cut list, a table of line ranges per new file, so no text is retyped. The
user approves the cut list before anything moves. The checks:

- every line of the old file stands in the new files the same number of
  times, and only includes, banners and the new `function` and `end` pairs
  are added;
- the 121 testset names are the same set;
- the gate's total equals a baseline taken at the same tip;
- each library test file passes alone in a fresh process;
- the docs build passes, since docstrings change files.

The move is two commits, source then tests, so that each total is read
with the other side frozen. Its record is this file. Rejected: the
pipeline, whose prototype finds unruled seams and whose cold review finds
what a builder missed. A pure move has neither once its decisions are
ruled, and the line check is stronger than a reading of 7000 moved lines.

**R9. The Structure group becomes Junctions, and its file is
`src/library/junctions.jl`.** `src/structure.jl` exists, and `Structure` is
the build's product, which the API page documents a few sections above the
library. The inventory defines most of the group by the junction: four
members are its aliases, `Fn` is its one-input form, `Switch` takes the
`Bool` it cannot type, and `Unpack` and `Fields` split what it joins. The
heading changed in `companions/library_inventory.md` and `docs/src/api.md`
as `3311fb89`. The old heading echoed the fourth didactic mechanism of the
inventory's section 2, "structure the declaration layer forces", which
keeps its wording. The report's table still names `structure.jl`.
Rejected: `structure.jl`, told from `src/structure.jl` by its folder
alone; `routing.jl`, since "route" is the framework's word for the face
routes; `stateless.jl`, since `Constant` and `Source` are stateless and
sit in `sources.jl`; a file name apart from the group's, a second scheme
by R5.

**R10. The library's test files are `test/test_library_<group>.jl`**, each
with the function `test_library_<group>()` and the queue name
`library_<group>`. The groups are `junctions`, `sources`, `continuous`,
`linear`, `discontinuities`, `discrete` and `controllers`. Rejected: a
folder `test/library/` holding `test_<group>.jl`. `test_discrete.jl` and
`test_continuous.jl` exist for the executor's tiers, and the functions and
queue names would keep the long form in any case, the suite being one
module.

**R11. Each model helper moves with the group whose testsets call it.** Of
about 120 definitions above `test_library()`, three serve the behavior
testsets of more than one group: `fed_by`, `feedback_loop` and
`held_reset_model`. Five serve the allocation testsets alone:
`two_state_discrete`, `two_state_direct`, `scalar_direct`, `lead_lag_loop`
and `vector_standby_loop`. Those eight stay at the head of
`test_library.jl`. The suite is one module, so a helper is visible from
any file, as `test_build.jl`'s `RealEntry` already is from
`test_library.jl`. Rejected: one shared file for the helpers, which this
file proposed on a count that took them to serve several groups;
`fixtures.jl`, which holds the suite's fixture components and is read for
every test.

**R12. All nine allocation testsets stay in `test_library.jl` through the
move**, the five that build one group's models included: the sum, the
reset, the step, the sequence and the comparators. This sharpens R7. Item
3 reworks the nine next, and one place gives it one count to hold.

**R13. The routing table takes one row for the library.** A change to any
file under `src/library/`, or to the shell, runs every `library*` file and
`build`. Rejected: a row per file. One group's tests build models from
other groups' components, as `limiter_model` in the discrete group feeds a
`RateLimiter` from a `Step`, so such rows would need a table of which
group's tests reach which file, and that table goes stale with no test to
show it.

The user's rulings on item 3's open decisions, the same day. Item 3 holds
the facts they rest on.

**R14. A check reads one call.** It measures one call after a warm-up, at
a state the test sets up. A flake is diagnosed to its cause. A minimum over
a few samples is accepted only where that cause is an allocation on another
thread. The form, `@ballocated` at one sample or `@allocated`, waits for
the trial. Rejected: the minimum over the default budget, which costs 174 s
and never shows an allocation that some calls make.

**R15. The rework covers every site**, the 121 in `test/` and the four in
`examples/test`. The library comes first, then the other files, one commit
each. BenchmarkTools leaves both test environments if the form is
`@allocated`. Rejected: the library's 34 sites alone, which leaves two
forms for one kind of check.

**R16. Item 3 does not run the pipeline.** A trial in a worktree comes
first, and its figures go to the user. The change is then mechanical. Its
checks are a mutant per form, a body that allocates and turns the check
red, and repeated gates. Rejected: a brief and a cold review, which add
little once the form is ruled. They return if the trial finds seams.

**R17. The `Dual` loop is no part of the form's change.** The form's
commits hold the assertion total, which shows that no check was lost, as it
did for the split. The loop of `pending.md`'s unordered bullet is its own
commit with a stated rise. Whether it lands within item 3 waits for the
trial's price.

**R18. The form is `@allocated`, through one function that keeps the
result.** The function sits in `test/utils.jl`. It calls without inlining,
hands the result to `Base.donotdelete`, and is itself what `@allocated`
measures. No test writes the bare macro, and `rules/code_rules.md` takes
that rule with the form's first commit. A canary testset pins the function
on a call that only allocates its result and on a clean call that returns a
value. It is its own commit with a stated rise of two assertions.
BenchmarkTools leaves both test environments with the last site. A user of
the framework reads with the tool of their choice, and the user guide owes
them the recipe, by its bullet in `pending.md`. Rejected: `@ballocated` at
one sample, which keeps the result by itself and needs no canary, at 7 s
more on `library` and a dependency kept; the bare macro, which reads 0 on a
call that only allocates its result.

**R19. The repeated block is two helpers in `test/utils.jl`**,
`bodies_allocate_nothing(sim)` and
`quiet_boundaries_allocate_nothing(sim, initial)`. Each makes the
assertions the block made, so the total holds. The user approved them on
the diff of the library's commit. Another file's copy of the block takes
them at that file's commit, where it warms up and reads the same calls.
Rejected: the block left in each testset, nine copies of the form in
`test_library.jl` alone.

**R20. `test_stepper.jl`'s attempt-loop check reads the frames past the
diagnostic ring's fill.** Its rig takes the floor in every frame, and each
frame's `StepFloor` report allocates its record until the model's ring
holds `DIAG_RING` entries. The test runs that many frames, then requires
the next eight to read 0, and its comment says why. This is what the
minimum measured, now stated. Item 3 holds the finding. Rejected: a rig
that rejects without reaching the floor, which changes what the test
exercises.

**R21. A `setup` is a statement before its read, and `allocated_bytes`
passes keywords on.** A site that re-ran from `init!` warms up with the
same pair first. A counter that walked the frames becomes a sum over eight
frames, each of which must read 0. A measured call with a keyword is
written as it is, `allocated_bytes(run!, sim; t_end = 10.0)`, and the
canary pins the keyword read, a rise of one assertion. Rejected: a small
function at each of the three keyword sites, which names a wrapper for a
call the reader wants to see.

**R22. The examples read a phase body with the plain `@allocated`.**
`examples/` is a second package and cannot reach `test/utils.jl`. Its four
sites all read a phase body, which writes its stores and returns nothing,
so the macro has no unused result to lose, and a comment at the first site
says so. This is also the recipe the user guide owes, shown at work. The
rule against the bare macro is `test/`'s, where sites read calls of every
kind. Rejected: a copy of the helpers in `examples/test/utils.jl`, which
no canary would pin and no user has.

**R23. §9.7 names `@allocated`.** The design document wrote `@ballocated` three
times there, once as the code block for what CI asserts, where §9.8 already
wrote `@allocated`. The three now agree with §9.8, as `f4e0b702`. The claim is
unchanged. `log.md` keeps the name in the entries that decided it.

**R24. The `Dual` loop leaves this arc.** Another session handles it under
its own bullet in `pending.md`, which stays. This settles what R17 left
open. The loop's new checks read through `allocated_bytes`, by the rule in
`rules/code_rules.md`, and raise the gate's total.

**R25. The nine allocation testsets divide by component.** Each model's
check goes to the `test_library_<group>.jl` of the component it exercises,
and a testset whose models cross groups splits, each piece keeping its
recipe. The move comes before the `Dual` loop, which then extends the
testsets in their new files. It is done by R8's method, from a cut list
the user approves first. Rejected: each testset whole to the file of its
theme, which leaves the discrete controllers checked in the discrete
group's file and "the loops" with no home.

## Ruled on 2026-12-08

**R26. A change to the library runs the whole suite, and the gate moves to
the push.** Ruled in another session and landed as `92a33afe` and
`b6dc6e23` in `rules/code_rules.md`. R13's one row stands with a wider run:
all of it, in place of every library file and `build`, since tests of every
layer build their models from the library's components. Every commit runs
its routed subset and no more, and the gate runs once per increment and
before every push.

## Ruled on 2026-12-09

The user's rulings on the two decisions that were due, on the runs of
2026-12-08 below.

**R27. The default stays four workers here, and a worker's allowance falls
from 4 GiB to 3.5 GiB.** The largest worker peaks at 2.44 GiB with four,
and the 4 GiB dated from the unsplit `library` under sampling. The new
figure still gives four here. On CI it gives four, where 4 GiB gave three,
since the runners read just under 16 GiB. It is `e50ea3a9`. The push of
`cb0a4e67` ran four workers on CI and passed at 13345. The driver took
886 s on Linux, 1123 s on Windows and 821 s under coverage, against 1399 s,
1319 s and 1594 s at three workers after item 1. Items 2 and 3 landed in
between, and no run of this suite at three workers exists, so the fourth
worker's own share is unknown. Startup is 211 s and 204 s of the two
gates. Rejected: a lower
allowance, for six or eight workers here. The gate gains 6% and 10%, a
routed row of seven files loses 12% with a worker a file, and load from
outside the gate costs six workers far more than four.

**R28. The file bodies take no item.** The library's body fell by 53% once
its one function of 3000 lines became eight, where every other file's fell
by 11%, the run's own gain. So a function of that size costs more than its
parts, and the split took the gain. No test function is left above about
1000 lines, and among the eight the cost per line shows no trend with
length. Rejected: splitting the next largest functions, which the figures
give no reason to expect a gain from.

**R29. The `Dual` sweep stays where it is.** A census of activations and
fourteen mutants showed that it earns its 25 s. It is the only activation
at a scalar other than `Float64` of 94 of its 166 fixtures, and two mutants
die through one leaf of it alone. Two things land beside it, as `3dc16ee3`. The
library-wide testset of `test_library.jl` builds each listed component at
`ProbeDual`, which holds D-280 for the components the repository ships.
And `test_build.jl`'s testset on the stop-request roster reads it at every
activation, the test one mutant showed missing. The record is
`20261209_dual_sweep/notes_dual_sweep.md`. Rejected: the sweep cut down to
the assemblies and the pinned fixtures by name, which leaves 90 fixtures
with no `Dual` activation; the same with the two leaves the mutants found,
or with a list by shape, each a hand-kept list that covers the faults
someone thought of; the sweep in a test file of its own, which buys
parallel running alone, about 24 s on the routing table's first row, for
11 s more work in every run that holds both files.

**R30. Pruning leaves the arc, and the arc closes.** The gate fell from
960 s to 262 s at four workers, more than the user expected at the audit,
and by R1 pruning adds nothing to that. What pruning serves is the suite's
weight on a refactor, which nothing measured. The audit found no sign of
many redundant tests, and a reading of 29570 lines in 37 files with a
mutant for each removal is the work of ten to twenty long agents, by an
estimate and no measurement. R2's bar holds for a removal that a later
change proposes in passing, and `../rules/code_rules.md` carries it from
here. The open decisions close unruled. The arc's last gate passed on
`cb0a4e67`, at 13345 of 13345 in 300 s, with the examples' 344 and the
docs build. Rejected: a pilot on `test_build.jl`, the file that changes
most with the source, which is one long agent for a yield nobody can state
beforehand; a reading of one section's testsets there with no mutants, to
size that yield first.

## Item 1: the parallel runner

Built, reviewed and pushed on 2026-12-07 as `fcc6aa37` and `27d236b1`. The
record, with its rulings P1 to P13 and C1 to C9, the measurements and the
driver's checks, is
`20261206_parallel_runner/notes_parallel_runner.md`. The driver runs the
files on `Distributed` workers, as many as the cores and the memory allow
at 4 GiB each, 3.5 GiB since R27. Each worker runs several files in turn, and the queue takes
the costliest first. The gate fell from 1014 s to about 480 s on this
machine and from about 44 minutes to 26 on CI, with `library` the floor.

## Item 2: the split of the library

Landed on 2026-12-07 as `e35f7fe1`, the source, and `6ddf1699`, the tests,
with the records as `2b6bd0d8`. R5 to R7 and R9 to R13 rule the shape, and
R8 the method. The report's section 7 holds the table. What follows is the
detail the move needed, read off `src/library.jl` at `707c60f3`, then the
result.

**Where the shared helpers go.**

| helper | used by | home |
|---|---|---|
| `as_static`, `shape_zero`, `broadcast_keywords`, `STATIC_WARN_LENGTH` | every component whose keywords share `V` | the shell |
| `reset_ports`, `data_input`, `reset_guard` | both discrete integrators, `Integrator`, `LimitedIntegrator` | the shell |
| `saturation_code`, `saturation_type`, `check_limits` | the limited integrators of both tiers, the PID, the tracker | the shell |
| `channel_type` | `saturation_type`, `Comparator`, the controllers | the shell |
| `check_time_constant` | `FirstOrderLag`, the PID, the tracker | the shell |
| `check_ports`, `resolve_names` | `Junction`, `Unpack` | `junctions.jl` |
| `first_nonzero`, `limit_events` | the two continuous limited integrators | `continuous.jl` |
| `realization`, `as_vector`, `as_port`, `port_type`, `static_system` | the six linear systems | `linear.jl` |
| `AsPort`, `shape_type`, `axis_ports`, `gated_error`, `correction_reference` | the PID and the tracker | `controllers.jl` |
| `splitmix`, `gaussian` | `GaussianWhiteNoise`, and `test_library.jl` by qualified name | `sources.jl` |

The shell's helpers come before every file. No file needs another loaded
first: the tracker names `static_system` in a comment and does not call it,
as this table once had it. `check_time_constant` tests for `AsPort()`,
which stays in `controllers.jl`, and the name resolves at the call.

**Members that leave their banner.** `UnitDelay` sits under the leaf
components' banner and goes to `discrete.jl`. `Constant` goes to
`sources.jl`. `Freeze` and `StopRequest` go to `junctions.jl`.

**Names.** R9 names the Structure group's file `junctions.jl`.
`test_continuous.jl` and `test_discrete.jl` exist and test the executor's
tiers, so the library's test files are `test_library_<group>.jl`, by R10.

**The test side.** The tests already run in nearly the files' order, and
most testsets move whole. Two kinds do not:

- the nine allocation testsets, four of which cross groups. The discrete
  tier's one loops over 42 models that include the discrete PID, the
  discrete tracker, the noise and the discretized systems;
- the library-wide sweeps: the keyword constructors, the shadowing check
  and the rig.

By R7 and R12 both stay in `test_library.jl` through the move. The model
helpers above `test_library()` move with their groups, and eight stay, by
R11.

**The records.** `code_map.md`'s entry splits by file. In
`rules/code_rules.md` the routing table takes R13's row, and the sentences
on the two test files kept for a source file and on `library` as the
gate's floor follow the move. `test/files.jl` takes the seven names at
their measured costs. `AGENTS.md` takes a line on the split, as it has for
`assembly.jl`. `docs/src/api.md` names the module and
not the file, and `src/precompile.jl` reaches the components by name, so
neither should change.

**What it gains.** A live session on one group runs that group's file. A
commit runs every library file by R13, spread over the workers, in place
of `library build` at about seven minutes in one. Since R26 it runs the
whole suite. The 59 s spent
on the body of `test_library()` may shrink once it is several functions,
which is unmeasured. The source split changes nothing at run time, since
Julia precompiles by package.

**The checks.** R8's five passed. On both sides the only code lines added
are the seven includes and the seven `function` and `end` pairs, and the
only lines gone are comments: three banners in the source and the test
file's header. The 121 names are the same set. The gate passed at 12285 of
12285, the baseline's total at `b2257952`. Each of the eight library files
passed alone in a fresh process, so the split exposed no order dependence.
The docs build passed. After a rebase over five commits of two other
sessions the gate passed at 12313, the library's files at 3712 as before.

**The figures**, from the two gates at four workers and the one at six, on
this machine:

| file | assertions | its testset's time at four workers, s |
|---|---|---|
| `library`, the allocation checks and the sweeps | 1659 | 229 to 256 |
| `library_continuous` | 451 | 55 to 62 |
| `library_controllers` | 882 | 49 to 56 |
| `library_junctions` | 227 | 21 to 22 |
| `library_linear` | 157 | 20 to 21 |
| `library_discrete` | 170 | 19 to 21 |
| `library_discontinuities` | 70 | 15 to 17 |
| `library_sources` | 96 | 15 to 16 |

The eight sum to 3712, the old file's count. The gate took 392 and 405 s at
four workers, against 476 to 488 s before the split, and 346 s at six.
`library` is still the floor: from its call to its result it took 242 and
270 s at four workers and 290 s at six. Item 3 is what shrinks it.

## Item 3: the allocation checks

R14 to R25 rule the reading, the scope, the method, the form, the
helpers, one test's reading, the `setup` sites, the examples' form, the
design document's wording, the `Dual` loop's place and the division. The state
is at the section's end. The facts are in the report's section 4. The 24
allocation testsets take 218 s, and 174 s of that is `@ballocated` sampling at
its default budget. The library's testsets in the report's table take 161 s of
the 218.

**The sites.** `test/` has 121 `@ballocated` sites, and `examples/test` has
four more with a BenchmarkTools dependency of its own. Fifteen pass a
`setup` and `evals = 1`, where the report counts three: five in
`test_dataplane.jl`, three in `test_stepper.jl`, two each in
`test_localization.jl`, `test_log.jl` and `test_roster.jl`, and one in
`test_adaptive.jl`. They skip the tuning pass and still sample to the
budget. Some sites compare with a measured count and not with zero, as
`== 2 * publish_bytes` does. Two sites use `@allocated` already and one
`@allocations`. Three comments in `src/` name the form
`@ballocated(body()) == 0`, two in `executor.jl` and one in `model.jl`.

**What `@ballocated` reports.** A sample reads the byte counter, runs its
evaluations back to back, reads the counter again and divides by the
evaluations, rounding down. A trial keeps the least memory over up to 10000
samples. For a deterministic body that equals one sample of one evaluation
taken after a warm-up call.

**The candidate forms** are `@ballocated` at one sample and one evaluation
after a warm-up call, and plain `@allocated`, which would drop
BenchmarkTools from those sites. On Julia 1.13, the package's floor,
`@allocated` gives the function barrier itself. A call whose callee and
arguments are names or literals expands to `Base.allocated(f, args...)`,
which specializes on both and calls `f` without inlining between two reads
of the counter. Any other call is wrapped in a closure first, as one with
keywords is, or one with a field read for an argument.
`rules/increment_rules.md` names a trap, that `@allocated` can read 0 on a
dynamic call whose result goes unused. Whether it holds of either expansion
is untested.

**What the two readings say.** The minimum says that one sample was clean.
One sample says that one call was clean, at the state the test set up.
Neither says that every call is. Case by case:

- For a deterministic body the two agree.
- An allocation in some calls only never shows in the minimum. One sample
  shows it when the measured call is one of those, and then on every run.
- An allocation from some call on, as a counter boxes past 511, shows in the
  minimum only if the tuning pass ran past that call before the first
  sample. One sample shows it only if the test drives the state there, which
  `rules/code_rules.md` already asks of a long run.
- With the evaluations tuned to 1000, 16 B once in a sample rounds down to
  zero.
- Both counters are process-wide: `Base.gc_num()` under `@ballocated` and
  `jl_gc_get_total_bytes` under `@allocated`. A worker runs with the
  driver's threads, so one sample also reads what a task on another thread
  allocates meanwhile. That is a false red, which the minimum hides. Which
  tasks are live in a worker while a library file runs is unchecked.

So one sample is cheaper and exact, a failure of it repeats, and it leaves
the coverage of states to the test's own setup, where the many samples walk
the state by accident. A trial run decides the form. It has to show that
each form goes red on a body that allocates, how often a foreign allocation
reaches one sample, and whether any site passes or fails today by the walk
alone.

**The trial** ran on 2026-12-07, by R16, in a scratch worktree at
`613644e2`, since removed. Its probes, scripts, logs and the mutant's patch
are in `20261207_allocation_checks/`, with the landing's. Two helpers in `test/utils.jl` replace the nine blocks of
`test_library.jl`, one for the bodies and one for the quiet boundaries, and
a switch there chooses among today's form and the two candidates. No other
file's sites are converted. Every figure is from this machine.

What each form reads on a body whose allocation is known, in bytes:

| body | today's form | `@ballocated`, one sample | `@allocated` |
|---|---|---|---|
| clean | 0 | 0 | 0 |
| allocates on every call by a side effect | 64 | 64 | 64 |
| a dynamic call that boxes its result | 16 | 16 | 16 |
| returns a fresh object and does nothing else | 16 | 16 | 0 |
| clean, while another thread allocates without pause, reds in 2000 reads | 0 | 676 | 324 |

- The trap of `rules/increment_rules.md` is the fourth row. `@allocated`
  drops the call's result, so the compiler deletes a call that does nothing
  but allocate it. `@allocated Base.donotdelete(f(x))` reads 0 there too.
  A helper that calls `f` without inlining, hands the result to
  `Base.donotdelete` and is itself measured by `@allocated` reads the 16 B,
  and 0 on a clean call that returns a plain value. A phase body writes
  stores and returns nothing, so the library's sites are outside the trap.
  A site that measures a call for its value, as `gather_reads`, is not.
- `@allocated` read true on every call it wraps in a closure: a keyword, a
  field read for an argument, and a local reassigned before the call.
- The last row confirms that both counters are process-wide.
- At default flags the fourth row is the shape of a stage, a pure function
  that returns its outputs. On `f(x) = [x, 2x]`, a `Vector` where an
  `SVector` was meant, `@allocated f(1.0)` reads 0 inside a function and at
  global scope, and `@ballocated` reads 80.
- At global scope either tool reads bytes on a clean phase body when the
  expression holds an untyped read. With `bodies` and `rhs = bodies.rhs`
  global, `@allocated bodies.rhs()` and `@ballocated bodies.rhs()` read 96,
  and `@allocated rhs()` and `@ballocated $rhs()` read 0. A plain call
  under `@allocated` passes its arguments through a function, as `$` does:
  `@allocated add(x)` reads 0 where `@ballocated add(x)` reads 16.

The library file, through the driver and under the gate's flags:

| form | `library`'s testset alone | runs | assertions |
|---|---|---|---|
| today's `@ballocated` | 205 s | 1 | 1659 |
| `@ballocated`, one sample | 80.5 to 81.8 s | 7 | 1659 |
| `@allocated` | 73.8 to 75.2 s | 7 | 1659 |

- No site fails under either one-sample form, and the total holds.
- With `UnitDelay`'s `s_update` and `Freeze`'s `y_feedthrough` made to
  allocate, both one-sample forms fail the same 15 assertions, 13 at 64 B
  and two at 80 B.
- No red in six runs of `library` alone under each one-sample form, nor in
  three under each with `library` last in one worker, after `devices`,
  `lifecycle` and `trace`. That is about 11500 reads a form.

The gate in the worktree, at 12313 assertions in each run:

| form | workers | the gate, s | `library`, call to result, s | `build`, s |
|---|---|---|---|---|
| today's `@ballocated` | 4 | 388 | 253 | 99 |
| `@allocated` | 4 | 345 and 356 | 103 and 102 | 99 |
| `@allocated` | 6 | 319 | 126 | 121 |

`library` and `build` now tie for the floor.

The ruled form, R18's, run in the worktree after the ruling:

- `library` passes at 1659 in 75.6 and 75.9 s, and the mutant fails the
  same 15 assertions with the same bytes.
- The canary's two assertions pass at the head of `test_executor.jl`,
  which comes to 134.
- A type as the callee or as an argument arrives unspecialized and reads
  the boxes of a dynamic call. `allocated_bytes(Complex, 1.0, 2.0)` reads
  32 and `allocated_bytes(convert, Float64, 1)` reads 48, both on clean
  calls, and each reads 0 once the call is wrapped in a function. That is a
  false red, and the function's comment states the limit. None of the 125
  sites calls a type or passes one. The canary first read 32 on `Ref` for
  this reason, so it calls a function.

**Landed.** The library's sites are converted as `587981dd`: the three
functions in `test/utils.jl`, the nine testsets of `test_library.jl`, the
rule in `rules/code_rules.md` and the entry in `code_map.md`. The gate
passed at 12313, the total unchanged, in 352 s at four workers, with
`library` at 99 s and `build` at 94 s. The canary is `0110e30c`, with the
gate at 12315 in 329 s.

The eleven files with no `setup` site follow, a commit each from `1b3dbdbd`
to `ca92188f`: `executor`, `conditions`, `readers`, `store`, `discrete`,
`trim`, `events`, `continuous`, `bindings`, `trace` and `linearize`, 59
sites in all. One gate ran on the eleven together and passed at 12315 in
341 s, each file's count as before. Each commit touches one test file and
the files share no state, so every tree between them is made of file
versions a gate has run. What is not the plain rewrite:

- five blocks take `bodies_allocate_nothing`, four in `test_executor.jl`
  and one in `test_store.jl`. The blocks that read `body(0)` or `body(2)`,
  or warm up otherwise, keep their loop;
- the two sites that pass a type, in `test_trim.jl` and
  `test_linearize.jl`, call through a function with the type written in it,
  and `test_bindings.jl`'s idiom calls through one that keeps
  `binding(handle)` inside the read;
- the bare `@allocated` of `test_conditions.jl` goes through the function;
- ten sites gain a warm-up call. A call resolved at compile time reads 0
  cold, and one with a dynamic call inside reads its compilation, 30720 B
  in the probe `20261207_allocation_checks/cold_read.jl`;
- the three comments in `src/` now say "an allocation read of `body()`",
  in `1b3dbdbd`.

With the mutant of allocating stages on the real tree, `test_executor.jl`'s
read of `ticks(1)` over a `UnitDelay` goes red at 928 B.
`test_diagnostics.jl`'s one site compares counts by `@allocations`, another
measure, and stays.

The six files with a `setup` site follow by R21, a commit each from
`ba7a443e` to `30f340a9`, after `127909d7`, which passes keywords on and
adds the canary's keyword read. One gate ran on the seven together and
passed at 12316 in 341 s, each of the six files' counts as before. The
keyword form read as the small-function form did on every call of the
probe `20261207_allocation_checks/keyword_form.jl`. No `@ballocated` is
left under `test/`.

One check failed on the way, and its cause is found. In
`test_stepper.jl`'s "the attempt loop allocates nothing, rejections
included", frames 3 to 16 allocate 224 to 592 B each and frames from 17 on
allocate nothing, so the check passed by the minimum alone. Its rig takes
the floor in every frame, and each frame reports one `StepFloor` through
`_report_floor!` and `report_cell!`, which copies the cell's ring and
appends the record until the ring holds `DIAG_RING` entries, 16. Nothing
drains a standalone model's ring. The probe is
`20261207_allocation_checks/stepper_frames.jl`. The test now reads the
eight frames past the ring's fill, by R20. In a simulation the loop drains
the ring at every frame, so a run held at the floor allocates a record a
frame. `roadmap_publication_garbage.md` lists that among what its analysis
assesses.

The examples' four sites follow by R22 as `44fd80fa`, with BenchmarkTools
out of `examples/test`, and `f526d6c2` takes it out of `test/`. The
workspace's manifest is resolved again. The examples' runner passed at 344
of 344, the gate at 12316 in 384 s beside another session's run, and the
root `Pkg.test()` at 12316. No site in either package reads through
BenchmarkTools now.

**The division**, by R25, is `eaf5f1bd`, on top of another session's
`5acb3040`, which raised the gate from 12322 to 12380. The script, kept as
`20261207_allocation_checks/divide_testsets.py`, cuts every model
expression from its old testset and retypes none. The nine testsets become
16 at the heads of the seven group functions:

| file | testsets, by the words that open their names | assertions added |
|---|---|---|
| `library_junctions` | the stateless junctions', the sum model's | 208 |
| `library_sources` | the stateless sources', the noise models', the step model's, the sequence model's | 132 |
| `library_continuous` | the reset model's, the lag models', the limited integrator models' | 262 |
| `library_linear` | the discrete linear systems', the linear systems' | 209 |
| `library_discontinuities` | the comparator models', the relay models' | 60 |
| `library_discrete` | the discrete tier's | 209 |
| `library_controllers` | the discrete controllers', the loops' | 168 |

- `servo_loop` and `bang_bang_loop` exercise a limited integrator and a
  relay and no controller. The split had left them in the controllers'
  file by the old file's line order. Each went home with its helper and
  its behaviour testset, the first to `library_continuous` and the second
  to `library_discontinuities`, 17 and 3 assertions.
- Five helpers left the head of `test_library.jl`: `two_state_discrete`,
  `two_state_direct`, `scalar_direct` and `lead_lag_loop` for
  `test_library_linear.jl`, and `vector_standby_loop` for
  `test_library_controllers.jl`. `fed_by`, `feedback_loop` and
  `held_reset_model` stay.
- A piece with no root inputs loops over its models and passes `set()`,
  which is identical to the `set(u = (;))` its origin passed.
- The gate passed at 12380, equal to `5acb3040`'s, in 350 s. Each library
  file passed alone in a fresh worker, at 411, 730, 1088, 435, 366, 379,
  133 and 228, each as computed beforehand.
- `library` takes 15 s and has left the five slowest files. `build` sets
  the floor alone, at about 100 s.
- `ec2796ac` orders `test/files.jl` by that gate's times. Its own gate
  passed at 12380. That run and one at six workers took 396 s and 619 s
  under a load average above 50 from outside the gate, so neither time
  says anything of the order or of the worker count.

**Item 3 is done.** The `Dual` loop, handled apart by R24, landed after it
as `2cea131b`. Each of the 16 testsets reads its models' phase bodies a
second time, on a model of the same deployment at `LinearizeDual`, eight
assertions for each of the 120 models. The gate rose by 960, from 12380 to
13340, and the loop's bullet left `pending.md`.

## Item 4: pruning

Dropped by R30, with none of it started. R2 rules the bar. The classes of
candidate, as proposed and not ruled:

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

**The churn**, which the report's section 8 lists as not measured, was
read on 2026-12-09 off `git log --no-merges --no-renames --numstat` up to
2026-12-06. Of 2502 commits, 700 touch `src/` or `ext/`, and 485 of those
touch `test/`. The lines those 700 delete from each file under `test/`:

| file | commits of the 700 that touch it | lines deleted | lines added |
|---|---|---|---|
| `build` | 116 | 1964 | 4520 |
| `library`, as `test_blocks.jl` until `a12a8e86`, the rename left out | 84 | 1672 | 5351 |
| `fixtures.jl` | 71 | 1048 | 2957 |
| `diagnostics` | 187 | 1046 | 2808 |
| `devices` | 56 | 737 | 2059 |
| `assembly` | 58 | 735 | 1539 |
| `trace` | 66 | 694 | 2554 |
| `discrete` | 63 | 653 | 1489 |
| `conditions` | 52 | 650 | 1796 |
| `lifecycle` | 71 | 613 | 1606 |
| `readers` | 60 | 563 | 1722 |

A deleted line is test text that a source change rewrote, where an added
line is mostly a new test. By this measure a reading would have started
at `test_build.jl`. `diagnostics` leads by commits and holds 12 testsets,
each new kind adding its rows.

The per-line coverage data answers which testsets run a given line. It is
not in the tree. The report's section 1 gives the two commands that rebuild
it, in about 65 minutes.

## The two levers

Both had no place in the order until the runs below.

- **The file bodies**, 216 s of compilation outside any testset at the
  audit. The probe cannot say whether a body's time is the function's own
  compilation or its callees'. The library's split was the experiment, and
  R28 closes the lever on its result.
- **The `Dual` activation sweep** in `test_build.jl`, one testset.
  `build_dual_sweep` builds each fixture that has a zero-argument
  constructor at nominal, and each that builds there again at
  `(Float64, ProbeDual)`. That is 166 fixtures built twice and 128 refused
  at nominal, for five assertions. It takes 23 s in one process and 25 to
  28 s in a worker of four. Of the 166, seven are assemblies, none with
  more than four leaves, by `20261208_worker_count/sweep_census.jl`. It
  runs no line of `src/` that another testset does not, by the audit's
  `units.tsv`. R29 leaves it in place.

**What a saving is worth.** The gate's wall time is the larger of two
bounds: its costliest file with the worker's load before it, and the whole
work shared among the workers. Before the split the first bound held:
`library` took 412 to 428 s in a worker, and the gate 476 to 488 s. On item
2's figures the second holds at four workers, where `library` takes 242 to
270 s and the gate 392 to 405 s. At six the two meet, at 290 s and 346 s.
Under the second bound a saving in any file is worth about its share among
the workers, so at four the 174 s of sampling come to about 45 s, the
bodies' 216 s to 54 s at most, and the sweep's 25 s to 6 s at most. Item 3
also lowers the first bound, which is what lets more workers pay.

Since R26 the common run is a routed row, and a row no larger than the
worker count takes the startup and its costliest file. `build` is that file
in the table's first row, so a saving in `build` shortens that row one for
one.

## The runs of 2026-12-08

For the two decisions that were due. They ran in a worktree at `87b378ff`,
on this machine with every application closed but the terminal. Each run
sampled every Julia process's resident memory and the system's at 5 s, and
the CPU of every process outside the run, which averaged 14% to 56% of one
core. The scripts, logs and samples are in `20261208_worker_count/`.

The gate, at 13340 of 13340 in each run:

| workers | the gate, s | startup, s | peak worker, GiB | peak sum, GiB | peak compressor, GiB | `build`, call to result, s |
|---|---|---|---|---|---|---|
| 4 | 263.1 and 262.0 | 42.7 and 42.0 | 2.44 | 8.20 | 2.4 | 80 and 81 |
| 5 | 250.5 | 47.2 | 2.06 | 8.10 | 2.7 | 91 |
| 6 | 249.1 and 246.5 | 52.0 and 50.8 | 1.83 | 8.29 | 3.4 | 103 and 99 |
| 8 | 237.8 | 57.7 | 1.43 | 8.17 | 4.1 | 116 |

- Swap stayed at 1.20 GiB in every run, and free and inactive memory above
  4.6 GiB.
- A first gate at four workers took 304.8 s with about one core of load
  from outside and spikes above two in its startup. It is kept as
  `loaded_gate_a4`.

The routing table's first row, seven files at 3728 assertions:

| workers | the run, s | startup, s | `build`, s |
|---|---|---|---|
| 4 | 122.3 | 42.7 | 79 |
| 7, a worker a file, with eight asked | 136.9 | 54.2 | 82 |

The audit's probe, in one process and in the audit's file order, with the
library's eight files where `library` stood. The run took 690 s against
960 s, and the bodies 167 s against 216 s:

| | function lines | body at the audit, s | body now, s | ratio |
|---|---|---|---|---|
| `library`, one function then eight | 3088, then 3098 | 59.2 | 27.6 | 0.47 |
| every other file | unchanged | 156.3 | 139.3 | 0.89 |

- The other files' ratios run from 0.79 to 0.97.
- The eight library functions have 176 to 715 lines and bodies of 0.8 to
  6.6 s. `show` is the outlier among the rest, at 20.7 s for 713 lines.
- One confound: item 3 changed the library's content between the two
  runs. The other files it converted fell by no more than the rest.
- Startup is 43 s of the row's 122 s, each worker loading the suite from
  source. No lever on it is listed.

## Open decisions

R30 closed the arc with all five unruled. Each names the item that needed
it.

- **A target for the gate's time.** The arc as a whole.
- **Which items run the pipeline** of `rules/increment_rules.md`. The
  runner ran it. The split and the allocation rework do not, by R8 and
  R16. Pruning is many small commits. Item 4, before it starts.
- **The churn measure.** Item 4.
- **Who rules on a removal**, one at a time or by file. Item 4.
- **A cheap subsumed test.** Whether it goes, or only a costly one does.
  Item 4.

## Risks

- **Hidden order dependence.** A file may pass only because an earlier one
  ran in its process. The runner's prototype found no such file, in three
  orders and with a fresh process per file. The split exposed none within
  `library`, each of whose eight files passes alone in a fresh process.
- **Load.** The rules forbid a test that passes by timing. The device
  tests have run beside three other workers here and two on CI with no
  flake.
- **Figures from one run.** Each of the report's figures is one run on one
  machine. CI runs Linux and Windows on four virtual cores.
- **Shared working tree.** Other sessions commit here. A gate run beside
  another session's gate slows both, and the runner and the split both
  touch `test/RedstoneTests.jl` and the routing table.
