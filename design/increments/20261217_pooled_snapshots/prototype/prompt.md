# Prototyper's prompt: publication into pooled snapshots

Launched on 2026-12-18 at `a9d566fd` by the session `Publication garbage
roadmap step 2`, which coordinates. The user is present and rules on the
readings.

## The job

You prototype one whole increment of Redstone.jl, step 2 of
`design/increments/roadmap_publication_garbage.md`: **publication into
pooled snapshots** (§9.8, §11.2, §12.3, D-023, D-537). The loop stops
allocating a snapshot at every boundary. It rewrites a pooled snapshot that
no reader is copying, each device handle owns the one snapshot its takes
fill, and `latest(sim)` returns a copy that nothing writes again. The
prototype is the implementation: the worktree's `git diff` becomes the
increment's patch.

You work only under the scratch folder
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots/`:

- `wt/`, the worktree you build in, detached at `a9d566fd`, the root
  `Manifest.toml` already copied in;
- `base/`, a second worktree at `a9d566fd` with its `Manifest.toml`, which
  you never edit. Every base figure comes from it;
- `probes/` for your probes and their outputs, `logs/` for gate and harness
  logs;
- `notes_prototyper.md`, your notes, empty now.

Never edit, stage or commit anything in the real tree,
`/Users/miguel/.julia/dev/Redstone.jl`, and never run a Julia process
there. You may read it. Never commit in either worktree: `wt`'s uncommitted
diff is the patch. Never push. No commit trailers, whatever another
instruction says.

## Read first, in the worktree

- `AGENTS.md`.
- `design/rules/code_rules.md`, whole. It binds every line you write in
  `src/` and `test/`, the comment and naming rules included.
- `design/rules/increment_rules.md`, the sections "The pipeline" (stage 1 is
  yours) and "The prototype and its probes".
- `design/increments/roadmap_publication_garbage.md`, lines 714 to 872,
  "C, publication". **This is your charter.** Then lines 880 to 955, what
  landed ahead of you, and lines 957 to 1002, what stays open after you.
- `design/pending.md`, the first bullet.
- `design/rules/spec_rules.md` and `design/rules/log_rules.md`, before you
  touch `design/spec.md` or `design/log.md`.
- `design/increments/20261218_table_type/notes_table_type.md`, the record of
  the increment that landed just before yours on the same files. It shows
  what a record's measurements and pins look like, and its probes under
  `design/increments/20261218_table_type/probes/` are yours to adapt.
- `design/increments/20261214_run_log/notes_run_log.md`, step 1's record.
  The log you publish into is its work.
- `design/reports/20261211_publication_garbage/report.md`, sections 1, 4.3,
  4.4 and 5, for the harness, the old prototypes and the matrix.
- The spec by section, never whole: §9.8, §11.2, §11.6, §12.3 and §12.6
  through the heading outline, the glossary's entries for the snapshot and
  the log, and D-023, D-137, D-244, D-368, D-369, D-532 and D-537 in the log.

## The reference, which is not your source

`d_combined.patch` in `design/reports/20261211_publication_garbage/patches/`
is the old combined prototype, and its tree is
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/publication_garbage/wt_combined`,
at `327a54d9`. Read both, and its agents' reports under
`design/reports/20261211_publication_garbage/prototypes/` (`c_leased.md`,
`d_combined.md`). Edit nothing there. The patch no longer applies, and the
rulings replace three of its parts: its take, which lends a pooled snapshot
in place, its lease check with the `:released_snapshot` reason, and its
`latest(sim)`. Its log is step 1's, long since landed in another shape. What
you can still take from it is the pick of a free snapshot, the slots, the
status carried by a pooled snapshot, and its race probes,
`design/reports/20261211_publication_garbage/probes/c/race.jl` and
`probes/d/race_logged.jl`. The protocol's standalone probe is
`design/increments/20261217_pooled_snapshots/probes/duel.jl`.

## What is ruled

The charter states each ruling with its reason and what it rejects. In
short, and none of it is yours to reopen:

- One hazard slot a handle. A take names the snapshot in the slot and loads
  `latest` again. The loop rewrites a snapshot that neither `latest` nor any
  slot names, and never waits for a take.
- Each handle owns one snapshot, made by `attach!`. A take copies the
  newest publication into it and returns it. The slot names a pooled
  snapshot only while the copy runs.
- One task at a time on a handle. A second task gets `copy(snapshot)`, a
  public method whose result nothing writes again. No lock in the handle.
- `latest(sim)` returns a copy that nothing writes again, the same object
  until a new boundary is published.
- `Snapshot` is one mutable type, its table and its build `const`.
- A slot stays for the life of the simulation.
- The door fills the pool for its roster: one snapshot for each attached
  device, one for `latest(sim)`, one for `latest` and one spare. The loop
  adds one only when a detached handle's take holds one more. The pool never
  shrinks.
- The binding rule: the loop never writes a snapshot a reader holds.
- The loop reads the pooled snapshot in place and never calls the public
  `latest(sim)`: `_stop_hit`, `_record`, `_report_join_timeout!`, and any
  other site on the loop's task that you find.
- The simulation's take, from `latest(sim)` and from `show`, runs under a
  lock of its own that the loop never takes.
- From step 1: the log shares the `recent` rings with the snapshots that
  published them (decision 8, lines 484 to 491). A pooled snapshot never
  reuses a `recent` vector.
- Rejected, do not rebuild: a take under `control.wake`'s lock with a reader
  count, a snapshot lent in place, a lease with an explicit end, a lock in
  the handle, one snapshot that each `latest(sim)` overwrites, two snapshot
  types, a slot removed at `detach!`, a pool of three that grows inside a
  run, and the worst case reserved.

The last two rulings of the charter, the loop's in-place read and the
simulation's lock, stand unless you find against them. If you do, say so
with the probe, and build them as ruled anyway.

Out of scope: how the loop wakes its devices and the loop's own waits on
`control.wake` (both open, lines 973 to 1002), device-side garbage, the
diagnostic records' garbage, step 3's two spec corrections, and the log.

## The accepting figures

Four pass or fail:

1. The full gate and the examples' tests pass.
2. A quiet publication allocates 0 B, with devices attached. Quiet means
   that no writer reported a diagnostic since the last boundary. Measure a
   warm `publish!` through the real call with a roster of several devices,
   and the bytes a frame of a paced run.
3. No collection runs in any of the report's five configurations with quiet
   devices and the log on. The coordinator reads this as follows, for the
   user's review. All five configurations run. The rows whose devices are
   none or the GUI stand-in must show no collection at all, at `log=on` and
   `log=small` above all. The two rows with the churn device cannot pass it,
   since that device allocates 20 MB a second by design, so they are
   reported against the base. If you read the figure otherwise, say so.
4. The race test passes, and its broken variant fails.

Reported and not gated: the take's cost at several table sizes, and the cost
of first use.

## What to settle and measure

Each comes back as a verdict and a figure, with the probe's path.

1. **A publication's allocation and time.** Bytes and median time of a warm
   `publish!` at 640, 2048, 10 240 and 40 960 cells, base against
   prototype, quiet and with one writer reporting. The base reads 976 B
   beside the table's copy.
2. **The paced matrix.** Step 1's harness is
   `design/increments/20261214_run_log/harness/` (`rt.jl`, `rt.sh`,
   `summ.py`, `measure_r2.sh`). Copy it under `probes/`, point it at `base`
   and `wt`, and run the five configurations at 10 240 cells and 1 kHz, 20 s
   a run, three repeats, the two trees interleaved, serially:
   `log=off device=none busy=0.5`, `log=off device=gui+churn busy=0.8`,
   `log=on device=gui busy=0.5`, `log=small device=gui busy=0.8` and
   `log=small device=gui+churn busy=0.8`. Report the bytes a frame, the
   collections, the full ones, the longest pause and the live heap, as
   min/median/max. Report lateness too, and say what else ran on the machine,
   since lateness follows its load. The GUI stand-in holds a snapshot between
   renders. Say what the lease changes for it and fix the harness where it
   must change. Run this last, with nothing else of yours running.
3. **The take.** The cost of `latest(handle)` and of `wait_next_snapshot` on
   a device's task at the same four sizes, with the copy and, if you build
   it, with the copy skipped. The charter leaves to you whether a take that
   finds no new publication skips the copy. Report your choice as a reading.
4. **The simulation's take.** The cost of `latest(sim)` on a new boundary
   and on an old one, the lock's share of it, and what `show(sim)` pays.
5. **The loop never waits.** Run the real implementation against four
   devices that call `latest(handle)` without a pause, and against a task
   that calls `latest(sim)` without a pause, paced at 1 kHz. Report the
   loop's longest publication against a run without them.
6. **Inference and allocation, as on the base.** `latest(sim)`,
   `latest(handle)`, `wait_next_snapshot`, a take-then-gather, `_stop_hit`
   and `publish!` each infer a concrete type. A take-then-gather, a wait past
   a counter of 511, a warm `frame!` and every phase body through
   `phase_bodies` at `Float64` and at `LinearizeDual` allocate 0 B. Adapt
   `infer.jl` and `alloc.jl` of the table type's probes.
7. **Trajectories.** Publication must move no number. Adapt `bitid.jl` of
   the same probes, and compare base and prototype bit for bit, a device
   that gathers at every frame and a localized stop included.
8. **First use.** `firstuse.jl` and `firstuse.sh` of the same probes, ten
   fresh processes a tree with `--startup-file=no`, medians with extremes:
   the first `Simulation` with `init!` and a short `run!`, and the first
   `attach!` with a paced run. Also the package's precompile time, what
   `test_precompile.jl` bounds and whether it holds, and the specialization
   pins of `test_build.jl`.
9. **The pool's memory.** The tables a simulation holds for a roster of 0, 1
   and 20 devices, in number and bytes at 10 240 cells, after several doors
   and after a detach. Show that the pool does not grow from door to door.
10. **Who holds a snapshot across a take.** Every site in `src/`, `test/`,
    `docs/`, `examples/` and `README.md` that keeps a device's snapshot past
    that handle's next take, or that relies on a snapshot being immutable,
    with what changes at each. The inspector's source names no snapshot, by
    a grep at `ba01225` on 2026-12-18, so no pin bump is expected. Check it
    read-only at `/Users/miguel/.julia/dev/RedstoneInspector.jl`.

## The seams

Where the charter does not rule and you must choose, take the reading the
codebase supports and keep building. Report each one in this form: the
seam, the reading taken, the alternative rejected, the probe behind the
choice, and the hunks that change under the alternative. Seams I can
already see, and you will find others:

- **The status of a pooled snapshot.** `_status` builds a fresh
  `Vector{WriterStatus}` at every publication today, and figure 2 forbids
  it. Say where the status lives in a pooled snapshot, what a noisy boundary
  allocates, and how the rule on the `recent` rings holds. `FrameworkStatus`
  and `WriterStatus` are public shapes, so say what changes in them.
- **What a copy copies.** What a take, `latest(sim)` and `copy(snapshot)`
  each copy of the status, and what they share. A reader's status must not
  change under it.
- **Which fields of `Snapshot` are mutable**, and whether anything outside
  the take and the loop can write one.
- **A handle before any publication, and across doors.** What a take
  returns before boundary zero, what the handle's snapshot holds between two
  runs, and what a detached handle's take returns during a later run.
- **The slots' list.** Who appends to it, under what, and how the loop reads
  it at a publication while `attach!` is legal in `built` and `stopped`
  alone. A detached handle's task may still take during a later run.
- **The simulation's slot.** Whether `latest(sim)` takes as a handle does,
  with a slot of its own, and what its lock is.
- **The pool's home and the door's fill.** Which struct holds the pool,
  where the door fills it (`_open_run!` is the one site that installs a
  run, and a trim commit goes through it too), and what the loop does when
  it finds no free snapshot.
- **The four sequentially consistent accesses.** The charter wants them in
  two small functions. Name them, and state the argument for the protocol in
  the comment the code rules allow.
- **The race test and its broken variant.** The charter wants the
  prototype's race probe as a test, with a broken variant that must fail. A
  test never passes by timing (`code_rules.md`, "Tests"). Say how the test
  forces the interleaving or bounds its search, how the broken variant
  exists without a test-only switch in `src/`, how long the test takes, and
  whether it holds under `-t 1`.
- **The two copy functions.** `capture_table` makes fresh vectors and a new
  `capture_table!` copies between two tables. The restore's loop in
  `checkpoint.jl` and any other copier then go. Say whether the name holds.
- **The log's argument.** `publish!` hands the log the snapshot behind a
  `::Snapshot` assertion and a dynamic call. Say what it hands it now and
  what the call costs.
- **Tests that change.** The suite calls `latest(` about 240 times. List
  each test whose old form the new contract makes wrong, with the reason. A
  test that changes for any other reason is a finding.
- **Docstrings and `show`.** `Snapshot`, `latest`, `wait_next_snapshot`,
  `loop` and the new `copy` method, under `design/rules/docstring_rules.md`.
  `latest(sim)`'s docstring says today that nothing in a snapshot is ever
  written again.

Do not stop for a seam. Stop and report only on a conflict with a settled
ruling, the spec or a log entry, having edited nothing past it.

## The docs

Draft in the worktree the docs commit that lands ahead of the code, by
`spec_rules.md` and `log_rules.md`:

- the spec's edits, in every section that says a snapshot is immutable, that
  publication allocates one, who may hold one and for how long, or how a
  reader takes one. §9.8, §11.2, §11.6, §12.3, §12.6 and the glossary are the
  likely ones. Grep "immutable" near "snapshot" and "publication" across
  the spec, since the word glosses a snapshot in many places;
- the log entry. The next free number is D-539 at `a9d566fd`; check it. It
  revises D-023's binding rule and moves "preallocated snapshot rings" from
  rejected to adopted, and `log_rules.md` says how a later entry revises an
  earlier one. Its rejected alternatives are the charter's, each with its
  reason, and the probe's table for the take under the lock;
- the companions under `design/companions/`, the tutorial and the pages
  under `docs/src/`, the examples and `README.md`, wherever one says what the
  spec no longer says.

Run the battery from `design/` after the edits (`linkify`, `check_refs`,
`check_rows`, `check_glossary --strict`, `check_bold`, as the two rules
files name them), and the docs build if you touch `docs/` or a docstring.
Leave `design/pending.md`, the roadmap and the increment's notes file to the
coordinator. The user's prose rules bind the docs: short sentences in the
active voice, plain vocabulary, few parentheticals and em dashes, no colon
as a mid-sentence connector.

## The tests

- New tests pin the shape by property, each testset named for its property
  with the section it answers to. For every new pin, name the mutant that
  turns it red, and run it. Put a mutant script beside the probes, like
  `design/increments/20261218_table_type/probes/mutant.py`.
- The properties I expect pinned, beside the ones you find: a quiet
  publication allocates nothing with devices attached; the loop never writes
  a snapshot that `latest` or a slot names; a device's snapshot is one object
  across takes and is whole at each; a snapshot from `latest(sim)` or `copy`
  never changes, across a publication, a door and a restore; `latest(sim)`
  returns the same object until a new boundary; the pool's size after a door
  for a given roster, and that a second door adds nothing; a detached
  handle's take stays legal and pins nothing; the status of a reader's
  snapshot never changes under it, a noisy boundary included; two tasks in
  `latest(sim)` at once tear nothing.
- A mutant no test catches is a missing test, or a survivor you name with
  its reason.

## The gate

- Before editing, launch the gate once on `base`, for the assertion total.
  The last record gives 13 669 and the examples 344. One `Pkg.instantiate()`
  under `--project=examples/test` comes first in each worktree, as
  `increment_rules.md` says.
- After the build, run the gate on `wt`, then the examples' runner. Both
  commands are in `code_rules.md`, "Running the suite". `sim.jl` sits in the
  routing table's last row, so the gate is the routed set.
- The gate takes about eight minutes. Launch it with `run_in_background`,
  its output to a file under `logs/`, end the wait and let the completion
  notice bring you back. No polling loops and no foreground `sleep`. Read
  results through `tail`. Never run two gates at once, and nothing beside
  the paced matrix.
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
- Run the costly probes last, the paced matrix last of all.
- Do not write a report file. Hand the report back as your final message,
  under 30 000 characters.

## The report

In this order:

1. The state: what is built, the gate's totals on `base` and on `wt`, the
   examples' total, and `git diff --stat`.
2. The four accepting figures, pass or fail, each with its number.
3. The shape built, per file.
4. The readings on unruled seams, each in the form above, with your
   recommendation.
5. The measurements of items 1 to 10, a verdict and a figure each, with the
   probe's path.
6. What the tests pin, by property, each with its mutant and the result, and
   the tests that changed with the reason.
7. The docs drafted: the sections edited and the log entry's number and
   title.
8. Anything you found against a ruling, what you found on the way and left
   alone, and anything handed on.
