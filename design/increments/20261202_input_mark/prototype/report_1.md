# The input mark `NoFeedthrough{V}`: prototype report

I built all four parts of the scope. The worktree's last state is not fully verified. The full gate ran once (gate 1): 11222 passed, 9 failed and 2 errored, of 11233. All 11 were in the tests and are fixed. The files they touched were then re-run green: build 456 of 456, diagnostics 1117 of 1117, library 3537 of 3537. The full gate has not run since those fixes. Mutants were not run. The coordinator's context stop came first. Everything else is listed as handed on below.

Paths:
- Worktree: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/input_mark`, at `a1f8656a`, changes uncommitted. Its `git diff` (20 files, +466 −326) is the patch.
- Notes, milestones 0 to 5: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/input_mark_notes.md`
- Probes and logs: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/input_mark_probes/`, holding p01, p02, run1 to run3, gate1 and examples1.

## The shape built

### `src/leaves.jl`
- `struct NoFeedthrough{P} end` sits beside `Pinned`.
- `_withholds(P)` tests for the mark at the top of an entry, and `_unmarked(P)` strips it there.
- `_holds_marker` now finds either marker below the top of an entry.
- `retype_entry(T, NoFeedthrough{P}) = retype_entry(T, P)`, so `NoFeedthrough{Pinned{F}}` yields `F`.

### `src/declare.jl`
- The `NoFeedthrough` docstring sits beside `Pinned`'s, and the `u_types` docstring gains one paragraph.
- `contract_at` strips the mark on both tiers. The discrete tier still reads `Pinned` as written.
- `withheld_faces(comp)` lists the marked faces, read off the declaration as written. A marked bare contract gives `[:u]`.
- `feedthrough_faces(comp, tier)` is the declared faces less the withheld ones.
- `bundle_names`: `y_feedthrough` gets `u` only if some face is received. The update laws keep the full `u`. Guards and handlers are untouched.
- `bundle_read_reason(family, tier, withheld, field)` is shared by the probe and the runtime catch site. It returns `:no_feedthrough` when `y_feedthrough` reads `u` and every input is marked.
- `invoke_probed` gains the face arm: a `FieldError` against `typeof(bundle.u)` on a withheld face.

### `src/model.jl`
- `_species` gains the same two arms at run time, matched by names. A face read must match `u`'s names, which are the received faces.

### `src/assembly.jl`
`classify_tier`'s per-entry checks now run in this order:
- A mark in `y_types` is refused as `IllegalPortType` `:mark_on_port`.
- Otherwise the top mark is stripped, then `:not_a_type` is checked.
- Either marker below the top, or a second `NoFeedthrough`, is `:nested_marker`.
- A `Pinned` under a top mark on a discrete primitive is `DeclarationOnWrongTier` `:pinned_entry`.

### `src/build.jl`
- `_outputs` loops over `feedthrough_faces`, so a marked face adds no edge. Kahn's sort and the strongly connected components are unchanged.
- `probe_stage2` hands `y_feedthrough` the received faces only.
- In `compile`, the stage-2 entry's input group holds the received faces, or `NamedTuple()` when the bundle has no `u`.
- `in_values` and `in_group` take an optional face list.

### `src/show.jl`
- `_feedthrough(structure, outputs)` loops over `feedthrough_faces` and no longer takes the activation's `Decls`.

### `src/descriptor.jl` and `src/descriptor.json`
- Each primitive input face carries `no_feedthrough::Bool`, with the mark stripped before `pinned` and the type are read. Output faces omit the field.
- The schema property is optional.
- `DESCRIPTOR_FORMAT` moves to 2.1.

### `src/diagnostics.jl`
- `BundleFieldError` gains reason `:no_feedthrough`. Its message: "`p`: `y_feedthrough` reads `v`, which a `NoFeedthrough` mark in `u_types` withholds from every output stage — it receives {r, y}. Drop the mark if an output needs the input (§5.2, §8.2)".
- `IllegalPortType` gains `:mark_on_port`, and its `:nested_marker` message names both markers.
- The `AlgebraicCycle` message adds the mark as an exit: "…mark that input `NoFeedthrough` in `u_types` where no output stage reads it, and otherwise split or refactor that member (§5.4, §8.2)".

### `src/library.jl`
- The marks of roadmap section 7 are all in place (R9).
- `axis_ports` marks `saturation`, `engaged` and `v`.
- PID `u_types` marks the scheduled `Ki` and `Tt`. The trackers mark `z` in `data_ports`, plus scheduled `K_int` and `Tt`.
- New constants: `PID_INTEGRAL_PARAMETERS`, `PID_DIRECT_PARAMETERS`, `LQR_INTEGRAL_PARAMETERS`, `LQR_DIRECT_PARAMETERS`. The direct set is computed with `filter` at load.
- Each family now has `direct_parameters(c, u)`, which the four `y_feedthrough`s call. `parameters(c, u)` keeps the full roster for the update laws.
- The four docstrings' false-edge paragraphs are rewritten, and two `# Design:` comments drop the clamp-cycle reason.

### Also edited
- `NoFeedthrough` added to `docs/src/api.md`, to `test/imports.jl` (with `feedthrough_faces` and `withheld_faces`), and to the library's import list.

## The readings

**1. A mark on a component with no `y_feedthrough`** (open decision 1)
- Reading: legal, and it has no effect. No check was added.
- Rejected: refusing it as `DeclarationOnWrongTier`, or as a new reason.
- Probe: none run. The argument is that `AbstractLinearSystem{FT}` gets its stage-2 method from a type parameter. A generic type that shares one `u_types` would then be refused in some instances.
- Hunks under the alternative: one arm in `classify_tier` (assembly.jl), a reason in diagnostics.jl, and a test.

**2. The kind and wording for a read of a marked face** (open decision 2)
- Reading: `BundleFieldError` with the new reason `:no_feedthrough`. `field` is the name read: the face, or `u` when the whole side is withheld. `legal` is the list in hand: the received faces for a face read, the bundle's names for a `u` read.
- One message serves both cases, since "withheld by a `NoFeedthrough` mark" is true of each.
- Rejected: a new kind, `NoFeedthroughRead`, with its own payload (path, family, face, received). It is cleaner data, but it costs an Appendix C row, the descriptor's `_function` list and the runtime species.
- Probe: none needed. The choice rests on the bundle law: the stage reads a name its bundle lacks.
- Hunks under the alternative: diagnostics.jl, both arms in `invoke_probed` and `_species`, descriptor.jl's `_function`, the tests.

**3. How `show` and the descriptor render a marked face** (open decision 3)
- `show`: nothing new. The `feedthrough:` line simply loses the edge.
- Descriptor: each input face carries `no_feedthrough`, so a client derives the edges exactly (§13.9). That is a minor bump to 2.1, since it only adds a field.
- Rejected:
- a `withheld:` line in `show`;
- a node-level `withheld` list in the descriptor;
- a major bump to 3.0, so that the released 2.0 page refuses the file instead of deriving false edges.
- Probe: none.
- Hunks under the alternative: `_lines(::Build)` in show.jl plus its test, or the descriptor's version constant and its tests.

**4. `u` in `y_feedthrough` when a named contract is fully marked**
- Reading: `u` is absent, as for a marked bare contract. One rule: `u` is present iff some face is received. This keeps the bundle law's "absent, never empty".
- Rejected: an empty `(;)` `u`.
- Probe: `bundle_names` is pinned on `BareMarkedReader`, `(:x, :t)`.
- Hunks under the alternative: one line in `bundle_names`, plus the `:u in bundle_fields` guard in `compile`.

**5. Where the marks live**
- Reading: a helper, `withheld_faces(comp)`, invoked wherever the marks are needed. `Decls.ins` stays stripped, and no new field is added.
- Rejected: a `Decls` field. It is per activation, while the marks do not depend on `T`, and `show` and `_species` hold no `Decls`.
- Probe: none.
- Hunks under the alternative: the `Decls` struct, `declarations`, and the call sites in build.jl.

**6. The parameters' fetch**
- Reading: `direct_parameters(c, u)`, one per family, with the roster a constant in its body.
- Rejected: `parameters(c, u, names)`.
- Probe (routed run 1): the argument form made `NamedTuple{names}` dynamic. Every controller model's stage-2 sweep then allocated 832 to 2208 B per call (library allocation tests at lines 1562 and 3736 to 3742). The fix restored 0 B in run 3.
- Hunks under the alternative: none to change; it is the broken form.

**7. Mark placement on the tiers**
- `NoFeedthrough` is legal on both tiers, outermost over `Pinned` (R8). `contract_at` strips it on the discrete tier too, where before it returned entries as written.
- Rejected: none.

**8. Examples and pages**
- `selection()` and `mode_selection()` drop the `solution` argument, the two `UnitDelay`s and the faces `δe_prev` and `δt_prev`. The models wire `selection/δe` and `selection/δt` straight to the `δe_track` and `δt_track` faces.
- Rejected: keeping `selection(solution)` with `δe_prev` as a second name for `δe`, as engage.md's first block had it. That leaves an unused argument and a misleading face name.
- Hunks under the alternative: examples/src/longitudinal.jl, the two pages' code blocks, and the examples' wire tests.

## The probes owed (roadmap section 12)

1. **No tree shows the third loop shape.** Not searched. Handed on.
2. **The examples and fixtures swept for controllers of the library's shape.**
 - `examples/`: the cascade and tracker uses are all library controllers, and `flight_modes`' tracker reaches `lqr/v` through a `Pack`. Both now build without delays.
 - Test fixtures: no user controller of that shape was found among the cycle tests read. A complete sweep is not done.
3. **Who reads a raw `u_types` entry.**
 - Verdict: four readers.
   - `classify_tier`: handled.
   - descriptor `_primitive_faces`: handled.
   - `withheld_faces`: new.
   - `linearize.jl:566`, the unseedable-tap refusal: shows the entry as declared, so `NoFeedthrough{…}` would print there. Left as declared.
 - The passthrough helpers and `data_ports` read through `_contract` or `declared_at`, which strip the mark. `conditions.jl`'s `_bare_field` reads `Decls.ins`, which is stripped.
4. **A read on an unprobed branch surfaces as a `StepError` naming the component and the stage.**
 - Verdict: yes.
 - Figure: `LateMarkedReader` reads `u.b` once `t > 0.05`. The run gives `StepError{BundleFieldError}` with reason `:no_feedthrough`, field `:b` and legal `[:a]`, pinned in `test_build.jl`.
5. **The standby loop with no delay builds for each controller under `(Float64, LinearizeDual)`, and the refusal returns without the mark.**
 - Verdict: yes for all four.
 - `standby_siblings(delay = false)` builds for `PID` and `DiscretePID`.
 - `tracker_cycle(:v)` builds for both trackers. That is `v` wired from a clamp of the tracker's own `u`. A tracker sibling-switch fixture was not written.
 - `tracker_cascade(delay = false)` builds.
 - The refusal through an unmarked face stays, pinned two ways:
   - `scheduled_pid_cycle(:Kp)`, refused with wires `controller/u → gain/u, gain/y → controller/Kp`;
   - each tracker's `z_ref` cycle.
 - The literal "mark removed from a library controller" refusal is pinned only on the `UnmarkedSum` twin fixture: an `AlgebraicCycle` with wires `sum/y → gain/u, gain/y → sum/b`. A wrapper that strips a library controller's marks is handed on.
6. **The narrowed stage entry steps without allocating.**
 - Verdict: yes, after fix 6 above.
 - Figure: 0 B, from the library allocation testsets, which cover the PID and tracker loops, the standby siblings and the tracker cascade, in run 3. Before the fix it read 832 to 2208 B.

## The gate and the runs

| Run | Result |
|---|---|
| Gate 1, full suite under the gate's flags | 11222 pass, 9 fail, 2 error, of 11233, 10m42s |
| Run 3: library, diagnostics | 3537 of 3537; 1117 of 1117 |
| Build, final | 456 of 456; Dual sweep 147 covered, 63 skipped (pinned count unchanged), 115 refused |
| Examples, `longitudinal` | 336 of 337 before one repin; not re-run since |

Gate 1's failures were all in the tests:
- six `u_types` equalities that now carry the marks;
- my own `MarkedSum` closed form, which had the wrong ODE;
- `diagnostic` called on a collected carrier.

All are fixed. The examples' one moved figure is the throttle's jump at the hand-back to the cascade at 120.2 s: 7.07e-3 before, 8.155e-3 now. It is repinned at `atol = 1e-3`. Every other chapter 6 and 9 pin held, including the engage's 6.28e-4 rad and 1.059e-2.

## What the tests pin, with the mutant meant to turn each red (none run)

### `test/test_build.jl`, `build_input_mark()`, with top-level fixtures
- **The loop through a marked face builds; the unmarked twin is refused.** It pins the feedthrough line `sum/y → gain/u`, the cycle's wires, and the cycle message naming the mark. Mutant: iterate `keys(keyed_ins)` in `_outputs`.
- **The bundles and the values.** `bundle_names` gives `(:x, :u, :t)` for the marked stage, `(:x, :t)` for the bare marked one, and a full `u` for `x_deriv`. `withheld_faces` and `feedthrough_faces` are pinned too. A run of the closed form `x = 4(e^{t/2} − 1)` at `atol = 1e-8` shows that the update reads this instant's `b`. Mutants: drop the `fn === y_feedthrough` arm in `bundle_names`; gather the full `u` group in `compile`, which should still pass the values while the bundle test goes red.
- **Probe reads.** A face read gives `:no_feedthrough` with field `:b` and legal `[:a]`. A bare read gives field `:u`. Mutants: drop the `invoke_probed` face arm, which gives `UserCodeFraming`; use `classify_bundle_field` in place of `bundle_read_reason`, which gives `:undeclared`.
- **The runtime species.** Mutant: drop `_species`' second arm, which leaves the cause a bare `FieldError`.
- **Misplaced marks.** `:mark_on_port` and `:nested_marker` (`Pinned{NoFeedthrough{F}}`). Mutants: drop the `y_types` arm; drop `_withholds(p)` from `_holds_marker`.

### `test/test_library.jl`
- The cured refusals now build under `(Float64, LinearizeDual)`:
- `pid_clamp_loop` on both tiers;
- `scheduled_pid_cycle(:Ki)`;
- `standby_siblings(delay = false)` on both tiers;
- `tracker_cycle(:v)` on both tiers;
- `tracker_cascade(delay = false)`.
- Mutants: drop any one of the marks in `axis_ports`, the PID's integral marks or the tracker's `z`.
- `u_types` equalities carry each mark. Mutants: the same.
- Zero-allocation pins on the sweeps. Mutant: the argument-roster fetch.

### `test/test_diagnostics.jl`
- The cycle message, the `:no_feedthrough` message and the `:mark_on_port` text.

### `test/test_descriptor.jl`
- Format 2.1. The `no_feedthrough` field itself is validated by the schema round trip only, with no value assertion. Handed on.

### `examples/test/test_longitudinal.jl`
- Chapters 6 and 9: the direct tracking wires are present, the feedthrough line names no edge into a `/v`, and the divisor table drops `command_δe` and `command_δt`.

## Bookkeeping, not done (handed on)

**`code_map.md` entries owed:**
- `leaves.jl`: `NoFeedthrough`, `_withholds`, `_unmarked`, and the extended `_holds_marker`.
- `declare.jl`: the `NoFeedthrough` docstring, `withheld_faces`, `feedthrough_faces`, `bundle_read_reason`, `contract_at` on the discrete tier, and the `invoke_probed` arm.
- `model.jl`: the `_species` arms.
- `assembly.jl`: `classify_tier`'s mark checks.
- `build.jl`: the received faces in `_outputs`, `probe_stage2` and `compile`.
- `show.jl`: `_feedthrough`'s new signature.
- `descriptor.jl`: `no_feedthrough`, format 2.1.
- `library.jl`: `direct_parameters` and the four rosters.
- `test/test_build.jl`: the fixtures.

**Inventory rows:** the four controllers' rows, with the ports marked.

**Docstrings:** `NoFeedthrough` is new; `u_types` gains a paragraph; `PID`, `DiscretePID`, `LQRTracker` and `DiscreteLQRTracker` are rewritten. The docstring roster's 20-word check is not run. The new summary has 14 words.

## The pages

### `engage.md`
- The first `selection` block becomes the only one, as `selection()` with no `_prev` faces.
- The refusal `@repl` block and the delayed `selection` are gone.
- The two loop sections are replaced by a heading, "The tracking wires", and a comment saying the coordinator writes this section (R10).

Sentences made false and changed:
- "The wires that let it follow close an algebraic loop, which the framework refuses and a delay breaks." Now: "…close no algebraic loop, and the chapter shows how to tell."
- "The group publishes each selected command twice, as `δe` for the actuators and as `δe_prev` for the cascade to follow, and the same for the throttle. In this first version the two are one signal, straight from the switch. The function takes the trim's solution, which only the next version needs." Now one sentence: the group publishes each command as `δe` or `δt`, for both uses.
- "from `δe_prev` and `δt_prev` to the cascade's `δe_track`…" Now "from `δe` and `δt`".

Sentences removed with the two sections: lines 147 to 203 of the original, among them "5 ms old… beside the 20 ms of `Tt`".

### `tracker.md`
- `mode_selection()` without the delays.
- "…and it keeps the two delays." is deleted.
- "both read the selected command one tick old" now reads "both read the selected command".

### Not checked
The docs build did not run, so the prose numbers are unchecked against the new output. In engage.md: 0.0006, 0.011, 0.005, 0.026, 0.0024, 988 to 1017 m and 0.06 m. In tracker.md: its figures. The examples' pins for the engage at 30.2 s held, which suggests engage's engage figures stand. Handed on.

## Spec, log, companions and inspector (out of scope, reported)

**Spec sentences contradicted:**
- §5.2: "There are no dependency annotations anywhere in the design." Also the bundle-law row for `u`, and the `y_feedthrough` set's `u`.
- §5.3: "`y_feedthrough` receives all wired inputs…" and "Conservatively, every stage-2 output is presumed dependent on every wired input."
- §5.4: the last paragraph, "An input consumed only by `x_deriv`… still creates a feedthrough edge…".
- §8.2: "admits two pieces of framework vocabulary". The mark is a third. A marker below the top is now either marker, and `NoFeedthrough` in `y_types` is refused.
- §13.8: "The message names every exit" lists no mark.
- Appendix C: `BundleFieldError`'s reasons, and `IllegalPortType`'s reasons `:mark_on_port` and `:nested_marker` over both markers.
- §13.9: format 2.0, and the primitive face's fields (`no_feedthrough`).
- Appendix B: `NoFeedthrough` is a new name on the surface.

**Spec sentences relied on:** §13.2's `FieldError` match against the bundle's own type, §9.3's probe in topological order, and §13.9's "derives the feedthrough edges from the stage lists", which now needs the flag.

**Log:** the entry that roadmap section 10 lists, plus the readings above, or the rulings that replace them.

**Companions:**
- `pid_anti_windup.md`: sections 3, 9, 10 and 11.
- `lqr_tracker.md`: sections 4, 6 and 7. Section 7's table rows "`AlgebraicCycle`" are now false.
- `longitudinal_aircraft.md`: lines 352 and 493, on `δe_prev` and `δt_prev`.
- `examples_inventory.md`: lines 192 and 208, `selection(solution)` and `mode_selection(solution)`.

**Inspector:** wherever it derives feedthrough edges from the stage lists, it must skip an input face with `no_feedthrough: true`. Under D-483 the format moves 2.0 → 2.1, a minor bump that only adds a field. A released 2.0 page reading a 2.1 file draws the old, conservative superset of edges. Whether that counts as breaking is reading 3.

**R4:** the stored `saturated` code is untouched.

## Handed on
1. The full gate on the worktree after the final test fixes.
2. The examples runner after the 120.2 s repin.
3. `julia --project=docs docs/make.jl engage tracker`, then rule 17's check of the pages' numbers.
4. The mutant runs listed above.
5. A tracker sibling-switch fixture, and a wrapper fixture that strips a library controller's marks to show its refusal returns.
6. `code_map.md` entries and inventory rows.
7. A sweep of the test fixtures for user controllers of the library's shape, and the third-loop-shape search.
8. A descriptor test asserting `no_feedthrough` values.
9. The docstring roster's checks.
