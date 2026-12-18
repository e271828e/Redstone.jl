# Cold review: publication into pooled snapshots (a9d566fd..22f355b6)

## 1. Verdict

The protocol is sound. I found no interleaving where the loop writes a snapshot a take is copying, and nothing a reader holds changes under it. The defects are in the tests and the docs: four behaviours that nothing pins, one test that passes by timing, one false comment, and a few overclaims or leftover "immutable" glosses in the spec, the log and the companions.

- **Gate** at 22f355b6 on Julia 1.13.5: 13 720 assertions, all pass, 37 files, 300 s (`review/gate.log`).
- **Examples:** 344 pass (`review/examples.log`).
- **Docs battery:** linkify is a no-op, and check_refs, check_rows, check_glossary --strict and check_bold all pass.
- **comment_check.jl** on the six touched source files: OK.
- **Docs build:** passes.

All paths below are under `/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots/review/`.

## 2. Findings, most severe first

None of these predates the increment, except the old testset name noted under F8.

**F1. Four behaviours that no test pins (four surviving mutants).** Each mutant survives the routed set (9 files, 3304 assertions), and the two in `sim.jl` also survive the full suite (13 720/13 720). `probe_gaps.jl` passes 4/4 at the tip, and each mutant fails exactly its own check (`probe_mutants.out`, `logs/probe_gaps_*.log`).
- `src/sim.jl:2539`, `latest(sim)`'s skip.
  - Mutant `sim_take_by_boundary`: compare `boundary` instead of `counter`.
  - Then `init!(u=1); latest(sim); init!(u=2); latest(sim)` returns the old copy holding u = 1. A door publishes boundary 0 again, and no test reads `latest(sim)` across two doors.
- `src/dataplane.jl:499`, `capture_snapshot!`.
  - Mutant `take_keeps_frame`: the take does not copy `frame`.
  - A device's snapshot then keeps a stale frame index. Nothing compares `latest(handle).frame` with the publication.
- `src/dataplane.jl:504`.
  - Mutant `take_keeps_pacer`: the take keeps the old `status.pacer`.
  - No test reads a device's pacer record after a paced `run!`.
- `src/roster.jl:273-274`, the fallback when no pooled snapshot is free.
  - Mutant `install_no_fallback`: write `pool[1]` instead of adding a snapshot.
  - The fallback is reachable on one task: a detached handle, then two slots naming two older snapshots, turns a pool of 3 into 4 (`probe_alloc.jl`).
  - With the mutant, the loop rewrites a named snapshot and no test notices.
- **Fix:** add the four checks of `probe_gaps.jl` (lines 19-55) to `dataplane_pool`.

**F2. `test/test_dataplane.jl:464` passes by timing.** It asserts `timedwait(() -> istaskdone(second), 0.2) === :timed_out`. The code rules forbid this ("a test never passes by timing … parks on a condition").
- It can park on a condition. `probe_lock_park.jl` waits until the task is done or `second.queue === inspection.cond_wait.waitq`, read under `lock(inspection.cond_wait)`, then asserts `!istaskdone(second)`.
- It passes 2/2 at the tip. Under the prototyper's `sim_take_unlocked` mutant it fails 2/2 (`logs/probe_lock_park_unlocked.log`).
- **Fix:** take that form.

**F3. False comment at `src/dataplane.jl:495`.** It says "A take copies through it, and so does the loop into a pooled snapshot."
- `capture_snapshot!` has one caller, `take_snapshot!` at line 628. `publish!` writes the fields itself, and `_install!` uses `copy`.
- **Fix:** drop the clause about the loop.

**F4. The D-539 rule claims more than the code does.**
- The texts:
  - `design/spec.md:9795-9796`: "**Every call on a device handle is a safepoint** … Each handle primitive passes one before it stores the heartbeat."
  - The `loop` docstring at `src/devices.jl:162`: "Each call on the handle is a point where Julia's garbage collector may run."
  - D-539 and the record: "every call on a handle already stores the heartbeat, at seven sites".
- The seven sites are `running`, `latest`, `pending`, `stage!`, `gather`, `report!` and `wait_next_snapshot`. Calls with no `_beat!` and no `GC.safepoint`, shown by grep:
  - `binding(handle)` (`devices.jl:245`), a field read.
  - `stop!(handle)` (`:230`), a lock and a notify.
  - `peek(view, handle, snapshot)` on a view that is not live (`:521`), which only calls `gather_cell`.
- `port_views` allocates, so it is a safepoint.
- The risk is small, since a loop that checks `running` is safe. But the bold rule is false as written, and D-539 rejected "safepoint in `running` alone" because an inner loop may poll something else.
- **Fix:** name the seven primitives in the spec, the docstring and an annotation on D-539, or put `GC.safepoint()` in `peek` too.

**F5. `design/spec.md:8456`, the unchanged sentence "The exchange is wait-free in both directions (D-023)" is now false on the reader's side.**
- `latest(sim)` waits on its lock for another `latest(sim)` or `show`.
- A take retries while publications fall between its two loads. That makes it lock-free, not wait-free.
- **Fix:** "The loop never waits for a reader. A take retries only when a publication falls between its two loads, and `latest(sim)` waits only for another inspection."

**F6. `design/log.md:26841, 26861, 26866`: D-541 says D-532 "allows eight calls" and "the other six need nothing".**
- D-532 and §12.6 list nine calls. `stage!` is left out.
- The behaviour is fine: `stage!(sim, "u" => x)` allocates 384 B, so it reaches a safepoint (`probe_stage.jl`).
- **Fix:** correct the count and name `stage!` with `show` as calls that allocate.

**F7. Naming rule broken in the new tests.** The code rules say no local shares a name with a function its module imports.
- `test/test_dataplane.jl:322, 329` use the local `stale`.
- Lines 273 (a parameter) and 305 use the local `state`.
- Both `stale` and `state` are imported API functions (`test/imports.jl:77`).
- **Fix:** `superseded` and `held`, or similar.

**F8. Leftover "immutable" wording the increment did not sweep.**
- `design/tools/gloss_table.md:187` still glosses snapshot as "the immutable per-boundary publication".
- `design/companions/event_visibility_walkthrough.md:32-33` says §11.2 publishes across tasks "since a published value never changes". A pooled snapshot is rewritten once nothing names it.
- `design/companions/frame_walkthrough.md:351-353` has `publish!` "builds" and "releases" the snapshot.
- The testset name at `test/test_dataplane.jl:105`, "one immutable value per frame-top boundary", predates the increment. The increment made it inaccurate.
- The README, the tutorial, the examples and the inspector (at ba01225) say nothing a device could misread. None of them calls `latest(handle)`.

## 3. The charter's questions

- **A write under a take?** No.
  - The pick ahead is safe because `latest` changes only in `_install!`. The scan excludes the new `latest` and every named snapshot. A slot can validly name only the current `latest`, and the picked snapshot is never `latest` before its own install.
  - A door's `_fill_pool!` only drops snapshots from the pool and never writes one.
  - Restore, overlay, trim, init and replay all publish through `publish!`.
  - A throw inside a take leaves the slot named. That pins one snapshot at most per slot, which the pool covers, and a detached handle's slot falls to the fallback.
  - Hardening, not shown to happen: `capture_snapshot!` stores `counter` before the table and the records. A throw in `resize!` (first take, OOM or interrupt) would leave a counter that makes later takes skip until the next publication. Store `counter` last.
- **Does what a reader holds change?** No. The table, the records and `recent` hold across a noisy boundary, a door, a restore and a roster change. This rests on the existing tests and my reading. `copy_shares_table` is red in 8 places.
- **A quiet publication allocating where the tests do not look?** No, apart from the fallback.
  - `probe_alloc.jl`, tip against base: `publish!` right after a door that changed the roster is 0 B against 1840 B, and the same after a restore. 990 stepped frames allocate 0 B against 1.82 MB.
  - Replay of 1000 more boundaries allocates 22 080 B at the tip and 1 270 080 B at the base, which is the same 22 080 plus 1000 × 1248. So the 22 kB is replay's own overhead on both trees, not publication (`probe_replay.jl`).
  - The fallback allocates 1232 B, reached deterministically, as §11.2 says it may.
- **`first(plane.hazards)` against a concurrent `attach!`?** Not a fault under D-532. `attach!` is refused while running, and an overlap at rest is outside the contract. A `const` field for the simulation's slot would remove the question.
- **Can the 0.2 s test park on a condition?** Yes. See F2.
- **Is the door's replacement or the `_status!` resize redundant?** The resize is.
  - Mutant `status_no_resize` survives both the routed set and the full suite.
  - The replacement is needed. `fill_keeps_shape` is red, and without it the first publications after a roster change would allocate inside the run.
  - A resize at publication would be safe, since the snapshot being written is never named. R5's reasoning holds only for a resize at the door.
- **Assignable `Snapshot` fields?** No framework path depends on users not assigning them.
  - `latest(sim)` gives one object to every caller until the next boundary, so a user's assignment shows up in other callers and in `show` too.
  - The take's skip trusts the handle snapshot's `counter`.
  - Nothing documents that users must not assign the fields.
- **Do the documents agree?** The spec, D-540 and the docstrings agree on the protocol. The exceptions are F4, F5, F6 and F8.
- **The safepoint tests.** The settled mutant hangs with no safepoint left in the spin, and a slow machine changes nothing. In the gate the devices file took 16.8 s and the lifecycle file 16.9 s, children included, so the 120 s bound has a wide margin.
- **Long lines.** Accepted. No code rule sets a width, and `comment_check.jl` passes. `sim.jl` already had 105 lines over 92 at the base.

## 4. The mutants

Mine are applied by `mutant_review.py` and run by `mutants_review.sh` against `dataplane roster bindings devices trace lifecycle log diagnostics localization`, on `mut_tree`. Results are in `mutants_review.out` and `logs/`.

**Red:**
- `take_skips_by_boundary`: red only at `test_devices.jl:1269`.
- `take_keeps_time`: red at `test_dataplane.jl:376`, and only because the blank snapshot's `t` is NaN.
- `copy_shares_table`: 8 failures, in `test_dataplane` 125 and 376 and in `test_log`.

**Survivors, missing tests (F1):** `sim_take_by_boundary` (full suite included), `take_keeps_frame`, `take_keeps_pacer`, `install_no_fallback`.

**Survivor, redundant:** `status_no_resize` (full suite included).

**Survivors that only a concurrent schedule can show.** The forced one-task schedule cannot reach inside a copy or between the sequentially consistent accesses. I count them acceptable:
- `take_releases_early` and `sim_take_releases_early`: the slot is emptied before the copy.
- `install_scan_first`: the scan runs before the store of `latest`.
- `hold_store_release`: the slot's store weakened to release.
- `sim_take_last_slot`: `latest(sim)` uses a handle's slot.

**The prototyper's fifteen** stand as recorded. I added `sim_take_unlocked` against the parked form of F2, and it is red.

**The surviving safepoint mutant of `latest(sim)`.** The reason is acceptable but empirical. `Base.CodegenParams` has `safepoint_on_entry`, yet `code_llvm` of a small `@noinline` function shows no safepoint. That matches the record's "mechanism not established". With a `try`/`finally` and a copy, `latest(sim)` is unlikely ever to inline, and the line costs about 1 ns. I would keep it.

## 5. Where I would have ruled otherwise

- **R10:** I would keep the simulation's slot in a `const` field of the plane, also pushed into `hazards`, rather than as the list's first element. That removes the read of the vector outside any lock and the dependence on its order.
- **R14:** I would say in `Snapshot`'s docstring that user code reads the fields and never assigns them, since one `latest(sim)` copy is shared by every caller.
- **R5 with R6:** I would drop the `resize!` in `_status!`, or turn it into an assertion. As it stands it hides a sizing fault as an in-run allocation.
- **R3:** keep it, and store `counter` last in `capture_snapshot!`.
- **L2:** I agree. The churn rows cannot be zero by construction.
- L1, L3, L4, L5, R1, R2, R4, R7, R8, R9, R11, R12 and R13: no objection.

## 6. Seen on the way, no defect

- The handle's take and the hazard protocol: `_hold!` and `_install!` pair their sequentially consistent accesses correctly, and the release that empties the slot orders the copy's reads.
- The log copies from the pooled snapshot on the loop's own task and keeps only `recent` vectors, which are never written again.
- `_record`, `_stop_hit` and `_report_join_timeout!` read in place, and all three run on the loop's or the run's own task.
- `lifecycle` is called inside the framework only at entry checks and in the masked `finally` (`sim.jl:1571`).
- `_hold!`'s comment mostly restates §11.2's paragraph and joins its clauses with a colon. `copy`'s comment repeats the `FrameworkStatus` one. Both are nits.
- `Snapshot`'s docstring lost the paragraph break before "Read a root input…" (`dataplane.jl:446-447`).
- A pre-existing replay overhead of about 22 B per boundary of halt distance exists on both trees.

## Cleanup

- No commits.
- The real tree was not touched. One stray file I created outside the trees by mistake, `/Users/miguel/.julia/dev/Redristone-placeholder`, was removed at once.
- `wt_review` is clean, `mut_tree` holds the tip's `src`, and no Julia process of mine is running.
- Notes are in `notes_reviewer.md`.
