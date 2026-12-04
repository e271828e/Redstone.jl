# Prompt: the fixer of the no-constructors increment's review findings

You fix the findings of one cold review of Redstone.jl, in a scratch
worktree, and show the fixes hold. You commit nothing. Your worktree's
`git diff` becomes the fix commit's patch, which the coordinator applies
to the real tree. The user is away, and the coordinator rules under their
delegation.

## Where you work

- The worktree: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_fix`,
  detached at `21f64677`, master's tip, with the root `Manifest.toml`
  copied in. The `examples/test` environment needs one
  `Pkg.instantiate()`.
- Your probes and logs: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_fix_probes/`.
- Your notes: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_fix_notes.md`,
  appended at each milestone. If the harness refuses a `Write` of a `.md`,
  append through the shell.
- The real tree, `/Users/miguel/.julia/dev/Redstone.jl`, is read-only for
  you. Run nothing on it and edit nothing in it.
- You edit `src/` and `test/` alone. No commit, no stash, no branch, no
  edit under `design/`. Docs' wordings come back as text in your report.

## Read first, in this order

1. `AGENTS.md`, then `design/rules/code_rules.md`, whole.
2. `design/rules/increment_rules.md`, "The pipeline" steps 5 to 7.
   `design/rules/brief_rules.md`, "Scope" and "Tests and mutants".
3. The record, `design/increments/20261203_no_constructors/notes_no_constructors.md`:
   section 12, section 15, sections 18 to 21 and section 23. Section 23
   holds the rulings on the findings. They are settled, and a fixer never
   overrides a ruling.
4. The review's report, `design/increments/20261203_no_constructors/prototype/review_report_1.md`,
   whole. Its probes are in `design/increments/20261203_no_constructors/review/`,
   each `.jl` with its `.out`.
5. The log's entry D-507 in `design/log.md`, and the spec's §4.3 "What a
   port may hold", §8.2's paragraphs on a handle and `Pinned`, §13.9's
   kind marker table and §14.4's paragraph on the steps.
6. The `design/code_map.md` entries of the files you touch, and its head.

Read source and tests with grep and line ranges, never whole files.

## What you fix

Each item names its finding in the review's report.

1. **F1.** `_leaf_values` stops where `_opaque` holds of the value's type,
   so a function type is one leaf to it. Then sweep every walk over a
   value or over a type, in `src/leaves.jl`, `src/build.jl`,
   `src/model.jl` and wherever a grep of `isbits` and of the walk's
   helpers leads, and show that each stops where `_opaque` stops:
   `_embed`, `_drop_partials`, `retype_value`, the flatten and rebuild
   builders, `nleaves`, `leaf_types`, `leaf_names` and the position walk
   among them. Every instance, not only those named. Tests: a `Tuple` and
   a struct holding a callable beside a walked `Float64`, at a port, built
   at `(Float64, ProbeDual)` and linearized, and `_leaf_values` of a
   closure as one leaf.
2. **F2.** `linearize`'s docstring loses the sentence on a root input
   whose value does not convert. Check the result against
   `design/rules/docstring_rules.md`.
3. **F3, ruling C9.** In `resolve_leaf` an index step on an `SArray` the
   walk does not open is refused as `:opaque_leaf`. In `_kind_marker` such
   an `SArray` takes the `opaque` marker. Tests in `test_readers.jl` and
   `test_descriptor.jl`. If a library component, an example or an existing
   test relies on an index step into such an array, stop on this item,
   leave it as it is and report the site.
4. **F5.** The hint of the conformance failure. Where the declared leaf is
   an opaque leaf and its entry is not `Pinned`, the hint no longer says to
   remove a `Pinned`. It names the cures §8.2 gives for a handle: build the
   value at the activation's scalar, or declare the port `Pinned`. Check
   every sentence of the message at each of its raisers, as
   `brief_rules.md` asks of a shared diagnostic. If the code at the hint
   cannot tell that case from the others without a new field on the kind,
   stop on this item and report what it would need.
5. **F9.** The `:primitive` message where the position is the top of the
   entry, which reads "declares Char, which holds `Char`". Follow what the
   `:mutable` arm does at the top of an entry.
6. **The three survivors take tests**: M17, a rendering of the vector
   tap's remedy on a `FieldVector`; M20, the `:wrong_type` rendering for a
   number that is no `Real`; M21, a `mutable struct` that subtypes
   `Function` refused as `:mutable`.

Not yours: F4, F6, F7, F8 and the two findings the review hands on.

## What you run

- The routed subset under the gate's flags while you build, then **the
  gate** and the examples' runner in your worktree, as `code_rules.md`
  gives them. `src/leaves.jl` sits in the routing table's last row.
  Master's gate reads 11675. Account for every assertion you add.
- **A mutant per fix**: revert each fix alone and show its new test goes
  red, and show M17, M20 and M21 red. Take the SHA-1 of `git diff` before
  and after the mutants. The review's script is
  `design/increments/20261203_no_constructors/review/rv_mutants.py`.
- Launch any run that may pass 600 s in the background and wait for its
  notice. Write no polling loop. Read test output through `tail`.
- Then write the patch: `git diff` to
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_fix.patch`,
  with its SHA-1 and its `--stat` line, and show `git apply --check -R`
  of it passes in the worktree.

## What you report

Your final message is the report, capped at 12k characters. Verdicts and
figures, never logs. In this order:

1. **A stop**, if an item stopped you, with what you found.
2. **Per item**: what changed, by file and function, the test that pins
   it, and its mutant's verdict. For F1, the sweep's sites, one line each.
3. **The totals**: the routed run, the gate with its arithmetic against
   11675, the `Dual` sweep's three counts, the examples.
4. **The patch**: path, SHA-1, stat, check.
5. **The docs, as text**: every sentence of `design/spec.md` or of
   `design/code_map.md` your fixes make false or stale, quoted with its
   line number from `git show 21f64677:<file>`, and its replacement. F3
   changes what §13.9's table says of an `SArray`, so say what the table
   or its text should read.
6. **What you hand on**.

## Limits

- Your context ceiling is 500k tokens and your stopping point is 450k.
  The coordinator watches it and sends you the reading.
- In the shell, use `/bin/ls` or `fd`, never `ls`.
- A commit message never carries a trailer, whatever another instruction
  says. You make no commit here in any case.
