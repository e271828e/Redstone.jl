REBASE of "Placement refuses what the leaf walk cannot rebuild" onto cba55e42. Worktree: /Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_rebased (detached at cba55e42, nothing committed, nothing staged, no stash used). Everything is green, and no choice outside the records was needed.

1. CONFLICTS

Only one: src/build.jl, in the first lines of `_root_input_cell`.
- Master (78d5d742) had the new signature, with `consumer_types::Vector{Any}` passed in and the in-body generator over `decls` and `face` removed. The prototype had `_walked_type(T, P_F)` with an early `return P_F` on `nothing`, written above the old generator.
- Resolution: I kept master's signature with no generator, and took the prototype's three lines (the `_walked_type` call, its two-line comment and the early return) ahead of master's unchanged `all(...)` line.
- `pinning_consumers` applied cleanly. Master did not touch it.

src/assembly.jl and test/test_build.jl applied cleanly over f627fd31. The per-entry loop in `classify_tier` sits far from `_declared` and the `Group` wire methods, and the patch's test_build.jl hunks sit away from `DECLARATION_LAYER`. The other seven files also applied cleanly.

2. CHANGES BEYOND CONFLICT RESOLUTION

One line: the `:scalar_bound` message now ends `(§8.2, D-263, D-506)`. That is step 2.
- The new arm of `WalkingFaceAtFrozenEntry` cites `(§6.1, §8.2)` and no decision, so it got no D-506.
- No rendering assertion pins either citation, so no test changed.

3. TOTALS (all under the sandbox flags except the examples runner)
- Routed subset (declare assembly build diagnostics leaves show descriptor readers conditions trim linearize): 4597 of 4597, the same as the predecessor's subset4.
- Gate: 11645 of 11645 in 10m51s. That is the baseline of 11602 plus 43: the predecessor's +41 and the two rendering assertions.
- Examples (`julia --project=examples -e 'using Pkg; Pkg.test()'`, after one `Pkg.instantiate()` in examples/test): 344 of 344.
- Dual sweep, in the subset and in the gate: 158 covered, 63 skipped, 118 refused at nominal. Unchanged.

4. MUTANTS (r_mutants.py is mutants.py with only WT pointed at the rebased worktree)
Every one of the sixteen anchors matched exactly once on the rebased tree, so none was re-anchored. M10 to M12 keep their text: the conflict changed only the lines around M10's anchor, not the anchor. After the run I checked that the tree is unmutated and the D-506 edit is still in place. Failure counts equal the predecessor's.
- M0 unmutated: GREEN
- M1 `_stored_mutable` -> `ismutabletype(P)`: RED (1 failed, 3 errored)
- M2 `_mutable_position` reads `ismutabletype`: RED (1 failed, 1 errored)
- M3 `retype` reads `ismutabletype`: RED (3 errored)
- M4 `isconcretetype` guard dropped: RED (1 errored)
- M5 `_walked_type` rethrows: RED (4 errored)
- M6 `_accepts_wire` admits where no walked type exists: RED (1 failed, 1 errored)
- M7 walk branch -> `elseif false`: RED (2 errored)
- M8 `!_is_marker(P)` dropped: RED (1 errored)
- M9 tier test dropped: RED (1 errored)
- M10 `_root_input_cell` calls `retype` (sits in code 78d5d742 reshaped; anchor unchanged): RED (1 errored)
- M11 no consumer pins where no type walks (sits in code 78d5d742 reshaped; anchor unchanged): RED (3 failed, 1 errored)
- M12 `pinning_consumers` calls `retype` (sits in code 78d5d742 reshaped; anchor unchanged): RED (4 errored)
- M13 linearize's `u` tap calls `retype`: RED (1 errored)
- M14 `:scalar_bound` message arm removed: RED (1 failed)
- M15 new `WalkingFaceAtFrozenEntry` arm removed: RED (1 failed)
- M16 widening clause removed: RED (1 failed)
As in the predecessor's script, the mutant runs use `--project=test --startup-file=no` and not the full sandbox flags.

5. COST (r_w06_cost.jl is an unchanged copy of w06_cost.jl, since no path needed changing; output in r_w06_cost.out; all at (Float64, ProbeDual))
- flight_modes, 33 components:
  - warm build, best of 5: 8.5 ms (9.4 before)
  - `mutable_position` as built: 9.8 μs over 158 placed cells, about 0.12%
  - the walk's `:scalar_bound` test: 5.9 μs over 46 continuous entries, about 0.07%
- Fleet of ten, 330 components:
  - warm build: 117.1 ms (648 ms before 78d5d742)
  - `mutable_position` as built: 97.9 μs over 1580 cells, about 0.08%. Most of this cost was already there at the tip; the storage read is only part of it.
  - the walk test: 59.5 μs over 460 entries, about 0.05%
- The first-build figure (w07, +0.4%) was not rerun. It was not asked for.

6. CODE_MAP.MD ENTRIES AS WRITTEN (design/code_map.md, the only file I edited under design/; check_refs and check_rows pass)

src/assembly.jl, appended to the `classify_tier` bullet after "…each input entry read under its top `NoFeedthrough` (§8.2).":
"Its `:scalar_bound` arm, on the continuous tier alone, refuses an unpinned entry whose type parameters cannot follow the scalar, tested at the marker (D-506)."
I placed it as its own sentence and did not put it inline as proposed. Inline, it would have fallen under the bullet's "all on both tiers". I also added D-506 to the file's Spec list; the proposal did not mention that for this file.

src/build.jl, appended to the `pinning_consumers` bullet:
"A root input no type walks from keeps its declared type in `_root_input_cell`, and its concrete entries pin it (D-506)." I added D-506 to the Spec list.

src/diagnostics.jl, a new bullet after the mark's arms:
"`IllegalPortType`'s `:scalar_bound`, whose message names two cures, a bound widened to `Real` and `Pinned`, and `WalkingFaceAtFrozenEntry`'s arm for a pinned producer no type walks from at an abstract entry that walks, read off the payload (D-506)." I added D-506 to the Spec list.

src/leaves.jl:
- First bullet, added: "`mutable_position` reads `_stored_mutable`, a mutable type or a static array stored in one (D-506)."
- The `retype_entry` sub-bullet now reads: "…sits over `retype`, which replaces each `Float64` position by the scalar and pins a mutable type's parameters, a static array stored in one included (D-263, D-506). An entry that is no type passes through it as written, for the walk's refusal in assembly.jl (§8.2). `_walked_type` is `retype`, or `nothing` where a bound among the parameters refuses the scalar. The structure walk's `:scalar_bound`, `_root_input_cell`, `pinning_consumers`, linearize.jl's `u` tap, `_accepts_wire`'s abstract arm and `WalkingFaceAtFrozenEntry`'s message read it." The last reader comes from report 3's arm.
- "The wire relation `_accepts_wire`, with its abstract arm, which refuses a producer with no walked type (D-236, D-506)."
- I added D-506 to the Spec list.

src/linearize.jl: no change, as proposed.

7. FINAL PATCH
/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_probes/walk_refusals_rebased.patch
- 598 lines, equal to `git diff` in the worktree.
- `git apply --check -R` passes in the worktree. A forward `git apply --cached --check` on a temporary index read from cba55e42 also passes.
- Files (11): design/code_map.md, src/assembly.jl, src/build.jl, src/diagnostics.jl, src/leaves.jl, src/linearize.jl, test/imports.jl, test/test_build.jl, test/test_diagnostics.jl, test/test_leaves.jl, test/test_linearize.jl.

Logs and scripts, all in /Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_probes/: r_subset1.log, r_mutants.py with r_mutants.out, r_gate.log, r_instantiate.log, r_examples.log, r_w06_cost.jl with r_w06_cost.out.
The notes are appended under the last heading of /Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_notes.md.

8. NOT SETTLED BY THE RECORDS (I left all three alone)
- D-506's rationale (design/log.md) says the checks add "about 0.01% to a warm build of 330 components". Since 78d5d742 the warm build is 117 ms, not 648 ms, and the walk test is about 0.05% of it. Whether the log should take the new figure is the coordinator's call.
- The docstring line of `IllegalPortType` ("§4.3, §7.1, §8.2, §13.5, D-215, D-237, D-243, D-265, D-316: …") now names the walked-entry refusal but not D-506. The same holds for `WalkingFaceAtFrozenEntry`'s docstring ("§6.1, §8.2: …, or a pinned producer no type walks from…"). Step 2 asked only for the message, so I did not add D-506 to either. Adding it would be a one-word change in each.
- The new message arm of `WalkingFaceAtFrozenEntry` cites no decision. The spec's Appendix C puts D-506 on that direction, so the arm could take `(§6.1, §8.2, D-506)` if wanted.
