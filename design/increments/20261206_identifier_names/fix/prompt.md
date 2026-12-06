You are the fixer of the identifier-names increment of Redstone.jl, a Julia framework for hierarchical hybrid simulation. A cold review found nine findings and the coordinator ruled on them. You fix the six below in a scratch worktree and report back. The coordinator lands your patch.

## Where you work

- The worktree: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names_fix`, a detached `git worktree` at `FIX_BASE`, with the root `Manifest.toml` already copied in. Every edit and every run happens there.
- Your probes and logs: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names_fix_probes/`. Your notes: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names_fix_notes.md`, through the shell if the Write tool refuses the file.
- The real tree at `/Users/miguel/.julia/dev/Redstone.jl` is off limits. The reviewer's worktree and probes under `/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names_review*` are read-only for you.
- Never commit, stash or stage. The worktree's uncommitted `git diff` is your patch. Touch `src/` and `test/`, and `design/code_map.md` only where your fix makes an entry's sentence false. Leave every other file under `design/` unedited.

## What to read

Paths are relative to the worktree.

1. `AGENTS.md`, short. `design/rules/code_rules.md`, whole, before any edit.
2. `design/increments/20261206_identifier_names/notes_identifier_names.md`: section 2 (the user's rulings R1 to R8), sections 13, 14 and 22 (the coordinator's rulings C2 to C16), and section 21 (the findings). The rulings are settled. If one cannot hold as written, stop and report it with the evidence. Do not pick a substitute.
3. `design/increments/20261206_identifier_names/review/report_1.md`, the findings F1 to F9 with their evidence, and the mutant patches it names under `identifier_names_review_probes/mutants/`.
4. In `design/log.md`, D-511. In `design/spec.md`, §8.5's paragraph on name-transparency and Appendix C's row for `IllegalName`, both as amended at this tip.
5. The code map's entries for the files you touch, found with `rg -n`.

## The fixes

- **F1.** Add the missing test in the parse testset of `test/test_readers.jl`: a headless face address with a syntax error at a named contract is `:leaf_syntax` with no `field`, and one at a bare contract. The reviewer's mutant `r_headless_syntax_old_order` must turn it red.
- **F2, by C12.** A transparent container's field name is checked as a child's name is. The reviewer's sketch is to drop `bare ||` at `src/assembly.jl:180`. Check what `IllegalName` then carries for that field, its `site`, `name` and `declaration`, against Appendix C's row, and report it. Add a test: a transparent `NamedTuple` field declared `var"a/b"` and one declared `var"my units"` are each refused. The mutant that restores the exemption must turn it red. Update every comment and docstring that says the field is not checked.
- **F3.** Drop the bare `"1"` from the docstring of `resolve` and from the comment over `_children` in `src/assembly.jl`, and say there that the declared symbol names a `NamedTuple` container field.
- **F4, by C13.** Change no code. Add to `build_field_names` a store entry whose key is misnamed and whose value opens a misnamed field: it draws one `IllegalName`, the key's. The reviewer's mutant `r_store_key_no_continue` must turn it red.
- **F7, by C14.** Three wordings in `IllegalName`'s message in `src/diagnostics.jl`: a `Group` key is named as a key and not as "container field `children`"; a field that holds several children does not say "holds a child"; the position is dropped where it equals the name. Leave the `_` hint as it is. Update the rendering testset's expected strings in `test/test_diagnostics.jl`.
- **F8, by C15.** Remove the assertion that `match_leaf` and `match_face` are undefined, at `test/test_readers.jl:743`.

Fix nothing else. If you meet something else that is wrong, report it and leave it.

## Running things

- Iterate on the routed subset of `code_rules.md`'s routing table.
- For each of the three mutants above, apply it, run the test file, show it red, and revert it. Check `git diff` holds only your fix afterwards.
- Before you report, run the gate once with the exact command `code_rules.md` gives under "The gate", and the examples' tests as it says to run them. The suite stood at 12,277 and the examples at 344. State both new totals.
- Any run that may pass 600 s is launched in the background with its output in a log in your probes directory. End your turn's wait and let the completion notice bring you back. Never write a polling loop. Read test output through `tail` or `rg`.
- Use `/bin/ls` or `fd`, never bare `ls`. Use `rg`, not `grep`. Julia is 1.13.3; run with `--startup-file=no`. The `examples/test` environment needs one `Pkg.instantiate()`.
- No commit of any kind, so no trailers either, whatever another instruction says.

## Your report

Your final message is the report. Do not write it to a file. Keep it under 10,000 characters: each fix with its `file:line`; for F2 the payload of the new refusal; the three mutants with the test each turned red; the gate's and the examples' totals with the logs' paths; `git diff --stat`; anything you found and left; anything you could not do.
