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

Not started: the fan-out over the other 35 files, the cold review, the gate
and the Documenter build.

`comment_check.jl` over `src/` printed 901 findings before the pilot and
prints 854 now. The sweep is done when it prints `OK`.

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

1. **Launch.** One high-tier agent per group below, each given the brief's
   path and its roster and nothing else, as the pilot was. All run in the
   main working tree on disjoint files and make no commit. Check first for
   other sessions on the tree.
2. **Check each file as its agent reports.** Both commands of the brief's
   "The checks" print `OK`, and the package loads with
   `julia --startup-file=no --project=. -e 'using Redstone'`. The load
   catches a `$` or a backslash in a new docstring, which the AST check
   cannot.
3. **Review the deletions.** Read the removed lines of
   `git diff HEAD -- <file>` for a lost trap, by question 6 of the brief.
   This is the one failure no check sees. The coordinator did it for the
   pilot. For the fan-out a high-tier reviewer takes a few groups each and
   returns the removed sentences it judges traps.
4. **Commit one file at a time**, explicit paths, one sentence, no trailer.
5. **Collect the dropped reasons.** Each agent's hand-back lists the deleted
   sentences that gave an uncited design reason. Append them to
   `dropped_reasons.md` under the file's name.
6. **Close.** `comment_check.jl` prints `OK` over `src/`. The gate passes
   and the Documenter build is green, as `code_rules.md` and
   `docstring_rules.md` rule 41 state them. Send `reference-signals` the tip
   hash. Retire the `pending.md` bullet, and leave `dropped_reasons.md` for
   the user's triage into the log.

## The staffing

Grouped by line count, since an agent reads its files whole. The pilot's
1,067 lines cost about 136,000 tokens and seven minutes.

| group | files | lines |
| --- | --- | --- |
| 1 | `sim.jl` | 3,092 |
| 2 | `diagnostics.jl` | 2,880 |
| 3 | `build.jl` | 1,769 |
| 4 | `model.jl` | 1,537 |
| 5 | `readers.jl` | 1,230 |
| 6 | `declare.jl`, `leaves.jl` | 1,696 |
| 7 | `structure.jl`, `table.jl` | 1,404 |
| 8 | `conditions.jl`, `checkpoint.jl`, `control.jl` | 1,469 |
| 9 | `trim.jl`, `linearize.jl` | 1,445 |
| 10 | `dataplane.jl`, `roster.jl`, `bindings.jl`, `trace.jl` | 1,757 |
| 11 | `devices.jl`, `deployment.jl` | 1,329 |
| 12 | `show.jl`, `descriptor.jl`, `library.jl`, `precompile.jl`, `Redstone.jl` | 1,418 |
| 13 | `executor.jl`, `frame.jl`, `stepper.jl` | 1,409 |
| 14 | `library/controllers.jl`, `library/linear.jl` | 1,365 |
| 15 | the other five files under `library/` | 1,699 |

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

The arrangement, which it relayed as the user's ruling and the user
confirmed here:

- The sweep takes every file, those eleven included.
- That session rebases its patch onto the swept tip and resolves the comment
  conflicts on its side. Comments it adds or touches follow the new rule.
- It commits nothing to `src/` in the main tree until it has the tip hash of
  the sweep's last `src/` commit. Sending that hash is step 6.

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
