All four checks are done and the gate is green at 11944 assertions. The shape is unchanged. One finding: the foreign-`Dual` message clause misfires in the `Vector{Any}` case (check 2).

**1. The nested-`Dual` case (R2b): it holds.**
- Probe `condition_entry_probes/p5_nested_dual.jl`, log `p5_nested_dual.log`.
- Redstone builds a `Model` at `TN = Dual{OuterTag, Dual{InnerTag,Float64,1}, 1}`.
- A value carrying only the inner tag's `Dual` takes step 3 (target `P`), both at the root input and at an `SVector` state field.
- Both paths land `===` values. Each leaf keeps the inner `Dual` whole (value 1.5, inner partial 2.0), and the outer partials are zero.
- ForwardDiff alone does the same: `convert(TN, inner)` gives `Dual{OuterTag}(Dual{InnerTag}(1.5,2.0), Dual{InnerTag}(0.0,0.0))`.

**2. R2's limit: step 2, and a framed throw, as you expected.**
- Pin: `test/test_conditions.jl:1015`, "a `Dual` its type does not declare reads as a constant, and its conversion is framed (§14.3)". It covers both paths, with a `Vector{Any}` of the activation's `Dual`s into a `StrictPair` root input and into the `SVector` state.
- What the user sees: `UserCodeFraming` with `fn == "convert"` and `inner` set to the declared `Float64` type (`StrictPair{Float64}` or `SVector{2,Float64}`).
  - Root input: the cause is StaticArrays' `ErrorException`, "The constructor for StrictPair{Float64}(::Dual…, ::Dual…) is missing!". My first pin assumed a `MethodError` and was red at :1024 until I corrected it.
  - State: the cause is `MethodError(Float64, (d,))`.
- Finding: in the state case `d` is the activation's own `Dual`, but `_conversion_frame`'s clause still says "a `Dual` of another tag or width than the activation's". The clause tests only that the target type does not hold the `Dual`, so it misreads this case. I left it as built, since the shape is fixed. Narrowing the clause to `Dual`s that are not the activation's scalar would need `T` in the payload or the message.
- Mutant: `mutants/m7_vector_any_step3.sh`, which is M2's substitution (step 2 at the cell's type). Run log `m7_vector_any_step3_b.run.log`. It turns the pin red at :1021: nothing throws, because the hidden `Dual`s convert at `StrictPair{D8}`. The testset also errors at :1015.

**3. S1 pins: in place, and both mutants turn them red.**
- Pin: `test/test_conditions.jl:989`, "a throw inside Base's own conversion is framed too: `InexactError`, a missing constructor (§14.3, §13.2)".
- (a) `1.5` into the `Int` field of `m` and of `s` gives a `UserCodeFraming` with `fn == "convert"`, `inner === Int` and an `InexactError` cause. This holds at resolution and at `compile_plan`, and on a later value in the specialized `apply!` (compiled from `2.0`).
- (b) New fixture `Meters <: Real`, whose only constructor takes a `Float64`. `1` into the root input, `m` and `s` is framed, with `cause.f === Meters` and `cause.args === (1,)`, on both ways. The state is left out because a state leaf cannot hold `Meters`.
- Mutant `mutants/m5_inexact_arm.sh` adds `err isa InexactError` to `_converted`'s catch. Red at :995, errored at :989. The specialized pin stays green: `Authored`'s catch is a separate path, so the arm cannot reach it.
- Mutant `mutants/m6_number_fallback_arm.sh` adds `err.f === L && err.args === (v,)`. Red at :1008. It also turns the foreign-tag testset red at :982 and :979, where a foreign `Dual` into a `Float64` leaf becomes `:unconvertible`.
- Logs are `m5_inexact_arm.run.log` and `m6_number_fallback_arm.run.log`. Both mutants are reverted, and the `src/conditions.jl` stat is unchanged.

**4. The slip:** "S5" was my mistake. I meant S1, S2 and S4. S3 is a plain fact, and no seam is missing from the report.

**Gate:** green, `Redstone | 11944 11944`, 11m51.6s, log `condition_entry_probes/gate_worktree_3.log`. That is 42 more than my report's 11902, all in conditions (367 → 409). An intermediate gate, `gate_worktree_2.log`, ran before I corrected the pin at :1024 and failed 2 assertions there.

**Patch:** `7 files changed, 477 insertions(+), 44 deletions(-)`

**Changes to section 9 (bookkeeping):**
- New fixture in `test_conditions.jl`: `Meters <: Real`, with `probe_value(::Type{Meters})`. It is not a component, so the `Dual` sweep's count is unchanged.
- Two new testsets, at :989 and :1015.
- Mutant scripts m5, m6 and m7 now sit beside m1 to m4, with runners `run_s1.sh` and `run_s1_b.sh`.
- For the log's Rejected list:
  - the `InexactError` arm and the number-fallback arm (M5 and M6, what each turns red);
  - the `Vector{Any}` limit of `_carries`: a hidden `Dual` reads as a constant, and its throw is framed.
- If the user wants the clause fixed: the misfiring foreign-`Dual` clause from check 2 is a candidate follow-up in `diagnostics.jl`.
