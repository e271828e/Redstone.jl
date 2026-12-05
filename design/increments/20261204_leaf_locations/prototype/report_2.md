All five checks are done; the gate and the examples runner are green. One fix is left for you to rule: for check 2 the cause is not one the precompile workload can cure, so I wrote a different fix as a patch and did not apply it.

**1. R7, the message: done.** `_unseedable_clause` in `src/diagnostics.jl` now reads:
- With a step: "`FixedField{Float64}` fixes the type of `.c`, which stays as declared at the seeded scalar, so it takes no seed — a seed enters a `Float64` leaf a type parameter carries to the scalar (§14.10)".
- Without a step, in the same voice: "`UnitFV` fixes the type of root input `in`, which stays as declared at the seeded scalar, so no leaf of it takes a seed — a seed enters a `Float64` leaf a type parameter carries to the scalar (§14.10)".
- The payload is unchanged. The rendering cases in `test/test_diagnostics.jl` (the block at about line 1465) are updated.

**2. R5, the slower first `gather`: cause found, and it is not a missing precompile line.**
- **Cause.** `_location` and `_leaves_before` specialize on the cell type. So the first location of each new cell type compiles its own copy, about 68 ms on the wide bundle.
- **Evidence** (`p07_location_warm.jl`, results in `p07_location_warm.out`, all on the prototype in fresh processes):
  - Warming `_location` on an unrelated type first leaves the first gather at 0.235 s.
  - Warming it on the wide cell itself drops the first gather to 0.169 s, against master's 0.179 s.
- **Why no precompile line.** Specialized code compiled in the workload would not cover new cell types.
- **Candidate fix.** `p07_nospecialize.patch` puts `@nospecialize` on both functions' type and chain arguments. In a scratch copy with it applied:
  - first gather 0.178–0.208 s over three fresh processes;
  - first read of a new sub-value 0.008 s, down from 0.027 s;
  - the `precompile`, `readers` and `linearize` testsets 683 of 683.
- It is not applied to the worktree; that is yours to rule.

**3. R14: added.** Fixture `TupleStore` and the test at `test/test_readers.jl:235`. It reads `t[1]`, `t[2][1]` and `t[2]` on an `s` field, through the compiled reader and by hand. `readers diagnostics build` ran 2245 of 2245.

**4. The examples runner: pass.** Longitudinal 344 of 344, exit 0. Log: `examples.log`.

**5. The gate: pass.** 12192 of 12192 in 12m28.7s, against 12023 at the tip. Log: `gate_proto2.log`.

**Touched this round:**
- `src/diagnostics.jl`, `test/test_diagnostics.jl`, `test/test_readers.jl`;
- in the probes directory: `p07_location_warm.jl`, `p07_location_warm.out`, `p07_nospecialize.patch`, `run4.log`, `examples.log`, `gate_proto2.log`;
- the notes file gained milestone M4.

Files are in /Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_probes/:
- p07_nospecialize.patch
- p07_location_warm.out
- gate_proto2.log
