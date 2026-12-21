# Cold review of exact staging: working notes

## Milestone 1: setup and reading
- Worktree `review` detached at 3449c576, root Manifest copied.
- Gate at -t auto launched in background -> gate_auto.out.
- Read: notes, code_rules.md, src diff, test diff, §9.8 fifth budget, §11.4 shim and sites, D-546.
- Candidates to probe:
  - key types: SubString, Char, custom AbstractString -> Symbol(key) may allocate on a clean call (partition).
  - _staging_remedy: cast that throws (Float64 -> Int non-integral, SVector length mismatch, Int -> Bool 2).
  - precompile pin: why the harness workload line covers the device route MI; does the count miss native compile.
  - _condition: oftype across deadzone/expo and data types.

## Milestone 2: gate -t auto, partition, remedy, precompile pin
- Gate -t auto: 13824 assertions, all passed, 37 files, 338 s, exit 0 (gate_auto.out).
- partition_keys.out: Char key 32 B clean, custom AbstractString key 128 B clean, both writers. Outside the partition.
  SubString, Symbol, Pair{Any,Float64}, Pair{Union{String,Symbol},Float64}: 0 B. Values Some, nothing, Union pair, SVector{3,Float32}, Int32: findings.
- remedy.out: 8 cases where the named cast throws (Float64->Int 1.5/1e20/NaN, Int->Bool 2, Float64->Bool 0.5, Int->Int32 2^40, Complex->Float64, SVector length).
- first_stage_mis.out: device-route MI of stage_writes! is in the image with invoke set, present right after `using`; attach! adds none. The (Nothing, Any) MI sits in the image without code: an MI count cannot tell code from a stub.
- Gate -t 1 launched -> gate_t1.out.

## Milestone 3: gate -t 1, condition, precompile pin mutant
- Gate -t 1: 13824 assertions, all passed, 37 files, 326 s, exit 0 (gate_t1.out).
- condition.out: 848 calls over deadzone/expo in {nothing, 0.1, 0.1f0, 1//10}, 8 data types, 9 levels: result type always float(value)'s under a parameter, value's own otherwise. map_input docstring false for a Rational datum (becomes Float64).
- stub_mutant.out / stub_mutant_pin.out: mutant_tree drops the workload's harness stage and plants a code-less MI of the device route. First stage! compiles 106 ms, pin script prints 0: passes for the wrong reason.
- pin_compiled.out: counting MIs whose CodeInstance has invoke set gives 1 on the mutant, 0 on the tip.

## Milestone 4: delta e454a00e / dab9700d
- Worktree moved to e454a00e (src identical to fix/tip).
- remedy2.out: no named cast throws among Base reals; a ForwardDiff.Dual on a Float64 face gets `Float64(Dual...)`, which throws MethodError.
- pin_fix.out: new shims() gives 1 on fix/mutant, 0 on fix/tip; stub_mutant_fix.out: 101 ms compile on the mutant.
- ci_chain.out: newest CodeInstance sits at the head; an invalidated one keeps invoke set with a finite max_world.
- pin_invalidated.out: after invalidating the image's shim (Base.isempty method), the fixed pin prints 0 while 26.5 ms compile; a predicate that walks the chain for owner nothing, max_world typemax and invoke set prints 1, and gives 0 on tip, 1 on mutant.

## Milestone 5: 790071d9
- pin_790.out: pin 0 on tip, 1 with invalidation (27 ms compile).
- remedy3.out: no named cast throws; Dual, SVector{2,Float32} and 1.5 on Int get the plain fallback.
- Worktree review removed.
