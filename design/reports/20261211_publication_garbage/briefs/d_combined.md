# Prototype D: the three combined

Read `common.md` first, for the goal, the harness and the working rules.
Its section "The report" is replaced by the one at the end of this file.
Your worktree is `wt_combined`.

## Where things stand

Three prototypes ran apart, each from `327a54d9`. Each has a report under
`PG/reports/` and a patch under `PG/patches/`. Read the three reports
whole before touching the tree.

- **B, `b_flat_log`.** The log copies each retained boundary into rows of
  bits types reserved when the run opens, and never holds a published
  snapshot. `log` also takes a read set. With the whole table logged it ran
  no full collection.
- **C, `c_leased`.** Publication rewrites a pooled snapshot that neither
  `latest` nor any handle's hazard slot names. A deviceless paced run with
  the log off allocates 0 B per frame. Its log still makes one owned copy
  per retained boundary, a cost B removes.
- **A, `a_gc_pacing`.** The pacer collects young in its wait and can hold
  collection off while a frame computes. `ENV["REDSTONE_GC_PACING"]`
  selects `off`, `schedule`, `gate` or `gate_only`, read once per run.

`wt_combined` already has B's patch applied, uncommitted. C and A do not
apply on top of it: `src/dataplane.jl`, `src/sim.jl`, `src/diagnostics.jl`,
`src/show.jl` and `test/test_log.jl` conflict.

## What to build

One tree that carries all three, so that the combination can be measured.

- **B's log under C's publication.** B's `log!` copies its row out of the
  snapshot `publish!` hands it. Under C that snapshot is the pooled record,
  rewritten in place and owned by the loop's task until the store of
  `latest`. Keep B's log whole, and drop from C everything that existed
  only so the log could hold a snapshot: the owned copies of `first` and of
  the retained middle, and whatever in `logged` leaned on them. `logged`
  is B's, building on call. Check what C's `copied` cache is still for once
  the log no longer sets it, and keep only that.
- **The terminal endpoint.** B's log keeps the last boundary in a slot of
  its own. C made `logged(sim)[end] === latest(sim)` hold through `copied`.
  Under B that identity is gone by design. State what `logged(sim)[end]`
  and `latest(sim)` are in the combined tree and make the tests agree.
- **A on top, off by default.** Apply A's change and make the default
  policy `off`, so that the tree without the variable measures B and C
  alone, and `REDSTONE_GC_PACING=schedule` or `gate` adds A. A's
  `PacerStatus` fields stay, and B's `StatusRow` stores the pacer's record
  whole, so check that the wider record still round-trips through the log.
- **The aim.** A paced run with the whole table logged under a finite
  `log_max`, devices quiet, allocates nothing per frame in the loop. Show
  it with `allocated_bytes` or the harness's `B_per_frame`, and say what is
  left if it is not zero.

Where two prototypes changed the same test, the combined contract decides
its form. Where the reports disagree on a contract, build the reading that
keeps the most of both and say which you chose.

## Verify

- The routed test files the three reports list, together, under the gate's
  flags.
- Then the full gate, once, on the final tree, in the background with a
  bounded wait. Here the full gate is allowed and wanted: it is the
  evidence that nothing is lost. Report its assertion count and every
  failure. A failure that follows from a contract the prototypes changed is
  listed with its reason; fix the test only where the new contract makes
  its old form wrong.
- `julia --project=examples -e 'using Pkg; Pkg.test()'`.
- C's race probe, `PG/probes_c/race.jl`, on the combined tree, in its sound
  mode.
- A smoke of the harness on the combined tree, `seconds=10`:
  `device=none log=on`, `device=gui log=small`, and
  `device=gui+churn log=small` under `REDSTONE_GC_PACING=gate`. The harness
  must run unchanged on this tree, `PG/harness/rt.sh`, since I use it to
  compare all five trees. A's extra fields are not needed there. If
  something forces a change to the harness, stop and report it.

Do not take lateness figures. I measure every tree serially once you are
done, on a quiet machine.

## Hand back

Write the tree's change with
`git -C PG/wt_combined diff > PG/patches/d_combined.patch`. Your final
message is the report, plain Markdown, at most 12 000 characters:

1. What merged cleanly and what you had to decide, each decision with its
   reason.
2. Bytes per frame and collections for the three smoke runs.
3. The tests: the routed files, the full gate's count and failures, the
   examples, the race probe.
4. What is still allocated per frame in a paced logged run, by whom.
5. Hazards, and what you did not check.
