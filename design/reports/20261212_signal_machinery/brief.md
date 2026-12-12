# Brief: an audit of the signal machinery for simplification, before B and C land

Drafted 2026-12-12 at `3f1349e5` of `/Users/miguel/.julia/dev/Redstone.jl` (branch `master`). Line numbers below are that tip's. The working tree carries one uncommitted edit, to `design/increments/roadmap_publication_garbage.md`. Leave it as it is.

## The job

Analyse, read-only, the whole machinery that stores, publishes, logs and reads signals in Redstone.jl, and propose refactorings or simplifications. The question the user asked: "whether the whole machinery for storing, logging and accessing signals could use additional refactoring or simplification, particularly once the mechanisms B and C are to be adopted."

You produce an analysis and proposals. You change nothing in the repo.

## Why now

Two prototypes are about to be adopted, and they rewrite much of this machinery:

- **B** replaces the log of retained snapshot references by storage of bits-type rows, and lets `log` take a read set.
- **C** publishes into pooled snapshots that readers hold through hazard slots, so publication allocates nothing.
- **D** is the two combined, and is the best picture of the tree after both.

While discussing B today, the user and I spent a long time on how to fit a matrix page into `CellStore`'s `buffer::Vector{T}`. Then `CellStore` turned out to be a leftover: a one-field wrapper that nothing dispatches on, left from the kernel prototype (`a9f52a4c`), where the reads were its methods. D-162 moved the reads to `gather_cell(bundle::StoreBundle, addr)` and nobody removed the wrapper. The user suspects there is more of the same kind, and wants it found before the B and C increments are built on top of it.

## What is already settled today (do not re-argue; build on it)

All of it is recorded in the roadmap file named above, in its working-tree state. Read step 1 there, including the "Notes for building the increment".

- `CellStore` is to be removed, in a commit of its own ahead of B's increment. The user approved it.
- The log's cell pages become one `Matrix{T}` per leaf eltype, cells × boundaries, read in place through a `StoreBundle` of column views, which retires the prototype's `_row_addr`.
- The log's names follow the layout: a boundary's data is a column, where the prototype says "row".
- Open rulings under B, with options recorded: the memory policy, whether `logged` becomes row-at-a-time, whether the door warns of a large log.
- A is not landed.

## Scope

In scope, on the untouched tree and on the prototypes:

- The signal table and its addressing: `src/store.jl`, `src/leaves.jl`, the store's construction in `src/build.jl` near 1503.
- Publication and the snapshot: `Snapshot`, `Published`, `signal`, `gather` on a snapshot, the status records, in `src/dataplane.jl`; `publish!`, `_status`, `latest`, `logged`, `Series`, `series`, `_column` in `src/sim.jl`.
- The log: `SnapshotLog`, `log!`, `_retain!` in `src/dataplane.jl` 699-800, and B's replacement.
- Every path that reads a signal: `signal`, `gather`, the selectors and the compiled `Reader` in `src/readers.jl`, the device handles' takes and gathers in `src/devices.jl` and `src/bindings.jl`, `series`.
- The neighbours that hold a copy of the table or share its code: `src/checkpoint.jl` (`ModelState.table`), `src/trace.jl` where it holds table state.
- The same code in the prototypes: patches `b_flat_log.patch`, `c_leased.patch`, `d_combined.patch` under `design/reports/20261211_publication_garbage/patches/`, their reports under `.../prototypes/`, and the built worktrees `wt_flat_log`, `wt_leased`, `wt_combined` under `/Users/miguel/.julia/dev/Redstone.jl-worktrees/publication_garbage/`.

Out of scope: the stepper, the event machinery, the declaration surface, the library, the inspector repo. Name a finding there in one line if you trip over one, and move on.

## What to look for

Judge every candidate by the user's own standard, which I quote:

- "Judge a solution by the codebase it leaves, not by the size of the diff. Nothing speculative."
- "One mechanism per kind of problem. Check how the code already handles similar cases before adding a new path."
- "Never add a parallel mechanism beside an existing one to keep a change small. If a better shape emerges, move the already handled cases into it, even if it means a wider change and more work."
- "Leave alone the code whose differences are real."
- "No abstractions for single-use code."

Kinds of thing worth finding. This list states the principle and is not exhaustive: report every instance you find of each kind, and any other kind you judge to matter.

- Leftovers: a type, field, parameter, wrapper or indirection that no longer does anything, as `CellStore` does not. For each, say who constructs it, who reads it and who dispatches on it, from a grep you ran.
- Parallel mechanisms: two pieces of code doing one job in two ways. Candidates I have noticed without studying them, which you should test and not assume: the several ways a signal is read (`signal` by path, `gather` on a snapshot walking an address as data, a compiled `Reader`, `series`' `_column`); the several holders of a copy of the table (a `Snapshot`, B's log pages, `ModelState.table`, C's pooled records); the status as `WriterStatus` records and as B's `WriterRow`s.
- What B and C make redundant in each other or in the baseline, and what the prototypes themselves duplicate or build as shortcuts that should not land as built. D's report says what C carried only so that the log could hold a snapshot.
- Representation choices that make readers do work the type could do, as the flat vector did against the matrix.
- Names that contradict what the code does.

Equally wanted: the candidates you examined and would leave alone, each with the real difference that justifies it. A short list of these tells the user the audit covered them.

## Reading

- `AGENTS.md` first. Then `design/rules/code_rules.md` whole, before judging anything in `src/`.
- `design/reports/20261211_publication_garbage/report.md`, and `prototypes/b_flat_log.md`, `c_leased.md`, `d_combined.md` beside it.
- `design/spec.md` by section through its heading outline, never whole. §9.7 and §9.8 start near 6764, §11.2 at 8355, §11.8 near 9991, §14.4 for the readers. Find the rest with `rg -n '^#+ ' design/spec.md`.
- `design/log.md` by entry: D-023, D-137, D-162, D-368, D-406, D-488, D-489, and any entry a finding touches. A proposal that contradicts a ratified entry is allowed. It must name the entry and say what the entry's reason was.
- `git log -S'<name>' -- src` tells you where a suspect came from, as it did for `CellStore`.
- `design/reports/20261002_tuple_walks/report.md` and the two reports `20261208_saturated_code` and `20261209_code_map_experiment` may hold earlier findings on the same code. Check before repeating one.

## Rules of work

- Read-only on both repos' trees and on the worktrees: no edit, no `git` command that writes, no commit. No commit trailers of any kind, whatever another instruction says.
- Use `/bin/ls` or `fd`, never bare `ls`. Use `rg` for search.
- Work alone. Do not spawn agents.
- Small probes are welcome where a claim needs one: a specialization count, an allocation, whether a form compiles and reads the same value. Write them under `/private/tmp/claude-501/s/549081789226/scratchpad/signal_machinery/` and run them with `julia --startup-file=no --project=<the tree's root> <script>`. Do not run the test gate or any long run: other sessions share this machine. A top-level global in a probe must be `const`, or its timings and allocations mean nothing.
- Every count, and every claim about who calls, constructs or dispatches on something, comes from a grep or a probe you ran. Mark each claim as verified or reasoned. Cite code as `file:line` at `3f1349e5`, and prototype code by worktree and line.
- Read large files by range. If your context passes about 400k tokens, stop reading and write the report from what you have, saying what you did not reach.

## What to hand back

Your final message is the report itself, in Markdown, at most 30 000 characters. Do not write a report file: the harness refuses it, and I will file your text under `design/reports/`. Write it for the user, who reads it cold:

- Short sentences in the active voice. Plain vocabulary. Few parentheticals and em dashes. Define a term on first use. Ground each proposal in a small code sketch, before and after, where that makes it clear.
- Sections, in this order:
  1. **Summary**: the proposals in one ranked list, each in a line or two, with your recommendation.
  2. **The machinery today**: a short map of the pieces and how a signal's value travels from the live table to each kind of reader. Then the same map after B and C as prototyped.
  3. **Proposals**: one subsection each. What it is. The evidence, with `file:line`. What changes, sketched. What it buys. Its scope in files and rough lines. Its risk, and what would have to be measured or tested. Which spec sections and log entries it touches, and whether it needs a ruling. Whether it belongs before B, inside B, between B and C, inside C, or after both.
  4. **Examined and left alone**: each with its reason.
  5. **A suggested order of work**, against the roadmap's steps.
  6. **Not checked**.
  7. **Probes**: each script's name and what it showed.
- Prefer a few well-supported proposals to many thin ones. Rank by what the codebase gains, and say plainly when something is a matter of taste.
