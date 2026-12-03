The citations now name D-505 for the vararg rule, and `build` and `diagnostics` pass under the gate's flags: build 555 of 555, diagnostics 1164 of 1164, exit 0. The Dual sweep is unchanged at 156 covered, 63 skipped, 118 refused. I skipped the battery, as you said. Nothing is committed.

Hunks changed in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value_x1`:
- **`src/declare.jl`:**
  - The section header now reads `# --- probe values (§9.3, D-501, D-503, D-505) ---`, at the same width as base.
  - The comment on `_states_default` ends "so `@kwdef` serves (D-505)".
  - The fallback arm's comment still cites D-503 for the unparameterized name's branch.
- **`test/test_build.jl`:**
  - The vararg testset's name ends `(§9.3, D-505)`.
  - The comment above the `Vec3`/`Flat3`/`Halved` fixtures cited D-503 for the vararg rule, so I changed it to D-505 as well. You didn't list it, but it is a citation of the vararg rule. The other D-503 citations, all for the name's branch, stay.
- **`design/code_map.md`:** declare.jl's bullet now ends "name's (D-503, D-505)", and its Spec line adds D-505. I left diagnostics.jl's bullet and Spec line alone, since nothing there is about the vararg rule.

The log is `/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value_x1_probes/routed4.log`, and I added this step to `notes.md` in the same folder.
