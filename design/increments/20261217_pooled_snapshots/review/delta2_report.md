# Delta check of 4a26bd04

**Verdict.** The commit is sound. I found nothing to fix beyond one optional nit in a comment.

- **Routed data-plane row** at 4a26bd04: 1952/1952 (`review/delta2_routed.log`).
- **Battery:** linkify is a no-op, and check_refs, check_rows, check_glossary --strict and check_bold pass.
- **`audit_fragments.jl` against 1540d980:** two changes, both intended. D-540 gains a citation of §11.1, and the code block in D-539 changed with N2's corrected comment.
- I did not re-run the full gate.

**1. The resize: as ruled.**
- `_status!` (`src/sim.jl:2491`) no longer resizes the vector of records.
- The §12.3 wait test still pins the same order. The `latest` store comes before the count, the handle never gets a stale snapshot, and the next wait parks. It now detaches its device before the door, so the pool is sized for the empty roster its hand publication passes.
- No comment or docstring became false.
  - `_fill_pool!`'s "replaced, never resized" is about the door.
  - `capture_snapshot!` still resizes, but that is the handle's own vector.
- Mutant `fill_keeps_shape` on the routed row: 2 failed and 5 errored.
  - It fails `test_dataplane.jl:416` and `:421`, which check the length of the vector of records.
  - The 5 errors are in `test_roster` and `test_trace` (`:146` among them), plus `test_dataplane.jl:294` and `:445`. They include BoundsErrors such as "attempt to access 2×65538 Matrix{WriterRow} at index [3, 1]".
  - So a sizing fault at the door now fails loudly. This confirms the fixer's figures.
- Optional nit: `_status!` writes at `end-1` and `end` on the length the door set, with no pointer to `_fill_pool!`. A one-line trap comment would help an editor.

**2. N1: as ruled.**
- Every sentence of §11.1's rewritten rule (`spec.md:8374-8384`) is true at 4a26bd04.
  - The staging cells are single-word `@atomic` fields: the drain swaps, the stage compares and swaps.
  - Publication's store of `latest` is one atomic store. The order is no longer named, which is right, since it is now sequentially consistent.
  - The take follows the hazard-slot protocol of §11.2.
- The bold headline still reads "every handoff". That holds now that the text names publication's store as the handoff and the take as the protocol.
- The prose rules are kept: two parentheticals, in different sentences, and no colon joining clauses.
- D-022's annotation has the log's form: "Annotation (date): amended by D-540.", after the Rationale line, as D-539's annotation is.

**3. The two changes beyond the ruling: both right by `log_rules.md`.**
- D-540 now amends D-022 as well as D-023. D-022 and D-023 each carry an annotation by D-540 (`log.md:1054`, `:1096`).
- The Spec field lists the sections where the mechanism lives, sorted. §11.1 now cites D-540, so adding it is correct.
- Nothing in the log or the spec is out of step with these two changes.

**4. N2 and N3.**
- N2: D-539's example now reads "a heartbeat and a take".
- N3: `parked_on` is gone. The lock test calls `parked_in(second, inspection.cond_wait)`, with the comment about the internal field moved beside it.
- `sim_take_unlocked` is red at `test_dataplane.jl:497` (`settled && !istaskdone(second)`) and at `:502`, the boundary read that follows from it.

**5.** See the figures above.

## State

- `wt_review` is detached at 4a26bd04 and clean.
- `mut_tree` is restored to the tip's `src`.
- No Julia process of mine is running.
- My files carry the `delta2_` prefix, and the notes are in `review/notes_reviewer.md`.
