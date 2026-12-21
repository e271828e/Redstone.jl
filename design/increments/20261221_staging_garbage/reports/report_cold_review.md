# Cold review of staging's garbage (`e2185ca0`)

The reviewer's report of 2026-12-21, as handed back. A path under `review/`,
or under `/Users/miguel/.julia/dev/Redstone.jl-worktrees/staging_garbage/review/`,
is under `../probes/review/` here, where the review's folder was copied.

## 1. Verdict

The cell holds up. The pointer code matches Julia's layout, and the orderings are right: an acquire compare-and-swap and a release store, `casab`/`stlrb` on arm64. No busy span holds a Julia call, a safepoint, an allocation or a yield. The gate, the examples and every concurrency probe are green at both thread layouts.

I found one real defect. A user `convert` that returns a type other than its target is now stored as raw bytes. That corrupts the batch, and with a wide enough return it segfaults the process. The parent threw a `MethodError` instead. Beside it there are two test gaps, the door test's timing-based kill, and some wording that the compiled code contradicts. The stall probe does not blame the cell: the spinning drain stalls too.

All probes, logs and notes are under `/Users/miguel/.julia/dev/Redstone.jl-worktrees/staging_garbage/review/`, with `notes_review.md` as the running record.

## 2. Findings, most severe first

### F1. Defect: a `convert` that breaks its contract corrupts memory
- **Where:** `src/dataplane.jl:452-465` (`_stage_findings!`), with the raw store in `_store_values!` (512-520).
- **What is wrong:**
  - `converted = convert(declared, value)` goes into `standing` unchecked.
  - `_store_values!` then writes it through `Ptr{typeof(converted)}` at the slot's offset.
  - A `convert` returning a narrower type writes part of the slot. A wider one writes over the neighbouring slots and the mask, or past the cell.
  - The old code was type-safe, because `Batch(convert(typeof(writer.blank.staged), …))` converted again and checked the type.
- **Probe:** `review/p6_convert.jl`, output `p6_convert.out`, run on the parent `b6857369` and on the tip.
  - **Parent:**
    - `Narrow → Float32` staged to a `Float64` face gives `a = 0.10000000149`.
    - `Wide → NTuple{3,Float64}` throws `MethodError`, and the pending `b = 7.0` and `c = [1,2,3]` stay intact.
  - **Tip:**
    - `Narrow` gives `a = 5.12e-315`, a garbage denormal.
    - `Wide` returns normally. It overwrites the pending `b` (7.0 → 5.0) and `c[1]` (1.0 → 5.0), and the next frame applies both to the model.
    - `HUGE=1`, a 512 B return, segfaults: signal 11, exit 139.
  - The mutant `type_check_dropped` (drop the `=== value_type` check) also killed its test driver, which is consistent with corruption.
- **Fix:** inside the `try`, assert the type: `converted = convert(declared, value)::declared`. The `TypeError` then lands in the existing `catch`, as `EntryTypeMismatch` for a device or `ArgumentInvalid :unconvertible` for the harness. This mirrors how Base enforces `convert`'s contract at a typed field. The cost is off the budget.
- **Pin:** a top-level fixture type whose `Base.convert(::Type{Float64}, x)` returns a `Float32`.
  - Through a handle, it records `EntryTypeMismatch`. The other pending faces stay as they were, and nothing is staged for that face.
  - Through `stage!(sim, …)`, it throws `:unconvertible`.

### F2. Missing test: nothing pins that `pending` waits out a busy word
- **Where:** `src/devices.jl:312` (`_wait_pending!(cell) || return false` in `_copy_slot!`).
- **What survives:**
  - `pending_tries`, where the read only tries and so returns `nothing` while a stage is in flight.
  - `reader_no_take`, where the read takes no word, which is the tearing hazard.
  - Both are green over `dataplane devices roster` (`mutants_review.out`).
- **The pin:** the stager test's own pattern. Hold busy with `_wait_busy!`, start `reader = @async pending(handle, 1)`, call `yield()`, assert `!istaskdone(reader)`, call `_leave!(cell, CELL_PENDING)`, then wait (bounded) and assert `fetch(reader) === Some(1.0)`.
- **Probe:** `review/p8_pending_wait.jl`, output `p8_pending_wait.out`. The real code was green 30/30 at both `-t 1` and `-t auto`. Both mutants, defined in-process, went red 30/30 on the parked check at both layouts.

### F3. Missing test: the door test's kill rests on a 0.2 s window
- **Where:** `test/test_dataplane.jl:660`.
- **The issue:** the correct code always passes. The `door_tries` mutant is caught only if the spawned door reaches the cell within 0.2 s. `code_rules.md` says a test never passes by timing.
- **Can the stager test's pattern replace it? Yes.** Use `door = @async init!(…)`, then one `yield()`, assert `!istaskdone(door)`, leave the word, and keep the existing bounded wait and the empty-cell checks.
- **Probe:** `review/p7_door.jl`, output `p7_door.out`. The real code was green 50/50 at `-t 1` and at `-t auto`. `door_tries`, defined in-process, was red 50/50 on both the parked check and the empty-cell check, at both layouts. So `init!` does not yield before `_reset_periphery!`.

### F4. Deviation in the design's wording: "no call" in a busy span
- **Where:**
  - spec §11.4: "It holds no call, no allocation, no yield…"
  - spec §11.1: "a copy of one batch and no call"
  - D-545
  - the comment at `src/dataplane.jl:26`
- **What the code holds:** busy spans contain libc leaf calls in native code.
  - `bl _memcpy` in `_drain!` and in the three discards for a 300-face writer, a 2704 B copy.
  - `bl _bzero` in `_merge_cell!` on an empty cell, from `Libc.memset`.
  - `bl _memmove` in `_copy_slot!`, from `unsafe_copyto!`.
- **What the spans do not hold:** a Julia call, a safepoint, an allocation or a yield.
- **Probe:** `review/p4_ir.jl` writes `review/ir/*.ll` and `*.s`.
- **Fix:** amend the wording rather than the code, for example "no call into Julia, only a libc copy". The span is still unreachable by an ordinary interrupt.

### F5. Docstring precision: the budget's claim fails past 32 pairs
- **Where:** `src/devices.jl:340`, "A call allocates nothing when each value already has its face's type", and §9.8's unbounded budget. Docstring rule 23 makes an imprecise claim a finding.
- **Probes:** `review/p2_wide.jl`, `review/p3_where.jl`, `review/p3b_threshold.jl`, each with its `.out`.
  - Measured through a wrapper, 32 pairs read 0 B.
  - A splatted call of 33 pairs or more allocates at the caller's splat: 1376 B at 33 pairs and 17 kB at 300. A literal 33-pair call reads 0 B. The `map_input` idiom splats, so a binding of more than 32 channels allocates.
  - Past 64 pairs, the shim's own `_value_offsets` (`src/dataplane.jl:489`) allocates about 17 B a pair: 1632 B at 96 pairs and 5120 B at 300.
- **Fix:** bound the docstring and §9.8 at 32 pairs, or build the offsets without a wide tuple. The first is enough, since the caller's splat dominates.
- **Pin:** `allocated_bytes` of a 32-pair stage through a wrapper on the wide writer.

### F6. Missing tests: the precompile workload's stage and the precompile statement
- **Where:** `src/precompile.jl:28` and `src/precompile.jl:62`.
- **What survives:** both `no_workload_stage` and `no_precompile_stmt`.
  - `test_precompile.jl` runs the workload itself, so it cannot see a line missing from it.
  - Nothing exercises the device route's first stage.
- **Pin:** in the same fresh `--trace-compile` process, attach a device after `Redstone.workload()`, stage one `"face" => Float64` pair, and assert that no trace line names `stage_writes!`.

### F7. Minor missing test: a stage of zero pairs
- **Where:** the guard `isempty(writes) && return nothing` (`src/dataplane.jl:399`).
- **What survives:** `empty_stage_merges`. Without the guard, `stage!(handle)` leaves the word pending with a cleared mask. The next drain then writes an empty trace record and reports a write.
- **Pin:** after `stage!(handle)` and `step!`, `trace(sim).batches` is empty.

### F8. Comment: the `DiagCell` comment is now false
- **Where:** `src/dataplane.jl:152`, "Single-writer, so it takes no lock".
- **Why it is false:** under ruling 3 and §11.8's new sentence, several tasks may write one device's diagnostic cell. `report_cell!` is a CAS append, so the code is safe and only the comment is wrong.
- **Fix:** for example "No lock: a CAS append serves every writer".

### F9. Code doing what the design does not say: a bad slot now throws even on an empty cell
- **What changed:** `pending(handle, slot)` with a slot outside the claim, on an empty cell, returned `nothing` on the parent. It now throws `BoundsError` (`review/p9_badslot.jl`, output `p9_badslot.out`). The comment says it throws "before the take", but neither the docstring nor the design records the change.
- **Judgment:** it is more consistent, so record it rather than revert it.
- **Fix:** one docstring sentence, and a pin that `pending(handle, n_claim + 1)` throws `BoundsError`.

### F10. Comment and bookkeeping nits
- `src/precompile.jl:60-61`: "the shim `workload`'s harness stage compiles" is missing "that".
- `src/dataplane.jl:399-403`: the comment above `stage_writes!` partly restates the line under it.
- `design/increments/roadmap_publication_garbage.md:40`: row 5 still reads "the code not yet". Commit `8cfdd5e7` updated only `pending.md` and the notes.

### Checked and found sound
- **Layout:** in `p1_facts.out`, the word sits at offset 0, the batch at 8 and the mask at 64 for a 5-face mixed writer. `isbitstype(B)` and `allocatedinline` both hold. A raw-pointer read of the word and the batch matches the `@atomic` and field reads.
- **`GC.@preserve`:** every pointer use sits inside one, including `value_bytes` in `_pending_slot`.
- **Orderings:**
  - Every taker takes the word with a compare-and-swap, acquire on success and monotonic on failure.
  - Every leave is a release store.
  - `_held_batch` copies before the leave.
  - `_wait_busy!` compares against the state it saw, so a state that changes and comes back is harmless.
- **Clean calls that read 0 B:** a duplicate face (the newest wins), `Symbol` keys, a `SubString` key, zero pairs, and `stage!(sim, two pairs)`.

## 3. Mutant table

My mutants ran under the gate's flags on `review_mut`, each reverted with `git checkout` (`review/mutants_review.py`, output `mutants_review.out`). The three ordering mutants were also run twice each through `review/p5_stress.jl` at `-t auto`.

| mutant | result |
|---|---|
| `pending_tries` (the read only tries) | survived. Missing test, F2. |
| `reader_no_take` (the read takes no word) | survived. Missing test, F2. |
| `pending_leaves_empty` | red: dataplane 574, 609, 611, 647; devices 1423 to 1477 |
| `drain_leaves_pending` | red: dataplane 609, 611 |
| `leave_monotonic` (the leave is monotonic) | survived the tests. Stress: torn drained batches 3 and 2, torn pending SVectors 20 and 159. |
| `cas_monotonic` (every take is monotonic) | survived the tests. Stress: torn drained batches 7 and 3, torn pending SVectors 94 and 138. |
| `leave_before_copy` (the drain leaves before it copies) | red: dataplane 598, the four-stager test. Stress: torn 1 and 1. |
| `type_check_dropped` (no `=== value_type` check) | red: dataplane 87, 91; devices 1423, 1427. Its driver died and left orphan workers (see F1). |
| `findings_no_merge` | red: dataplane 87; devices 1423 to 1427; roster 113 to 249 |
| `mask_clear_always` | red: dataplane 65, 66, 599, 628, 629, 647 |
| `wait_busy_no_yield` | red by hang: the stager test's `@async` stager spins forever on its thread. I killed its worker by pid after 12 min, and the driver recorded `ProcessExitedException`. |
| `empty_cell_keeps` (the door leaves pending) | red: dataplane 49, 664; lifecycle 1082 |
| `discard_held_keeps` | red: trace 986 and 1161 to 1330 |
| `empty_stage_merges` | survived. Minor missing test, F7. |
| `pending_no_second_check` | survived. Acceptable: only a drain between the read's two takes reaches it, a race window no deterministic test can hold. |
| `no_workload_stage` | survived. Missing test, F6. |
| `no_precompile_stmt` | survived. Missing test, F6. |

- **The ordering survivors are acceptable**, with their reason recorded. The tests cannot pin them deterministically, and CI's x86 runners hide weak orderings. The stress probe catches them on this arm64 machine. A fixer could cite `p5_stress.jl` in the four-stager testset's comment.
- **The prototypers' 13 mutants** are pinned as `mutants_rev.out` says. I relied on their record and did not rerun them. Mine cover different faults.
- **Process hygiene:** the coordinator flagged orphans 37403 and 37404 (parent 1, cwd `review_mut`, idle). They were left by `type_check_dropped` and I killed them by pid, along with the hung worker 44144 of `wait_busy_no_yield`. No Julia process of mine remains.

## 4. The charter, item by item

1. **The pointer code.** Sound. The layout, the preserves and the orderings are as described under "Checked and found sound" above.
2. **Busy spans in the compiled code.** No Julia call, safepoint, allocation or yield between any take and its leave, in either the LLVM IR or the native code of all 13 takers. The libc copies are the exception that F4's wording has to admit.
3. **The cell under real concurrency.** `p5_stress.jl` runs four stagers of 9 faces each, one an `SVector{3}`, beside two `pending` readers polling every slot and the loop stepping 20 000 frames.
   - Six runs at `-t auto` (10 threads, about 8 million stages per stager each) and two at `-t 1`: no torn drained batch, no torn pending value, no level going back, and the last levels land.
   - A first version left the readers running past the last frame top, and the final drain skipped. That is the design working, and the probe was fixed.
4. **The door test's window.** Replaceable by the stager test's pattern, per F3.
5. **Docstrings and comments.**
   - `stage!` and `pending` match D-545 apart from F5 and F9.
   - The citation sets only gained entries.
   - `comment_check.jl` reports nothing new in `src/` or in the touched tests: the counts equal the parent's, and the one hit, `build.jl:70`, is older than the increment.
   - F4, F8 and F10 are the comment findings.
6. **The stall.** Ten repeats each of the hot-loop row without the counter on the tip, and on the spinning drain (`probes/wt_baseline`), interleaved.
   - Script: `review/stall.sh`, output `stall.out`.
   - Settings: 1 kHz, 80 % busy, 60 s, log off, `-t auto`.
   - `pmset -g log` shows the display off from 19:32:18 to 19:54:08, the run's own start and end, so all 20 runs are clean.
   - All 20 runs had no collection and 0 B a frame, and the hot device never ran on the loop's thread.

   Each cell reads worst lateness in µs / frames over 200 µs late / peak debt in µs / longest compute in µs.

   | rep | ruled, no counter | spinning drain |
   |---|---|---|
   | 1 | 268.2 / 1 / 158.2 / 558 | 857.1 / 18 / 829.0 / 754 |
   | 2 | 49.8 / 0 / 0 / 471 | 51.9 / 0 / 0 / 468 |
   | 3 | 1142.1 / 16 / 1081.7 / 715 | 68.4 / 0 / 0 / 479 |
   | 4 | 1095.9 / 13 / 988.1 / 639 | 1325.3 / 11 / 1241.1 / 743 |
   | 5 | 66.2 / 0 / 0 / 458 | 50.0 / 0 / 0 / 475 |
   | 6 | 49.0 / 0 / 0 / 475 | 91.0 / 0 / 1.9 / 493 |
   | 7 | 75.9 / 0 / 0 / 474 | 103.1 / 0 / 0 / 469 |
   | 8 | 155.4 / 0 / 131.9 / 679 | 51.5 / 0 / 0 / 475 |
   | 9 | 351.8 / 3 / 276.8 / 595 | 97.3 / 0 / 0 / 495 |
   | 10 | 59.8 / 0 / 0 / 474 | 62.5 / 0 / 0 / 485 |

   - **Counts:** 4 of 10 ruled runs had a frame more than 200 µs late, two of them over 1 ms. 2 of 10 spinning-drain runs did, both over 1 ms. Fisher's exact test, two-sided, gives p ≈ 0.63.
   - **Shape:** the same as before. One frame computes 600 to 750 µs where about 470 is usual, then frames start late.
   - **What it separates:**
     - The stall is not the counting drain's alone, since it appears without the counter.
     - It is not the try-only policy's, since the spinning drain that ruling 2 measured against stalls as well, and as badly.
     - So this probe does not blame the cell against its alternative, and gives no reason to reopen ruling 2 or D-545.
   - **What it does not separate:**
     - A hot stager's presence from the machine itself: I ran no row without the stager.
     - The counter's own share: I reran no counted row.
     - The cause of the long frame.
     - The prototypers' 0 of 8 for the spinning drain against today's 2 of 10 points to conditions that change from day to day.
7. **The gate.** Green; figures below.

## 5. Gate and `-t 1` runs

- **The gate** on `e2185ca0` under Julia 1.13.5, at `-t auto` with the gate's flags: 13 803 assertions, 13 803 passed, in 37 files and 318.9 s (`review/gate.out`). It matches the coordinator's figure.
- **The examples:** 344 passed (`review/examples.out`).
- **The routed files** (`dataplane roster bindings devices trace lifecycle log precompile`) at `-t 1`, three runs: 2 025 of 2 025 each time, in about 120 s (`review/routed_t1.out`). No flake appeared in the new concurrency tests in four full or routed runs, nor in the mutant runs' unmutated testsets.

## 6. What I did not check

- Starvation of a waiter, such as a door or `pending` beside a hot stager. The spec's "each for one copy at most" holds per holder, but no fairness bounds a waiter under contention.
- First-call compile latency and the 15 s precompile figure. I took them from the record.
- The prototypers' figures for drain timing and the 1.3 % skip rate.
- Windows and Linux. All runs were on arm64 macOS, where weak ordering is visible and CI's x86 hides it.
- The inspector repo: no names it calls changed.

## Scratch state

- Worktrees `review_wt` (`e2185ca0`, clean apart from the copied Manifest), `review_mut` (clean) and `review_base` (`b6857369`) are left for the delta check. They go by `git worktree remove` at close.
- I made no commit and wrote nothing in the real tree.
