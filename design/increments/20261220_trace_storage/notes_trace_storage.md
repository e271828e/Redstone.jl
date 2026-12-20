# The trace's storage: the increment's notes

The trace's step of `../roadmap_publication_garbage.md`, whose section "The
trace's kept records" holds the rulings. The prototype is meant to be the
implementation, so this file becomes the increment's record and there is no
brief. It takes what the roadmap does not carry.

## State, 2026-12-20

Stage reached: the rulings are made and the docs have landed. No prototype
is launched, and no scratch exists.

| what | commit |
|---|---|
| the storage ruled, and what was open before a prototype | `3644c44f` |
| the record's layout | `b910a963` |
| the pages | `f8415946` |
| the types by position, `RunTrace`, replay's re-record, a page refused mid-run | `78b7bcb5` |
| the trace ahead of staging in the work order | `c5826385` |
| scope, process, accepting figures, and the unbounded log's index list | `e4d6979a` |
| the comment on `_claim_slot!` | `b0cba041` |
| D-543 and its spec passages | `5ee05944` |

- None of these is pushed. `origin/master` stands at `ea8f576c`.
- The gate has not run on the tip. The routed subset for `src/dataplane.jl`
  passed at `b0cba041`, 1952 assertions in seven files. Every later commit
  touches `design/` alone.
- The inspector's source and tests name neither `Trace`, `TraceBatch`,
  `trace(` nor `replay!`, by a grep on 2026-12-20. No pin bump is expected,
  and the prototyper confirms it.

## Where each ruling lives

- **The roadmap's section** holds every ruling with its rejected
  alternatives: the storage, `Trace` as an eager value, the record's layout,
  the pages, the types by position, `RunTrace` and the immutable `Trace`,
  replay's re-record, a page refused mid-run, and the scope, the process and
  the accepting figures.
- **D-543** holds the design content, with its passages in §9.8, §11.5,
  §12.6, §12.7, the glossary and Appendices B and C. D-176, D-391, D-524,
  D-530 and D-531 are annotated.
- **The roadmap alone** holds what the spec does not fix: the record's
  layout, a page's size, the exact fit test, `RunTrace`'s fields,
  `ReplayRecord`'s shape, the one function that records and applies, and the
  tests, the probes and the figures owed.
- **`../../pending.md`** holds the stage reached, on the bullet "The trace's
  kept records".

No ruling is recorded here alone.

## For the coordinator who launches the prototype

The pipeline is `../../rules/increment_rules.md`'s. The points below are what
this arc adds to it.

- **The worktree.** A fresh `git worktree` under
  `../Redstone.jl-worktrees/trace_storage/`, from the tip, with the root
  `Manifest.toml` copied in. Its probes and the prototyper's notes sit beside
  it there.
- **What the prototyper reads first.** `../../rules/code_rules.md` whole,
  `../../rules/docstring_rules.md` for the docstrings of `Trace`, `trace` and
  the doors, the roadmap's section, D-543, and §9.8 and §11.5 through the
  spec's outline.
- **What is ruled and what is a seam.** Every point of the roadmap's section
  is ruled. The seams the prototyper reads and reports are few:
  - the name of the function that records and applies, and of the one that
    gives a face's types;
  - whether `LOG_MAPPED` and its helpers keep names that say "log" once they
    count a trace's pages;
  - how `Run`'s docstring and the doors' word the new refusal;
  - anything in D-543 or the spec that its build contradicts.
- **The page's size is provisional.** It stands at 1 MiB unless the mapping
  measures badly. If the worst frame at a page's end passes the 200 µs
  tolerance, the prototyper reports the figure and builds no spare page. A
  spare page mapped ahead is a design change, and it waits for the user.
- **The tests owed.** A round trip over a padded struct, an enum, a `Bool`
  and an `SVector` in one writer, with a record that fills a page exactly and
  one that misses the fit by a byte. A drain that records allocates 0 B, for
  a dense writer, for a writer of 300 faces with one touched, and for a
  replayed record. The line of `test_trace.jl` that pins each feed entry's
  `record` goes. Each pin names the mutant that turns it red.
- **The probe owed.** A page refused mid-run, on a mutated tree that refuses
  the second page, as `../20261214_run_log/probes/page_refused.jl` did for the
  log. It reads the lifecycle, the cursor, `trace(sim)` and the table. No
  hook enters `src/` for it.
- **The figures.** The roadmap lists the three that pass or fail and those
  reported. The paced rows use `rt2.jl` of
  `../../reports/20261219_lateness_quiet/harness/`, which takes the door's
  keywords as options. They run last, alone on the machine, under the user's
  rules for a timing run.
- **After the readings round.** The cure's figures join D-543's Rationale.
  Two sentences of §11.5 hold estimates to replace with what is measured:
  "about a quarter of a gigabyte per hour", and "several times the bytes the
  run holds" for a decode. §11.5 also still says the format costs "about 2×"
  on a dense writer, where the layout gives about 1.5 times.
- **Nothing is pushed** before the user has verified the arc's diff.

## Open

- The unbounded log's index list, under the roadmap's "Open after both". Its
  probe is `probes/order_inf.jl`, with its output beside it. It is no part of
  this increment.
- Staging's garbage, the step after this one.
- A `Trace` that decodes on access and a packed replay feed, deferred to "Log
  and trace persistence" in `../../pending.md`. That bullet gains its
  question when this increment lands: what a loaded trace is in memory, and
  whether replay reads it packed.

## Scratch

None yet. `../Redstone.jl-worktrees/pooled_snapshots/` holds two worktrees of
step 2, which is pushed. They are another unit's and were left as found.
