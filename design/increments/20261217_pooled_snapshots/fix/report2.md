## Second commit: 4a26bd04 on top of c0421f17

Everything in the ruling landed as one commit with nothing to stop on. The message is "Drop the resize of a snapshot's records at publication and fix the three findings of the check of the review's fix", with no body and no trailers. I staged it by explicit paths and did not push. The post-commit hook rebuilt the PDFs, and the tree is clean. I left `pending.md`, the notes file and `design/increments/` untouched. No process of mine is running.

**1. Fix 10.**
- **The test:** in `test/test_devices.jl`, the wait testset of §12.3 now runs `dev = Collector(); attach!; detach!(sim, dev); init!`. A one-line comment says the door then sizes the pool for the empty roster the test publishes. Nothing else in the test changed: the two hand publications still pass `RosterEntry[]`, and the lock interleaving is as before.
- **The resize:** the `resize!` line of `_status!` is gone, with its comment. Its docstring and the comment of `_fill_pool!` stay true.
- **Assertion run:** the full suite ran on my copy with the length assertion in `_status!`. It passed 13 730 of 13 730, and the assertion never fired. Before the test change it fired only in this testset.
- **What pins the door's sizing now:** the prototyper's mutant `fill_keeps_shape` (the door keeps a snapshot of the wrong shape), run against the full suite on the copy.
  - The direct pins are still `test_dataplane.jl:416` and `:421`, `all(length(s.status.writers) == 6/5 for s in pool)`.
  - Without the resize the failure is also louder. Publication now carries a writers vector of the wrong length into the log, which raises a `BoundsError` on its `WriterRow` matrix.
  - That gives five errors, in `test_trace.jl:146`, `test_roster.jl:178` and `:181`, and `test_dataplane.jl:294` and `:445`. The run ended 13 719 passed, 2 failed, 5 errored.

**2. N1, §11.1's first binding rule** (`design/spec.md`, about line 8374):
- The bold rule stays, now said of the staging cells and of publication's store of the reference.
- "release/acquire" is gone, leaving just "`@atomic` fields". The staging cells use a default-order CAS and swap with an acquire read, and `latest` is sequentially consistent.
- One sentence is new: a reader's take follows the hazard-slot protocol instead (§11.2).
- The reclamation sentence now covers staged batches only. The paragraph ends that reused snapshots bring the problem back and the hazard slots solve it (§11.2, D-540).
- **D-022** has an annotation dated 2026-12-18, "amended by D-540", in the form of D-023's annotations.
- **Two small changes beyond the ruling**, to keep D-540 consistent with that annotation: its Position now reads "Amends D-022 and D-023", and its Spec field gains §11.1.

**3. N2.** D-539's example comment now reads `# a heartbeat and a take`.

**4. N3.** `parked_on` is gone from `test_dataplane.jl`. The lock test calls `parked_in(second, inspection.cond_wait)`, and the note that `cond_wait` is an internal field of `ReentrantLock` sits at the call.

**Mutants** (on the copy):
- `sim_take_unlocked` is red at `test_dataplane.jl:497` (`settled && !istaskdone(second)`) and `:502`.
- `fill_keeps_shape` is red as described under item 1.

**Checks:**
- Routed files: 1952 of 1952.
- Gate on the final tree: **13 730 of 13 730**, 274 s.
- Examples: **344 of 344**.
- Battery: `linkify` is a no-op on re-run, and `check_refs`, `check_rows`, `check_glossary --strict` and `check_bold` pass.
- `comment_check.jl` on `src/sim.jl`: OK.
- No docstring changed, so I did not rebuild the docs.

Logs and scripts are in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots/fix/`: `mutants_fix.out`, plus `routed2.log`, `gate2.log`, `examples2.log` and the `mutant_*.log` files under `logs/`.
