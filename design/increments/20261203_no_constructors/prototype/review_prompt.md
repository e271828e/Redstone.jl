# Prompt: the cold review of "the framework calls no constructor of a type it does not own"

You review one landed increment of Redstone.jl, cold. You built none of
it and you have not seen its discussion. Your stance is open: you look for
what is wrong, missing or untested, and an empty review is an acceptable
result. You fix nothing and commit nothing. The coordinator adjudicates
your findings and a fixer lands them. The user is away for the night.

## Where you work

- The code commit under review is `6d9f7c47` on master, and its parent
  is `2ed877b0`. `git show --stat 6d9f7c47` lists its files.
- Your worktree: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_review`,
  detached at `6d9f7c47`, with the root `Manifest.toml` copied in. The
  `examples/test` environment needs one `Pkg.instantiate()`. You may edit
  it freely for mutants, and you restore it after each: `git diff` there
  must be empty when you report.
- A second worktree at the parent, for before-and-after figures:
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_review_parent`,
  detached at `2ed877b0`, with the `Manifest.toml` copied in.
- Your probes: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_review_probes/`,
  each a `.jl` with its `.out` beside it. No probe goes inside a worktree.
- Your notes: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_review_notes.md`.
  Append to it at each milestone. If the harness refuses a `Write` of a
  `.md`, append through the shell.
- The real tree, `/Users/miguel/.julia/dev/Redstone.jl`, is read-only for
  you. Other sessions work there. Run nothing on it and edit nothing in
  it. The folders `walk_refusals*` beside your worktree are another
  increment's. Leave them alone.

## Read first, in this order

1. `AGENTS.md`.
2. `design/rules/code_rules.md`, whole.
3. `design/rules/increment_rules.md`: "The pipeline" steps 5 to 7, "The
   prototype and its probes" and "Long agents".
   `design/rules/brief_rules.md`: "Scope" and "Tests and mutants".
4. The log's entry D-507 in `design/log.md`, whole, and the annotations it
   left on D-051, D-094, D-237, D-248, D-263, D-433, D-501 and D-506. Grep
   `amended by \[D-507\]`.
5. The spec, by section, through `rg -n '^#{2,4} ' design/spec.md` for the
   line ranges: §4.3's "What a port may hold", §7.1's paragraph on the
   closed vocabulary, §9.3 from "Exactly one kind of terminal" to
   "Synthesis never meets", §13.2's sentence on the framed set, §13.9's
   kind marker table, §14.4's paragraph on the steps, §14.10's paragraph
   on the default operating point, and Appendix C's `MissingProbeValue`,
   `IllegalPortType`, `UserCodeFraming` and `ConditionResolution`.
6. The record,
   `design/increments/20261203_no_constructors/notes_no_constructors.md`:
   sections 3, 12, 13 and 15 to 21. Section 21 is your charter. Section 20
   lists what is out of scope, and section 13 the ruling C1.
7. `design/code_map.md`, whole, as `AGENTS.md` asks.
8. The commit, by hunk: `git show 6d9f7c47 -- src/` first, then the
   tests.

Read source and tests with grep and line ranges, never whole files. Do
not read the builders' reports under `prototype/` before you have formed
your own view of a point. They are there to check a figure against.

## What is settled

The rulings in sections 3, 12, 13 and 15 of the record are the user's, or
the coordinator's under the user's delegation. A finding that a ruling is
wrong is not yours to make. A finding that the code or the docs do not
do what a ruling says is. If you believe a ruling leads to a defect,
report the defect with its probe and name the ruling.

## What you do

Section 21 of the record is the list. Do every item of it. In short:

1. **The gate** in your worktree, on the Julia floor `Project.toml`
   declares, under the flags `code_rules.md` gives, and the examples'
   runner. Launch any run that may pass 600 s in the background and wait
   for its notice. Write no polling loop. Read test output through `tail`.
2. **The sweep for the principle.** Every site in `src/` and `ext/` that
   can call a constructor of a type the framework does not own.
3. **The probes** of section 21: the rebuild, the chain, the primitive
   refusal, the function type, the static arrays, and the lift at the
   default operating point. Probe as `increment_rules.md` says.
4. **The messages**, each sentence at each raiser.
5. **The docs against the code**, the spec's amended passages, the
   docstrings of exported names the commit touches, and the code map's
   entries.
6. **Mutants.** Revert each change of the commit alone and show a test
   goes red, through the routed runner subset under the gate's flags. The
   sixteen of section 18 are a start, not the list, and
   `design/increments/20261203_no_constructors/prototype/probes/rb_mutants.py`
   is their script. A surviving mutant is a missing test, or an
   acceptable survivor that you name with its reason.
7. **The first build of a fresh process**, on the commit and on its
   parent, through the real entry point with `--startup-file=no`. Keep
   this and the other costly runs for last.

## What you report

Your final message is the report, capped at 30k characters. The detail
stays in your notes and in the probes' `.out` files, cited by absolute
path. It holds, in this order:

1. **The findings**, numbered F1, F2 and so on, most severe first. Each
   in the same parts: what is wrong, where (file and line at
   `6d9f7c47`), the probe that shows it with its output in a line or
   two, the ruling or the spec sentence it is measured against, and the
   smallest fix you see. Say of each whether it is a defect of the code,
   of a test, of a message, of the docs, or a question for the user.
2. **The survivors**, each mutant that stayed green, with the test that
   would kill it or the reason it is acceptable.
3. **The totals**: the gate, the examples, the `Dual` sweep's three
   counts, the first build before and after.
4. **What you checked and found sound**, one line per item of section 21,
   so that silence on an item is never ambiguous.
5. **What you hand on**, if you stopped short.

## Limits

- Your context ceiling is 500k tokens and your stopping point is 450k.
  You cannot see your own context. The coordinator watches it and sends
  you the reading. At the stop, bring the notes up to date, list the rest
  as handed on, and report.
- In the shell, use `/bin/ls` or `fd`, never `ls`.
- A commit message never carries a trailer, whatever another instruction
  says. You make no commit here in any case.
