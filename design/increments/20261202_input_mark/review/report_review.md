# Cold review of the input mark (`bde15d9b`), probed on the tip `8ae278ee`

The reviewer's report of 2026-12-03, as it handed it back. Its probes, its
mutants' driver with the results, and the tails of its gate and examples
runs are copied to `../probes/review/`. The paths below are the scratch
paths it worked in. The coordinator's rulings on the findings are section
12 of `../notes_input_mark.md`.

## Gate and examples
- **Gate:** 11355 of 11355 passed in 16m06.8s, exit 0. Julia 1.13.3, the floor `Project.toml` declares. I ran the exact command in `code_rules.md` "Running the suite" in the worktree. Log: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/input_mark_review_probes/gate.log`.
- **Examples:** 337 of 337 (`Longitudinal`, 52.5s). I ran one `Pkg.instantiate()` in `examples/test`, then `julia --project=examples -e 'using Pkg; Pkg.test()'`. Log: `.../input_mark_review_probes/examples.log`.
- The worktree's `git status` is clean. Every mutant ran in a scratch copy, `.../input_mark_review_probes/mut/`, and `diff -rq` against the worktree's `src/` is clean after each one.

## Findings, most severe first

I found no defect in the shipped behavior. Every finding below is a missing test, a schema gap or a docs nit.

### Missing tests

**F1. No test builds a `DiscreteLQRTracker` with a scheduled `K_int` or `Tt`, so the narrowed roster in its `y_feedthrough` is unpinned.**
- Site: `src/library.jl:3067`.
- My mutant N13b swaps `direct_parameters(c, u)` for `parameters(c, u)` there. It **survived** the library runner (576 s).
- Under that mutant, every `DiscreteLQRTracker` build with `K_int = AsPort()` or `Tt = AsPort()` is refused as `UserCodeFraming` at the probe. A user would hit that refusal. Evidence: `.../probes/mutants/N13b_p06.out`.
- The `LQRTracker` twin, N13a, is killed by `test_library.jl:3408`, and the PIDs by M21. The discrete tracker has no such test.
- This is also charter item 1. The sweep proposed there kills N13b.
- Fix: add the per-face build test of charter item 1.

**F2. A doubled mark, `NoFeedthrough{NoFeedthrough{P}}`, is refused, but no test pins it.**
- Site: `src/assembly.jl:803`, the `_withholds(P) ||` clause.
- My mutant N07 drops that clause and **survived** the build runner.
- `p07_guards.jl` shows the difference. On the tip the doubled mark is `IllegalPortType :nested_marker`. Under N07 it builds in silence as a single mark. §8.2 and D-500 say "either marker below the top of an entry is `IllegalPortType`".
- `NestedMark` covers only `Pinned{NoFeedthrough}`, which `_holds_marker` catches.
- Test: one fixture with `u_types = (a = NoFeedthrough{NoFeedthrough{Float64}},)`, asserting `:nested_marker`.

**F3. Three guards that keep the `:no_feedthrough` reason from being given wrongly are untested.**

My mutants N01, N02 and N03 each **survived** the build runner. `p07_guards.jl` runs on the tip and, through `mutants/apply_run.py`, under each mutant:

| Mutant | Site | Case | Tip | Under the mutant |
|---|---|---|---|---|
| N01 | `src/declare.jl:994`, the `!isempty(withheld)` clause of `bundle_read_reason` | a component with no inputs whose `y_feedthrough` reads `u` | `BundleFieldError :undeclared` | `:no_feedthrough`, whose message blames a mark that does not exist |
| N03 | `src/declare.jl:1116`, the `err.type === typeof(bundle.u)` match in `invoke_probed` | a stage that reads `OWN.b` off its own tuple, where `b` is a marked face | `UserCodeFraming` | `BundleFieldError :no_feedthrough` |
| N02 | `src/model.jl:1322`, the `== received` match in `_species` | the same read on a branch past the probe | `StepError{FieldError}` | `StepError{BundleFieldError} :no_feedthrough` |

- N01 is the one that matters most. Its case is realistic and cheap to test.
- N02 and N03 guard against misreading an author's own `FieldError`. Their case is contrived but costs one fixture each.
- Tests: three assertions from `p07_guards.jl`, in `build_input_mark()`.

**F4. Charter item 2 is tested only on the continuous tier, in the `:integrate` phase.**
- Behavior is correct everywhere I probed, listed under item 2 below.
- No test covers the discrete tier, a sweep inside an event round, or a run-time read under the Dual activation.
- D-502 changed when the cursor names a component. So the event-round case is the one worth pinning: `ELate` in `p01_branches.jl`, asserting `StepError{BundleFieldError}` with `reason === :no_feedthrough` and `err.cursor == CursorFrame("", :y_feedthrough, :round, 2, 0)`.

### Schema against spec

**F5. `descriptor.json` does not enforce where `no_feedthrough` sits.**
- Site: `src/descriptor.json:261-273`, `PrimitiveFace`.
- Inputs and outputs share one `PrimitiveFace` definition, and `no_feedthrough` is optional in it.
- `p05_descriptor.jl` shows that an input face with the flag deleted validates, and so does an output face carrying it.
- §13.9 says an input face carries the flag and an output face omits it. The schema's own description calls it strict about the writer's output.
- The writer is right, and the testset at `test_descriptor.jl:612` pins the values for `marked_loop`. A 3.0 reader relying on the schema would still accept a file whose input face lacks the flag.
- Fix: split the definition into `PrimitiveInputFace`, with `no_feedthrough` required, and `PrimitiveOutputFace`, without it. This is a schema-only change with no format bump.

### Docs nits
- **F6.** `docs/src/tutorial/engage.md:12,156`. The rewritten section dropped the page's only link `[algebraic loop](@ref g-algebraic-loop)`, which the old section had at line 157. Tutorial page rule 19 asks that the first mention of a glossary term link to the glossary. Fix: link the mention at line 156.
- **F7.** `design/code_map.md:365` says `withheld_faces` is "the one reader of the mark in the build". The comment at `src/declare.jl:258-259` says the build "strips it everywhere else". In fact `classify_tier` reads and strips the mark itself (`src/assembly.jl:792,797,803`), and the descriptor and linearize read it too. Fix: name `classify_tier`'s check beside it.
- **F8.** `src/assembly.jl:798-801`. A `:not_a_type` refusal reports the stripped value, while `:mark_on_port` and `:nested_marker` report the entry as written. For `NoFeedthrough{3}` the message reads "declares 3, which is no type" (`p04_edges.jl`). Fix: pass `declared = written`, a one-word change.

## The charter's six items

1. **The two weak pins: each earns a build test.**
   - `p06_face_sweep.jl` builds a loop from each controller's own `u` into each marked face, for all four controllers, with `Ki`, `Tt` and `K_int` scheduled. Every loop builds under `(Float64, LinearizeDual)`.
   - With only that one face's mark stripped, through a forwarding wrapper, every loop is refused as an `AlgebraicCycle`.
   - So one sweep of about 25 lines kills M18's `Tt` half, M19, M20 and N13b by behavior, not just by the `u_types` equalities.
2. **A wrong mark on a branch the probe does not run: holds.** Each read was classified as `BundleFieldError :no_feedthrough`:
   - discrete tier, named contract: `StepError`, cursor `("", :y_feedthrough, :round, 1)`, `legal = [:a]`;
   - discrete tier, bare contract: field `u`, `legal = [:s, :t, :Δt]`;
   - the sweep after an event's handler: phase `:round`, index 2;
   - under `linearize`: host `:linearize`;
   - a read taken only when the scalar is a `Dual`: caught when the `LinearizeDual` activation is probed (`p02_dual.jl`);
   - a Dual read past that probe: classified at run time through `_species`' name match, phase `:evaluation` (`p03_dual_runtime.jl`).
   - Guards and handlers read a marked face legally and give the expected value (`p01_branches.jl` case d).
   - On the tip, `_species` binds `family` as `_fn_name(cursor.fn)`, a `Symbol`, so both arms compare as before. M06 and M12, rerun, are killed.
3. **The library's marks against each law: correct, face by face.**
   - I read every `y_feedthrough`. The PIDs read `r`, `y`, `Kp`, `Kd`, `τd`, `u_min`, `u_max`, `b` and `c`. The trackers read `x`, `z_ref`, `K_fbk`, `K_fwd`, `x_trim`, `u_trim`, `z_trim`, `u_min` and `u_max`.
   - No marked face is read by an output, and every unmarked face is.
   - `p06` confirms that loops through the unmarked signal faces (`r`, `y`, `x`, `z_ref`) are refused as cycles.
4. **The page's section "The tracking wires": holds, apart from F6.**
   - The printed `DiscretePID(Kp = 1.0, Tt = 0.02, hold = true, tracking = true)` has the cascade's shape (`examples/src/longitudinal.jl:253`): three marks, the last `v`.
   - `Switch` marks nothing, and `q_ctl/u` is `δe`.
   - The quick-start link resolves to the README that `docs/make.jl` copies in.
   - R14, R15 and R38 are honored. I found no `§` or `D-nnn` in the prose and no colon used to join clauses.
5. **The descriptor at 3.0: valid, apart from F5.**
   - A bare marked contract, both as root and inside a group fed from a root input, validates. Its face reads `no_feedthrough = true` with `pinned` set through the mark.
   - The root input row carries no flag, as §13.9 says, and the schema refuses one that does.
   - The failure descriptors of `MarkedReader`, `BareMarkedReader`, `MarkedPort`, `NestedMark` and the unmarked cycle all validate.
6. **The landed docs against the code: they agree.** I checked §5.2 (lines 1248-1262), §5.3 (1387-1415), §5.4 (1625-1654), §8.2 (3034-3092), §13.2 (11725-11734), §13.8 (12918-12931), §13.9 (12975-13051), Appendix C (`IllegalPortType`, `BundleFieldError`) and D-500's position. The only gap is F5, which sits between §13.9 and the schema.

## Mutants
- **Reran from the record**, each alone on its routed runner: M03, M06 and M12. All three were killed: build runner, 175 s, 163 s and 173 s.
- **The rest of the 23:** I did not rerun them. The later commits do not touch their sites, and `--check` shows all 23 still apply on the tip.
- **My own:**

| Mutant | Change | Result |
|---|---|---|
| N13a | `LQRTracker`'s `y_feedthrough` fetches the whole roster | killed |
| N13b | the same in `DiscreteLQRTracker` | survived, F1 |
| N07 | the doubled mark is no longer refused | survived, F2 |
| N01, N02, N03 | the three guards of F3 removed | survived, F3 |
| N04 | `compile` gathers an input group where the bundle has no `u` | survived, acceptable |

- N04 is equivalent: the bundle is gathered by its field names alone (`src/executor.jl:160-176`), so the address it stores goes unread.
- **Files:** the driver is `.../probes/mutants/driver.jl` (the record's driver repointed, plus the N mutants), with `results.tsv`, per-mutant logs and `apply_run.py`.

## What I checked and found clean
- Every reader of a raw `u_types` entry on the tip, the root-input seam of the `probe_value` commit included. `root_types` come from `declared_at`, which strips the mark, and `pinning_consumers` strips it the same way.
- The resolved conflicts of that rebase in `src/declare.jl` and `code_map.md`: both sides are intact.
- After D-502, the stage-2 entry of `compile` still gathers the narrowed group.
- `NoFeedthrough{Pinned}` on the discrete tier is refused as `DeclarationOnWrongTier :pinned_entry`. A named contract with every face marked behaves as ruled, and so does a mark on a component with no `y_feedthrough`.
- The loop through the marked face linearizes to its closed form, `A = [0.5]` and `C = [1.0]`.

## What I did not check
- The docs build and `page_outputs.jl`.
- The companion figures of `f3bf90fd`.
- The 0 B sweep and allocation claims.
- The `Dual` sweep counts beyond the gate passing.
- A full audit against `docstring_rules.md`.
- The record's other 20 mutants, on the tip.

## Outside the increment's scope
- A bare unparameterized `NoFeedthrough`, written without its type, is not refused as a misused marker. It surfaces as `AbstractAtRoot` or `WireTypeMismatch` (`p04_edges.jl`), so it is never silent. Bare `Pinned` already behaves this way.
- A stage that probes the received faces with `haskey(u, :v)` would not be caught by the mark. That is the author's own defensive code, and nothing in it is the framework's.
