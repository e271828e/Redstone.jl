# Exact types at staging: the cold review's report

By an independent high-tier reviewer, on 2026-12-21, over design `918627cf` and
code `3449c576`, base `dc9a7427`. Written here by the coordinator. The probes
it names are in `../probes/review/`.

## Findings

**F1. The partition fails for a key that is neither a String nor a Symbol.**
`Symbol(key)` in `_typed_position` (`src/dataplane.jl:419`) goes through
`string(key)` for a `Char` (32 B) or a user `AbstractString` (128 B), so a
one-pair call with no finding allocates, on both writers. A `String`, a
`Symbol`, a `SubString{String}`, a `Pair{Any,Float64}` and a
`Pair{Union{String,Symbol},Float64}` allocate nothing. §9.8's fifth budget, the
budget sentences of both `stage!` docstrings and D-546's Rationale state the
budget for every key. The prototype's partition probe tried `String` and
`Symbol` keys only. Probe: `partition_keys.jl`. A docs imprecision. Fix: word the
budget for a face given as a `String`, a `SubString{String}` or a `Symbol`.

**F2. The remedy names a cast that throws.** `_staging_remedy`
(`src/diagnostics.jl:1878-1889`) names a cast wherever `hasmethod(convert, …)`
holds, which says that a method exists and not that the conversion succeeds. In
8 of 25 probed cases the named cast throws: `Int64(1.5)`, `Int64(1.0e20)`,
`Int64(NaN)`, `Bool(2)`, `Bool(0.5)` and `Int32(2^40)` (InexactError),
`Float64(1.0 + 2.0im)` (InexactError), and `convert(SVector{3, Float64}, value)`
for an `SVector{2,Float64}` (DimensionMismatch). Before the increment these got
"does not convert". The other cases are sound, and the register matches §9.5's.
A hidden pair holding a value of another type, such as `Pair{String,Any}("a",
1)`, gets the cast remedy alone. Probe: `remedy.jl`. A defect in a message, low,
and a missing test. Fix: name the cast only where it is known to succeed, or
write "a value of the declared type, such as `Float64(4)`", or try `convert` at
render, which runs user code there. Add a rendering test for `1.5` on an `Int`
face.

**F3. The pin on a device's first `stage!` can pass for the wrong reason.**
`shims()` (`test/test_precompile.jl:59`) counts every MethodInstance of
`stage_writes!`, with or without compiled code. The image already holds one
without: `(…, Nothing, Any)`, whose CodeInstance has no `invoke`. On the tip the
pin passes for the right reason. A mutant that removes the workload's `stage!`
line and plants a code-less MethodInstance for the device route keeps the pin
green while the first `stage!` compiles for 106 ms (`stub_mutant.out`,
`stub_mutant_pin.out`). Contrived, but inference alone leaves such stubs. A weak
test. Fix: count only the instances whose CodeInstance has `invoke` set, which
reads 1 on the mutant and 0 on the tip (`pin_script_compiled.jl`,
`pin_compiled.out`).

**F4. A rule caveat is stale.** `design/rules/code_rules.md:189-194` says that
`stage!` discards a claimed face's write "its value converting". A docs
imprecision. Fix: a write of the declared type to a face a rostered device
claims is discarded into the harness writer's diagnostic cell, never to the
caller, and one of another type is refused at the caller.

**F5. Two sentences on `_condition`'s types are imprecise.** The `map_input`
docstring (`src/bindings.jl:91-94`) says only an integer under `deadzone` or
`expo` changes type, but a `Rational` becomes `Float64` too. The comment at
`src/bindings.jl:162-163` says the result has `float(value)`'s type, but with
neither parameter the value returns unchanged. The code is sound. A nit. Fix: "A
value under `deadzone` or `expo` takes the type `float` gives its datum field,
so an integer becomes a `Float64` and a `Float32` stays one. A value under
neither keeps its field's type." For the comment, "A conditioned result has …".

**F6. No citation of D-546 in `src/`.** The `# Design:` lines of both `stage!`
methods (`src/devices.jl:264`, `src/sim.jl:2342`), of `stage_writes!`
(`src/dataplane.jl:392`) and of `_stage_findings!` (`src/dataplane.jl:423`)
cite neither D-546 nor D-545, and the two `stage!` lines do not list §9.8,
whose budget their docstrings state. A nit. Fix: add them.

## The gates

- `-t auto`: 13 824 assertions in 37 files, all passed, 338.2 s.
- `-t 1`: 13 824 assertions in 37 files, all passed, 326.4 s.

## Found sound

1. The partition apart from F1. Exact `SVector{3,Float64}`, `Any` and `Union`
   key types read 0 B. An `SVector{3,Float32}`, `Some(1.0)`, `nothing`, a
   `Pair{String,Union{Nothing,Float64}}` and an `Int32` on an `Int` face each
   carry a finding. The spec's `Dict` example is right.
2. The raw store. Both checks compare the same `fieldtype(Pair, 2)` with a
   concrete declared type, the build refuses a leaf type that is not concrete,
   and the slow path rebuilds `face => value` from the runtime value. Read, and
   not mutated, because of the trap.
3. D-498's three parks. The first rests on `@async` making both tasks sticky to
   one thread, so its `yield()` is ordered. The other two pass only once a task
   is parked on `cond_wait`, and the 60 s bound only bounds a fault. The
   prototyper's four mutants each turned the file red.
4. The messages apart from F2.
5. `_condition`'s `oftype`, over 848 calls of deadzone and expo in {nothing,
   0.1, 0.1f0, 1//10} and data of eight types at nine levels.
6. The removed tests. Those of `pending`, `peek`, the multi-click, the lying
   `convert`, `LockWitness` and the view's slot and address held properties
   that are gone. Each surviving property is still held.
7. The precompile pin on the tip, apart from F3.
8. The docstrings, comments and annotations against D-546, apart from F1, F5
   and F6. No `peek` or `pending` remains in `src`, `docs/src`, `test` or
   `examples`.
9. Both gates.

## Accepted survivors

- No test pins that a stage waiting on a contended roster lock allocates
  nothing. A deterministic pin would need a parked lock under an allocation
  counter, and the prototype measured it over 1000 parks.
- The code-less MethodInstance mutant of F3, until F3 is fixed.

## Not checked

The prototyper's mutants were read, not rerun. The mutant that drops the type
check, the examples, the Documenter build, the docs battery, `comment_check.jl`,
a face name holding a NUL, and third-party string keys were not run.
