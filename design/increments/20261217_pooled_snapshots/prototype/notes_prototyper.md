# Prototyper's notes: publication into pooled snapshots (step 2)

Prompt: wt/design/increments/20261217_pooled_snapshots/prototype/prompt.md (real tree).
Worktrees: wt (build), base (untouched), both detached at a9d566fd.

## Milestone 0, 2026-12-18: setup
- `Pkg.instantiate()` under --project=examples/test in base and wt: ok (logs/instantiate_*.log).
- Base gate launched: logs/gate_base.log (command: code_rules.md "The gate", from base/).

## Design chosen before building (readings to report)
- Snapshot mutable: t, frame, boundary, counter, status mutable; table, build const.
- DataPlane{ST} gains: pool::Vector{Snapshot{ST}}, next::Int (index of the free
  snapshot the next publication writes, 0 before the first door),
  slots::Vector{HazardSlot{ST}} (slots[1] the simulation's, then every handle ever
  attached), inspection::ReentrantLock, inspected::Union{Nothing,Snapshot{ST}}
  (latest(sim)'s kept copy).
- Reader: `_hold!(slot, published)`: acquire-load latest, seq_cst store slot,
  seq_cst reload latest, retry. Writer: `_install!(plane, snapshot)`: seq_cst
  store latest, then seq_cst scan of slots to pick the next free snapshot
  (pre-pick). Pool grows by `copy(snapshot)` when none free.
- Take: hold; copy unless own.counter == pooled.counter (skip); clear slot.
- Door `_open_run!` fills the pool to roster+3 and sizes writers vectors
  (resize free ones, replace latest/slot-named ones in the pool).
- Loop-side reads: `_published(sim)` (acquire load, in place) at _stop_hit,
  _record, _report_join_timeout!.

## Milestone 1, 2026-12-18: built (wt's uncommitted diff)
Base gate: 13 669 assertions, all pass (logs/gate_base.log).
- src/table.jl: `capture_table!(table, source)` (generated unrolled copyto! per block).
- src/checkpoint.jl: restore's foreach(copyto!...) -> capture_table!.
- src/dataplane.jl: `Snapshot` mutable (t, frame, boundary, counter, status mutable;
  table, build const); `Base.copy(::Snapshot)` (fresh table + copy of writers
  vector, records shared); `capture_snapshot!(dst, src)` (fields, table, resize!+copyto!
  writers, new FrameworkStatus around dst's own vector); `HazardSlot{ST}` (@atomic held);
  `_hold!(hazard, published, snapshot = acquire load)` (seq_cst slot store + seq_cst
  reload, retry); `take_snapshot!(own, hazard, published)` (hold; skip copy when
  own.counter == pooled.counter; release-store nothing). signal/gather docstrings:
  safe from any task on latest(sim)/copy, device's own on its task.
- src/roster.jl: DataPlane{ST} new fields pool, next_pooled::Int, hazards (hazards[1]
  = the simulation's), inspection::ReentrantLock, inspected (latest(sim)'s kept copy).
  `_install!(plane, snapshot)`: seq_cst store latest, then seq_cst scan -> next_pooled
  = first pool index that is not the snapshot and no hazard names; none -> push
  copy(snapshot). `_fill_pool!(plane, table, build, n_writers)`: replace every pooled
  snapshot whose writers length != n_writers by a blank, grow to roster+3, next_pooled
  = 1 if 0. `_blank_snapshot` (writers filled with blank records).
- src/devices.jl: DeviceHandle gains const hazard::HazardSlot{ST}, const
  snapshot::Snapshot{ST}; latest(handle) = beat + take_snapshot!; docstrings of
  DeviceHandle, latest(handle), wait_next_snapshot, loop revised.
- src/sim.jl: attach! makes hazard + blank own snapshot, pushes hazard to
  plane.hazards after reclaim!. publish! writes pool[next_pooled] in place
  (fields, capture_table!, status via `_status!(writers, sim, roster)` which resize!s to
  roster+2 and writes records), then `_install!`, then `log!(run.log, snapshot)` (no
  assertion, concrete arg, still a dynamic call), then the counter. latest(sim): under
  plane.inspection: _hold!(hazards[1]); copy if inspected.counter differs; clear hazard;
  return kept. `_published(sim)` (acquire load, in place) used by _record, _stop_hit,
  _report_join_timeout!. _open_run! calls _fill_pool!(..., roster+2).
Readings so far (alternative in brackets):
- pre-pick in `_install!` so the writer's two seq_cst accesses sit in one function
  [lazy pick at the start of publish!, store and scan in two places].
- take skips the copy when the counter matches [always copy].
- pool home DataPlane [Published, which the comment keeps free of loop-owned state].
- door replaces mismatched snapshots [resize free ones, replace held ones].
- names: hazard/hazards (since `slot` means a claim position in devices.jl and a log
  slot in dataplane.jl), next_pooled, capture_table! kept [copyto!(::SignalTable,...)].
- race test deterministic on one task: two quiet frames put latest among the two
  lowest free snapshots (the pick is first free in index order), so the loop writes it
  next unless named; broken takes defined in the test (unnamed_hold,
  unchecked_hold); `_hold!` takes the stale start value as an argument.
- two tasks in latest(sim): test holds the inspection lock, spawned latest(sim) must
  not finish within timedwait 0.2 s, step! proceeds (loop never takes the lock).
Figures so far: probes/infer.jl on wt: publish! 0 B with a device, latest(handle) 0 B,
wait past 511 0 B, gather pass 0 B, latest(sim) on a new boundary 1344 B; all reads
infer Union{Nothing,Snapshot{ST}}; publish! one dynamic call log!.
Tests changed by the contract: test_devices.jl 335, 360, 371-372 (=== latest(sim) ->
counter equality; waiter's boundary vs `before`+2 since `received` is the same object),
1226 (detached); test_diagnostics.jl quiet publication now allocates 0 B.
New tests: test_dataplane.jl `dataplane_pool()` (9 testsets).

## Milestone 2: docs drafted, mutants scripted
- spec: gloss "(the immutable per-boundary publication)" swept (24 + 5 by hand);
  §9.8 quiet publication allocates nothing (bold, D-539); §11.2 rewritten (binding
  rule, pool, hazard slots + the order argument, handle's own snapshot, takes on
  one handle, latest(sim) copy + lock, status records shared, log copies from the
  pooled snapshot); §11.6 read sentence; §12.3 wait returns the handle's own
  snapshot; §12.6 read half; glossary `latest` and `snapshot`.
- log: D-539 "Publish into pooled snapshots that hazard slots guard, and copy at
  every take", D-023 annotated. Battery passes (run each tool from design/;
  check_glossary with --strict as a separate argument).
- docs/src/api.md: Base.copy(::Snapshot) after Snapshot.
- probes/mutant.py (15 mutants) + probes/mutants.sh <files> (scratch copy mut/,
  output probes/mutants.out, logs/mutant_<name>.log). Run after the gate.

## Milestone 3: gate on wt passes, 13 717 assertions (base 13 669), logs/gate_wt.log.
Examples: logs/examples_wt.log (running). Probes written: pubcost.jl, loopwait.jl, race.jl.

## Finding, 2026-12-18: a device that takes without a pause blocks the collector forever
race.jl (wt, -t auto) hung at 100% of one core with an empty race.out. The
coordinator's `sample 47031 2` after 6 min: one thread in
jl_alloc_genericmemory_unchecked -> jl_gc_alloc_ -> ijl_gc_collect ->
jl_gc_wait_for_the_world (waits for every thread at a safepoint); one thread spinning
in compiled code calling only jl_clock_now: a Checker with waits = false, `while
running(handle); s = latest(handle); whole(s); end`. The take allocates nothing and,
with the copy skipped, does almost nothing, so the loop has no safepoint (compiled
code has none at a back edge, report section 3.5). Every other thread parked.
Mutants done: 15/15 red (probes/mutants.out; stop_hit_public red in localization).
Gate wt 13 717 pass; examples 344 pass. pubcost: probes/pubcost_{wt,base}.out.
Base has the same hang: race.jl with SAFEPOINT=0 on base, 5 s simulated, killed by a
120 s alarm with no output (probes/race_base_nosafepoint.out, exit 142); with
SAFEPOINT=1 it finishes in 0.8 s wall (probes/race_base_safepoint.out).
Probes made sound on their own side: GC.safepoint() in race.jl's Checker and
inspector loops and in loopwait.jl's poller and sim reader; on -t 1 the polling
loops yield. Every run bounded: `perl -e 'alarm N; exec @ARGV' julia ...`.
Candidate fix measured, not built (probes/safepoint_cost.jl, .out): latest(handle)
skipped copy 15.3 ns plain vs 16.6 ns with GC.safepoint(); with a copy (small table)
54.8 vs 56.2 ns. Seam: whether a take is a safepoint [alternative: a sentence in
loop's docstring and §11.6 that a loop must yield, wait or allocate].

## Milestone 4: figures
- race.jl (wt, 2048 cells, unpaced, 3 checkers + latest(sim) poller): real 20 s
  sim -> 0 torn in ~4.2 M takes, pool 6 (probes/race.out); mutant (_hold! names
  nothing) -> 21 torn (probes/race2.out); -t 1, 5 s -> 0 torn (race2.out).
- loopwait.jl (10 240 cells, 1 kHz, 10 s, 4 pollers or a latest(sim) poller, two reps,
  publication timed by redefining settled!): wt max 40 / 14 µs with devices, 13 / 10
  µs with the sim poller, 43 ms / 14 µs with none (first rep includes boundary zero's
  compile); base p99.9 186-260 µs, max 1.3-43 ms (probes/loopwait.out).
- pubcost.jl (probes/pubcost_{wt,base}.out): wt publish 0 B quiet and noisy at all
  four sizes, 0.25/0.42/1.21/4.71 µs; base 7248/18512/84048/329808 B, 0.38/0.67/1.42/
  4.83 µs. Take copy 0.12/0.33/1.33/4.92 µs 0 B, skip 0.041 µs (timer floor);
  latest(sim) new 0.29/1.04/1.5/5.58 µs with 7248/18512/84048/329808 B, old 0 B;
  pool 3/4/23 for roster 0/1/20, same after 3 doors and after a detach.

## Handed on (not run), each with its exact command from pooled_snapshots/:
- infer/alloc on base and alloc on wt:
  julia --startup-file=no --project=<t>/test probes/infer.jl $PWD/<t>
  julia --startup-file=no --project=<t>/test probes/alloc.jl $PWD/<t>
- bitid: julia --startup-file=no --project=<t>/test probes/bitid.jl $PWD/<t> probes/bitid_<t>.out ; cmp
- first use: zsh probes/firstuse.sh $PWD base wt > probes/firstuse.out  (firstuse.jl reads
  its tree from ARGS); precompile: zsh probes/precompile_time.sh $PWD > probes/precompile_time.out
- docs build (docstrings changed, api.md gains Base.copy(::Snapshot)).
- paced matrix: copy design/increments/20261214_run_log/harness/ to probes/harness/,
  point at base and wt, five configurations at 10 240 cells, 1 kHz, 20 s, 3 repeats,
  interleaved; the GUI stand-in must GC.safepoint() or wait if it polls, and holds its
  device snapshot only until its next take (copy to keep). Run alone, last.

## Milestone 5: the successor's figures
Run 2026-12-18 by the successor, from pooled_snapshots/, one Julia job at a time.

### 1. Inference and allocation (probes/{infer,alloc}_{base,wt}.out, logs/infer_alloc.log)
Command: `perl -e 'alarm 900; exec @ARGV' julia --startup-file=no --project=<t>/test probes/{infer,alloc}.jl $PWD/<t>` for t in base wt.
- Inference identical on both trees: every read Union{Nothing,Snapshot{ST}}; gathers,
  _stop_hit(sim) and publish! concrete; publish!'s one dynamic call log! on both.
- Allocation differs in three places only: publish! base 1344 B -> wt 0 B; latest(sim)
  on a new boundary base 0 B -> wt 1344 B (the copy, by design); paced run with a
  waiting, gathering device base 1403.1 B a frame -> wt 0.0 B a frame (2544 B fixed).
- Same on both: gather pass 0 B, wait past 511 0 B, latest(handle) 0 B, _stop_hit 0 B,
  frame! and phase bodies 0 B at Float64 and LinearizeDual, RK4/Heun/BS3.

### 2. Trajectories (probes/bitid_{base,wt}.out, .meta; logs/bitid.log)
Command: `perl -e 'alarm 900; exec @ARGV' julia --startup-file=no --project=<t>/test probes/bitid.jl $PWD/<t> probes/bitid_<t>.out`, then `cmp`.
- `cmp probes/bitid_base.out probes/bitid_wt.out`: identical, 23 670 lines each (RK4, Heun,
  BS3: sim, resumed, model, twin, dual, dev 460/460/3364 lines, localized stop 27 each).
  The .meta files differ only in pathof.

### 3. The docs build (logs/docs_wt.log)
Command, from wt/ as Documenter.yml runs it (the workspace manifest at the root was
already instantiated): `JULIA_LOAD_PATH="@" perl -e 'alarm 3000; exec @ARGV' julia --startup-file=no --project=docs docs/make.jl`.
- Pass, exit 0, doctests and checkdocs = :exports run, strict. One warning only:
  "Documenter could not auto-detect the building environment. Skipping deployment"
  (local build). No warning names a changed docstring; `Base.copy(::Snapshot)`
  renders in docs/build/api.html. No fix made.

### 4. What show(sim) pays (probes/showcost.jl, probes/showcost_{base,wt}.out)
Command: `perl -e 'alarm 900; exec @ARGV' julia --startup-file=no --project=<t>/test probes/showcost.jl $PWD/<t>`.
- The compact `show(io, sim)` calls no `latest`. The `text/plain` form (the REPL's
  display, `_lines` -> `_status_lines`, src/show.jl:486) calls `latest(sim)` once.
- Per show, median over 200, one device attached, log off; new boundary / old boundary:
  compact: 1040 B, 0.4-0.7 µs on both trees, sizes alike.
  text/plain, workload_loop: base 5648 B 2.04 µs / 5648 B 1.75; wt 6992 B 2.12 / 5648 B 1.88.
  text/plain, wide 2048 cells: base 5152 B 1.88 / 5152 1.58; wt 22752 B 3.33 µs / 5152 1.96.
  text/plain, wide 10240 cells: base 5152 B 2.00 / 5152 1.71; wt 88288 B 3.88 µs / 5152 1.96.
  latest(sim) alone on a new boundary: base 0 B; wt 1344 / 17600 / 83136 B.
- The prototyper's 2.5 µs on both trees is the formatting cost; under wt a REPL show
  after a new boundary pays one table copy, ~+1.9 µs and the table's bytes at 10 240 cells.

### 5. First use and precompile time (probes/firstuse.out, probes/precompile_time.out, logs/firstuse_precompile.log)
Commands: `zsh probes/firstuse.sh $PWD base wt > probes/firstuse.out`; `zsh probes/precompile_time.sh $PWD 10 > probes/precompile_time.out`
(the precompile script now takes a repeat count, default 3; each julia call in both
scripts now bounded by `perl -e 'alarm 600; ...'`). Medians [min, max], ten fresh processes a tree, interleaved:
- load: base 0.241 s [0.236, 0.262], wt 0.242 [0.238, 0.319].
- first Simulation + init! + run!: base 1.116 [1.105, 1.168], wt 1.135 [1.129, 1.332] (+19 ms, +1.7 %).
- first attach! + paced run: base 0.701 [0.687, 0.708], wt 0.714 [0.704, 0.734] (+13 ms, +1.9 %).
- forced compilecache: base 15.1 s [15.0, 15.3], wt 15.1 [15.0, 15.3].
- test_precompile.jl (no method compiled on declaring components) and test_build.jl's
  pins pass in both gates (logs/gate_{base,wt}.log).

### 6. The paced matrix (probes/harness/matrix.txt, logs/matrix.log, logs/matrix_smoke.log)
Harness copied from the real tree's design/increments/20261214_run_log/harness/ (rt.jl,
rt.sh, summ.py) to probes/harness/. One change: rt.sh's julia call is bounded by
`perl -e 'alarm 600; ...'`. rt.jl unchanged: the GUI stand-in rendered ~1122 times a
run on both trees (its `held` is the handle's own snapshot under wt, rewritten only at
its next take, after the render). New: probes/harness/matrix.sh (after measure_r2.sh,
both trees api=new), probes/harness/tabulate.py (min/median/max of every column).
Smoke: `probes/harness/rt.sh $PWD/<t> cells=10240 hz=1000 seconds=5 label=<t> api=new log=small device=gui+churn busy=0.8`, both pass.
Matrix: `sh probes/harness/matrix.sh $PWD/probes/harness/matrix.txt 20 3`, 12:58-13:11,
30/30 RESULT lines, no FAILED. Tables: `python3 probes/harness/tabulate.py probes/harness/matrix.txt`.
Machine: no other Julia process before the start (ps); terminal, Firefox, a music
stream open; load average (1 min) 1.99-3.03 across all runs.

log=off device=none busy=0.5

| tree | n | B a frame | collections | full | longest pause, ms | live heap, MB | lateness p99.9, µs | worst lateness, µs | frames over 200 µs | overruns | re-anchors |
|---|---|---|---|---|---|---|---|---|---|---|---|
| base | 3 | 99248/99248/99248 | 310/312/312 | 0/0/0 | 0.36/0.41/1.29 | 27/43/44 | 40/1128/2466 | 137/10016/18084 | 0/46/80 | 0/20/36 | 0/2/7 |
| wt | 3 | 0/0/0 | 0/0/0 | 0/0/0 | 0.00/0.00/0.00 | 46/47/47 | 43/144/1678 | 199/1003/31737 | 0/10/133 | 0/10/81 | 0/0/4 |

log=off device=gui+churn busy=0.8

| tree | n | B a frame | collections | full | longest pause, ms | live heap, MB | lateness p99.9, µs | worst lateness, µs | frames over 200 µs | overruns | re-anchors |
|---|---|---|---|---|---|---|---|---|---|---|---|
| base | 3 | 132892/133217/133251 | 380/382/388 | 0/0/0 | 0.35/0.40/0.81 | 42/43/45 | 138/351/4865 | 1036/1815/6005 | 10/35/19105 | 169/207/915 | 0/0/12 |
| wt | 3 | 33482/33502/33506 | 91/92/93 | 0/0/0 | 0.51/0.60/0.67 | 30/32/42 | 203/1796/3530 | 453/2515/5010 | 24/107/192 | 33/52/71 | 0/0/1 |

log=on device=gui busy=0.5

| tree | n | B a frame | collections | full | longest pause, ms | live heap, MB | lateness p99.9, µs | worst lateness, µs | frames over 200 µs | overruns | re-anchors |
|---|---|---|---|---|---|---|---|---|---|---|---|
| base | 3 | 100167/100171/100171 | 302/303/310 | 0/0/0 | 0.64/1.33/1.49 | 40/42/46 | 32/39/40 | 237/852/995 | 1/2/4 | 1/3/4 | 0/0/0 |
| wt | 3 | 644/645/648 | 0/0/0 | 0/0/0 | 0.00/0.00/0.00 | 59/59/60 | 32/38/869 | 181/456/13949 | 0/1/37 | 0/1/15 | 0/0/3 |

log=small device=gui busy=0.8

| tree | n | B a frame | collections | full | longest pause, ms | live heap, MB | lateness p99.9, µs | worst lateness, µs | frames over 200 µs | overruns | re-anchors |
|---|---|---|---|---|---|---|---|---|---|---|---|
| base | 3 | 100164/100164/100166 | 303/305/306 | 0/0/0 | 0.31/0.33/0.37 | 39/41/43 | 124/144/145 | 326/557/608 | 7/15/15 | 178/197/254 | 0/0/0 |
| wt | 3 | 644/644/653 | 0/0/0 | 0/0/0 | 0.00/0.00/0.00 | 59/59/60 | 38/43/5002 | 77/458/5264 | 0/3/497 | 1/5/414 | 0/0/21 |

log=small device=gui+churn busy=0.8

| tree | n | B a frame | collections | full | longest pause, ms | live heap, MB | lateness p99.9, µs | worst lateness, µs | frames over 200 µs | overruns | re-anchors |
|---|---|---|---|---|---|---|---|---|---|---|---|
| base | 3 | 133294/133298/133298 | 387/387/392 | 0/0/0 | 0.35/0.35/0.43 | 37/39/41 | 122/135/397 | 230/288/972 | 1/6/33 | 162/168/205 | 0/0/0 |
| wt | 3 | 33355/33374/33506 | 91/92/93 | 0/0/0 | 0.37/0.44/0.50 | 28/41/41 | 217/399/3416 | 426/1149/7532 | 27/43/211 | 26/38/95 | 0/0/4 |

- Accepting figure 3 (no collection in the rows whose devices are none or the GUI
  stand-in): PASS in all three rows, 0 collections in each of the 9 wt runs (base
  302-312). wt bytes a frame: 0 with no device; 644-653 with the GUI stand-in, which is
  its own JSON render (~11.5 kB a render at 56 renders a second), not the loop.
- Churn rows, against the base: collections 380-392 -> 91-93, B a frame 133 kB -> 33.5 kB
  (the churn device's own pieces), no full sweeps on either tree.
- Live heap wt 59-60 MB in the GUI rows against base 39-46: with no collection the GUI's
  ~13 MB of garbage over a run stays counted.
- Lateness: multi-ms episodes on both trees, in runs with no collection at all (wt
  log=off none rep 2: 31.7 ms worst, 0 collections; wt log=small gui rep 3: 5.3 ms, a
  ramp of ~250 µs a frame over frames 728-744 with compute max 730 µs; base log=off none
  rep 1: 18 ms). They follow the machine, not the collector; three repeats cannot
  separate the trees on lateness under this load.

## Milestone 6: the revision round
On the coordinator's message, 2026-12-18: wt moved from a9d566fd to the tip 077f45af,
which carries the safepoint fix (88670155 docs, 8031d75b code: `_beat!` calls
GC.safepoint(); master's D-539).
- Patch saved: prototype_a9d566fd.patch (1512 lines, 88 917 B; `git -C base apply --check` ok).
- Renumbered copy prototype_d540.patch: 53 `D-539` and 22 `d-539` -> D-540 / d-540, 0 left.
- wt: restored, `checkout --detach 077f45af`, root Manifest.toml still in place (ignored,
  untouched), `git apply --3way prototype_d540.patch`, `git reset`.
- Conflicts, all of them insertions at the same place, resolved with both sides kept:
  src/devices.jl `loop`'s Design line (now cites D-539, D-540; the docstring merged
  clean with both paragraphs); design/log.md index row, entry and link definition
  (D-539 then D-540); design/spec.md link definition. §11.6's body, test_devices.jl and
  dataplane.jl merged clean. One sentence added to D-540's rationale after the
  skipped-copy sentence: "Such a take does almost nothing, and it still passes the
  safepoint of every call on a handle ([D-539][d-539])."
- Battery from wt/design: linkify (twice, no-op second), check_refs, check_rows,
  check_glossary --strict, check_bold: all OK.
- race.jl gained DEVICE_SAFEPOINT (device loops alone); `DEVICE_SAFEPOINT=0 perl -e 'alarm 180; ...'
  julia -t auto --startup-file=no --project=wt/test probes/race.jl $PWD/wt 20` (probes/race_r1.out):
  `RACE mutant=false threads=10 frames=20000 wall_s=1.8 pool=6 safepoint=true device_safepoint=false`,
  polling checker 2 378 778 takes, 0 torn in all four readers. No hang.
- Docs build (logs/docs_wt_r1.log): pass, only the deployment-skipped warning.
- Gate (logs/gate_wt_r1.log): 13 718 assertions, all pass, 303.9 s; against 13 717
  only `devices` differs, 344 -> 345.
- Examples (logs/examples_wt_r1.log): Longitudinal 344 pass.
- Review corrections (spec.md, docs only, no gate): §11.2's pool sentence now reads "With twenty devices the pool holds 23 tables and the handles 20 more, 3.5 MB at 10 240 cells." (the only place the 23 / 1.9 MB figure appeared); eight paragraphs the draft had left over 80 rendered columns rewrapped, words unchanged (§11.2 intro and "The loop writes each boundary", §11.6 "Every attached device receives the same handle", §11.7 driven-widget item, §12.2 "Undersized sessions", §12.4 item 1, §12.6 read half, §12.7 `to_boundary`); battery (linkify twice, check_refs, check_rows, check_glossary --strict, check_bold) OK.
