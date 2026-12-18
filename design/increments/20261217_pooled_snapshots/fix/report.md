## Fixer's report: the review's findings on publication into pooled snapshots

Twelve of the thirteen fixes landed as commit **1540d980** on master, "Fix the review's findings on publication into pooled snapshots". It was staged by explicit paths and has no body or trailers. Nothing was pushed. The tree is clean, and the post-commit hook rebuilt the PDFs. I left `design/pending.md`, the notes file and `design/increments/` untouched.

**I stopped on fix 10 (`_status!` no longer resizes) and reverted it.** The `resize!` line and its comment are back as they were. To check the brief's condition, I ran the full suite on the copy with an assertion in `_status!`. It fired in exactly one testset, `test/test_devices.jl:338`, "a wait never returns a publication the device received from an earlier one (§12.3)". That test calls `publish!(sim, Redstone.RosterEntry[])` by hand with an empty roster, after a door sized the pool for one device. So the vector has length 3 and the roster 0. No framework path reached the assertion anywhere else in the suite (`logs/mutant_status_length_check.log`). The fix can land once the user rules on that test, for example that it passes `sim.data_plane.roster`.

### Per fix
1. **F1**, in `test/test_dataplane.jl`:
   - A check that each of two doors gives a new copy from `latest(sim)`, in "latest(sim) returns the same copy…".
   - `second_take.frame == latest(sim).frame == 3`, plus a paced `run!` and two pacer checks, in "a device's snapshot is one object…".
   - A new testset in `dataplane_pool`, "with every pooled snapshot named, the loop adds one and writes no named one". The detached handle's slot and the simulation's slot each hold a snapshot, and the test asserts the pool grows from 3 to 4 and both held snapshots stay unchanged.
2. **F2:** the lock test waits until the second task is done or sits in the lock's queue, then asserts it is not done. The helper `parked_on` sits at top level, with a comment that it reads `ReentrantLock`'s internal fields.
3. **F3:** `capture_snapshot!`'s comment drops the clause about the loop.
4. **F4:** `binding`, `stop!(handle)` and `peek` each call `GC.safepoint()`, and `peek` calls it first so every path passes one.
   - Their Design lines cite D-539.
   - The comment over the primitives now names the three and says a new call stores the heartbeat or calls `GC.safepoint()`.
   - §11.6 names the seven calls that store the heartbeat, then `binding`, `stop!` and `peek`, which pass the safepoint alone, then `port_views`, which allocates.
   - D-539's Position and Rationale are corrected in place. "seven" stays only where it counts the calls that store the heartbeat.
   - `loop`'s docstring was already true and is unchanged.
   - New testset in `test_devices.jl`: "a loop that spins on `binding`, `stop!` or `peek` alone lets a collection in (§11.6, D-539)". It starts three children at once, each under a 120 s bound. The three together take about 1.1 s of wall time, and the devices file went from 16.8 s to 17.9 s in the gate.
5. **F5:** §11.2 now says "The loop never waits for a reader ([D-540]). A take retries only when a publication falls between its two loads, and `latest(sim)` waits only for another `latest(sim)` or the simulation's `show`." I cite D-540 because D-023 still says "wait-free both ways", while D-540's Position and Rationale carry all three claims. I avoided the word "inspection" because the glossary's "inspection read" means something else.
6. **F6:** D-541 now counts nine calls, "the other seven", and "`stage!` and `show` allocate", and its Rejected item reads "nine".
7. **F7:** the local `state` became `recorded` and `stale` became `superseded`.
8. **F8:**
   - The gloss row now reads "the per-boundary publication of the signal table and status".
   - Both walkthroughs now say what §11.2 says: the loop never writes a snapshot a reader holds, and `publish!` writes a pooled snapshot and stores it as `latest`.
   - The testset at line 105 is now "publication: one value per frame-top boundary (§11.2)".
   - The sweep found two more spec sentences, both corrected. In §11.1, the "Every handoff is one atomic reference operation" bullet said the GC reclaims every exchanged object and that their deep immutability makes this sound. It now says the GC reclaims staged batches, and that published snapshots are reused and guarded by hazard slots (§11.2, D-540). Appendix B's `latest(sim)` line said "the same immutable value device handles read" and now says "A copy of the current published snapshot, which nothing writes again". The docs pages, README, docstrings and comments had nothing left.
9. **Slot field:** `DataPlane` has a new field `const sim_hazard`, which is also the first entry of `hazards`. `latest(sim)` reads the field. The field comments no longer depend on the list's order. §11.2 and D-540 already said nothing about the order.
   - The race test now loops over each reader's own slot: `[plane.sim_hazard; [handle.hazard for handle in handles]]`.
11. **`Snapshot`'s docstring** gains "User code reads them and never assigns them." and its paragraph break before "Read a root input".
12. **Count last:** `capture_snapshot!` stores `counter` last, with a one-line reason comment.
13. **Two comments:** `_hold!`'s comment is now a trap without a colon ("A weaker order passes every test that runs on one task"). `copy`'s comment points to `FrameworkStatus` instead of repeating it.

### Mutants
All ran on `fix/mut_tree` or `fix/mut_child`. Results are in `fix/mutants_fix.out` and `fix/mutants_child.out`, logs in `fix/logs/`.

**Red:**
- `sim_take_by_boundary` → `test_dataplane.jl:403`, `latest(sim) !== at_first_door && signal(…) == 2.0`.
- `take_keeps_frame` → `:358`, which evaluated `0 == 3 == 3`.
- `take_keeps_pacer` → `:365` (pacer Inf against 100) and `:366`.
- `install_no_fallback` → `:445` (`length(plane.pool) == 4`, evaluated `3 == 4`) and `:446` (`unchanged`).
- `sim_take_unlocked` → `:501` (`settled && !istaskdone(second)`) and `:506`.
- `binding_no_safepoint` → `test_devices.jl:1151` (`returned && success(child)`), after the child was killed at the bound.
- The slot left out of `hazards`:
  - Against the tests at cda71f94 it **survives** (104/104).
  - With the new tests it is red at `:320`, the race test on the simulation's slot, and at `:445`/`:446`. With the race test in its old form it is still red through the new fallback testset.

**Accepted survivors:**
- `stop_no_safepoint` and `peek_no_safepoint` pass the devices file, and each spin child exits 0 under its mutant. `fix/probes/inspect_spin.jl` runs on a tree with both lines removed, and its output is in `fix/logs/inspect_spin.out`. The compiled spin keeps an outlined `call @j__request_stop!` in one case and `call @j_peek` in the other. The calls do not inline, so they let the collector in, the same reason as `latest(sim)` in section 5. Both lines are kept.
- `counter_first` (fix 12) survives, as the ruling expects.

### Methods of `src/` that take a `DeviceHandle`, and their safepoints
- **`_beat!`, which stores the heartbeat after `GC.safepoint()`:** `running`, `latest(handle)`, `pending`, `stage!`, `gather(handle, snapshot)`, `report!(handle, ::MalformedDatum)`, `wait_next_snapshot`.
- **`GC.safepoint()` alone:** `binding`, `stop!(handle)`, `peek`. On a live view `peek` also beats through `pending`.
- **Allocates:** `port_views`. The `loop` fallback, with an untyped handle, throws, and is unreachable.
- **Neither stores, calls nor allocates:** `_assert_attached(handle)`, internal. Its only callers, `stage!` and `report!`, beat right after it or throw. I report it and did not extend the fix.

### Checks
- **Routed set** (7 files) before the revert: 1952/1952.
- **Gate** on the final tree: **13 730 assertions, all pass**, 37 files, 294.9 s (`fix/logs/gate.log`). The review measured 13 720. The 10 added are 7 in `dataplane` (105 → 112) and 3 in `devices` (345 → 348).
- **Examples:** 344 pass.
- **Battery:** `linkify` is a no-op on re-run (same diff hash), and `check_refs`, `check_rows`, `check_glossary --strict` and `check_bold` pass.
- **`comment_check.jl`:** OK on the four touched source files after the revert. The 9 hits in the two test files are the same as at HEAD.
- **Docs build:** passes. Its one warning is that deployment is skipped.

Scripts, probes and logs are under `/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots/fix/`. No process of mine is running.
