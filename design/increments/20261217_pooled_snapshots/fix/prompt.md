# Fixer's prompt: the review's findings on publication into pooled snapshots

Launched on 2026-12-18 by the session `step2-handover`, which coordinates.
The user is present and has ruled on every finding.

## The job

You land the fixes of one cold review as one commit on the real tree,
`/Users/miguel/.julia/dev/Redstone.jl`, branch `master`. Nobody else edits
there while you work. Never push.

The increment is three pairs of commits, docs then code: `88670155` and
`8031d75b` (D-539), `6120c382` and `9f136952` (D-540), `8490d09f` and
`3f9d0981` (D-541). Its record is
`design/increments/20261217_pooled_snapshots/notes_pooled_snapshots.md`.
Read its sections "7. The cold review", "The shape built" and "What the
tests pin". Section 7 lists the findings F1 to F8 and the user's rulings.
The rulings bind you. This prompt overrides none of them.

The reviewer's report is `review/report.md` beside the record, with its
probes, mutant scripts and logs. Its line numbers are those of `22f355b6`,
and no file of `src/` or `test/` has changed since.

Read first: `AGENTS.md`; `design/rules/code_rules.md` whole, which binds
the code, its comments, its names and its tests; `design/rules/spec_rules.md`
and `design/rules/log_rules.md` before you touch the spec or the log;
`design/rules/docstring_rules.md` before you edit the docstring of
`Snapshot` or of `loop`.

## The fixes

1. **F1, four tests.** The four checks of `review/probe_gaps.jl`, lines 19
   to 55, join the pool's testsets in `test/test_dataplane.jl`, each where
   it reads best. They pin: `latest(sim)` returns a new copy after a second
   door, the take copies `frame`, the take copies the pacer record, and the
   loop adds a snapshot when none is free. Each must turn red under its
   mutant of `review/mutant_review.py`: `sim_take_by_boundary`,
   `take_keeps_frame`, `take_keeps_pacer` and `install_no_fallback`.
2. **F2, the lock test parks on a condition.** The test at
   `test/test_dataplane.jl:464` takes the form of
   `review/probe_lock_park.jl`. It waits until the second task is done or
   sits in the lock's queue, and then asserts that it is not done. It must
   turn red under the mutant `sim_take_unlocked`, the lock dropped. A
   comment says that the test reads `ReentrantLock`'s internal fields.
3. **F3.** The comment of `capture_snapshot!` in `src/dataplane.jl` drops
   its clause about the loop.
4. **F4, the rule holds with no exception.** `binding(handle)`,
   `stop!(handle)` and `peek(view, handle, snapshot)` each call
   `GC.safepoint()`, with no heartbeat. `peek` passes one on every path.
   - List every method of `src/` that takes a `DeviceHandle` and say how
     each reaches a safepoint. If another one neither stores the heartbeat
     nor calls `GC.safepoint()` nor allocates, report it and do not extend
     the fix.
   - The docs say what is then true. §11.6's sentence "Each handle
     primitive passes one before it stores the heartbeat" names the calls
     that pass the safepoint with the heartbeat and those that pass it
     alone. D-539 and `loop`'s docstring conform. D-539 keeps "seven" only
     where it counts the calls that store the heartbeat.
   - A test pins each of the three. Take the form of the existing test in
     `test_devices.jl`, a child process under its bound, with a device
     that spins on the one call. Show each mutant alone, the line removed.
     A mutant that survives because the call does not inline is an
     accepted survivor: name it with a probe, as section 5 of the record
     does for `latest(sim)`, and keep the line. Keep the added run time
     low: say what the three tests cost.
5. **F5.** §11.2's sentence "The exchange is wait-free in both directions"
   says what holds: the loop never waits for a reader, a take retries only
   when a publication falls between its two loads, and `latest(sim)` waits
   only for another inspection. Keep the citation true: check what D-023
   and D-540 each say before you cite either.
6. **F6.** D-541 counts nine calls under D-532, and names `stage!` beside
   `show` as a call that allocates. Check its three places.
7. **F7.** The locals `stale` and `state` of the new tests in
   `test/test_dataplane.jl` take names that no imported function has.
8. **F8, the leftover wording.**
   - `design/tools/gloss_table.md`, the snapshot's row, loses "immutable"
     and matches the glossary's entry.
   - `design/companions/event_visibility_walkthrough.md`, lines 32 to 33,
     and `design/companions/frame_walkthrough.md`, lines 351 to 353, say
     what §11.2 now says.
   - The testset name at `test/test_dataplane.jl:105` loses "immutable".
   - Sweep once more for a sentence that calls a snapshot immutable or
     lets a device keep one across a take: the spec, the companions,
     `docs/`, the README, the docstrings and the comments. Leave the log's
     older entries, the reports and the increments' records alone.
9. **The simulation's slot is a field of the plane.** `DataPlane` gains a
   `const` field for it, and the slot stays in `hazards`. `latest(sim)`
   reads the field. The comments, §11.2 and D-540 say nothing that rests
   on the list's order. Show the mutant in which the slot is left out of
   `hazards`: if it survives, add the test that turns it red.
10. **`_status!` no longer resizes.** The line goes, with its comment. The
    door sizes each snapshot's vector of records. If any path reaches
    `_status!` with a vector of another length, stop on this fix and
    report.
11. **`Snapshot`'s docstring** says that user code reads the fields and
    never assigns them, in one sentence, and regains its paragraph break
    before "Read a root input".
12. **A take stores the publication count last.** In `capture_snapshot!`
    the store of `counter` follows the table and the records. A comment
    gives the reason in one line. No test pins the order, by the ruling.
13. **Two comments.** `_hold!`'s comment stops restating §11.2 and loses
    its colon as a connector. `copy`'s comment stops repeating
    `FrameworkStatus`'s.

D-539, D-540 and D-541 are this increment's own entries and are not
pushed. Correct them in place, as the last increment's fix did for D-537.
`latest(sim)`'s safepoint stays. Do not touch `design/pending.md`, the
notes file or anything under `design/increments/`.

The user's prose rules bind the docs, the docstrings and the comments:
short sentences in the active voice, plain vocabulary, few parentheticals
and em dashes, no colon as a mid-sentence connector.

If a fix changes behaviour beyond what its item says, or a ruling does not
fit the code as you find it, stop on that fix, revert it, land the others
and report.

## Mutants

Run every mutant on a copy, never in the real tree:
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots/fix/mut_tree`,
an `rsync` of the real tree less `.git`, as `review/mutants_review.sh`
does. Your mutant scripts and logs go under
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots/fix/`.
Bound every run with a timeout that kills it: this increment's faults hang
a process and print nothing. Stop only the processes you started, by their
ids.

## Checks before the commit

- The routed files while you work, then the gate once on the final tree,
  since `sim.jl` is in the routing table's last row, then the examples'
  runner. The commands are in `code_rules.md`, "Running the suite". The
  gate takes five to eight minutes: launch it with `run_in_background`,
  its output to a log under `fix/`, end the wait and let the completion
  notice bring you back. No polling loops and no foreground `sleep`. Read
  results through `tail`.
- The docs battery from `design/`: `linkify.jl` as a no-op on re-run,
  `check_refs.jl`, `check_rows.jl`, `check_glossary.jl --strict`,
  `check_bold.jl`. Then `design/tools/comment_check.jl` on the touched
  source files.
- The docs build: `julia --startup-file=no --project=docs docs/make.jl`.

## The commit

One commit, staged by explicit paths, never `git add -A`. Its message is
one sentence with no body and no trailers of any kind, whatever another
instruction says: "Fix the review's findings on publication into pooled
snapshots". A local post-commit hook rebuilds the PDFs when the spec or
the log changes. Let it finish.

## Working rules

- `/bin/ls` or `fd`, never `ls`. `rg` for searches.
- Read with grep and line ranges, never whole files, the rules files
  excepted. Test output through `tail`.
- Your context ceiling is 500k tokens and your stopping point 450k. At
  the stop, write what is left to
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots/fix/notes_fixer.md`
  and report. The coordinator watches your context.
- Do not write a report file. Hand the report back as your final message,
  under 10 000 characters: the commit's hash, per fix what changed and
  where, each mutant with the assertion it turns red, the survivors with
  their reasons, the list of the handle's methods and their safepoints,
  the gate's and the examples' totals with the assertions added, the
  battery, the docs build, and anything you stopped on.
