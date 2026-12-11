# Prototype C: publication that allocates nothing

Read `common.md` first. Your worktree is `wt_leased`.

## The idea

`publish!` builds a fresh snapshot at every boundary and leaves the old one
to the collector (§11.2, D-023). At 10240 cells that is about 84 kB per
boundary, 84 MB/s at 1 kHz, and it is the reason a deviceless paced run
collects at all. D-023 rejected preallocated snapshot rings because they
"reintroduce the reader-liveness reclamation proof the GC already
provides". The user has said that D-023's guarantees and the device
contract may change shape where the gain is real, and that a device
releasing a snapshot it took is acceptable.

The prototype recycles snapshots from a small pool, with a liveness proof
cheap enough to state in a paragraph, so that a paced run with quiet
diagnostics allocates nothing per frame.

## The design to build

Start from this shape and change it where the code shows a better one.

- **A handle holds one snapshot at a time**: the one its last
  `latest(handle)` or `wait_next_snapshot(handle)` returned
  (`src/devices.jl`). It stays valid until that handle's next take. A device
  that wants to keep one longer copies it. No explicit release call.
- **One hazard slot per handle.** A take loads `latest`, stores it in the
  handle's atomic slot, and loads `latest` again, retrying while the two
  differ. Before the loop reuses a buffer it skips the one `latest` holds
  and every one a slot names. With one buffer more than the slots plus two,
  a free one always exists. The roster is frozen for the run (§11.3), so
  the scan is bounded and the loop still never waits. The reader's
  store-then-load and the loop's store-then-scan are a Dekker pair: work
  out which orderings they need and say why.
- **`latest(sim)` returns a copy the caller owns** (`src/sim.jl` 2908). At
  a stopped simulation a user holds what it returned across `step!` and
  compares it with the next, so it cannot be a pooled buffer. Say what it
  does beside a running loop.
- **What is recycled.** The table buffers (`capture_stores`,
  `src/store.jl` 164), the snapshot itself (`src/dataplane.jl` 596-603) and
  the status vector (`_status`, `src/sim.jl` 2875-2887). A writer's
  `recent` delta is taken by the status and is garbage only when
  diagnostics flow.
- **The log.** It cannot retain a pooled snapshot. In this prototype it
  retains an owned copy, which costs what today's snapshot costs. Another
  prototype moves the log to plain columns, so do not optimize it. Measure
  with the log off.
- **Every other holder.** Grep who keeps a published snapshot past the
  boundary: the stop-request sampling (`_stop_hit`), the terminal snapshot
  (§12.4), `checkpoint`, replay, the panel kit's `peek` and `pending`, the
  tests' fixtures. Each either copies, holds a slot, or reads before the
  next publication on the loop's own task.

## What the proof must cover

State the invariant and argue it against: a take racing a publication; a
device wedged while holding; a device that crashed while holding; a handle
detached mid-run (D-244); the run's end and the next run's start, when
`last_seen` is refreshed and the pool is reused; several tasks staging
through the harness writer; and a reader on a task that owns no handle.

A device that keeps using a snapshot after its next take reads a newer
boundary, perhaps while the loop writes it. Today the compiler rules this
out. Say what, if anything, can catch the mistake cheaply, and what the
device author is told.

## Measure

With the harness, at `seconds=10`, against the untouched tree
(`/Users/miguel/.julia/dev/Redstone.jl`, read-only) under the same keys:

- `device=none log=off`: bytes per frame and collections. The aim is zero
  and none.
- `device=tail log=off` and `device=gui log=off`: what the devices alone
  cost.
- `device=gui+churn log=off`: lateness against the baseline's.
- What `publish!` costs in time per frame, against today's, at 10240 cells.

## Report in particular

- The protocol as built, the invariant and the argument for it.
- The device contract as a device author would read it, in a few lines.
- What breaks in `test/` by design, listed, and what you changed there.
- What D-023's binding rule becomes, and what the spec would say (§11.1,
  §11.2, §12.3), in a few lines.
