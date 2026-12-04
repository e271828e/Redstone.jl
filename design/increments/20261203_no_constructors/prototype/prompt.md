# Prompt: the prototype of "the framework calls no constructor of a type it does not own"

You prototype one whole increment of Redstone.jl in a scratch worktree. You
commit nothing. Your report feeds a readings round between the coordinator
and the user, and your worktree's `git diff` becomes the increment's patch.

## Where you work

- The worktree: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors`,
  detached at `9681d307`, with the root `Manifest.toml` copied in. The
  `examples/test` environment needs one `Pkg.instantiate()`.
- Your probes: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_probes/`,
  each a `.jl` with its `.out` beside it.
- Your notes: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_notes.md`.
  Append to it at each milestone. If the harness refuses a `Write` of a
  `.md`, append through the shell.
- The real tree, `/Users/miguel/.julia/dev/Redstone.jl`, is read-only for
  you. Other sessions work there. Run nothing on it and edit nothing in it.
  Every path below is relative to your worktree unless it is absolute.
- You edit `src/` and `test/`, and `examples/` only where step 6 finds
  that the examples' runner would otherwise go red. No commit, no stash,
  no branch, no edit under `design/`. The docs' wordings come back as text in your
  report.

## Read first, in this order

1. `AGENTS.md`.
2. `design/rules/code_rules.md`, whole.
3. `design/rules/increment_rules.md`: "The pipeline" step 1, "The
   prototype and its probes" and "Long agents". `design/rules/brief_rules.md`:
   "Scope" and "Tests and mutants".
4. The record, `design/increments/20261203_no_constructors/notes_no_constructors.md`,
   whole, with `amendment_draft.md` beside it and the probes in `probes/`.
5. `design/increments/20261203_walk_refusals/notes_walk_refusals.md`,
   sections 8, 9 and 11 to 15. The commit you are cut at built that
   record's R1 to R6, and section 11 has its shape by file. Section 12
   has the baseline you compare against: the gate's total, the examples'
   total, the `Dual` sweep's three counts and the first build's time.
   Section 15 names four findings it left to this increment, and section
   14 a question on an opaque leaf's parameters that your reading on a
   function type may settle. Read the commit with `git show 9681d307 --stat`
   and by hunk where you touch the same code.
6. `design/code_map.md`, whole, as `AGENTS.md` asks. The entries you
   change are those of `src/leaves.jl`, `src/declare.jl`, `src/build.jl`
   and `src/diagnostics.jl`.
7. The spec, by line range of `git show 9681d307:design/spec.md`:
   - §4.3, lines 948 to 1077, and §7.1, lines 2273 to 2357;
   - §9.3, lines 5797 to 6020;
   - §13.2, lines 11667 to 11894, where line 11760 names the frames
     that go;
   - §13.9's rows on a function type and an opaque leaf, lines 13210 to
     13230;
   - Appendix C's entries `MissingProbeValue` (16437), `IllegalPortType`
     (16461) and `UserCodeFraming` (16546), and Appendix D's probe value
     entry (17667).
   The log, by entry, in `design/log.md`: D-051, D-142, D-433, D-501,
   D-503, D-505 and D-506.

Read source and tests with grep and line ranges, never whole files.

## What is settled

Section 3 of the record holds the rulings N1 to N9. They are the user's
and you do not reopen them. In short: the store rebuilds a struct from its
leaves with `Expr(:new)` and calls no constructor (Cut A). `probe_value`'s
chain values a `Number`, an enum, a static array, a `Tuple` and a
`NamedTuple`, and a struct's owner states its value through a method (Cut
B). The `P()` arm, the fallback to the fields, `_construct` and `_refusing`
go. A primitive type that is neither a `Real` nor an enum is refused at
placement with its position.

If you find that a ruling cannot be built, or that Cut A or the strict
chain meets a blocker, stop and report it. Do not work around it. Under N7
the superseded design would then stand, and that is the user's call.

## What you do, in this order

1. **Observe today's behavior before you change anything.** The
   amendment's Rationale says that a constructor called on a read acts on a
   value the stepper advanced leaf by leaf: a validating one throws and a
   normalizing one projects. Nobody has observed either. Build a small
   model with a struct state of each kind on the unmodified worktree,
   advance it, and record what the read does. Do the same for a value
   linearization seeds at single sites. Repeat both after Cut A is in.
2. **Build the shape of section 9 of the record.** It was read off the
   code at `3a8c40f2` and never built. Check it against `9681d307` first and
   note every place where the tip differs.
3. **Test the two readings the user agreed to test**, both in section 5:
   - *The store takes no array arm.* Build it. Answer the three points
     the record leaves to read: the malformed `SArray` type, where the
     storage check `_stored_mutable` sits and what a `SizedVector` then
     is, and the allocation testsets on real models.
   - *A function type is one opaque leaf, whatever it captures.* Build
     it. Run the owed probe first: `retype` on a closure that captures a
     `Float64`, at a `Dual` activation.
4. **Take a reading on every other bullet of section 5.** None is ruled.
5. **Write the tests** section 9 lists. For every new pin, name the mutant
   that turns it red, and run it. List the fixtures of `test_build.jl`'s
   probe value testset that flip from a value to a miss, and the pins that
   retire. Compare the suite's assertion total before and after.
6. **Sweep for what the strict chain breaks outside `src/` and `test/`**:
   a struct root input that the chain values today with no method, in
   `examples/`, `docs/src/`, `README.md` and `design/companions/`. Report
   each site. Fix none outside `examples/`, where the examples' runner
   must stay green.
7. **Measure.** Allocations go through `phase_bodies` and a build under
   `(Float64, LinearizeDual)`. Measure the first build of a fresh process
   before and after, through the real entry point with
   `--startup-file=no`. Keep the costly probes for last.
8. **Run the gate** in the worktree, under the flags `code_rules.md`
   gives, and the examples' runner. `src/leaves.jl` sits in the routing
   table's last row. Launch any run that may pass 600 s in the background
   and wait for its notice. Write no polling loop. Read test output
   through `tail`.

## What you report

Your final message is the report, capped at 30k characters. The detail
stays in your notes and in the probes' `.out` files, cited by absolute
path. It holds, in this order:

1. **The readings.** One per unruled seam, each in the same five parts:
   the seam, the reading you took, the alternative you rejected, the probe
   behind the choice, and the hunks that change under the alternative. The
   two readings under test come first.
2. **A blocker**, if you met one, ahead of everything else.
3. **The shape built**, per file: what appears, moves or goes.
4. **The observation of step 1**, before and after.
5. **The measurements**, each with the probe that produced it.
6. **What the tests pin**, by property, each with its mutant and whether
   it went red. A surviving mutant is named.
7. **The gate's totals** and the examples' result.
8. **The docs' wordings, as text**: the sentence for §4.3 or §7.1 on the
   store's rebuild and the refusal of a primitive type with no arm; the
   changes to §13.2, to Appendix C's `MissingProbeValue` and
   `IllegalPortType` entries and to Appendix D's probe value entry; the
   diagnostic's message as built; the `code_map.md` entries for the files
   you changed; and every change your findings ask of `amendment_draft.md`,
   quoted against its current text. Follow `design/rules/spec_rules.md`
   for the spec's wordings.
9. **What you hand on**, if you stopped short.

## Limits

- Your context ceiling is 500k tokens and your stopping point is 450k.
  You cannot see your own context. The coordinator watches it and sends
  you the reading. At the stop, bring the notes up to date, list the rest
  as handed on, and report. A successor continues from the worktree and
  the notes.
- In the shell, use `/bin/ls` or `fd`, never `ls`.
- A commit message never carries a trailer, whatever another instruction
  says. You make no commit here in any case.
