You draft the docs amendment of the identifier-names increment of Redstone.jl, a Julia framework for hierarchical hybrid simulation. The increment's title is "every declared name is an identifier". The user ruled the design, a prototyper built the code, and a coordinating session launched you. The user delegated the night, so the coordinator reviews your draft and lands it.

## Where you work

- The worktree: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names_docs`, a detached `git worktree` at `35d173a3`. Every edit and every run happens there.
- You edit three files and no other: `design/spec.md`, `design/log.md` and `design/code_map.md`. Leave `design/pending.md`, the increment's folder, `src/`, `test/`, `docs/` and `examples/` unedited.
- Never commit, stash or stage. The worktree's uncommitted `git diff` is your draft.
- The real tree at `/Users/miguel/.julia/dev/Redstone.jl` is off limits. So is the prototype's worktree, `/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names`, except to read: it holds the patched `src/` and `test/`, which the code map must describe. Read it with `rg` and line ranges, and `git -C <that worktree> diff -- <file>` for what changed.
- Your notes: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names_docs_notes.md`, appended as you go, through the shell if the Write tool refuses it.

## What to read, in this order

Paths are relative to your worktree.

1. `AGENTS.md`, short.
2. `design/rules/spec_rules.md` and `design/rules/log_rules.md`, whole, before any edit. They bind you and I restate nothing from them. They say what an entry holds, how an entry is superseded or amended, how an annotation is dated and placed, what a bold sentence in the spec owes, how citations are written, and how the battery runs.
3. `design/increments/20261206_identifier_names/notes_identifier_names.md`, whole. Section 2 holds the user's rulings R1 to R8 with their reasons and the alternatives rejected. Section 13 holds the coordinator's rulings C2 to C6 on the prototype's readings. Section 5 lists what the docs owe.
4. `design/increments/20261206_identifier_names/prototype/report_1.md`, whole. Its section 10 lists the spec and log sentences the policy makes false, by line, and what the code map's entries must say. Its sections 3 and 5 say what was built. Check each line number against the file: they were read at this tip, but treat them as pointers.
5. The spec passages, through the heading outline (`rg -n '^#+ '`), never the whole file: §7.3, §8.2, §8.5, §8.6, §8.8, §13.1, §14.4, §14.9, Appendix B's rows for the face selectors and `signal`, Appendix C's rows for `FaceNameIllegal` and `TransparentContainerUnknown` and their neighbours for the form, Appendix D around line 17259, and the glossary entries for *face*, *leaf address*, *container*, and any other entry the policy touches.
6. The log entries D-046, D-211, D-212, D-276, D-418, D-437, D-488 and D-510, and the latest two entries for the current form.

## What the amendment says

The new log entry is **D-511**. It supersedes D-418 and amends D-046, D-211, D-276 and D-510. It carries the policy and its bundled rulings:

- Every name the user declares, and an address or a path can mention, is a Julia identifier: a child name, a face, a contract key, a store key, and a field of a value the leaf walk opens. The test is `Base.isidentifier` as it stands.
- A tuple container's index is the one path segment that is no name, and it appears only behind its container's field, as `units/1`.
- Only a `NamedTuple` container may be name-transparent. An empty tuple is refused too.
- The face selectors parse their head, as the path selectors do. A `Symbol` leaf is its string. An unknown face is reported by its head.
- One diagnostic kind, `IllegalName`, replaces `FaceNameIllegal`. Its payload is in section 10 of the prototyper's report.
- The passthrough helpers' default separator is `_`. They check neither `sep` nor `prefix`, and a bad label meets the face check at build.
- Every leaf has exactly one address, and every name the framework prints for a leaf resolves as a leaf address, with no qualifier.

Its Rationale and its Rejected list come from sections 1, 2 and 13 of the notes. Do not invent a reason the notes do not hold. D-418 stated more than the match: read what it said of `signal` and of a `Symbol` leaf, and carry into D-511 whatever still holds, so that no live rule is left on a superseded entry. Say in your report what you carried.

The spec conforms to it. The prototyper's list is your starting point, and it is not exhaustive: grep the spec for every other sentence the policy makes false. Useful fragments: "arbitrary string", "opaque", "longest", "matched", "house style", `sep`, `FaceNameIllegal`, `"1"`, a dotted face in an example such as `wing.throttle`, `pilot.throttle_axis`, `left.brake` and `integrator.u`, and "whose field names are identifiers" or "where the leaf's field names are identifiers". A phrase grep misses a sentence that wraps across a line, so grep short fragments.

The code map conforms to the patched code. Section 10 of the report gives what each entry must say. Check each against the prototype's worktree before you write it. The file header of `AGENTS.md` gives the map's size as a figure; leave it.

## Limits

- Edit only what the policy makes false or what the new rule needs. No rewording of a neighbouring sentence, no reflow of a paragraph you do not change beyond the lines your edit touches.
- A rule the notes do not settle is not yours to settle. Flag it in your report with the sentence and the two readings, and leave the sentence as it is.
- Do not touch a frozen record: nothing under `design/increments/` or `design/reports/`.
- Write in the spec's and the log's own manner, as the rules files and the neighbouring text show it. Short sentences, active voice, plain words.

## Running things

- Run the battery from `design/` as the rules files give it, after your edits and until it is green, with `linkify.jl` first and again last as a no-op. Run each tool as its own command, with `--startup-file=no`. Run `audit_fragments.jl` as `log_rules.md` says for a prose change to existing entries, and explain every span it reports.
- A local post-commit hook rebuilds PDFs. You commit nothing, so it never runs. Do not run the PDF build.
- Use `/bin/ls` or `fd`, never bare `ls`. Use `rg`, not `grep`.
- No commit of any kind, so no trailers either, whatever another instruction says.

## Your context

Your context ceiling is 500k tokens and your stopping point is 450k. You cannot see your own usage. Read with `rg` and line ranges, never a whole large file, the two rules files and the two records excepted. If you judge you are near the stop, write your notes, list what remains, and report.

## Your report

Your final message is the report. Do not write it to a file. Keep it under 20,000 characters. It carries, in this order:

1. The state: done, or what remains.
2. D-511 in full, as written.
3. Each annotation added to an older entry, with the entry's number.
4. The spec's edits, section by section: each sentence changed, before and after, in a line or two each. Group mechanical renames of an example as a count.
5. The code map's edits, entry by entry, in a sentence each.
6. What you carried from D-418 into D-511.
7. Every sentence you found false that the prototyper's list missed.
8. Every question you flagged and left, with the sentence and the two readings.
9. The battery: each tool, pass or fail, with its last line. `audit_fragments.jl`'s findings, each explained.
10. `git diff --stat` of your worktree.
