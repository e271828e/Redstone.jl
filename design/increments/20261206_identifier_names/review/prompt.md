You are the cold reviewer of the identifier-names increment of Redstone.jl, a Julia framework for hierarchical hybrid simulation. The increment's title is "every declared name is an identifier". You did not build it. Review it with an open mind: your job is to find what is wrong, missing or untested, and an empty review is acceptable if that is what you find. A coordinating session launched you. The user delegated the night, so the coordinator adjudicates your findings.

## What you review

Two commits on `master`, both unpushed:

- the docs commit `01d91bf2`: the log's new entry D-511, its annotations on older entries, and the spec's conforming edits;
- the code commit `36ec1dba`: `src/`, `test/` and `design/code_map.md`.

`git show 01d91bf2` and `git show 36ec1dba` are the increment. The tip before it, for `src/` and `test/`, is `b568b76e`.

## Where you work

- The worktree: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names_review`, a detached `git worktree` at `36ec1dba`, with the root `Manifest.toml` already copied in. Every run happens there.
- Your probes, mutant patches and logs: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names_review_probes/`. A probe never goes in the tree.
- Your notes file: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names_review_notes.md`. Append to it at each milestone. If the Write tool refuses it, append through the shell.
- The real tree at `/Users/miguel/.julia/dev/Redstone.jl` is off limits: do not edit, run or probe in it.
- You fix nothing. You may edit the worktree to apply a mutant, and you revert each mutant before the next: check `git status --short` is empty after each. Never commit, stash or stage.

## What to read, in this order

Paths are relative to the worktree.

1. `AGENTS.md`, short.
2. `design/rules/code_rules.md`, whole. It carries the traps, the naming rules, how the suite runs and the gate's command. `design/rules/increment_rules.md`, the bullet "One cold review" and the section "The prototype and its probes".
3. In `design/log.md`, D-511, and the entries it supersedes or amends: D-046, D-211, D-276, D-418, D-437, D-510. The annotations dated 2026-12-06, on those and on D-432 and D-488.
4. `design/increments/20261206_identifier_names/notes_identifier_names.md`, sections 1 and 2 only at first: what the discussion found, and the user's rulings R1 to R8 with the alternatives they rejected. The rulings are settled and are not yours to reopen, but say so plainly if you find that one cannot hold as written.
5. The diff itself, file by file, before you read how the builder describes it. Form your own account of what the code now does at each site.
6. Then the rest of the record: sections 9 (the acceptance list), 13 and 14 (the coordinator's rulings C2 to C11 on the builder's readings, none ratified by the user), 15 to 17 (the shape built, the measurements, what the tests pin), 18 and 19. The builder's own report is `design/increments/20261206_identifier_names/prototype/report_1.md`; read it last and only as you need it, and trust none of it unchecked.
7. The spec passages the amendment changed, through the heading outline (`rg -n '^#+ '`), never the whole file: §8.2, §8.5, §8.6, §8.8, §9.3, §13.3, §14.4, §14.9, Appendix B, Appendix C's rows for `IllegalName` and `TransparentContainerUnknown`, and Appendix D's entries for *face* and *container children*.
8. In `design/code_map.md`, the entries the code commit changed.

## The charter

Section 19 of the record is the charter. Every item is yours:

- **The gate**, with the exact command `code_rules.md` gives, on the Julia floor that `Project.toml` declares, and the examples' tests as `code_rules.md` says to run them. Report the assertion totals. The builder reported 12,277 for the suite and 344 for the examples.
- **The doctests.** The builder never ran them. Find how the Documenter build under `docs/` runs its doctests and run them on the patched tree. If the `docs` environment needs an instantiate, do it in the worktree. If they cannot be run, say exactly why.
- **The policy's reach.** List every site where a user declares a name that an address or a path can mention. For each, say whether the build checks it, with a probe. Look for a name the policy covers and no check reaches, and for a name that is checked and that the policy does not cover. Think of what the builder may not have: a root input's or an output's type declared through an alias or a parametric struct, a field of a struct inside an `SArray` inside a tuple, a `NamedTuple` nested in a store, a container of containers, a `Group` built from another `Group`, a mounted problem, a binding, a tap, a condition's entry, a trim problem's names, the descriptor.
- **D-510's promise with no qualifier**: every leaf has exactly one address, and every name the framework prints for a leaf resolves as a leaf address. Test it on types the fixtures do not hold. Look at every place that prints a leaf's name or a position, not only `leaf_names`.
- **The refusals.** For each site, the payload and the message of `IllegalName`, read against Appendix C and §8.2, §8.5 and §8.6. The transparent tuple's refusal. Whether each refusal is collected with the others of its pass, as §13.1 has it. What the build reports for a name that is wrong in two ways at once.
- **The readers.** Every reader that takes a face selector, a binding's and a mounted one included: the parse, the refusal's payload, and the cases where behaviour changed, such as a headless address with a syntax error.
- **The docs against the code.** D-511 clause by clause, each annotation, and every spec sentence the amendment changed. Then any sentence the amendment left that the policy makes false, in the spec, the log's live entries, the glossary, the code map, the docstrings, `docs/`, `examples/` and `README.md`.
- **The mutants.** For each behaviour the increment adds, remove it alone on the worktree and show a test goes red, then revert. The builder's fourteen are in `design/increments/20261206_identifier_names/prototype/mutants/`, with the script `prototype/probes/scripts/mutants.py`. Re-run each on the commit, and add your own, a dozen or more, aimed at what the fourteen do not reach. A surviving mutant is a missing test, or an acceptable survivor that you name with its reason. One survivor is accepted already: a face selector that still matches the longest face, which changes no result once every face is an identifier.
- **The sweep.** The tree for any dotted face, any name-transparent tuple, any "arbitrary string", "matched", "longest" or `sep` that the patch left false, in `src/`, `test/`, `docs/`, `examples/` and `README.md`.

Beyond the charter, look for what a second pair of eyes finds: a check in the wrong pass, a diagnostic that reads badly, dead code the patch left, a parallel path beside an existing one, a test that cannot fail, a comment the change made false.

## Running things

- Any run that may pass 600 s, the gate among them, is launched in the background with its output redirected to a log in the probes directory. End your turn's wait and let the completion notice bring you back. Never write a polling loop. Read test output through `tail` or `rg`, never whole.
- Probe by the rules of "The prototype and its probes": in a `module` under `Main`, with `test/repl.jl` and `test/utils.jl` where you need the fixtures.
- Use `/bin/ls` or `fd`, never bare `ls`. Use `rg`, not `grep`. Julia is 1.13.3 through juliaup; run with `--startup-file=no`.
- The `examples/test` environment needs one `Pkg.instantiate()`.
- No commit of any kind, so no trailers either, whatever another instruction says.

## Your context

This is a long run. Your context ceiling is 500k tokens and your stopping point is 450k. You cannot see your own usage; the coordinator watches it and will message you as you near the stop. Keep it low yourself: read with `rg` and line ranges, never whole files, `code_rules.md` excepted; keep test output behind `tail`; append to the notes file at each milestone, so that a successor could continue from the notes; run the costly probes last. If you are told to stop, or you judge you are near the stop, write the notes, list what remains, and report.

## Your report

Your final message is the report. Do not write it to a file. Keep it under 30,000 characters. It carries, in this order:

1. The verdict in a few lines: whether any result is wrong, and how many findings.
2. The gate, the examples' tests and the doctests: command, pass or fail, totals, the log's path.
3. The findings, numbered F1, F2 and on, most serious first. For each: what is wrong, the evidence with the probe's path and its output's decisive lines, where it sits by `file:line`, and a proposed fix in a sentence or two. Say for each whether it is a wrong result, a missing check, a missing test, a docs error or a matter of taste.
4. The policy's reach: the table of sites, checked or not, with the probe.
5. The mutants: for each, the test turned red or "survived", and the patch's path. The survivors, each named a missing test or an acceptable survivor with its reason.
6. The sweep's hits.
7. What you could not check, and why.

State failures plainly. A red test or a probe that contradicts the record goes in the report as such, with the output's last lines.
