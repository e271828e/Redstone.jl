You are the fixer of the leaf-locations increment of Redstone.jl, a Julia framework for hierarchical hybrid simulation. A cold review of the increment's code commit found five things to fix in `src/` and `test/`. The user has ruled on each. You fix them in a scratch worktree and report back; the coordinator lands your patch.

## Where you work

- The worktree: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_fix`, a detached `git worktree` at `fddbb265`, with the root `Manifest.toml` already copied in. Every edit and every run happens there.
- Your probes, mutant scripts and logs: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_fix_probes/`.
- Your notes file: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_fix_notes.md`, appended at each milestone.
- Off limits: the real tree at `/Users/miguel/.julia/dev/Redstone.jl`, and every other folder under `Redstone.jl-worktrees/`. Do not edit, run or probe in them.
- Never commit, stash, or stage. The worktree's uncommitted `git diff` is the patch. Touch `src/` and `test/` only; the coordinator lands the code map's line.

## What to read

Paths are relative to the worktree.

1. `AGENTS.md`, short.
2. `design/rules/code_rules.md`, whole, before any edit.
3. `design/increments/20261204_leaf_locations/notes_leaf_locations.md`, sections 22 and 23: the findings and the rulings. Section 16 gives the shape built and section 18 the pins, if you need them.
4. The reviewer's report, `design/increments/20261204_leaf_locations/review/report_1.md`, findings F1 to F6. Its probes are in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_review_probes/`, which you may read but not run in place; copy what you need into your probes directory.
5. D-510 at its current text, `rg -n '^### D-510' design/log.md`, and Appendix C's `TapResolution` row in `design/spec.md`, found through the heading outline. Commit `fddbb265` amended both for F2.
6. The `code_map.md` entries for `src/linearize.jl`, `src/readers.jl` and `src/diagnostics.jl`, by line range.

## The fixes

- **F1.** The compile pin at `test/test_readers.jl:353` asserts an absolute absence of a `gather_cell` specialization, so the file fails its second run in one process. Make it a delta across the leaf reads, as `code_rules.md` asks and `test/test_build.jl`'s `specialization_counts` does. Show the readers file passes when run twice in one process, and that the reviewer's mutant m6 (`leaf_locations_review_probes/mutants/m6_whole_gather.patch`) still turns it red on a first run.
- **F2.** `_fixed_part` in `src/linearize.jl` names a tuple or `NamedTuple` as the type that fixes a leaf. As ruled, it steps back past any tuple or `NamedTuple` to the nearest struct that holds the leaf, or to the root input's type where none does, and the payload's `step` spells every step from that type to the part that keeps its type, as `.t[2]`. The case `struct WithTup{T}; t::Tuple{T,Float64}; u::T; end` tapped at `in.t[2]` then reads `declared = WithTup{Float64}`, `step = ".t[2]"`, and the `NamedTuple` field case likewise. Check that the message `_unseedable_clause` renders still reads well with a step of several parts, and update its comment and `_fixed_part`'s. Add the cases to the testset at `test/test_linearize.jl:569` and a rendering case to `test/test_diagnostics.jl`.
- **F3.** Add a fixing part in the middle of a chain to the testset at `test/test_linearize.jl:569`: the reviewer's `Outer3{Float64}` tapped at `in.o.p.b`, which gives `step = ".p"` (or the joined steps under F2's rule, if they differ) and `declared = Outer2{Float64}`. Show the reviewer's mutant g3a now goes red.
- **F4.** Add `Tuple{Float64,Symbol}` tapped or read at `[1]` to the testset at `test/test_readers.jl:306`, refused as `:opaque_leaf`. Show the reviewer's mutant x7 now goes red.
- **F6.** Add a `y` tap on a port whose leaf types change between activations, a fixed `Float64` field interleaved with fields at the scalar as the reviewer's `FixedMix{T}` is, to `test/test_linearize.jl`. Compare `C`, `D` and `y₀` with known values. Show the reviewer's mutant g4d now goes red in the suite, not only at the precompile workload.

New fixtures go where `code_rules.md` puts them, and a new `AbstractComponent` fixture routes `build`. Update every comment or docstring your change makes false. A conflict with a ruling is reported with its evidence, never worked around.

## Running things

- Iterate on the routed subset: `readers conditions trim linearize`, plus `diagnostics` for the rendering case and `build` for any new component fixture.
- Run the gate once at the end, with the exact command `code_rules.md` gives under "The gate", in the background, output to a log in your probes directory. The tip's total is 12192. End your turn's wait and let the completion notice bring you back. Never write a polling loop. Read output through `tail` or `rg`.
- Use `/bin/ls` or `fd`, never bare `ls`. Use `rg`, not `grep`. Julia 1.13.3, `--startup-file=no`.
- Apply each mutant in your worktree, run its tests, revert it, and check `git diff` holds your fixes alone afterwards.
- No commit of any kind, so no trailers either, whatever another instruction says.

## Your report

Your final message is the report, under 15,000 characters. Do not write it to a file. In this order:

1. The state: done, or what is handed on.
2. Per finding: what changed, by function and file, the test's `file:line`, and the mutant with the failure it now shows.
3. F2's rendered message for the tuple case, the `NamedTuple` case and the middle case, verbatim.
4. The gate: command, result, assertion total, log path.
5. Anything the code map, D-510 or Appendix C must now say that they do not.
6. The worktree's `git diff --stat`.
