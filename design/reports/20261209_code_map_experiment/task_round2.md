HEAD: bca1df97291d5d88481ebde1214bd7dd47e80331

## Task: Let a sample time delay its first tick past one period

### Brief
<<<BRIEF
A sample time's phase must today be less than one period. `Relative(D, Φ)` requires `0 ≤ Φ < D`, `Absolute(Δt, τ)` requires `0 ≤ τ < Δt`, and the pair reads as a residue. I am reversing that constraint of D-185, D-291 and D-478 so that a sample time can also state a delayed start, such as a monitor that first samples after a warm-up. From now on a `Relative` entry admits any `Φ ≥ 0` with `D ≥ 1`, and an `Absolute` entry admits any `τ ≥ 0` with `Δt > 0`. The pair now reads as a start and a period. The child ticks first at its scope's `Φ`-th tick (at `t₀ + τ`), then every `D` scope ticks (every `Δt`), and never before. In base ticks, a component is due at index `n` exactly when `n ≥ Φ₀` and `D₀` divides `n − Φ₀`. Under the old constraint the two readings agree, so every model that builds today keeps its ticks.

The composition law down the tree does not change, and neither does boundary zero: every discrete output stage still publishes there, and only components with `Φ₀ = 0` update. A negative phase or offset is still refused at build as `RatesViolation` `:phase` or `:offset`, and those messages must state the new bounds. Some phases leave `Int` when composed or counted in base ticks, and some push the first tick so far that the run's positions leave `Int`. Refuse such a phase exactly where and how a divisor that does the same is refused today. At build that is a `RatesViolation` `:range` on the entry that composed it, and its message must not claim that a divisor overflowed. At `Deployment` it is the existing refusal of the base tick or the frame.

Renderings follow the run. The `Schedule`'s hyperperiod stays `lcm D₀`. Two charts keep their current extent: the schedule's hyperperiod chart and the deployment's chart against the frame tops. Both must mark a tick only where the run takes one, counting from base tick 0. A row whose first tick lies past a chart's extent therefore shows no tick. Update the docstrings and the tests that state or pin the old constraint.
BRIEF>>>

### Why it has no sibling
- **No earlier change of this kind.** Nothing in the tree has ever loosened or tightened an invariant on sample times. The `(D, Φ)` residue `0 ≤ Φ < D` has stood since D-185.
- **Git history.** `git log -S'0 ≤ rate.Φ < rate.D'`, `-S'(tick - entry.Φ) % entry.D'` and `-S'mod(row.Φ - first_tick'` find only 7c24c484 (renamed K/φ to D/Φ, notation only), 0c4f9343 (local renames) and c3e7faeb (the frame lattices, which introduced `_next_due` as written). `git log --grep` for phase, residue, offset, stagger and "first tick" finds nothing that changed the constraint. The nearest commits are a7df7337 and D-459, which added `:range` refusals for overflow. Those are additions, not a change in meaning.
- **No single linking identifier.** A search on the brief's terms (`sample_times`, `RatesViolation`, `:phase`, `:offset`, `Relative`, `Absolute`, chart) finds the check, the messages, the docstrings, the charts and the refusal tests. The rest depend on the residue without naming it:
  - the run-time gate, which uses truncated `%` and is safe only because `Φ₀ < D₀`;
  - `_next_due`, whose `mod` returns a tick before the start;
  - the fold's second copy of the guard;
  - the trial binding's overflow attribution, which assumes only a divisor can overflow and otherwise raises `InternalInvariant`;
  - the `Int` frame margin in two places;
  - the grid report's upper-neighbour filter;
  - a test whose `:phase` case turns into `:range`.
- `Φ` has about 130 hits in `src/`. Each must be read to tell whether it relies on the residue.

### Answer key
"No test fails" means the existing suite stays green if this site is missed: every current model has `Φ < D`. Test rows fail on their own once the code change lands.

| # | file:line | construct | change and why | req/opt | reach | test that fails if missed | pass |
|---|---|---|---|---|---|---|---|
| 1 | src/structure.jl:331-338 (docstring 312-314, comment 328-330) | `_check_sample_times`, the Relative and Absolute arms | Relax to `0 ≤ rate.Φ` and `0 ≤ rate.τ`, keeping `:phase` and `:offset` for negatives. The docstring states the old bounds. | required | search: the brief's terms and `:phase` | none (rows 14 and 15 are the tests that then flip) | 1 |
| 2 | src/structure.jl:391 (comment 389-390) | `_child_scope`, guard `1 ≤ rate.D && 0 ≤ rate.Φ < rate.D` | Must become `0 ≤ rate.Φ`. Otherwise an entry that passes row 1 with `Φ ≥ D` composes nothing, and the child silently runs at the enclosing timing. The comment "a phase past Int needs a multiplier past it first" becomes false. The checked add already handles that case. | required | search: the same expression as row 1 | none | 1 |
| 3 | src/executor.jl:561 (comment 557-560) | `run_at!(::Gated, …, tick::Int)` | Add `tick ≥ entry.Φ`. Truncated `rem` is 0 at `tick = Φ − jD`. Boundary zero calls `ticks(0)` (model.jl:706), so with `Φ₀ = D₀` the component would update at `t₀`, and with `Φ₀ = 2D₀` at tick `D₀`. The comment cites the residue. | required | trace: Φ₀ from the schedule through `_gates` and `Gated` | none | 1 |
| 4 | src/model.jl:590 | `_next_due` | Must become `max(row.Φ, first_tick + mod(row.Φ - first_tick, row.D))`. Otherwise it reports due instants before the start. Those add spurious boundaries and snapshots, and run ticks wherever row 3 is also missed. | required | trace: frame.jl:117/171 into this function | none | 1 |
| 5 | src/show.jl:231 (comments 174-176, 201-203) | `_lines(::Schedule)`, the hyperperiod chart | This is a second, independent computation of the gate, `(n - row.Φ) % row.D == 0`. Add `n ≥ row.Φ` so it marks only real ticks. The "complete truth" comment becomes false. | required | search: the brief names the chart | none | 1 |
| 6 | src/show.jl:357 (comment 312) | `_chart_lines(::Deployment)`, the chart against the frame tops | A third copy of the gate: `(k ÷ lattice.base - row.Φ) % row.D == 0` needs the same start test. The `Int` claim at 312 ("and `Φ₀ < D₀`") rests on the residue and holds again once row 12/13 bounds `Φ₀·base`. | required | search: the brief names the chart; it is the second copy found | none | 2 |
| 7 | src/diagnostics.jl:849, 851 | `message(::RatesViolation)`, `:phase` and `:offset` | Change "0 ≤ Φₛ < Dₛ" to "Φₛ ≥ 0" and "0 ≤ τ < Δt" to "τ ≥ 0", since the brief says the messages state the new bounds. | required | search | none (row 16 must change with it) | 1 |
| 8 | src/diagnostics.jl:847 | `message(::RatesViolation)`, `:range` with a `Relative` | It says "composes a divisor past `Int`". A phase can now be the cause, so it must say divisor or phase, or name which one. | required | search: the brief points at it | none (row 17 pins the text) | 2 |
| 9 | src/declare.jl:470-471 (and optionally 473-476) | `Relative` docstring | "refuses … a `Φ` outside `0 ≤ Φ < D`" must change to `Φ < 0`. The overflow paragraph at 473-476 speaks of multipliers only. Optional: add phases. | required | search | none | 1 |
| 10 | src/declare.jl:509-510 | `Absolute` docstring | "an offset outside `0 ≤ τ < Δt`" must change to a negative offset. | required | search | none | 1 |
| 11 | src/structure.jl:936-946 and 993-996 (comment 991-992) | `_composing_link` and `tick_divisor` in `_check_trial_binding` | Today only a divisor can overflow ("only a divisor overflows"). Under an anchor, an entry with `Φₐ ≥ Dₐ` can push `Φ₀ = Φ₀(a) + Φₐ·D₀(a)` past `Int` while `D₀` fits. `_composing_link` tracks the divisor only, finds no link and throws `InternalInvariant`. Example: anchors `Absolute(2^40)` and `Absolute(1)`, with `Relative(1, 2^30)` under the first. It must track the phase's affine composition and return the link that pushed it past the limit, so the result is `:range` on that entry. | required | knowledge: no textual link; the brief's "as a divisor" clause and the D-465 trial binding lead there | none | 1 |
| 12 | src/structure.jl:928-929 and 1005-1011 (comment 925-927) | `_max_frame` and the trial binding's frame margin and refusal loop | The margin assumes the largest position is "at most a period past the frame top". Before a delayed start, `_next_due` returns position `Φ₀·base`. The margin must cover `Φ₀`, for example `max(D₀, Φ₀)` per row. The refusal loop must then name the entry that composed the largest `D₀` or `Φ₀` (it uses row 11's generalized link finder). Without this, a start that leaves no frame indexable is not refused as the brief requires. | required (exact bound is open) | knowledge | none | 1 |
| 13 | src/deployment.jl:158 (comment 135-137) | `_lattice`, `_max_frame(frame, base, (row.D for row in rows))` | Pass the phases too, so `max_frame` keeps `Φ₀·base` inside `Int`. Otherwise `_next_due`'s `tick * base` wraps at a fine base tick. The refusal stays `:Δt_base`/`:Δt_frame` `:range`, as the brief says. | required | knowledge | none | 1 |
| 14 | test/test_discrete.jl:250-253 | the fold-validation loop, `(Relative(2, 2), :phase)` and `(Absolute(1//50, 1//40), :offset)` | Both now build, so the test fails. Use negatives such as `Relative(2, -1)` and `Absolute(1//50, -1//100)`. The constructors accept both. | required | search: `:phase`/`:offset` in test/ | fails after row 1 | 1 |
| 15 | test/test_discrete.jl:317-327 | the `(2, 2^62, :phase)` case under `Relative(4)` | `Relative(2, 2^62)` is now valid. Its composed phase `2^62·4` overflows, so the build records `:range` with value `Relative(2, 2^62)` on `g`/`:a`, not `:phase`. Move this case to `:range` and keep a negative phase for `:phase`. The comment at 317-318 changes with it. | required | knowledge: you must work out that the phase now composes and overflows | fails after rows 1-2 | 2 |
| 16 | test/test_diagnostics.jl:970-971, 975-976 | rendering tests for `:phase` and `:offset` | Pin the old texts. Update them to row 7's texts. | required | search | fails after row 7 | 1 |
| 17 | test/test_diagnostics.jl:961-965 | rendering test for `:range` with `Relative(2^32 + 1)` | Pins "composes a divisor past `Int`". Update it to row 8's text. | required | trace: from row 8 | fails after row 8 | 2 |
| 18 | src/structure.jl:891 (comment 876-879) | `_grid_report`, `upper < Δt_anchor` filter | The filter exists because "the fold requires 0 ≤ τ < Δt". An upper neighbour at or past the period is now a valid offset. I would drop the filter and its comment. No existing test reaches the filtered case. | optional, lean change | knowledge | none | 2 |
| 19 | src/diagnostics.jl:1578-1587 | `message(::DeploymentInvalid)`, the `:range` arms for `:Δt_frame` and `:Δt_base` | "too fine to index one frame, or to count a component's period". A delayed first tick now also triggers this. I would add "or its first tick". If so, test/test_diagnostics.jl:897-901 and 904-909 change. | optional, lean change | knowledge | none | 2 |
| 20 | test/test_diagnostics.jl:398, 402 | rendering sweep: `RatesViolation(:phase, value = 5)` and `(:offset, value = 3//1)` | Values that are now legal but only render. I would use negatives for coherence. | optional | search | none | 2 |
| 21 | test/test_discrete.jl, test/test_show.jl (new testsets) | new tests | A delayed start that ticks first at Φ₀ with no boundary before it, for `Relative(2, 3)` and `Absolute(1//10, 3//10)`. `Φ₀ = D₀` not updating at boundary zero. An anchored phase overflow refused as `:range`, not `InternalInvariant`. A chart row with a delayed start. Expected by the code rules; not in the brief's letter. | optional (expected) | n/a | n/a | 1 |
| 22 | comments stating the residue | src/structure.jl:307-309; src/deployment.jl:295-300; src/model.jl:580-584, 732-735; src/executor.jl:557-560; src/show.jl:174-176, 201-203, 307-312; src/diagnostics.jl:827 ("the residue bounds") | They state `Φ < D`, "the complete truth" or the truncated-rem argument. They should be reworded. No behaviour depends on them. | optional | search: "residue", `Φ₀ < D₀` | none | 2 |

### Decoys
- src/structure.jl:917-921 `_timing_counts` and :392-395, the multiply-add in `_child_scope`: the affine law is unchanged. A start composes as `Φₖ(i) = Φₖ(s) + Φₛ(i)·Dₖ(s)`. Only row 2's guard moves.
- src/deployment.jl:303-318, the schedule construction in `bind_schedule`: a phase that overflows here already gives `schedule === nothing`, which leads to the `:Δt_base`/`:Δt_frame` refusal the brief asks for. Only its comment at 295-300 goes stale.
- src/model.jl:705-706 `run_ticks!(::Establish)` → `ticks(0)`, plus src/sim.jl:723 and src/executor.jl:543-545: once row 3 lands, boundary zero still updates exactly the `Φ₀ = 0` components, and "first consumed sample at `Φ₀·Δt_base`" stays true.
- src/show.jl:321-322, the split-frames test in `_steps_line`: ticks at `(Φ₀ + jD₀)·base`, j ≥ 0, all fall on frame tops exactly when the frame divides `Φ₀·base` and `D₀·base`. That stays exact under delayed starts.
- src/show.jl:177 `_hyperperiod`: the brief keeps `lcm D₀`.
- src/descriptor.json:92, 102, 113, 383, 397, `"phi": {"type": "integer", "minimum": 0}`, and src/descriptor.jl:88-90, 172, 264: there is no upper bound to remove, and the values are written unchanged.
- src/checkpoint.jl:210-235: compares schedule columns by value on restore and assumes no residue.
- src/deployment.jl:95-104 `_gates`, src/build.jl:1546 `gate(ci)`, src/frame.jl:117/171: they pass `(D₀, Φ₀)` through or call `_next_due` unchanged. The bundle's `Δt = D₀·Δt_base` (deployment.jl:308) is untouched, since a phase never changes the period.
- src/declare.jl:463-465, "`D = 1` admits no stagger": still true. A delay is not a stagger.

### Spec and log edits (not scored)
- **Spec §6.3:** the forms table's constraints column; "One constraint holds in every lattice, `D ≥ 1` and `0 ≤ Φ < D`"; the canonical-residue induction paragraph; "that one hyperperiod is the complete truth"; "A relative phase … cannot place a tick between scope ticks" (still true).
- **Spec, other sections:**
  - §8.7: the entry spellings and constraints.
  - §9.1: the trial binding now attributes phase overflow and widens the margin.
  - §9.2: the Schedule, the grid report's offset neighbours and the two charts' marking rule.
  - §10.5: the gate becomes `n ≥ Φ₀ ∧ (n − Φ₀) mod D₀ = 0`.
  - §14.5: wording only.
  - Appendix A/B and the glossary's phase and offset entries.
- **Log:** a new entry recording the reversal of the residue constraint in D-185, D-291 and D-478. Its rejected alternatives: normalizing `Φ mod D` (a silent reinterpretation) and a separate `start` field beside the phase (two concepts for one). Annotate D-185, D-291 and D-478, and D-187 for the offset neighbours.

### Candidates dropped, and why
- **Stop-source precedence at a boundary** (control stop, then `t_end`, then requests; D-203/D-268/D-413). The sites sit in sim.jl's loop and replay halting, plus tests: fewer than five source files, and the termination-source types give a searchable thread.
- **Endpoints counting against `log_max`** (D-137/D-368). Confined to dataplane.jl's `SnapshotLog`, `init!`'s docstring and a few tests. The single identifier `log_max` links every site.
- **`t_end` reach-or-exceed changed to refusing off-grid bounds.** `_frames_to`/`_frames_fit` link all sites by name, and `_frame_at` already exists as the floor counterpart. That is effectively a sibling.
- **Changing the path separator `/`.** A pure literal search with hundreds of sites. It collides with D-040 and the leaf-address grammar (`.`, `[`), so it is not well-posed.

### Where you are unsure
- Rows 11-13 come from reasoning, not a run. I did not build the anchored overflow example. That `_composing_link` throws `InternalInvariant` follows from its loop, which multiplies only `link.entry.D`. The exact form of the margin is open: `max(D₀, Φ₀)` per row is sufficient, and a tighter bound is also correct.
- Row 12's refusal loop could instead refuse every entry whose start is at the maximum. Any implementation that names the composing entry and never throws satisfies the brief.
- Rows 18 and 19 are judgment calls. The brief does not force them.
- Reach labels: many sites can be found by grepping `Φ`, but that gives about 130 hits. I labelled a site `trace` when reading the data flow of Φ, not the hit itself, shows that the site relies on the residue.
- I did not open every testset in test_show.jl or test_lattices.jl. Every phased entry in the suite has `Φ < D` (rg over `Relative(a, b)` and `Absolute(a, b)`), so I expect no other assertion to flip.
