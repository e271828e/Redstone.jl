D-507 citation sweep: done. The worktree is still detached at `ed4bb5ed` with the diff unstaged. No commit, stash, branch or `design/` edit. Notes: end of section 8 of `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_notes.md`.

**Citations changed** (file:line in the worktree, old → new):
- src/build.jl:154 (`_embed` docstring) — (§7.1) → (§7.1, D-507)
- src/build.jl:391 (placement comment) — (D-237) → (D-237, D-507)
- src/build.jl:483 (lift comment) — no citation → (D-507)
- src/declare.jl:998 (section header) — (§9.3, D-501) → (§9.3, D-501, D-507)
- src/declare.jl:1022 (`zero` comment) — (§13.2) → (§13.2, D-507)
- src/descriptor.jl:307 (`_kind_marker`) — (D-237, D-433) → (D-237, D-433, D-507)
- src/diagnostics.jl:835 (`MissingProbeValue` docstring) — §9.3, D-501 → §9.3, D-501, D-507
- src/diagnostics.jl:935 (`IllegalPortType` docstring) — …D-316, D-506 → …D-316, D-506, D-507
- src/diagnostics.jl:1293 (`_probe_value_frame` comment) — no citation → (D-501, D-507)
- src/leaves.jl:4 (header, static array as a struct) — no citation → (D-507)
- src/leaves.jl:9 (header, rebuild with `new`) — (§7.1) → (§7.1, D-507)
- src/leaves.jl:17 (function type) — (§13.9, D-433) → (§13.9, D-433, D-507)
- src/leaves.jl:71 (`leaf_names`) — (D-276) → (D-276, D-507)
- src/leaves.jl:86 (`_named_parts`) — no citation → (D-507)
- src/leaves.jl:97 (`_unstored_primitive`) — (§4.3) → (§4.3, D-507)
- src/leaves.jl:105 (`unstorable_position`) — (D-237) → (D-237, D-507)
- src/leaves.jl:139 (`_rebuild_expr`) — (§7.1) → (§7.1, D-507)
- src/linearize.jl:198 (`# Design:` header) — D-428 → D-507
- src/linearize.jl:361 (default-point lift) — (§7.1, §14.10) → (§7.1, §14.10, D-507)
- src/readers.jl:496 (`resolve_leaf`) — (§14.4, D-276) → (§14.4, D-276, D-507)
- test/fixtures.jl:1974 (`Pose3`) — (§13.9, §14.4) → (§13.9, §14.4, D-507)
- test/test_build.jl:749 (`WithDefault`) — (D-501) → (D-507)
- test/test_build.jl:781 (`FloatOnly`) — (§7.1) → (§7.1, D-507)
- test/test_build.jl:826 (`CharTag`) — (§4.3) → (§4.3, D-507)
- test/test_build.jl:842 (`SizedPair`) — (§4.3, §8.2) → (§4.3, §8.2, D-507)
- test/test_build.jl, SizedPair testset title — (§4.3, §8.2, D-237, D-506) → (…, D-506, D-507)
- test/test_build.jl, "each kind the framework values" title — (§9.3, D-501) → (§9.3, D-501, D-507)
- test/test_build.jl, comment ending "leaf for leaf" — (§7.1) → (§7.1, D-507)
- test/test_build.jl, "a struct with no method is a miss" title — (§9.3, D-501) → (§9.3, D-507)
- test/test_build.jl, "author's method or a number's `zero`" title — (§9.3, §13.2) → (§9.3, §13.2, D-501, D-507)
- test/test_build.jl, `:primitive` placement title — (§4.3) → (§4.3, D-507)
- test/test_diagnostics.jl:1255 (wrapper comment) — (§9.3, D-501) → (§9.3, D-507)
- test/test_diagnostics.jl:1362 (`:primitive` comment) — (§4.3) → (§4.3, D-507)
- test/test_leaves.jl:71 (`Bits16`) — (§4.3) → (§4.3, D-507)
- test/test_leaves.jl:78 (`ZeroArgPair`) — (§7.1) → (§7.1, D-507)
- test/test_leaves.jl:209 (`SVector{2,Matrix}`) — (D-237) → (D-237, D-507)
- test/test_leaves.jl:225 (`SizedVector`) — (D-237) → (D-237, D-507)
- test/test_leaves.jl:240 (function type) — (§13.9, D-433) → (§13.9, D-433, D-507)
- test/test_leaves.jl:305 (store calls no constructor) — (§7.1) → (§7.1, D-507)
- test/test_leaves.jl:417 (static array's parameters) — (§8.2) → (§8.2, D-507)
- test/test_linearize.jl:67 (`BoundedPair`) — no citation → (D-507), after "a struct to the selectors"
- test/test_linearize.jl, lift testset title — (§14.10, §7.1) → (§14.10, §7.1, D-507)
- test/test_linearize.jl:544 (`FieldVector` root input) — (§14.4) → (§14.4, D-507)
- test/test_readers.jl:286 (`FieldVector` and `SArray` steps) — (§14.4) → (§14.4, D-507)

**Left as they were:**
- D-237, D-263 and D-506 where they rule alone.
- Message strings and the tests that assert them: they cite sections only, and changing them would change rendered text.
- Added comments that carry no citation and state no D-507 ruling.

Seven comment and docstring blocks were reflowed to width after the edits. `rg 'D-428|D-503|D-505' src test ext` now finds nothing.

**`test/imports.jl`:** `unstorable_position` now sits between `unblock!` and `wait_deadline!`.

**Routed run** (same file list, gate flags): 4613 of 4613, exit 0; sweep 158/63/118. Log: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_probes/rb_routed2.log`.

**Patch** `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors.patch`:
- SHA-1 `ad63240619dc11dc728968545618675cf597aecd`
- 15 files changed, 503 insertions(+), 651 deletions(-)
- `git apply --check -R` in the worktree passes.
