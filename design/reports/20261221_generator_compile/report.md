# The generators' compile cost per signature

An audit of the `@generated` functions of `src/` and `ext/` for one
compile-cost trap, made on 2026-12-21 by a high-tier agent at the user's
request, on a worktree at `b6891594`. It edited and committed nothing. The
coordinating session checked its two code facts against the tree and filed
this record. The trap was found beside the drain's compile, and its first two
instances were fixed in `b6891594`
(`design/increments/20261221_drain_compile/notes_drain_compile.md`, "Found
beside the increment").

The user was working on the machine while the probes ran, with the display
on. Each figure says how many fresh processes it comes from. Section 4 says
which differences sit inside their spread.

## 1. Verdict

**One helper has the exact trap: `_bundle_expr` (`src/executor.jl:122`).** Its
`map(BN) do field` captures the state type `XT`. It serves the five bundle
generators and hits four of them; the update entry passes a constant
`Nothing`. It costs 6 ms per distinct continuous state type, plus about 2.5 ms
for each further bundle length. That is 7 to 12 ms on the three models of
`design/reports/20261001_compile_cost_reeval/report.md`, too little to see end
to end. It is about 550 ms of 10.0 s on a model with 64 distinct state types.

**A second cost is larger, and it is not a closure.** The four expression
builders in `src/leaves.jl` are declared `(::Type{P}, …) where {P}`, so Julia
compiles each one again for every type it walks. They cost 122 to 130 ms on
the earlier report's models, and 550 to 1200 ms on two models of distinct
types.

Measured end to end, fixing both saves 0.10 to 0.16 s on the earlier report's
models (2 to 5 %). It saves 1.1 s of 10.0 s and 1.7 s of 19.0 s on the two
models of distinct types (11 % and 9 %).

## 2. Every generator and helper

`src/` has 42 generators, not 43: the hit at `table.jl:24` is a comment.
`ext/` has none. All 42 were called directly, without compiling what they
emit, on signatures new to the process, once at a fixed tuple width and once
with a new width per signature. Julia compiles the generators themselves
once, on `Vararg{Any}`, so only what they call can compile again.

### Models

| Model | Content |
|---|---|
| small | 10 components, 5 types (the earlier report's) |
| repeated | 128 components, 2 types (the earlier report's) |
| distinct | 64 components, 64 types (the earlier report's); its 32 bodies share one state type |
| states | new: 64 components, 64 types, each with its own state type, a mode and an event |
| structs | new: `states`, and each component also publishes its own struct type |

`states` and `structs` are deliberate worst cases. A real large model should
fall between `distinct` and these.

### Affected

"Alone" is the generator called by itself. "Whole" is `precompile` of the
generated function. Each figure comes from three fresh processes, with five
new types after a warm-up. Each process's median was taken and the lowest is
given; the three agreed within 10 %. R1 rewrites `_bundle_expr`, and R2 the
four builders (section 3).

| Generator | Alone, now → rewritten (ms) | Whole, now → R1 → R1+R2 (ms) | New signatures: small / repeated / distinct / states / structs |
|---|---|---|---|
| `make_bundle`, stage, `executor.jl:140` | 6.0 → 0.0 | 17.4 → 11.2 → 3.3 | 7 / 3 / 96 / 64 / 64 |
| `make_bundle`, `x_deriv`, `:148` | 5.8 → 0.0 | 17.0 → 11.0 → 3.2 | 2 / 1 / 32 / 64 / 64 |
| `make_bundle`, event, `:213` | 5.8 → 0.0 | 17.0 → 11.2 → 3.3 | 0 / 0 / 0 / 64 / 64 |
| `make_handler_bundle`, `:223` | 5.8 → 0.0 | 16.8 → 10.9 → 3.1 | 0 / 0 / 0 / 64 / 64 |
| `reconstruct`, `leaves.jl:216` | 7.6 → 0.0 | 9.2 → 9.1 → 1.3 | 6 / 3 / 3 / 192 / 192 |
| `flatten!`, `:357` | 6.3 → 0.0 | 7.8 → 7.8 → 1.3 | 0 on all five |
| `flatten_state!`, named, `:372` | 6.3 → 0.0 | 7.8 → 7.8 → 1.3 | 2 / 1 / 1 / 64 / 64 |
| `flatten_state!`, bare, `:402` | 6.3 → 0.0 | 7.8 → 7.8 → 1.3 | 0 on all five |
| `gather_cell`, `table.jl:33` | 7.4 → 4.1 | 9.9 → 9.8 → 6.5 | 3 / 3 / 3 / 1 / 65 |
| `scatter_cell!`, `table.jl:46` | 10.0 → 4.1 | 12.5 → 12.3 → 6.9 | 4 / 4 / 4 / 2 / 66 |

The 4.1 ms left in the last two is `leaf_eltypes` and `leaf_types`. In a real
run `build` usually compiles those first.

**These signature counts are not to be multiplied by the cost.** The compile
is shared: `_bundle_expr` pays per state type and bundle length, the builders
per walked type. The estimates below therefore sum the affected compiles in
Julia's `--trace-compile-timing` output, one run each.

| Helper | small | repeated | distinct | states | structs |
|---|---|---|---|---|---|
| Distinct state types | 2 | 1 | 1 | 64 | 64 |
| `_bundle_expr`, estimated saving (ms) | 12 | 7 | 7 | 546 | 562 |
| `_reconstruct_expr`, new types | 6 | 5 | 5 | 66 | 66 |
| `_flatten_expr`, new types | 4 | 4 | 4 | 2 | 2 |
| `_mreconstruct_expr`, new types | 5 | 5 | 5 | 0 | 67 |
| `_mflatten_expr`, new types | 6 | 6 | 6 | 0 | 68 |
| Four builders, estimated saving (ms) | 130 | 124 | 122 | 553 | 1199 |

### Compiles per tuple width, not per type

| Generator | Cost per new width | Cause |
|---|---|---|
| `map_input`, `bindings.jl:103` | 13 ms | the closure captures `K`, an `NTuple{N,Symbol}` |
| `_store_successor!`, `executor.jl:361` | 7 ms | `Set` of the field-name tuple |
| `scatter_group!`, named, `table.jl:80` | 5.7 ms | `enumerate(Ns)` |
| `_cell_pages`, `dataplane.jl:779` | 3 ms | the closure after `\|>` captures `K`; the width is the number of element-type blocks |

`map_input` costs nothing for a new type at a known width. None of the five
models has a device, so its count there is zero. `_cell_pages` paid 3.3 ms
once per model.

### Clear: 0.00 to 0.02 ms per new signature, at a new width too

- `executor.jl`: `make_bundle` for updates (155), `_project_chunks` (302),
  `_project_walk` (306), `_guard_chunks` (311), `_guard_walk` (315),
  `_fire_chunks` (328), `_fire_walk` (332), `_merge_modes!` (390), `_walk`
  (496), `_walk_at` (499), `_walk_chunks` (518, 519)
- `table.jl`: `gather_group` (60), `scatter_group!` on a bare cell (105, but
  see `_accepts` below), `_captured_blocks` (134), `_copy_blocks!` (141)
- `dataplane.jl`: `_merge` (393), `_apply!` (412), `_copy_ranges!` (968)
- `trace.jl`: `_record_size` (108), `_store_entries!` (123)
- `readers.jl`: `walk_steps` (477), `_read_entries` (609)
- `conditions.jl`: `_authored_values` (748), `_writes!` (853),
  `_sweep_prefixes` (856)
- `library/junctions.jl`: `resolve_names` (10), `selected_input` (319)
- Helpers `_unrolled` and `_unrolled_tuple`: their callers' closures capture
  no type.

**`_accepts` is clear when types match and costly when they do not.** Its
closure captures only the activation `T`, but the method compiles per
`(P, V, T)`. A `Float64` value embedded in a `Dual` cell costs
`scatter_group!` 26 ms alone. That case did not arise in the five models'
first frame.

## 3. The rewrites tested

The emitted expressions of the original and rewritten generators were
compared on 987 signatures: structs, enums, `Dual`s, nested tuples, empty
types, refused and embedded pairs, and all ten bundle fields. They are
identical. The only differences are the line stamps inside `@inbounds` macro
nodes, which `remove_linenums!` leaves in place.

**R1, `_bundle_expr`:**

```julia
args = Expr[]
for field in BN    # a loop, not a closure over `XT` (code_rules.md, "Source")
    push!(args,
          field === :x ? :(reconstruct($XT, xbuf, entry.x_off)) :
          …            # the other branches unchanged
          throw(InternalInvariant("no source for bundle field $field")))
end
```

**R2, the builders in `leaves.jl`.** They take the type unspecialized and
walk it by index, since `fieldtypes(P)` returns a tuple whose iteration
compiles per length.

```julia
_atom(@nospecialize(P::Type)) = P <: Real || P <: Enum
function _reconstruct_expr(@nospecialize(P::Type), base::Int)
    …
    for i in 1:fieldcount(P)
        child_expr, next_base = _reconstruct_expr(fieldtype(P, i), next_base)
_rebuild_expr(@nospecialize(P::Type), args::Vector{Expr}) = …
function _flatten_expr(@nospecialize(P::Type), @nospecialize(value_expr), base::Int)
function _mreconstruct_expr(@nospecialize(P::Type), eltypes::Vector, bases::Vector{Int})
    # its comprehension over `fieldtypes(P)` becomes a `push!` loop
function _mflatten_expr(@nospecialize(P::Type), @nospecialize(value_expr), eltypes::Vector, bases::Vector{Int})
```

**R3, an extra beyond the question.** It gives `leaf_types`, `leaf_eltypes`
and `_accepts` the same treatment, and builds `map_input` in a loop. `build`
calls the first three as well, so part of this saving is not the generators'.

The full text is in `harness/patch_trees.py`. The diffs are 26 changed lines
for R1, 57 for R1+R2 and 91 for all three, counting removed and added lines.

**Tests.** 16 test files ran under the gate's flags on the R1+R2 tree and on
the R1+R2+R3 tree. Each passed 5071 of 5071 assertions. This is not the full
gate, which `design/rules/code_rules.md` requires for a change to `leaves.jl`.

## 4. End to end

Time from `build` through the first `step!`, in ms, with models interleaved.

**Patched copies of the tree, five fresh processes each, minimum (maximum):**

| Model | As written | R1 | R1+R2 | R1+R2+R3 |
|---|---|---|---|---|
| small | 3051 (3120) | 3033 (3101) | 2890 (2996) | 2828 (2978) |
| repeated | 3327 (3421) | 3307 (3396) | 3197 (3276) | 3098 (3347) |
| distinct | 6187 (6798) | 6212 (6485) | 6087 (6659) | 5990 (6525) |
| states | 9970 (10708) | 9402 (9777) | 8873 (9150) | 8897 (9135) |
| structs | 19028 (19492) | 18434 (18769) | 17328 (17675) | 17021 (17566) |

**Swapped in through `@eval`, four fresh processes each.** The control
re-evaluates the original text, since the swap itself costs about 0.7 s.

| Model | Control | R1 | R1+R2 |
|---|---|---|---|
| states | 10721 (10878) | 10177 (10229) | 9678 (9794) |
| structs | 19790 (20091) | 19255 (19434) | 18093 (18384) |

- **The largest estimate holds.** For `structs` the trace predicts
  562 + 1199 = 1761 ms. The tree copies measured 1700 ms and the swap
  1697 ms. For `states` it predicts 1099 ms against 1096 and 1042 ms.
- **R1 alone cannot be seen on the earlier report's models.** The differences
  are -18, -20 and +25 ms, inside a spread of 70 to 600 ms.
- On `distinct`, the 100 ms from R1+R2 is also smaller than the spread. It
  agrees with the trace's 129 ms, but this timing alone would not prove it.
- The final state's hash is the same in every variant of a model.
- The runs were interleaved, and medians sit within 2 % of the minima.

**Each further activation pays again**, because the state type at `Dual` is
new. The first `linearize` after the first frame, three processes each,
minimum (maximum) in ms:

| Model | As written | R1 | R1+R2 |
|---|---|---|---|
| small | 1816 (1823) | 1796 (1822) | 1709 (1730) |
| states | 6053 (6116) | 5513 (5591) | 4983 (4992) |

## 5. The agent's recommendation, and what is open

**The agent recommends landing R1 and R2 together.** R1 follows the rule
already written. R2 is the larger saving on every model except `states`,
where the two are equal. If R2 lands, the caveat in
`design/rules/code_rules.md` needs a second sentence: a helper that a
generator calls on a type takes it with `@nospecialize`, not through
`where {P}`. The per-width costs it would leave alone. R3 is optional: it
saved 60 to 310 ms more on four models and nothing on `states`. Nothing is
ruled.

**Not checked:**

- The full gate, the examples package, and run time after the first frame.
  The emitted code is identical, so no change is expected there.
- A real aerospace model. `states` and `structs` are synthetic.
- Models with devices, `trim!`, or the adaptive stepper.
- `linearize` on `structs`, whose port structs cannot hold a `Dual`.

**Other compile costs seen per type, outside the generators.** These are
single-run trace sums on `structs`, 64 types, and some may include compiles
nested in them:

- `place!`, the closure in `cell_layout`: 1.8 s.
- `invoke_probed`: 1.3 s.
- `retype_value`: 0.9 s.
- `_check_derivative`: 0.9 s.
- `_embed_ports`: 0.6 s, and `_check_ports`: 0.5 s.
- Keyword-call wrappers (`Core.kwcall`): 4.4 s over 139 compiles. Which
  functions they belong to was not traced.

A smaller one: `findfirst(==(P), eltypes)` in the two mixed-cell builders
compiles once per new leaf type, such as a user's enum, because `==(P)`
stores the type as a parameter. R2 leaves it.

## 6. Files

`harness/` holds the probes and `results/` their smaller outputs. The four
tree copies the runners expect beside them, `tree_stock`, `tree_bundle`,
`tree_builders` and `tree_walkers`, are not kept: `harness/patch_trees.py`
makes the last three from a copy of the tree at `b6891594`. The compile
traces and the dumps of the emitted expressions, 33 MB, are not kept either.
The three runner scripts were changed in one line each on filing, to find
their own folder in place of a path on the machine that ran them.

| File | What it does |
|---|---|
| `harness/generators_direct.jl` | calls all 42 generators alone on new signatures, at fixed or new widths |
| `harness/marks.awk` | lists what each new signature compiled, from that probe's trace |
| `harness/signatures.jl` | per-signature cost of the affected ones, alone and whole |
| `harness/counts.jl` | new signatures per generator and helper on a model |
| `harness/models.jl` | the earlier report's three models ported to the current API, plus `states` and `structs` |
| `harness/one_frame.jl` | `build` through the first `step!` |
| `harness/activation.jl` | the first `linearize` |
| `harness/exprs.jl` | dumps the emitted expressions for comparison |
| `harness/patch_trees.py` | the rewrites, applied to the tree copies |
| `harness/swap_common.jl`, `swap_control.jl`, `swap_bundle.jl`, `swap_builders.jl` | the `@eval` swaps |
| `harness/run.sh`, `matrix.sh`, `final.sh` | the runners |
| `harness/categories.py` | sums a compile trace by function |
| `harness/smoke.jl` | checks that the ported models build and step |
| `results/` | `matrix.txt`, `matrix_swap.txt`, `signatures.txt`, `counts.txt`, `activation.txt`, `generators_direct*.txt`, `tests_*.txt` |

After the end-to-end runs one constructor in the `states` and `structs`
fixtures was changed so that `linearize` accepts a `Dual`. The `linearize`
figures use the changed version.
