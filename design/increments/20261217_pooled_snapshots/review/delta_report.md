# Delta check of 1540d980

**Verdict.** The fix commit is sound, and every new test turns red under its own mutant. I found two small new issues and two nits.
- **Routed data-plane row** at 1540d980: 1952/1952 (`review/delta_routed.log`).
- **Battery:** linkify is a no-op, and check_refs, check_rows, check_glossary --strict and check_bold all pass.
- **comment_check:** OK on the four touched `src/` files.
- **Full gate:** not re-run, since nothing called for it.

All paths below are under `/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots/review/`.

## Per fix

1. **F1: as ruled.** It adds four checks and a new testset, and nothing else.
2. **F2: as ruled, with one nit (N3).**
3. **F3: as ruled.**
4. **F4: as ruled.**
   - `binding`, `stop!` and `peek` each call `GC.safepoint()`; `peek` calls it first, so every path passes one.
   - §11.6 and D-539 name which calls pass the safepoint with the heartbeat and which pass it alone, and both are true of the code.
   - `_assert_attached` passes none, but it is internal and only `stage!` and `report!` call it. The fixer was right to report it and not extend the fix.
5. **F5: as ruled.** The citation of D-540 holds: D-540 says the loop never waits, a take retries only across a publication, and the lock is uncontended for the loop. D-023 still says "wait-free both ways", so citing D-540 instead was right.
6. **F6: as ruled.** "Nine", "the other seven", "`stage!` and `show` allocate" and "all nine calls" are all correct.
7. **F7: as ruled.** `recorded` and `superseded` collide with no function in scope.
8. **F8: as ruled.** The gloss row, both walkthroughs, the testset name and Appendix B's `latest(sim)` line are fixed. §11.1 is only partly fixed (N1).
9. **The simulation's slot as a field: as ruled.** `sim_hazard` is also the first entry of `hazards`, and the race test now loops over each reader's own slot.
10. **The `_status!` resize: not landed.** See the open point.
11. **`Snapshot`'s docstring: as ruled.**
12. **A take stores the count last: as ruled.** The comment is one line.
13. **The two comments: as ruled.** Neither restates the spec now, and neither joins its clauses with a colon.

## Mutants I re-ran

Results are in `delta_mutants.out` and `logs/delta_mutant_*.log`, on `mut_tree`, against `test_dataplane` unless marked.

| mutant | red at |
|---|---|
| `sim_take_by_boundary` | `test_dataplane.jl:403`, the new copy after a second door |
| `take_keeps_frame` | `:358`, `second_take.frame == latest(sim).frame == 3` |
| `take_keeps_pacer` | `:365` and `:366`, the pacer checks |
| `install_no_fallback` | `:445`, the pool growing to 4, and `:446`, the held snapshots unchanged |
| `sim_take_unlocked` | `:501`, the parked assertion, and `:506`, which follows from it |
| `sim_slot_unscanned` (the simulation's slot left out of `hazards`) | `:320`, the race test on `sim_hazard`, and `:445`/`:446` |
| `binding_no_safepoint` (against `test_devices`) | `test_devices.jl:1151`, the child killed at its 120 s bound |

No new test passes by timing. Each one waits on a condition or a count.

## The `stop!` and `peek` children

I accept both survivors.
- The fixer's `inspect_spin` output shows `_request_stop!` and `peek` stay outlined calls.
- I went one step further (`delta_child_inline.jl`, logs `logs/delta_child_inline_*.log`). With both safepoints removed and the call forced inline at the call site with `@inline`, both children still exit 0. The inner calls `_request_stop!` and `gather_cell` stay outlined and still let the collector in.
- So on this tree the two tests pin the property, that the spin does not hang, but they cannot pin the line. This is the same standing as `latest(sim)`'s safepoint.
- They cost little: the three children together take about 1 s of wall time.
- In the `stop!` child, the first `stop!(handle)` ends the run, so the collection starts beside a loop that is already in its tail. That is still a fair test of the call.

## New findings

**N1. §11.1 is still inconsistent (`design/spec.md:8374-8383`).**
- The bold rule still reads "Every handoff is one atomic reference operation". A take is a store and two loads plus a copy, so the snapshot handoff no longer fits it.
- It still calls the `latest` reference a "release/acquire `@atomic` field". `_install!` and `_hold!` access it sequentially consistent.
- It says the GC "dissolves the reclamation problem (hazard pointers, …)" one sentence before saying that snapshots are reused and guarded by hazard slots.
- **Fix:**
  - Narrow the GC sentence to staged batches.
  - Say that reused snapshots bring the reclamation problem back, and that hazard slots solve it (§11.2, D-540).
  - Write "`@atomic` fields" without the memory order.
  - Keep the bold rule only if D-022's headline still covers the snapshot exchange; otherwise annotate D-022.

**N2. The D-539 example comment is stale (`design/log.md:26686`).** `s = latest(handle)  # a heartbeat and an atomic load` is now a take. Since D-539 is being corrected in place, write "a heartbeat and a take".

**N3. `parked_on` duplicates `parked_in` (`test/test_dataplane.jl:282-286`).**
- `parked_in` already exists at module level in `test_devices.jl:236`.
- `parked_in(second, inspection.cond_wait)` does the same job, checked in `delta_open_point.jl`, 7/7.
- **Fix:** reuse it and drop `parked_on`. That is one mechanism instead of two, and only the test's own comment about `ReentrantLock`'s internal field would remain.

**Seen, no defect.** The new sentences in §11.2, §11.6 and D-541, Appendix B, both walkthroughs and the gloss row are true at 1540d980 and keep the user's prose rules. The sweep finds no sentence left that calls a snapshot immutable or lets a device keep one across a take. `sim_hazard` follows the naming rules.

## The open point

I would land fix 10 and change that test so that its device is detached before the door.
- The test calls `publish!` by hand with an empty roster, after a door that sized the pool for one device. The framework never produces that state.
- The test's property is the order of the `latest` store against the count in §12.3. It needs a handle that can wait, not a rostered device. A detached handle's reads stay legal (D-244), and `wait_next_snapshot` reads only `control`.
- With `attach!; detach!; init!`, the door sizes the pool for the empty roster that the hand publication passes. The lock interleaving stays untouched.
- I checked this on a tree with the `resize!` removed. The test body with that change passes 7/7, the pool's vectors are all of length 2, and every wait and park holds (`delta_open_point.jl`, `logs/delta_open_point.log`).
- Passing the real roster instead would make `_status!` take `control.wake` before `_install!`, which the test holds, so that is not an option.
- Keeping the `resize!` only to serve a test of an internal call would leave the in-run allocation guard that the user ruled out.

## State

- `wt_review` is detached at 1540d980 and clean.
- `mut_tree` holds the tip's `src`.
- No Julia process of mine is running.
- Notes are in `notes_reviewer.md`.
