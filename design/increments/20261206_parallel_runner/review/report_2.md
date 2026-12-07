# Delta check of `27d236b1`: the fixes are verified

The fix does what C4 to C9 say. All eight checks pass on `27d236b1`. M25 and M20 each turn exactly one check red, for the intended reason. The SIGTERM verdict holds. I found nothing new. I did not rerun the gate. Nothing in the real tree was edited or committed.

## 1. The diff against its rulings: verified

**`test/runtests.jl`**
- **C4:** `BUSY` and its exit hook match the patch I proposed. The entry is added before `remotecall_eval` and removed after its `try`, so `BUSY` is empty after a normal end and the workers still leave through `Distributed`'s shutdown, coverage files included.
  - A replacement worker is registered on its next turn of the loop.
  - `worker_from_id` is never called on a dead worker: a dead `pid` is either replaced or the loop ends with the empty queue.
- **C8:**
  - The header comment now names both queue orders.
  - The `crashed` message drops "after the output above".
  - `repr.(unknown)` quotes the names, so an empty argument reads `""`.
  - `counted` fixes the plurals in both the `Running` line and the total line.
- Nothing else changed.

**`code_rules.md`**
- "never more than the files named and never fewer than one; `REDSTONE_TEST_WORKERS` replaces the first two bounds" matches `clamp(n, 1, n_files)`, applied after the override.
- "a named set no larger than the worker count takes that minute and its costliest file" is right.
- No other sentence is touched.

**`code_map.md`**
- The `BUSY` bullet matches the code.

C5 left no docs change on the thread claim, as ruled.

## 2. The kept script `fix/driver_checks.sh`: sound

Check 8 holds up:
- `pgrep -P $D` limits the workers to this driver's own children. `addprocs` starts them with `detach`, which gives them their own session but keeps the driver as parent. So a peer's workers cannot pass or fail the check.
- `-n $kids` stops a vacuous pass.
- `^Running` shows that startup ended before the interrupt.
- `! ^Redstone:` shows the run was really cut short.
- At 90 s, `library` is busy and the worker that ran `declare` is idle. That is the case F1 was about.
- The check kills any survivor, so a red run leaves nothing behind.

The other changes are right:
- Checks 3, 5, 6 and 7 were updated to the new wording: the quoted `"leavs"`, and "1 worker," / "1 file on 1 worker,".
- `patch -F0` makes a stale mutant fail loudly instead of applying with fuzz.
- One residual: the default paths point at the fixer's scratch folder. They are overridable through the environment, as C6 rules.

Runs on a scratch copy of `27d236b1` (`delta/`), 09:43 to 10:08, with no other Julia process running:

| run | result |
|---|---|
| no mutant | all 8 checks pass: failure, crash, name, flags, clean (283), order, zero, sigint |
| M25 (reverts C4) | only `sigint` is red: status 130, workers `[11180 11181]`, `[11180]` still alive, the `Running` line present, no total line. That is the busy `library` worker, so it fails for the right reason. |
| M20 (no floor) | only `zero` is red: status 0, with no "1 file on 1 worker" line |

## 3. The SIGTERM verdict: confirmed

I ran `sigterm_probe.sh` once against `27d236b1`.
- The driver exits with status 143.
- No worker is alive at 5 s or at 30 s.
- The log shows the `Running` line, `signal 15` and `Distributed`'s "Forcibly interrupting busy workers" warning. That warning comes from `Distributed`'s own exit hook, as C4 expects.

## 4. Anything broken or left: nothing

- No capture file is left in `$TMPDIR` after any delta run, the SIGINT and SIGTERM ones included. The temporary files' cleanup at exit now covers the killed worker's file. On `fcc6aa37`, SIGTERM had left one behind.
- I deleted one leftover capture file that my own earlier SIGTERM probe had made at 03:53.
- All my findings that called for code or docs (F1, F2's P13 docs fix dropped, F3, F4, F5) are addressed. C9 stays an after-push watch item.

The delta scratch and its log are in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/parallel_runner_review/delta/`; the log is `delta_summary.log`. My notes, with milestones D1 and D2 appended, are in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/parallel_runner_review/reviewer_notes.txt`.
