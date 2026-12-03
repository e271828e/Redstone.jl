N1 is fixed in the same worktree, uncommitted: a lift frame now always carries a non-empty spelling, so it can no longer read as a `T()` frame. `build` and `diagnostics` are green, and the mutant that drops the fix goes red.

I kept the placeholder approach you suggested. No cleaner way met the constraints: without a new field, and with `fn` kept as the descriptor's `function`, the spelling is the only thing that tells the lift's frame apart.

**Placeholder text:** `<shows nothing>`

**Hunks:**
- `src/declare.jl` 1128–1135: `_value_spelling` keeps the spelling in a local and returns `isempty(spelling) ? "<shows nothing>" : spelling`. The comment now says the spelling is never empty because the lift's frame is told apart by it.
- **Other callers:** `invoke_probed` reaches `_value_spelling` only through `_inputs_spelling`, and only when the bundle has a `u`. Those frames have `inner === nothing`, so the discriminator never reads them. A `u` whose `show` prints nothing now shows "inputs <shows nothing>" instead of being dropped from the message, which is better.
- `test/imports.jl` 54: adds `_value_spelling`.
- `test/test_build.jl` 808–814: fixture `QuietOnly{T}`. Its constructor accepts `Float64` alone, and `Base.show(::IO, ::QuietOnly) = nothing`.
- `test/test_build.jl` 1028–1032: in the lift testset, `Probed{QuietOnly{Float64}}` built at `(Float64, ProbeDual)` gives `UserCodeFraming` with `face === :in`, `fn == "QuietOnly"`, `inner === QuietOnly{ProbeDual}` and `inputs == "<shows nothing>"`.
- `test/test_diagnostics.jl` 1380–1388: two new assertions.
  - `_value_spelling(QuietOnly{Float64}(0.0)) == "<shows nothing>"`.
  - A frame carrying that spelling renders as the lift's. The rendering uses `inner = Some{Float64}`, because a test-module type prints with a module prefix that depends on where it is printed.

**Routed runs** (same flags as the gate): build 512 of 512 (+2 over my last report) and diagnostics 1163 of 1163 (+2). The Dual sweep still reads 152 covered, 63 skipped, 115 refused. I did not run the gate or the examples, as you asked.

**Mutant N1** (the line back to plain `spelling`, run on a copy outside the worktree): **red**, with 1 failure in build and 2 in diagnostics, all three on the new assertions. The worktree has no mutant left in it.

Files are in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value_fix_probes/`:
- `routed_n1.log`
- `mutant_n1.sh`
- `mutants/N1.diff`
- `mutants/N1.log`
