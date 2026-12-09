# Prototype and evidence: what `test_build.jl`'s `Dual` sweep alone protects

Drafted on 2026-12-09 at `8ec15882`. Every line number below is from
`git show 8ec15882:<file>`. You work in the scratch worktree
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/dual_sweep`, detached at that
commit, with the root `Manifest.toml` already copied in. Your probes, logs,
patches and notes go in
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/dual_sweep_probes/`.

## The question

The user is deciding what to do with one testset, and wants evidence before
ruling. Your job is to produce that evidence, not to defend an answer.

`build_dual_sweep()` (`test/test_build.jl` 2538 to 2597, its comment from
2517, called at 3088) walks every concrete `AbstractComponent` type defined
in the test module that has a zero-argument constructor. It builds each at
nominal, and each that builds there again with
`activations = (Float64, ProbeDual)`. It asserts that the only refusals at
`ProbeDual` are the four of `DUAL_PINNED` (2523), and it pins a floor on the
covered count and the exact skipped count. It holds the policy of D-280
(`design/log.md` from 13258) and §9.4 (`design/spec.md` 6135 to 6160): every
component gets a `Dual` activation built in CI.

What is known, each from a probe at `87b378ff`, which differs from your tip
in no file under `src/` or `test/` but `test/runtests.jl`:

- The sweep covers 166 fixtures and refuses 128 at nominal. It takes 23 s in
  one process and 25 to 28 s in a worker of four, about a third of `build`.
- Of the 166, seven are assemblies: `GreekGains`, `KeyedGains`,
  `SampledLoop`, `TerrainRig`, `VectorWires`, `Vehicle` and `MultiRate`. The
  other 159 are leaves. The census is
  `design/increments/20261208_worker_count/sweep_census.jl`.
- The sweep sees fixtures only. The library's components are in
  `Redstone.Library` and never enter it.
- The audit of 2026-12-06 found that the sweep runs no line of `src/` that
  another testset does not also run. Lines say nothing of types or shapes.

The change under discussion, which you prototype as **the cut**:

1. The policy is aimed at the components the repository ships. For the
   library, `test/test_library.jl`'s testset at 218 already walks a
   hand-kept list of library component instances and builds each at 272.
   That call gains `activations = (Float64, ProbeDual)`. The examples
   already do this in `examples/test/test_longitudinal.jl` at 203.
2. In `test_build.jl` the sweep is replaced by a testset over fixtures
   listed by name: the seven assemblies, each of which must build with
   `activations = (Float64, ProbeDual)`, and the four of `DUAL_PINNED`, each
   of which must refuse there with diagnostics that satisfy `dual_refusal`
   (2531 to 2533). The walk, the counts and `NOMINAL_PASSTHROUGH` go.

The open question is the 159 leaves the cut drops. **Which of them, if any,
does the sweep alone protect?** Take the stance that some do, and try to
show it. An empty result is acceptable only after a real attempt.

## What to do, in this order

**A. Baseline.** At the unmodified worktree, run the files `build` and
`library` through the driver and record each one's assertion count, its
testset's time and the sweep's own printed line. The first run also
precompiles the worktree's copy of the package, so do not time it: run the
`precompile` file alone first.

**B. The census of `Dual` activations.** Find out, by instrumenting the
worktree's `src/` for this probe only, which component types are activated
at a scalar other than `Float64` anywhere in the suite, and by which test
file. `_activate` (`src/build.jl` 1076) and `activation` (1015) are where to
look first; choose the hook yourself after reading them. Gate it on an
environment variable and write one line per activation to a file per
process, since the gate's workers are separate processes. Run the gate once
with the hook on and the original sweep in place. From the output, list the
fixture types among the 166 that get a non-`Float64` activation from the
sweep and from nothing else, as leaves or inside any model. That list is the
sweep's own coverage by type. Group it by what the fixtures declare: the
shapes of their stores and ports, events, rates, pins, typed projections.
Remove the hook before task D.

**C. The cut.** Make the two edits above in the worktree. If a library
instance of the list at 218 refuses at `ProbeDual`, do not work around it:
record which and why, since that is a finding. Run `build` and `library`
again and record the new counts and times, and the difference in each
file's assertion count. Run the routing table's first row,
`build descriptor show assembly diagnostics leaves declare`, once before
and once after, for the wall time. The machine is not guaranteed quiet, so
give times as indications and say what else ran.

**D. Mutants.** Write at least eight mutants of `src/`, each a small patch
kept as `mutants/Mnn_<name>.patch` in the probes folder. Each must:

- break behavior at a non-nominal scalar and leave the nominal build
  intact, so that it models the bugs D-280 names or a framework fault on the
  same path;
- change a result, by `design/rules/brief_rules.md`'s section "Tests and
  mutants" (from line 96);
- aim where the leaves have their best chance. Use the list from task B:
  for each group of shapes the sweep alone activates, write the mutant most
  likely to be caught by a fixture of that group and by nothing else.
  Cover at least the retyping of a leaf's stores and ports, the activation
  step, the conformance checks at the new scalar, `pinning_consumers`
  (`src/build.jl` 560), the probe values and the layout at the new scalar.

For each mutant, run the gate with the cut in place. If the gate passes,
the mutant survived the cut: run `build` again with the original sweep
restored and the mutant still applied. Record, per mutant: the code path it
breaks and why you chose it; which testsets caught it under the cut; and,
for a survivor, whether the original sweep catches it and through which
fixtures. A mutant that survives both is a missing test, reported apart.

Restore `src/` after every mutant and check `git status` shows only the
cut's two test files changed.

**E. The prototype's patch.** Save the cut as `cut.patch`, the worktree's
`git diff` over `test/`. If task D shows leaves that the sweep alone
protects, add them to the named list in a second patch, `cut_with_leaves.patch`,
and say for each which mutant it answers.

## Reading, before you edit anything

- `AGENTS.md` at the repository root, then `design/rules/code_rules.md`
  whole: `AGENTS.md` requires it before any edit under `src/` or `test/`.
- `design/code_map.md`: the entry `### src/build.jl` from line 123 and the
  entry `### test/fixtures.jl` from line 1880. Not the whole file.
- `design/rules/increment_rules.md` 76 to 107, "The prototype and its
  probes".
- `design/increments/roadmap_test_suite.md`: R2 from line 36, the bar a
  removal must pass, and "The two levers" from line 675.
- `design/log.md`: D-280 from 13258, D-099 from 3529, D-263 from 11690.

## How to run things

The gate, from the worktree's root:

    JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl

Named files follow the script's name, for example `... test/runtests.jl build library`.
The driver starts four workers here by default. A gate takes about five
minutes and passes at 13340 assertions at this tip.

- Send each run's output to a log in the probes folder and read it through
  `rg` or `tail`. The driver's `Redstone:` line gives the total, and a
  failing run prints `Failed:` with the file names.
- Launch any run that may pass 600 s with `run_in_background` and end the
  wait there; the completion notice brings you back. No polling loops and
  no foreground `sleep`.
- Use `/bin/ls` or `fd`, never `ls`. Use `rg`, never `grep`.
- Read with `rg` and line ranges, never whole files, `code_rules.md` being
  the one exception.

## Limits

- Scratch only. Edit nothing under `/Users/miguel/.julia/dev/Redstone.jl`,
  the main tree. Commit nothing, anywhere. Leave other folders under
  `Redstone.jl-worktrees/` alone. Another session is working on this
  repository in worktrees of its own.
- Do not edit `design/`, the spec or the log, in the worktree either. The
  docs change follows the user's ruling and is not yours.
- If a shape above proves wrong at the keyboard, stop and report rather
  than deviate.
- Your context ceiling is 500k tokens and your stopping point 450k. You
  cannot see your own context, so the coordinator may send you a reading.
  At the stopping point, bring the notes up to date, list what is left as
  handed on, and report.

## Notes and report

Keep `notes.txt` in the probes folder and append to it at every milestone:
each task's result as soon as you have it, with the paths of its logs. A
different session may have to read your result from that file alone, so it
must stand without your report. Do not write a `.md` file.

Your final message is the report, under 30k characters. It holds:

1. The baseline and the cut: per file, assertions and time before and
   after, and the first row's wall time before and after.
2. Any library instance that refused at `ProbeDual`.
3. Task B's list: the fixture types only the sweep activates at a `Dual`,
   grouped by shape, with the count.
4. One row per mutant: its name, the code path, why chosen, caught under
   the cut by which testsets, and for a survivor what the original sweep
   did.
5. Your recommendation on the named list: which leaves join it and why, or
   why none. Say plainly if the evidence points against the cut.
6. Each reading you took on a point this prompt left open: the seam, the
   reading taken, the alternative, and what would change under it.
7. What you did not get to.
