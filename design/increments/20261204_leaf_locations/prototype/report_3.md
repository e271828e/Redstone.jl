I applied `p07_nospecialize.patch` to the worktree's `src/readers.jl`, and the gate passed.

- **Gate:** 12192 of 12192 assertions, in 12m29.7s. The log is `/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_probes/gate_proto3.log`.
- **Routed run before the gate:** `readers linearize precompile` passed, 683 of 683 (`/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_probes/run5.log`).
- **`git diff --stat` last line:** `13 files changed, 521 insertions(+), 160 deletions(-)`.
- **Cold-path callers:** `_state_location(decl::Decls, layout::Layout, ci::Int, chain::Tuple)` still specializes on the chain's type only to pass it on to `_location`. No other cold-path caller does. I left it unchanged, since no test needs the change.
- **Notes:** milestone M5 is appended to `/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_notes.md`.
