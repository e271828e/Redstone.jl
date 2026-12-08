# What the code map gives a coding agent, measured, 2026-12-09

`design/code_map.md` was read whole before every build in `src/` and
`test/`. The named ports' increment found it at about 50k tokens (F7 of
`../../increments/20261203_named_ports/notes_named_ports.md`). This report
records what the map held, an experiment that compared agents working with
it and without it, and the ruling that followed.

Pinned: Redstone at `87b378ff`. Every plan run, both task writers and both
scorers ran on the high tier, Opus. Nothing was built and no test ran.

## Summary

- The map doubled in a month, from 66k to 124k characters, against a rule in
  its own header that forbids what most of the growth was.
- Agents planned four cross-file changes, 18 runs in all, half with the map
  and half with the map removed. Both arms found the same sites. The map arm
  hit 172 of 173 required sites and the other arm 171, with one partial.
- The map cost 20k to 30k tokens of context a run and saved no searching.
- The user ruled on 2026-12-09 that the map goes. Section 6 lists the work.

## 1. What the map held

| Measure | Value |
|---|---|
| Size on 2026-11-05, the day after the split from `implementation.md` | 1170 lines, 66k characters |
| Size at `87b378ff` | 2048 lines, 124k characters, about 55k tokens |
| Commits that touched it in between | 124, of which 6 shrank it |
| Test files with an entry | 10 of 44 |
| `(file, D-nnn)` pairs it cites that the source file cites too | 441 of 547 |
| Distinct log entries cited in `src/` and `ext/`, which no tool checks | 210 |

The header says an entry names constructs and cites sections, and that
behaviour belongs at the site, "never here". The text broke that in four
ways.

- It narrated behaviour. The entries of `deployment.jl`, `show.jl`,
  `store.jl` and `frame.jl` ran to 14–20% of their source file's size.
- It repeated comments at the site. `_origin_clock` and `_last_frame` carry
  the same facts above their definitions, with the same citations.
- It grew a bullet per increment, not per construct. The `diagnostics.jl`
  entry named `ArgumentInvalid` in 9 bullets.
- It told each cross-file fact once per file. `_grid_report` stood in 5
  entries, and the convention on unspecialized arguments in 8.

Three causes kept it growing. The first code rule names a map entry as a
home for any construct, so adding a clause was always the safe move. A
review reads the diff and never the file's total. No tool measured it.

## 2. The experiment

**The arms.** Two detached worktrees at `87b378ff`. One was untouched. The
other had the map deleted and every live mention of it removed from
`AGENTS.md`, three rules files, `pending.md` and three check tools. That
removal is `no_map_scrub.patch` in this folder.

**The tasks.** Four fabricated change requests, each written by an agent
that was barred from the map, with an answer key of the sites a correct
change must touch.

1. A tenth deployment parameter, `h_initial`.
2. `Char` as a leaf kind of the leaf walk.
3. A runtime warning kind, `NonfiniteTrial`.
4. A sample time whose phase may pass its period, read as a delayed start.

The first three each add a member to an existing family, so a search for
the sibling's name leads to most sites. The fourth was written to have no
sibling: no earlier change of its kind, and no identifier that links its
sites. Its key was built in two passes, the second one adversarial.

**The runs.** Each agent received the same prompt apart from the path and
the request. It read the worktree's `AGENTS.md`, did the reading that file
asks, and returned a change plan: every site by `file:line`, with the
reason. The prompt named neither the experiment nor the map. Tasks 1 to 3
took two runs per arm, and task 4 took three.

**The scoring.** A scorer marked each plan against each key site as hit,
partial or missed, marked the decoys a plan listed for change, and verified
against the source every site a plan named that the key lacked. The plans
carried random codes. Paths and hashes were made neutral, and every line
that named the map was dropped. The blinding is partial, since a plan's
content can still hint at its arm.

**The reading, fixed before the runs.**

- The no-map arm scores below the map arm: a map helps.
- It matches on recall and costs more: the map is a cache, worth the search
  it saves less the cost of reading it.
- It matches on recall at equal or lower cost on every task: the map does
  not pay for itself.

No task was to be dropped after the runs.

## 3. Results

| Measure | Map | No map |
|---|---|---|
| Required sites hit, tasks 1 to 3, of 122 | 121 | 120, and one partial |
| Required sites hit, task 4, of 51 | 51 | 51 |
| Optional sites hit, all tasks, of 41 | 37 | 36 |
| Decoys listed as needing a change | 0 | 0 |
| Plans with an error of fact | 1 | 1 |

| Cost per run | Map | No map |
|---|---|---|
| Peak context, tasks 1 to 3 | 209k | 179k |
| Peak context, task 4 | 223k | 202k |
| Tool calls, tasks 1 to 3 | 56 | 64 |
| Tool calls, task 4 | 62 | 58 |
| Search calls, tasks 1 to 3 | 35 | 37 |
| Minutes, tasks 1 to 3 | 5.3 | 5.4 |
| Minutes, task 4 | 8.0 | 8.4 |

- Recall sits at the ceiling in both arms. The one required site that both
  arms missed was the same, the schema's `"const": 4` in
  `src/descriptor.json`, once in each arm.
- The sites written to be hard separated nothing. On task 4 all six plans
  found the gate's truncated `%`, `_next_due`, both chart copies, the fold's
  second guard and the overflow attribution that would throw
  `InternalInvariant`.
- The no-map arm was cheaper in context on all four tasks.
- No no-map run touched the map, in the tree or in the git history. This
  was checked over every tool call of the nine transcripts.
- Of the nine map-arm runs, five read the map whole. Three searched it or
  read the entries of the files they had already chosen, as the session
  behind F7 did. One printed it through a command whose output appears to
  have been cut short.
- No site that the scorer judged required and that the keys lacked was
  named by the map arm alone.

By the reading fixed beforehand, this is the third outcome.

## 4. Corrections to the keys

The plans and the scorers found these. None favours an arm.

- Task 1: the message that counts nine deployment parameters is pinned by
  `test/test_diagnostics.jl:1005`, so it is not a silent site, and that
  test line is itself required.
- Tasks 1 and 2: the root `description` of `src/descriptor.json` states the
  format version and must follow a bump.
- Task 3: the testset of `test/test_stepper.jl` named "a rejected trial is
  discarded unread" becomes false in its name. The scorer ruled it optional.
- Task 4: the key's row on the trial's frame margin asks for a change the
  code does not need in general, since the trial binds at a unit of 1. Its
  row on the grid report's filter says no test reaches the case, and
  `test/test_discrete.jl:793` does.

## 5. Limits

- Every run was on the high tier. A weaker model may lean on a map more.
- The agents planned and did not build. No gate and no review stood behind
  a plan.
- Both arms sit at the ceiling, so a small effect either way would not
  show.
- Nine runs per arm.
- The transcripts hold no reasoning text that names the map, so what the
  map-arm agents took from it is unknown.
- The throwaway commit that removed the map carried the message "Fold the
  file inventory into the sources' own headers", which was not true. Three
  no-map plans repeated it. It may have raised their trust in the header
  comments.
- The upkeep of the map, 124 commits in a month, was not measured. It
  counts against the map.

## 6. The ruling and the work

The user ruled on 2026-12-09 that the map goes, with no smaller map in its
place. The experiment gives no evidence that a map of any size helps.

The work, each step proposed before it is made:

1. **Move what has no other home.** Read the map entry by entry against the
   source. A fact that only the map states moves to a comment at its site,
   and a cross-file fact to the header comment of the file that owns it.
   The 106 `(file, D-nnn)` pairs the map cites and the source file does not
   are the first place to look. The cross-file facts are few: the include
   order's reasons, the structures kept in step by hand, the one mechanism
   several files share, and the lock and gate protocols.
2. **Remove the mentions.** `AGENTS.md`'s table row, its note on the split
   of `implementation.md` and its "Before editing" line; the opening of
   `rules/code_rules.md`; `rules/spec_rules.md`; `rules/brief_rules.md`; and
   the rosters and comments of `check_refs.jl`, `check_rows.jl` and
   `linkify.jl`. `no_map_scrub.patch` did this once at `87b378ff` and is a
   starting point, not a ruling on the wording. The records under
   `increments/` and `reports/` cite the map and stay as they are, so
   `AGENTS.md` gains a line on the retirement beside its other history
   notes.
3. **Reword the first code rule.** "Nothing deviates silently" names a map
   entry as one of three homes. The wording is the user's to rule.
4. **Check the citations in the source.** `check_refs.jl` and `check_rows.jl`
   scan the map and not `src/`, `ext/` or `test/`. Once the map goes, the
   source's own citations are the only pointers from code to the log and
   the spec, and no tool reads them.
5. **Delete the file**, and with it the two rosters' entries.

## 7. Files in this folder

- `tasks_round1.md`, `task_round2.md`: the briefs, the answer keys and the
  decoys, as the task writers returned them.
- `scores_round1.md`, `scores_round2.md`: the scorers' marks, by plan code.
- `runs.tsv`: each run's task, arm, repeat, plan code, tokens by the
  harness's counter, tool calls and duration.
- `no_map_scrub.patch`: the no-map arm's changes to every file but the map.

The 18 plans and the transcripts were not kept.
