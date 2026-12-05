# The condition entry's compile latency, 2026-12-05

The cold review of the condition-entry increment measured the first
`compile_plan` of a seven-leaf tree at 20% above its parent
(`increments/20261204_condition_entry/`, section 22). This probe asks where
the rise goes, whether it is paid once per session or once per shape, and
what `Base.@nospecializeinfer` on `_carries` recovers. Every figure is the
median of six runs, each in a fresh process with `--startup-file=no`, the
variants interleaved run by run, on Julia 1.13.3.

| File | What it holds |
|---|---|
| `p_latency.jl` | the probe: a `Model` at `Dual{Nothing,Float64,2}` with a `FieldVector` root input, a `Float64` root input, `x`, `m` and `s`; three condition shapes; three modes |
| `run.sh`, `runs.log` | the parent, the tip and the tip with `@nospecialize` on `_carries` |
| `run2.sh`, `runs2.log` | the tip and the tip with `@nospecializeinfer` on `_carries` |
| `run3.sh`, `runs3.log` | the parent, the tip and the fix, and the fix's routed tests |
| `routed_noinfer.log` | `readers conditions trim linearize` on the fix, under the gate's flags |
| `routed_landed.log` | the same files on the real tree at the fix's commit |

The parent is `3baf7938`, the tip `bb0e9f85`. Shape 1 is the review's tree.
Shape 2 brings new leaf types: an `SVector` of `Float64`s for the struct and
`Int`s for `Float64` leaves. Shape 3 is shape 1's leaf types, nested and
ordered otherwise. Mode `static` times `compile_plan` and the first
specialized `apply!`. Mode `dynamic` times `resolve_condition`, the path
`init!` and `about` take. Mode `attr` times the step functions alone and
counts their compiled instances.

## Where the rise goes

From `runs3.log`, in milliseconds.

| first call | parent | tip | fix | tip's rise | fix's rise |
|---|---|---|---|---|---|
| `compile_plan`, shape 1 | 458 | 543 | 531 | +85, +19% | +73, +16% |
| `compile_plan`, shape 2 | 207 | 292 | 280 | +85, +41% | +73, +35% |
| `compile_plan`, shape 3 | 237 | 257 | 258 | +19, +8% | +20, +9% |
| specialized `apply!` | 63 | 57 | 58 | −6 | −4 |
| `resolve_condition`, shape 1 | 353 | 431 | 384 | +78, +22% | +31, +9% |
| `resolve_condition`, shape 2 | 171 | 246 | 225 | +75, +44% | +54, +31% |
| `resolve_condition`, shape 3 | 161 | 172 | 167 | +11, +7% | +7, +4% |

- **The rise recurs with each new pairing of cell type and value type.** A
  shape with new leaf types pays it again. A shape that only rearranges
  known types pays 19 ms on the static path, for the richer `Authored`
  plan type, and almost nothing on the dynamic one.
- **`_carries` compiled one instance per type it met**, 12 for this model,
  though it only reads a type's structure. Its first calls alone took
  46 ms (`runs2.log`, mode `attr`). `@nospecialize` alone left 10
  instances, since inference still ran per type (`runs.log`).
  `Base.@nospecializeinfer` leaves one, and the first calls take 22 ms.
- **The fix more than halves the dynamic path's first-call rise**, from
  78 ms to 31. Its gain on the static path is smaller and less steady:
  12 ms here, 30 ms in `runs2.log`.
- **The rest is the rule's own cost.** `_accepts`, `_conversion_target`,
  `_converted` and `_seeded_into_pinned` compile per type triple, and a
  step-2 entry compiles a conversion and a lift. `_accepts` keeps its
  specialization, since the always-on check on a stage's return needs it
  folded at compile time.

The fix landed as `23216bc4`. The routed tests read 1347 of 1347 on the fix
in its worktree at `bb0e9f85`, and 1508 of 1508 on the real tree at the
commit, which also carries the leaf locations' increment. A peer session's
prototype kept one of the machine's ten cores busy throughout, so the
absolute times run about 15% above the review's. The interleaving keeps the
comparisons fair.
