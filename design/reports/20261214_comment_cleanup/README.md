# The comment sweep

`src/` carried about one comment line for every two of code, most of it
restating the code, the spec or the log. The user ruled on 2026-12-14 that
comments be cut to citation tags, traps, labels and one-sentence docstrings.
The rule is the "Comments" section of `design/rules/code_rules.md`. This
folder holds the sweep that brings every file under `src/` to it: the brief
its agents get, the check that proves a file's code unchanged, and the
record.

## State

Landed, in order.

| commit | what |
| --- | --- |
| `c6b30486` | the comment rules, `design/tools/comment_check.jl`, the brief, `sweep_check.jl`, and the docstring sheet's rules 3, 22, 29, 31, 32 and 33 amended so removed prose is dropped |
| `970615cb` | the brief amended with the pilot's nine findings |
| `b16026ac` | the pilot, `src/assembly.jl` |
| `8502f88b` to `c8b921fc` | the seven files under `src/library/`, one commit each |
| `72c5004d` to `51d8827d` | group 12's five files, one commit each |
| `d12425db` to `78c603a5` | the other 23 files, one commit each |

The user ruled on 2026-12-14 that the fan-out start without waiting for "A
run fixes its roster" and "Publication's garbage". It started from
`bfd6d218`, the tip that holds "Signals are bits types". Those two items'
prototypes rebase onto the swept files.

Each file was reviewed for lost traps before its commit, by a high-tier
reviewer over one to five files. Every review found some, mostly pointers
between related definitions and hazards whose reason was cut. The reviewers
applied the drafts the coordinator accepted. `comment_check.jl` over `src/`
prints `OK`. The gate passed on `78c603a5`, 13,445 assertions, and the
Documenter build is green with its doctests.

`sweep_check.jl` compares code with its whitespace stripped, so it missed one
change: an agent's edit turned `r = Float64[` into `r =Float64[` in
`trim.jl`, since the Edit tool drops a trailing space at the end of a
replacement. A scan of every swept file's changed code lines for
whitespace-only differences found that one, and it was restored.

## The rulings

All the user's, of 2026-12-14.

- The sweep covers all of `src/` in one go. `test/` is not swept, and the
  rule binds it for new and touched code.
- An unexported name's description is a docstring, so the REPL and an editor
  show it. A comment says what an editor of the body needs.
- A trap longer than three lines stands only where `code_rules.md` names it.
  The comment above `_advance!` in `sim.jl` is the one case in `src/`.
- A file's set of citations is the same before and after.
- A diagnostic kind's docstring keeps its sentences and loses only its
  citations, to a tag. Of the 84 kinds, 73 have a docstring of one or two
  lines and 11 a longer one that explains payload fields. Whether the kinds
  are API is the exported-name audit's to settle.
- `resolve_terminal` stays off the API page. Its standing is a boundary case
  in `design/increments/roadmap_api_audit.md`.
- No routed test run per file. `sweep_check.jl` proves the code identical,
  and the gate and the Documenter build run once at the end.

## The procedure

The coordinator is the session that runs the sweep. Agents edit, the
coordinator checks and commits.

1. **Launch.** One agent per group below, at the tier its row names, each
   given the brief's path and its roster and nothing else, as the pilot was.
   All run in the main working tree on disjoint files and make no commit.
   Check first for other sessions on the tree.
2. **Check each file as its agent reports.** Both commands of the brief's
   "The checks" print `OK`, and the package loads with
   `julia --startup-file=no --project=. -e 'using Redstone'`. The load
   catches a `$` or a backslash in a new docstring, which the AST check
   cannot.
3. **Review the deletions.** Read the removed lines of
   `git diff HEAD -- <file>` for a lost trap, by question 6 of the brief.
   This is the one failure no check sees. The coordinator did it for the
   pilot. For the fan-out a high-tier reviewer takes a few groups each and
   returns the removed sentences it judges traps. For a mid-tier group the
   reviewer also reads the kept comments for a changed fact and a missed
   false clause, and drafts each restored trap. The trial below lost three
   traps and kept one false clause in a file of 1,067 lines.
4. **Commit one file at a time**, explicit paths, one sentence, no trailer.
5. **Collect the dropped reasons.** Each agent's hand-back lists the deleted
   sentences that gave an uncited design reason. Append them to
   `dropped_reasons.md` under the file's name.
6. **Close.** `comment_check.jl` prints `OK` over `src/`. The gate passes
   and the Documenter build is green, as `code_rules.md` and
   `docstring_rules.md` rule 41 state them. Retire the `pending.md` bullet,
   and leave `dropped_reasons.md` for the user's triage into the log.

## The staffing

Grouped by line count, since an agent reads its files whole. The pilot's
1,067 lines cost a high-tier agent about 136,000 tokens and seven minutes.

The tier follows the work, by the trial below. Where most of what is kept
are traps, chosen and cut by judgment, the agent is high-tier. Where most of
the work is moving citations and stripping prose under a tag above an API
docstring, it is mid-tier, and the review restores what it loses.

| group | files | lines | tier |
| --- | --- | --- | --- |
| 1 | `sim.jl` | 3,092 | high |
| 2 | `diagnostics.jl` | 2,880 | mid |
| 3 | `build.jl` | 1,769 | high |
| 4 | `model.jl` | 1,537 | high |
| 5 | `readers.jl` | 1,230 | high |
| 6 | `declare.jl`, `leaves.jl` | 1,696 | high |
| 7 | `structure.jl`, `table.jl` | 1,404 | high |
| 8 | `conditions.jl`, `checkpoint.jl`, `control.jl` | 1,469 | high |
| 9 | `trim.jl`, `linearize.jl` | 1,445 | high |
| 10 | `dataplane.jl`, `roster.jl`, `bindings.jl`, `trace.jl` | 1,757 | high |
| 11 | `devices.jl`, `deployment.jl` | 1,329 | high |
| 12 | `show.jl`, `descriptor.jl`, `library.jl`, `precompile.jl`, `Redstone.jl` | 1,418 | high |
| 13 | `executor.jl`, `frame.jl`, `stepper.jl` | 1,409 | high |
| 14 | `library/controllers.jl`, `library/linear.jl` | 1,365 | mid |
| 15 | the other five files under `library/` | 1,699 | mid |

Group 1 is the one to watch for context. Its file is three times the
pilot's.

Two homes matter across groups. Group 7 owns `_walk!` and group 3
`probe_stage1`, where the closure trap is stated for the sites that point
there. The brief tells each.

## The other session

The session `reference-signals` holds the bits-types increment, the next
item in `pending.md`. Its prototype is an uncommitted diff in the worktree
`Redstone.jl-worktrees/bits_only_signals/wt`, over these files under
`src/`: `assembly.jl`, `build.jl`, `declare.jl`, `descriptor.jl`,
`descriptor.json`, `diagnostics.jl`, `leaves.jl`, `library/discrete.jl`,
`library/sources.jl`, `linearize.jl` and `readers.jl`.

The arrangement, as the user ruled it last:

- The bits-types patch lands first, with its review, and the sweep starts
  from the tip that holds it. Its `pending.md` bullet retired and its code
  on master are the signal, since the session that lands it may not be the
  one that runs the sweep. It also sends the tip hash to this file's
  author where that session still runs.
- Later on 2026-12-14 the user put two more items ahead of the sweep in
  `pending.md`'s work order, "A run fixes its roster" and "Publication's
  garbage". The sweep starts from the tip that holds all three, and the
  signal is the three bullets retired with their code on master.
- The patch rebases its hunk in `assembly.jl` onto the swept version.
  Comments it adds or touches follow the new rule, and it sweeps no other
  comment.
- The sweep then takes every file under `src/`, those eleven included, each
  proven against the code the patch left.

## The pilot's record

`src/assembly.jl`: 1,067 lines to 894, comment lines 249 to 93, lint
findings 37 to 0. Fifteen traps survive, each at three lines or fewer. The
coordinator read the whole result against the original and found no lost
trap.

The agent left one comment whole, on `_walked_children`, since it called
`_one_level` "the one caller" and `resolve_terminal` calls it too. The
coordinator cut it to two lines without the false clause. The brief now
tells an agent to make that correction itself.

The nine findings that amended the brief:

1. A false clause is corrected where the file's own code shows the truth.
2. A one-line body comment that marks where a cited rule is enforced may
   stay.
3. An API docstring counts as "elsewhere in the file", so a field comment
   that repeats it goes.
4. A citation from prose under a banner goes to the banner.
5. A one-line docstring runs to 92 columns, and a longer one takes the
   block form at 80. The brief's own example broke this.
6. A constant table is treated as a type is.
7. An agent may read an excerpt of another file to check a trap it keeps.
8. The closure trap had no home. Five sites said ``(see `_walk!`)`` and the
   comment at `_walk!` never stated the hazard.
9. The spec describes `resolve_terminal` beside three public primitives and
   the API page omits it. The sweep treats it as unexported.

## The mid-tier trial

One mid-tier agent swept `src/assembly.jl` from its text before the pilot,
in a scratch worktree at `970615cb`, with the brief as amended there and no
sight of the pilot's result. Its file was compared with `b16026ac`.

| | original | pilot, high-tier | trial, mid-tier |
| --- | --- | --- | --- |
| comment lines | 249 | 93 | 96 |
| prose blocks at three lines | 13 | 3 | 5 |
| prose blocks over three lines | 23 | 1 | 1 |
| tokens, time | | 136,000, 7.4 min | 96,000, 3.3 min |

Both checks printed `OK`, and the agent did not cut every block to the
three-line limit. It lost three of the pilot's fifteen traps:

- `_children`: a bare container field's own name is checked as an
  identifier, since the rate declaration's sugar keys on it.
- `check_store_form`: the presence tests in `structure.jl` read `(;)` as a
  store, so they run only where this check passes.
- `check_store_names`: a continuous state opens no field, and a value
  `check_stores` refuses is not walked.

It kept the false clause on `_walked_children`, "`_one_level`, the one
caller", and reported no false comment, although the brief asks it to
correct one. It wrote the description of `_elements` and `_element_keys` as
a `#` comment, against the ruling that a description is a docstring, and
gave `_passthrough_faces` a docstring of two sentences.

It found one imprecision the pilot missed. `classify`'s docstring says it
throws an error "naming what makes it unreadable", and it also throws
`ClassMixed`. The sweep of `assembly.jl` is committed, so the fan-out's
reviewer or the next edit of the file settles it.

## Left open

Found by the fan-out's reviewers, each outside what the sweep may change.

- `state(model, path)` in `model.jl` works a component's `x` offset out
  again from the declarations, so two comments are false on its account:
  `cell_layout`'s "The one home every `x` offset is read from" in
  `build.jl`, and `nleaves`'s "at layout only" in `leaves.jl`. The proposed
  code fix reads `first(model.exec.act.layout.xblocks[ci]) - 1` and drops
  the loop.
- The comment above `_advance!` in `sim.jl`, which the sweep may not touch,
  says only `step!` binds the frame budget `upto` finitely. `replay!` binds
  it too, and `_run_body!` caps any run in `:replay` by the recording.
- `sweep_check.jl` ignores whitespace in code, as above.
- `code_rules.md`'s "Source" caveat counts three kinds of site that print a
  type in full. `descriptor.jl`'s `_type_string`, `string(T)`, is a fourth.
- The stepper seam in `stepper.jl` (`bind_stepper`, `propose`, `attempt!`
  and the rest) is on no API page, so the sweep cut its docstrings to one
  sentence each. If the exported-name audit makes the seam API, they need
  the API docstring rules.
- `classify`'s docstring in `assembly.jl`, from the trial above.
