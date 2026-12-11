# Prototype A: the pacer owns collection

Read `common.md` first. Your worktree is `wt_gc_pacing`.

## The idea

In a paced run the frame has slack: the pacer waits for the deadline after
the frame's work is done. A collection that runs inside that wait and ends
before the deadline costs nothing. A collection that starts while the frame
computes delays it. §9.8 names a scheduled `GC.gc(false)` at frame
boundaries and nothing in `src/` builds it. The prototype builds it, and
tests a stronger form in which nothing can start a collection while a frame
computes.

## Establish first, by probe

1. What `GC.enable(false)` does on Julia 1.13.5. Is the switch process-wide
   or per thread? Is it counted? What is left behind when a task disables
   on one thread, migrates, and enables on another? The loop runs on the
   task that called `run!`, which may or may not be sticky. Find every
   point between the wait's end and the frame's last publication where the
   loop's task can yield or migrate (`publish!` takes `control.wake`). The
   C source is not in the install: read `jl_gc_enable` at the `v1.13.5` tag
   on GitHub if you can reach it, and confirm by experiment either way.
2. What a young collection costs here. Time `GC.gc(false)` on the harness
   model as a function of the bytes allocated since the last collection and
   of the live heap: collect every frame, every 10 frames, every 100. Does
   the automatic trigger still fire between scheduled collections? Does a
   scheduled young collection ever run a full sweep?
3. What turns a collection full when the log is on, and whether scheduling
   changes it. Another prototype removes the log's objects from the heap, so
   this is for the record, not for you to fix.

4. Where the loop's compute can be stopped. The harness's load polls the
   safepoint in its spin, and `safepoint=off` drops the poll. Find out
   which is closer to a real model: does a compiled phase body with no
   allocation reach a safepoint at function entry, at a loop's back edge,
   or nowhere? Probe with a collection requested from another thread while
   a non-allocating body runs.

## Build

Two variants, switchable for measurement only (an environment variable or a
constant is fine in a prototype):

- **Schedule.** In `wait_deadline!` (`src/control.jl` 162-193), before the
  coarse sleep: collect when enough has been allocated since the last
  collection and the time to the deadline exceeds the recent pauses with a
  margin. The estimate comes from the pauses the pacer itself measured.
- **Gate and schedule.** The same, and collection is disabled from the end
  of the wait to the frame's last publication, so a device's allocation
  cannot start one mid-frame. Every exit path of the loop restores the
  switch: the frame's `try`, the interrupt arm, a stop, a failed frame, the
  run's tail (`_advance!`, `src/sim.jl` from 2118). A run that ends with
  collection disabled is the worst outcome this prototype can have, so test
  each exit.

Both need a ceiling: when a run has no slack, the heap must not grow
without bound. Decide what bounds it and what the run reports when the
bound forces a collection inside a frame.

`PacerStatus` (`src/dataplane.jl` 287) reports what happened: scheduled
collections, their total and longest pause, and forced ones. `step!` and
unpaced runs collect as they do today. Pacing is outside the semantics
(§10.7, D-021), so a paced and an unpaced run stay bit-identical.

Look for defaults that need no knob. If a knob proves unavoidable, say
which and why.

## Measure

With the harness, at `seconds=10`, against the untouched tree
(`/Users/miguel/.julia/dev/Redstone.jl`, read-only) under the same keys:

- `device=gui+churn log=off`, at `busy=0.5` and `busy=0.8`, `hz=1000` and
  `hz=250`. The churn device is what triggers collections at phases
  unrelated to the frame. Try `churn_mb=20` and `churn_mb=100`.
- `device=none log=off`, to show the scheduled collection alone.
- `device=gui log=small`, to show what the log's full collections do to
  each variant.

## Report in particular

- The answer to each probe above, with the evidence.
- Which variant you recommend and what the other costs.
- Other runs in the same process. A paced run may share a process with
  unpaced runs on other threads, with a REPL, with another paced run. Say
  what each variant does to them.
- What the spec would have to say (§9.8, §10.7, §12.2), in a few lines.
