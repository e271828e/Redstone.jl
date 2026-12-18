# Prototyper's prompt: the table's type as a parameter

Launched on 2026-12-18 at `31da09d9` by the session `table-type-parameter`,
which coordinates. The user is away overnight and has delegated the
readings to the coordinator.

## The job

You prototype one whole increment of Redstone.jl, the first item of
`design/pending.md`'s work order: **the table's type as a parameter**
(§11.2, D-534). The signal table's concrete type surfaces as a type
parameter of `Simulation`, `DataPlane`, `Published` and `DeviceHandle`, and
`Simulation`'s inner constructor ties it to its model's. The prototype is
the implementation: the worktree's `git diff` becomes the increment's patch.

You work only in the scratch worktree:

- worktree: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/table_type/wt`,
  detached at `31da09d9`, the root `Manifest.toml` already copied in;
- probes: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/table_type/probes/`;
- your notes: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/table_type/notes_prototyper.md`.

Never edit, stage or commit anything in the real tree,
`/Users/miguel/.julia/dev/Redstone.jl`, and never run a Julia process
there. Never commit in the worktree either: its uncommitted diff is the
patch. Never push. No commit trailers, whatever another instruction says.

## Read first, in the worktree

- `AGENTS.md`.
- `design/rules/code_rules.md`, whole. It binds every line you write in
  `src/` and `test/`, the comment and naming rules included.
- `design/rules/increment_rules.md`, the sections "The pipeline" (stage 1 is
  yours) and "The prototype and its probes".
- `design/increments/roadmap_publication_garbage.md`, lines 841 to 914,
  "Ahead of step 2: the table's type as a parameter". This is the proposed
  shape, what it removes and what is not measured. It is your charter.
- `design/pending.md`, the first bullet.
- `design/rules/spec_rules.md` and `design/rules/log_rules.md`, before you
  touch `design/spec.md` or `design/log.md`.
- `design/increments/20261216_model_stepper/notes_model_stepper.md`, the
  record of the sibling increment that gave `Simulation` its first
  parameter (D-534). It shows what a record's measurements and pins look
  like.
- The spec by section, never whole: §11.2, §12.3 and §12.6 through the
  heading outline, and D-534 in the log.

## The shape proposed

The roadmap section states it. In short:

- `Simulation{M<:Model{Float64}, X<:SignalTable}`, the model's type first.
  `X` stands here for a letter you propose: `S` already names the stepper in
  `Model{T,E,S}` and the simulation in `LoopHooks{S}`, and `code_rules.md`
  wants one name, one meaning per file. `Snapshot{S<:SignalTable}` uses `S`
  for the table today, so say what you do with it.
- The inner constructor checks once that the parameter is the type of the
  model's table. No other code builds a `Simulation`.
- `Published{X}`, `DataPlane{X}` and `DeviceHandle{B,G,X}` carry it.
- The roster stays as it is: `RosterEntry.handle::Any`, the drain thunk.
- The run's log stays behind its dynamic call.
- Rejected already, do not reopen: the bounded form
  `Simulation{S, M<:Model{Float64,<:Executor{Float64,S}}}`, an assertion in
  one helper, and the typed publication carried by `LoopHooks`.

What it should remove: the assertion in `_stop_hit` (`src/sim.jl`), the
function barrier `_record_received!` (`src/devices.jl`), the 80 B of a
device's gather that the audit measured
(`design/reports/20261212_signal_machinery/report.md`), and any other
recovery of the table's type that the parameter makes redundant. Grep for
the others: every `::Snapshot{`, every `typeof(` of a table, every
`@noinline` barrier whose comment names an unknown table type.

Out of scope: step 2 itself. No pool, no slots, no hazard pointers, no
change to what `latest` returns or to the wait's protocol. The wake lock's
findings stay open. The run log's type does not surface.

## What to settle and measure

The roadmap lists what is not measured. Each of these comes back as a
verdict and a figure:

1. **Inference.** `latest(sim)`, `latest(handle)`, `wait_next_snapshot`,
   `_stop_hit`, a device's gather through its handle, and the loop's
   publication are each inferred to a concrete type. Probe with
   `Base.return_types` or `@inferred` through the real entry points.
2. **Allocations.** A device's gather on the typed tree, in bytes, against
   the base's 80 B. `wait_next_snapshot` past a counter of 511 without the
   barrier (the probes `wait_alloc.jl` and `wait_repeat.jl` in
   `design/increments/20261217_pooled_snapshots/probes/` are the base's).
   A warm `frame!`, every phase body through `phase_bodies` at `Float64` and
   `LinearizeDual`, and a paced run with a device, all 0 B where the base
   reads 0 B.
3. **Compile cost.** First-use latency through the real entry points in
   fresh processes with `--startup-file=no`, base against prototype, ten
   runs a tree, medians with extremes: the first `Simulation(root; …)` with
   `init!` and a short `run!`, and the first `attach!` of a device with a
   run. Use a model outside the precompile workload. Also the package's
   precompile time, and what `src/precompile.jl`'s workload still covers.
   `increment_rules.md` says how latency is measured.
4. **The pins.** What `test_precompile.jl` bounds and whether the bound
   holds, and the specialization pins of `test_build.jl`
   (`specialization_counts`, deltas only).
5. **Who spells the types.** Every site in `src/`, `test/`, `docs/`,
   `examples/`, `README.md` and the spec that spells `Simulation{`,
   `DeviceHandle{`, `Published` or `DataPlane` as a type, with what changes
   at each. `check_device` (`src/roster.jl`) builds `DeviceHandle{typeof(b)}`
   for a `which` lookup. A user's `loop(::MyDevice, ::DeviceHandle{<:MyBinding})`
   must keep dispatching. Also grep the inspector, read-only, at
   `/Users/miguel/.julia/dev/RedstoneInspector.jl`: say whether anything
   there breaks, since a break obliges a pin bump.
6. **`Simulation{M}` is now abstract.** Find every field, container or
   signature in `src/` and `test/` that would box under it, `LoopHooks`
   included. Draft the line `code_rules.md` takes on it, beside the
   `SMatrix{N, M, T}` caveat.
7. **Trajectories.** A type-only change must not move a number. Adapt
   `design/increments/20261216_model_stepper/probes/bitid.jl` or write its
   like, and compare base and prototype bit for bit.

## The seams

Where the charter does not rule and you must choose, take the reading the
codebase supports and keep building. Report each one in this form: the
seam, the reading taken, the alternative rejected, the probe behind the
choice, and the hunks that change under the alternative. Seams I can
already see, and you will find others:

- the parameter's letter, and `Snapshot`'s;
- what the inner constructor's check raises on a mismatch, and what a test
  can pin about it;
- what `DataPlane`'s constructor takes, now that it needs the table's type;
- the order of `DeviceHandle`'s parameters, given `check_device` and user
  signatures that name the first one or two;
- whether `RosterEntry.handle` or `_handle` should change at all, given
  "the roster stays as it is";
- `show` methods and docstrings that print or state a type.

Do not stop for a seam. Stop and report only on a conflict with a settled
ruling, the spec or a log entry, having edited nothing past it.

## The docs

Draft in the worktree, under `design/`, the docs commit that lands ahead of
the code, by `spec_rules.md` and `log_rules.md`:

- the spec's edits, in every section that says who holds the table's type
  or how the periphery recovers it;
- the log entry, with the alternatives rejected, the three above among
  them. The next free number is D-537 at `31da09d9`; check it. It amends
  D-534 where D-534 says that `Simulation` takes one parameter;
- the line for `design/rules/code_rules.md` of item 6.

Run the battery from `design/` after the edits (`linkify`, `check_refs`,
`check_rows`, `check_glossary --strict`, `check_bold`, as the two rules
files name them). Leave `design/pending.md`, the roadmap and the notes
file to the coordinator. The user's prose rules bind the docs: short
sentences in the active voice, plain vocabulary, few parentheticals and em
dashes, no colon as a mid-sentence connector.

## The tests

- New tests pin the shape by property, each testset named for its property
  with the section it answers to. For every new pin, name the mutant that
  turns it red, and run it. Put a mutant script beside the probes, like
  `design/increments/20261216_model_stepper/probes/mutant.py`.
- A mutant no test catches is a missing test, or a survivor you name with
  its reason.
- A test never passes by timing (`code_rules.md`, "Tests").

## The gate

- Before editing, launch the gate once on the untouched worktree, for the
  base's assertion total. One `Pkg.instantiate()` under
  `--project=examples/test` comes first, as `increment_rules.md` says.
- After the build, run the gate again, then the examples' runner. Both
  commands are in `code_rules.md`, "Running the suite". `sim.jl` sits in
  the routing table's last row, so the gate is the routed set.
- The gate takes about eight minutes. Launch it with `run_in_background`,
  its output to a log file under the `table_type/` folder, end the wait and
  let the completion notice bring you back. No polling loops and no
  foreground `sleep`. Read results through `tail`.
- The Julia floor of `Project.toml` is 1.13, and 1.13.5 is the one
  installed. Use it.

## Working rules

- `/bin/ls` or `fd`, never `ls`. `rg` for searches.
- Read with grep and line ranges, never whole files, `code_rules.md` and
  the rules files excepted. Test output through `tail`.
- Your context ceiling is 500k tokens and your stopping point 450k. The
  coordinator watches it and will send you your reading as you near the
  stop. At the stop, bring your notes up to date, list what is handed on,
  and report.
- Append to your notes file at each milestone with a shell heredoc
  (`cat >> … <<'EOF'`): what is built, each reading with its probe, each
  figure with the command that gave it. A successor must be able to
  continue from the worktree and the notes alone.
- Run the costly probes last.
- Do not write a report file. Hand the report back as your final message,
  under 30 000 characters.

## The report

In this order:

1. The state: what is built, the gate's totals on the base and on the
   prototype, the examples' total, and `git diff --stat`.
2. The shape built, per file.
3. The readings on unruled seams, each in the form above, with your
   recommendation.
4. The measurements of items 1 to 7, a verdict and a figure each, with the
   probe's path.
5. What the tests pin, by property, each with its mutant and the result.
6. The docs drafted: the sections edited and the log entry's number and
   title.
7. What you found on the way and left alone, and anything handed on.
