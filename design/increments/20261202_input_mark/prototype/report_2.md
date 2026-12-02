# The input mark `NoFeedthrough{V}`: successor's report

All eight tasks are done, and all three rulings are applied, including the second wording of the cycle message.

**Final state of the worktree**
- 24 files changed (+652 −373), uncommitted. No stash, no untracked file.
- Last full gate (gate 3): **11257 of 11257** (12m51s).
- Dual sweep: 149 covered, 63 skipped (pinned count unchanged), 115 refused.
- Examples: **337 of 337**.
- Mutants: 23 run, all 23 killed. One survived at first (M12); I added a test for it and it now dies.
- The cycle message in the worktree is the user's final two-sentence wording.

**Paths**
- Worktree: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/input_mark`, at `a1f8656a`.
- Notes: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/input_mark_notes.md`, under "Successor", milestones S0–S9.
- Probes and logs: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/input_mark_probes/`.
- Probes: `p03_fixtures.jl`, `p04_handback.jl` with `p04.log`, `p05_readme.jl`.
- Logs: run4, run5, gate2, gate3, examples2, examples3, docs1, `engage_outputs.txt`, `tracker_outputs.txt`, the roster and signatures outputs.
- Mutants: `mutants/driver.jl`, `mutants/results.tsv`, `mutants/Mxx.log`.

## Two test failures the predecessor never saw

Its last run skipped `descriptor`. My run 4 (`library build descriptor`) found two failures there:
- **`test_descriptor.jl:608`**: `PinnedGain`'s input face now carries `no_feedthrough = false`. I added the field to the equality.
- **`test_descriptor.jl:916`**: `!occursin(r"\(@ref [A-Z]", pid.docstring)` failed. The four controllers' docstrings linked `[`NoFeedthrough`](@ref Redstone.NoFeedthrough)`.
- `Library` imports `NoFeedthrough`, and the file links its other imports bare, as `[`Pinned`](@ref)` and `[`StopFlag`](@ref)` do.
- So I made the four links bare in `src/library.jl`. That is a docstring change only.
- Run 5 (`descriptor`) then passed, 930 of 930.

## Task 1: the missing fixtures and pins

All three are written and pass.

**Tracker sibling switch**
- `tracker_siblings(controller)` in `test/test_library.jl` is the trackers' twin of `standby_siblings(delay = false)`:
- two holding and tracking trackers drive `tracker_plant()` through `Switch{SVector{2,Float64}}` on the root input `mode`;
- `engaged` comes from `mode` through two `Fn`s, and `saturation` from a zero code;
- `v` is wired straight from the switch.
- New testset, on both tiers:
- it builds under `(Float64, LinearizeDual)`;
- the feedthrough line is exactly `a/u → sel/in1, b/u → sel/in2`;
- the standby tracker's `u` is more than 0.5 from `sel` at 2 s (probe 0.549) and within 1e-3 at 20 s (probe 1.6e-4).

**Wrapper that strips the marks**
- `MarksStripped{C}` forwards every declaration of a `PID` or `DiscretePID`, with `u_types` unmarked.
- It is parametric, so the Dual sweep never sees it and its count is unchanged.
- The standby testset now also refuses `standby_siblings(MarksStripped(pair), …; delay = false)` on both tiers. The refusal is an `AlgebraicCycle` with wires `a/u → sel/in1, sel/y → a/v, sel/y → b/v, b/u → sel/in2`.
- With the delay, the stripped model builds.

**Descriptor value pin**
- New testset on `marked_loop()`:
- face `a` is `(…, pinned = false, no_feedthrough = false)`;
- face `b` is `(…, pinned = false, no_feedthrough = true)`;
- the output `y` omits the field.

**Added for mutant M12**
- `LateBareMarkedReader` in `test_build.jl` is a bare marked contract read whole past the probe.
- It gives `StepError{BundleFieldError}`, reason `:no_feedthrough`, field `:u`, legal `[:x, :t]`.

## Task 2: the mutants

Each was run alone through `mutants/driver.jl`, on its routed runner under the gate's flags, and restored afterwards. The file was clean after every run.

| # | Mutant | Runner | Result |
|---|---|---|---|
| M01 | `_outputs` iterates every declared face | build | killed (2 errored) |
| M02 | `bundle_names` gives `y_feedthrough` the full `u` | build | killed |
| M03 | `compile` gathers the full `u` group | build | killed (the run-time read testset) |
| M04 | `invoke_probed` loses the face arm | build | killed |
| M05 | `invoke_probed` uses `classify_bundle_field` | build | killed |
| M06 | `_species` loses its withheld-face arm | build | killed |
| M07 | `classify_tier` loses the `y_types` arm | build | killed |
| M08 | `_holds_marker` no longer finds `NoFeedthrough` | build | killed |
| M09 | `probe_stage2` hands `y_feedthrough` every face | build | killed (3 errored) |
| M10 | show's `_feedthrough` iterates every face | build | killed |
| M11 | `retype_entry` loses its `NoFeedthrough` method | build | killed (3 errored) |
| M12 | `_species`' first arm uses `classify_bundle_field` | build | **survived**, then killed by `LateBareMarkedReader` |
| M13 | descriptor writes `no_feedthrough = false` | descriptor | killed |
| M14 | descriptor leaves a marked face's type unstripped | descriptor | killed |
| M15 | the cycle message drops the mark, rerun on the final wording | diagnostics | killed (1116 of 1117) |
| M16 | `axis_ports` drops the mark on `v` | library | killed (4 fail, 8 error) |
| M17 | `axis_ports` drops the marks on `saturation` and `engaged` | library | killed (9) |
| M18 | the PID drops its `Ki` and `Tt` marks | library | killed |
| M19 | the trackers drop the mark on `z` | library | killed, by the `u_types` equalities only |
| M20 | the trackers drop their `K_int` and `Tt` marks | library | killed, by the `u_types` equality only |
| M21 | the PIDs fetch the direct roster through an argument | library | killed (38 allocation pins) |
| M22 | `contract_at` keeps the mark on the discrete tier | library | killed (1 fail, 28 error) |
| M23 | the unseedable refusal names the entry with its mark (ruling 3) | linearize | killed |

**Weak pins, accepted:** M19 and M20 die only on declaration equalities. No test builds a loop through `z` or through a scheduled `K_int` or `Tt` driven by the tracker's own `u`. The mark is pinned as written, not by behaviour. I judged this acceptable and added nothing.

## Task 3: the full gate, then the examples

| Run | Result |
|---|---|
| Gate 2 (after the format and ruling 3) | 11257 of 11257, 11m44s |
| Examples 2 | 337 of 337 |
| Examples 3 (after the repins) | 337 of 337 |
| Gate 3 (task 8, final) | 11257 of 11257 |

## Task 4: the docs build and rule 17

**Build**
- `julia --project=docs docs/make.jl engage tracker` exited 0.
- Its only warnings are the pages-only build's expected unresolved links to pages it leaves out.
- `design/tools/page_outputs.jl` was run over `docs/build_pages/tutorial/{engage,tracker}.html`.

**engage.md: every prose number holds**

| Prose | Output |
|---|---|
| 0.0006 | −6.28e-4 |
| 0.011 | 1.059e-2 |
| 0.005 | 4.79e-3 |
| 0.026 | 2.55e-2 |
| 0.0024 | 2.36e-3 |
| 988 to 1017 m | 988.02 and 1016.74 |
| 0.06 m | 5.96e-2 |
| 5.0025 s, 30.0025 s, 30.2 s | the same |

**tracker.md: two numbers were made false, and I corrected them**
- "elevator command moves by 0.0025, 0.0028 and 0.0058 rad" now reads **"0.0026, 0.0027 and 0.0058 rad"**. The outputs are 2.566e-3, 2.681e-3 and 5.842e-3.
- Every other number holds: 1.3 and 3.9 m/s, 1052.64 and 1050.06 m, 31.1 and 24.4 s, 0.020, 0.010, 0.0024, 0.0004, 0.00013, the engage's 0.0006 and 0.011.
- No other prose changed.

**Pins moved to the new probe values**
- In `examples/test/test_longitudinal.jl`, the hand-over pins and their comment now centre on 2.566e-3, 2.034e-2, 2.681e-3, 5.842e-3 and 8.359e-3.
- Tolerances are unchanged. These pins passed before too, inside their tolerance.

## Task 5: why the throttle jump grew from 7.07e-3 to 8.155e-3

**Verdict: not a fault in the patch.** The one-tick delay happened to offset part of the jump, and removing it took that offset away.

**The probe.** `p04_handback.jl` flies the chapter 9 tour twice: on the patched model, and on a twin that puts the old one-base-tick `UnitDelay`s back on the four tracking wires only. The twin gives −7.068e-3 and the patched model −8.155e-3, so the comparison reproduces both pins.

**How the jump is made**
- `V_ctl` ticks every 0.1 s with `Tt = 0.02`, so its update corrects about 99.3% of the gap to `v` each tick (β = 1 − e^{−5} ≈ 0.993).
- Its `u_raw` at a tick is therefore about the `v` its last update read, plus its proportional step on the new airspeed sample.
- At 120.2 s that step, −Kp·ΔV_meas, is −8.199e-3 in both runs. This is the bulk of the jump.
- At the 120.1 update the patched cascade read the current command, sel(120.1) = 0.371748.
- The delayed twin read the command one base tick older, sel(120.095) = 0.372860. That value predates the tracker's own step at the 120.1 air-data sample, which was −1.112e-3.
- The selected command then drifts only −2.35e-5 up to 120.1975.

**The arithmetic**
- Patched: −8.199e-3 + 2.35e-5 ≈ −8.18e-3 (observed −8.155e-3).
- Delayed: −8.199e-3 + 1.112e-3 + 2.35e-5 ≈ −7.06e-3 (observed −7.068e-3).

The stale target sat on the far side of the tracker's step, opposite in sign to the cascade's step at 120.2, so it cancelled 1.1e-3 of the jump by chance. Without the delay the cascade tracks the command in force exactly, and the jump is its own reaction to the fresh airspeed sample. Tracking cannot remove that reaction.

## Task 6: the two sweeps

The sweeps were done read-only by a delegated agent. I checked Motor, DerivativeFed and GearReader against `test/fixtures.jl` myself.

**Sweep 1, user controllers of the library's shape: 3 found, none marked.**
- 79 `y_feedthrough` definitions checked:

| File | Definitions |
|---|---|
| `test/fixtures.jl` | 33 |
| `test/test_build.jl` | 34 |
| `test/test_assembly.jl` | 7 |
| `test/test_discrete.jl` | 1 |
| `test/test_library.jl` | 1 |
| `examples/src/longitudinal.jl` | 1 |
| `docs/src/tutorial/autopilot.md` | 1 (a copy of the example's) |
| `design/prototypes/dual_model_uses.jl` | 1 |

- **Motor** (`test/fixtures.jl:162/166`): `y_feedthrough` does not read `M_load`, which `x_deriv` reads. It is fed only from the root, so no false loop arises.
- **DerivativeFed** (`fixtures.jl:1056/1058`): `b` is read by `x_deriv` alone. It is the deliberate unmarked case, refused in `test_build.jl:209-233`, the tangle's chord and the `d/y → g/e → d/b` pair. Its comment (`fixtures.jl:1044-1050`) predates the mark.
- **ThrowingFeedthrough** (`test_build.jl:908/910`): `y_feedthrough` throws, and nothing reads `in`. It is fed only from the root.
- The patch's own fixtures and the `UnmarkedSum` twin are in the shape on purpose.
- `examples/` and the docs show none outside the library controllers.

**Sweep 2, the third loop shape: no tree shows it.**
- 24 build-refusal sites were examined: `test_build.jl` 10, `test_descriptor.jl` 2, `test_library.jl` 12. Two more are synthetic message tests with no model built.
- Every one is a real loop, or the mark's case: DerivativeFed, `UnmarkedSum` and `MarksStripped`.
- None is the cross-coupled multi-port case.
- **Latent candidates, not wired into any loop:**
- **GearReader** (`fixtures.jl:1617-1621`): `drag` reads `gear` and `x`, `code` reads only `gear`.
- **In `src`, the four controllers:** `u` reads `u_min` and `u_max` through `clamp`, while `u_raw` reads neither. With `u_min` or `u_max` as a port, a wire from `u_raw` through a neighbour into it would be the third shape. Neither the mark nor `y_state` can cure that. No test wires `u_raw`.

## Task 7: the bookkeeping

**`design/code_map.md`, edited in the worktree**
- `leaves.jl`: both markers, `_withholds`, `_unmarked`, `retype_entry`, `_holds_marker`.
- `declare.jl`: the two docstrings; `contract_at` stripping the mark on both tiers; a bullet on the mark's readers (`withheld_faces`, `feedthrough_faces` and who shares it, `bundle_read_reason`); `invoke_probed`'s arm.
- `model.jl`: `_species`.
- `assembly.jl`: `classify_tier`'s `:mark_on_port`, the nested check over either marker, and the top mark read through.
- `build.jl`: `_outputs`, `probe_stage2` and `compile`.
- `show.jl`: `_feedthrough`.
- `descriptor.jl`: `no_feedthrough`, from format 3.0.
- `diagnostics.jl`: the mark's arms.
- `library.jl`: `direct_parameters`, the four rosters, the marked faces.
- Spec lines: §8.2 added to five of them, and §5.2 and §13.8 to diagnostics'.
- `check_refs.jl` and `check_rows.jl` both pass.
- `test_build.jl` and `test_library.jl` have no entry in the map, so their fixtures get none.

**Docstring roster checks (`design/tools/`)**
- `docstring_roster.jl`: 201 entries and 221 docstrings, against the base's 200 and 220. Every check is empty.
- Summary lengths: `NoFeedthrough` 14 words, `u_types` 19 (unchanged), PID and DiscretePID 10, the trackers 14.
- `docstring_signatures.jl` prints the same output as on the base tree.

## The rulings: what each changed and which runners reran

**1. Descriptor format 3.0**
- `DESCRIPTOR_FORMAT = (major = 3, minor = 0)`.
- Schema: `major` const 3. Its description now says "Version 3.0" and adds one sentence: the bump is major because a 2.0 reader would draw edges into marked faces (§8.2, D-483).
- The two `format_version` pins now expect 3.0. The testset name "at version two" became "from version two".
- The code map says 3.0.
- Reran: gate 2 and gate 3. M13 and M14 were killed under 2.1, before the change.

**2. The cycle message**
- The worktree holds the user's final wording. After the §5.5 sentence the message ends: "If a member's `y_feedthrough` does not read its input on the loop, mark that input `NoFeedthrough` in `u_types`. If it reads that input only for an output off the loop, split or refactor that member (§5.4, §8.2)".
- Changed in `src/diagnostics.jl`, the pin in `test_diagnostics.jl`, `README.md`'s quick start and mutant M15.
- `docs/src/index.md` is untracked: `make.jl` copies it from the README at build time.
- A grep for "split or refactor" finds one other copy, in a frozen increment record (`design/increments/20261202_drop_cycle_classification/notes_drop_cycle_classification.md:732`). Records stay untouched, so I left it.
- Probe p05 runs the README's quick start and finds the printed refusal in the actual error text.
- Reran: M15 on the final text (diagnostics) and gate 3.

**3. The unseedable-tap refusal strips the mark**
- `_seeded_tap` in `src/linearize.jl` now names the pinning entry through `_unmarked`, with a comment saying why.
- New fixture in `test_linearize.jl`: `MarkedPinnedSum`, with `e = NoFeedthrough{Pinned{Float64}}`, and its model `lin_marked_pinned()`.
- The pinned-root-input testset now asserts `pinning == [("g", :continuous, Pinned{Float64})]`. Its name now also says the mark is stripped and cites §8.2.
- The mutant is M23 (drop `_unmarked`), killed on the linearize runner.
- Reran: gate 2 and gate 3. Gate 3 covers readers, conditions and trim as well.

## Still undone, and why

- **For you to write (per the task):** the inventory rows, the spec, the log and the companions.
- `longitudinal_aircraft.md:557` still quotes the jumps as 0.0025 and 0.0028; they are now 0.0026 and 0.0027.
- The predecessor's list of spec, log and companion edits still stands.
- **R10 section not written:** engage.md's "The tracking wires" section is still the predecessor's placeholder comment, which leaves it to you.
- **Docstring links not checked by the build:** the named-pages build checks no docstring, so the four bare `NoFeedthrough` links are unchecked there. Only the whole-site build would check them, and I did not run it. They follow the file's existing `[`Pinned`](@ref)` form.
- **Side effect of probe p05:** its first version also ran the README's `Pkg.add(url = …)` block in the test environment. Pkg fetched the public GitHub repository into the depot, then failed on an assertion before writing anything. `Manifest.toml` is unchanged and identical to the real tree's. The probe now skips that block.
- **Pre-existing, outside the patch:** tracker.md's "agree to 2e-14" sits against an output of 9.7e-15. The patch does not touch that block, so I left it.
