# R8 revision: the chain's miss is now a private exception

Ruling R8 is in place in the worktree `/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value`, and the gate is green at **11307**. Nothing is committed and the real tree was not touched.

## The catch decision

**It is a local check, `_passes_chain(err) = err isa ProbeValueMiss || _passes_frame(err)`, not part of `_passes_frame`.** `_passes_frame` serves every user-code frame, so adding the miss there would let one escaping an author's declaration pass `invoke_declaration` unframed and reach the user as a private type.

## Hunks that changed (worktree line ranges)

**`src/declare.jl`**
- **932–951:** the section comment now names the miss.
- **940–946:** `struct ProbeValueMiss <: Exception` with fields `reason`, `inner`, `cause::Union{Nothing,Exception}` and `observed`. It is not a `Diagnostic`.
- **948–951:** `_passes_chain`.
- **The chain's three catches** now call `_passes_chain` instead of `_passes_frame`:
  - the `P()` catch in the struct arm, ~979;
  - the catch in `synthesize_probe_value`, ~996;
  - the catch in `_refusing`, ~1009.
- **`synthesize_probe_value`, ~982:** the type check throws `ProbeValueMiss(:wrong_type, P, nothing, typeof(value))`.
- **`_refusing`, ~1010:** throws `ProbeValueMiss(:refused, P, err, nothing)`.

**`src/build.jl` 443–465 (`cell_layout`):** the catch reads `err isa ProbeValueMiss` and builds `MissingProbeValue(face = face, declared = declared, reason, inner, cause, observed)` from it. The comment is reworded. The `UserCodeFraming` arm is unchanged.

**`src/diagnostics.jl` 818–851 (`MissingProbeValue`):**
- `face::Symbol` and `declared::Any` lose their `Nothing` union and their defaults.
- The faceless head of the message is gone.
- The docstring says `cell_layout` builds it from the chain's miss.

`UserCodeFraming` is unchanged.

**`test/test_diagnostics.jl`:** the faceless `MissingProbeValue` occurrence in the kinds list and its rendering assertion are removed. Every other occurrence already passed `face` and `declared`.

**`design/code_map.md`:** the `src/declare.jl` entry names `ProbeValueMiss` and `_passes_chain`. The `src/build.jl` entry says `cell_layout` turns `ProbeValueMiss` into `MissingProbeValue`.

**`test/test_build.jl`:** no change was needed, since its tests reach the miss only through `build`.

## Runs

- **Routed set** (`declare assembly build diagnostics leaves show descriptor`): 3411 pass, exit 0.
- **Gate**, exact command from `code_rules.md`: **11307 pass, exit 0**.
  - That is **−4 against 11311**, all in `diagnostics` (1141 → 1137): the removed faceless occurrence and its rendering assertion.
  - Every other file is unchanged.
  - `Dual` sweep: 147 covered, 63 skipped, 110 refused, the same as before.

## Mutants

Each mutant ran in one process against a green control.

| Mutant | Edit | Result |
|---|---|---|
| M00 | control, no edit | GREEN |
| M09 | no type check | RED (error 1) |
| M11 | refusal rethrown raw | RED (error 1) |
| M15 | `inner` not carried into the diagnostic | RED (fail 3) |
| M16 | `cause` not carried | RED (fail 2) |
| M17 | `observed` not carried | RED (fail 1) |
| M30, new | the outer `synthesize_probe_value` frames the miss as an author's throw | RED (error 1) |
| M31, extra | the struct arm's `P()` catch frames the miss | GREEN |

- **M24 is retired.** The faceless message arm it mutated no longer exists, so that pin can no longer fail.
- **M31 is a named survivor.** No fixture has a `P()` whose body calls into the chain and misses. The same holds for `_refusing`'s catch, since no constructor in the tests reaches the chain. Killing it would take one fixture: a struct whose `P()` calls `probe_value` on a type that misses, with the test asserting a `MissingProbeValue` on that inner type. I did not add it because the ruling says not to widen the change.

## §9.3 draft: changed sentences only

None. The draft never mentioned how the miss leaves the chain. Its sentences on `MissingProbeValue` (collected, naming the face, the declared type, the inner type, the remedies and the cause) and its quoted message all still hold.

## Not run

Only the mutants listed above were rerun. I did not rerun the path mutants (M28, M29) or the full mutant set, since R8 does not touch the code they mutate.

## New files

All in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value_probes/`:
- `p07e_list.jl` and `p07e_mutants.log`
- `run_routed3.log`
- `gate_r8.log`

The notes file `/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value_notes.md` is updated with this revision.

