The fix is rebased onto 6d9f7c47 and all runs pass. The rebase changed one thing in the tests.

**What the rebase changed**
- `git apply -3` applied all five files cleanly. I unstaged the changes with `git reset -q` so `git diff` would see them.
- **`test/test_build.jl`:** I dropped `Pose3` from the cures loop. Under the new strict probe-value rule, a `Pose3` root input has no probe value: 6d9f7c47 has a test pinning that `Pose3` is `MissingProbeValue :no_method`. So the cures could not build there. `Pose3` stays in the refused root shapes, which fail before any probe value is read.
- **The four renderings:** I reran the probe with probe-value methods defined in the probe process (d1_messages_rebased.out). The four renderings are word for word the same, so every sentence still holds, and both cures build at both activations at each raiser.
- **The code map:** my three sentences still fit the entries 6d9f7c47 rewrote. No clause is duplicated, and every reader named still calls `_walked_type`.
- **One sentence of 6d9f7c47's own** reads oddly: "A static array's walk as any struct's do (D-507)", in the leaves.jl entry. I left it, since it is not mine.

**Totals, under the sandbox flags**

| Run | Result | `Dual` sweep |
|---|---|---|
| Routed subset | 4627 of 4627 | 158 covered, 63 skipped, 118 refused |
| Gate | 11675 of 11675, 11m25s | 158 covered, 63 skipped, 118 refused |
| Examples | 344 of 344 | — |

**D1 mutant** (old producer-based condition restored): red, with two failures at test_diagnostics.jl:1494 and :1503.

**Patch:** /Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_fix_probes/walk_refusals_fix2_rebased.patch
- 227 lines, the same five files, 68 insertions and 48 deletions.
- `git apply --check` passes on a clean export of 6d9f7c47.
