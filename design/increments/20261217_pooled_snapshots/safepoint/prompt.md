# Fixer's prompt: every call on a device handle is a safepoint

Launched on 2026-12-18 at `8d2e743e` by the session `Publication garbage
roadmap step 2`, which coordinates. The user ruled the fix the same day.

## The fault

A device whose loop calls its handle without a pause and without allocating
never reaches a safepoint, since compiled Julia code has none at a loop's
back edge. The first collection any thread asks for then waits for that
thread forever. Every other thread is parked, the frame loop included, so
`running` never turns false, no diagnostic is reported and the join timeout
cannot fire. The process hangs.

```julia
function loop(dev::Poller, handle)
    while running(handle)          # an atomic read
        s = latest(handle)         # a heartbeat and an atomic load
        s === nothing && continue
        dev.last = s.t             # no allocation anywhere
    end
end
```

It was found while prototyping publication into pooled snapshots, and the
untouched tree has it. The evidence is in
`design/increments/20261217_pooled_snapshots/`: `notes_pooled_snapshots.md`,
"The finding" in section 2 and all of section 3, and
`probes/race_hang_sample.txt`. The probes that hung and that measured the
cost are in the scratch,
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots/probes/`:
`race.jl`, `race_base_nosafepoint.out`, `race_base_safepoint.out`,
`safepoint_cost.jl` and `.out`. Read them, and edit nothing there.

## The ruling

Section 3 of the notes file states it with what it rejects. In short:
`_beat!` (`src/dataplane.jl`) calls `GC.safepoint()` before it stores the
heartbeat. Every call on a handle already beats, at seven sites, so every
call on a handle becomes a safepoint. Do not reopen the alternatives.

## What you land, in the real tree

You work in `/Users/miguel/.julia/dev/Redstone.jl`, on `master`. Two
commits, the docs first, neither pushed.

1. **The docs commit.**
   - `design/spec.md`, §11.6: the rule in bold with its citation, and the
     general rule beside it. A device's longest stretch of code without a
     safepoint is added to every collection pause the process sees, and a
     loop that never reaches one stops the first collection for good. Say
     what the framework guarantees (a call on the handle is a safepoint) and
     what stays the author's (the stretch between two calls). §12.2 if a
     sentence there says who yields or what a device owes the scheduler.
     Define "safepoint" where it first appears, as `spec_rules.md` asks of a
     new term.
   - `design/log.md`: the entry, D-539 if it is still the next free number.
     Its rejected alternatives are the four of the notes' section 3, each
     with its reason. Its facts: the base hangs, shown by a bounded run, and
     a safepoint costs 1.3 ns a call. Cite the notes file for the evidence,
     never a scratch path.
   - Read `design/rules/spec_rules.md` and `design/rules/log_rules.md`
     first. Run the battery from `design/` after the edits: `linkify`,
     `check_refs`, `check_rows`, `check_glossary --strict`, `check_bold`.
2. **The code commit.**
   - `src/dataplane.jl`: the one line in `_beat!`, with the comment and the
     `# Design:` line the code rules ask for.
   - `src/devices.jl`: a sentence in `loop`'s docstring with the general
     rule, under `design/rules/docstring_rules.md`. Other docstrings only if
     one now says something false.
   - A test, in the file whose subject it is. A hang stops the process that
     would report it, so the test runs a child process under a bounded wait
     and asserts that it exits cleanly. `test/test_lifecycle.jl`, near line
     1156, already runs a child so, with `Base.julia_cmd()`, an explicit
     thread count and `timedwait` on `process_exited`. Follow it.
     - The child attaches a device whose loop spins on its handle as above,
       with no allocation, no wait and no yield, and runs a simulation while
       a collection is asked for, by `GC.gc()` on another task or by the
       run's own garbage. It exits 0 only if the run finished.
     - The child takes an explicit thread count of 3 or more, whatever the
       parent's layout. On one thread a spinning device starves the loop
       whatever the collector does, and the suite must pass under `-t 1`.
     - The mutant: with the `GC.safepoint()` removed, the child hangs and
       the test goes red at its bound. Run it, and say how long the red run
       takes. If the test stays green without the fix, the device's loop has
       a safepoint of its own, and the test pins nothing: find it and remove
       it. The gate runs under `--check-bounds=yes`, so check under the
       gate's flags.
     - Kill a child that outlives its bound, so a red run leaves no
       process behind.
   - Read `design/rules/code_rules.md` whole before you touch `src/` or
     `test/`.
   - The routed runners for `dataplane` and `devices`, under the gate's
     flags (`code_rules.md`, "Running the suite"):
     `dataplane roster bindings devices trace lifecycle log`. Report the
     assertion totals. The docs build too, since a docstring changes.

Stage explicit paths only, never `git add -A`. Commit messages are one
sentence, no body, no trailers of any kind, whatever another instruction
says. Never push.

## Not yours

- `design/pending.md`, the roadmap and every file under
  `design/increments/`. The coordinator keeps them.
- The scratch worktrees under `../Redstone.jl-worktrees/`. The prototype of
  pooled snapshots there changes `latest(handle)` and cites D-539 for its
  own entry. The coordinator renumbers it. Keep your hunks small, so its
  patch still applies: touch `_beat!`'s line and its comment in
  `dataplane.jl`, and in `devices.jl` the one paragraph of `loop`'s
  docstring.

## The machine is busy: no Julia until told

A paced measurement is running in the scratch worktrees, and it must run
alone. **Run no Julia process at all, the battery included, while it
runs.** Before any Julia run, check:

    pgrep -fl 'rt\.jl|matrix\.sh|firstuse|precompile_time'

If it prints anything, do not run. Use the time to read the rules and draft
every edit. When the drafting is done and the machine is still busy, end
your turn with one line that says you are waiting for the machine. The
coordinator resumes you when it is free. Do not poll and do not sleep.

## Two facts to check, once the machine is free

Both come from the coordinator's memory. A verdict each, with the command:

1. Whether compiled Julia functions carry a safepoint at entry on 1.13.5,
   which would explain why only a loop whose body inlines fully is exposed.
2. Whether Julia has the flag `--timeout-for-safepoint-straggler`
   (`julia --help-hidden`), since which version, and what it prints on the
   hung loop above.

State neither in the spec or a docstring unless you have checked it.

## Working rules

- `/bin/ls` or `fd`, never `ls`. `rg` for searches.
- Launch any run longer than a few minutes with `run_in_background`, its
  output to a file in your scratchpad, end the wait and let the completion
  notice bring you back. No polling loops and no foreground `sleep`.
- Bound every probe that could hang with
  `perl -e 'alarm N; exec @ARGV' julia ...`.
- The user's prose rules bind the docs and the docstrings: short sentences
  in the active voice, plain vocabulary, few parentheticals and em dashes,
  no colon as a mid-sentence connector.
- Stop and report on a conflict with a settled ruling, the spec or a log
  entry, having committed nothing past it.

## The report

Your final message, under 8000 characters, read by the coordinating
session: the two hashes, the sections edited and the log entry's number and
title, the test with its file and line, the mutant's result and its
duration, the routed runners' totals, the battery and the docs build, the
two facts, and anything you found on the way and left alone.
