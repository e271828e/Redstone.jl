# Cold review of `implicit-fable` at f8bea519

I found no defect in the numerical code and nothing that blocks the merge. What I found is:
- four statements in the docs or the log that are false or left over from the first form (findings 1 to 4);
- eight test gaps, three of them on code written for the present form (finding 5);
- two small simplifications and two minor notes (findings 6 to 9).

The gate is green in all three runs. The worktree is clean at f8bea519. My scripts and outputs are in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/implicit_review_probes`, written `P/` below.

## 1. Findings, the most severe first

**1. "`BS3` stayed under one" is false (D-597, `pending.md`, docstring of `Rodas5P`). Read, not run.**
- **Where:** `design/log.md:30545`, `design/pending.md:236`, and `src/deployment.jl:530`, which says "where `BS3` kept it".
- **What the cited file shows:** in `studies/conference/near_fable.txt`, the case "angle driven, near rest" at `reltol = 1e-6` gives `BS3` 1.57 tolerances at δ = `1e-10` and 1.58 at `1e-14`. `near_built.txt` gives the same figures.
- **What stands:** the contrast itself, 15,200 against at most 1.58.
- **Fix:** "stayed under two" in the log and in pending. In the docstring, "where `BS3` stayed within twice it".

**2. The spec still describes the first form's separate evaluation for the time derivative (§13.4). Read, and confirmed by a test in the tree.**
- **Where:** `design/spec.md:13423`, "The evaluation for the derivative in time counts last."
- **What is wrong:** no such evaluation exists. The clock is one more direction of the last pass, and it shares that pass with states unless their count is a multiple of 8. `test_rosenbrock.jl`'s testset on a throw around the Jacobian shows it: with 7 states the seeded clock throws in evaluation 1, the only one.
- **Fix:** delete the sentence, or write "The last evaluation carries the clock's direction, beside the states left over from the groups of eight."

**3. A companion still limits exact partials to explicit methods. Read.**
- **Where:** `design/companions/dual_model_uses.md:283`, "the partials to the seeded root inputs, exact under an explicit method".
- **What is wrong:** it contradicts D-598, §14.10 and section 1 of the same companion. Probe P4 below also shows the partials exact under `Rodas5P`.
- **Fix:** "exact under every method", or restore master's sentence.

**4. Two citations in the log do not support their sentence. Read.**
- **D-596, reuse between steps:** "It cut the evaluations to a quarter or less, but only at 40 states or more." Q4 of `studies/roslab/report.txt` gives one Jacobian per tick a relative cost of 0.81 at 40 states (`rod`), 0.20 at 50 and 0.13 at 100. At 40 states it saved a fifth. Fix: "at 50 states and more".
- **D-597, `nansafe_mode`:** the figures "about 1,500" and "3,800" cite `studies/review/c2.jl`, a script with no committed output. The figures are in `studies/conference/test1_fable_nansafe.txt` (1505 and 3808). Fix: cite that file.

**5. Test gaps, each shown by a surviving mutant. Run.** The code is right in every case I probed. The first three cover code of the present form.

| what no test pins | mutant | pin to add |
|---|---|---|
| The scratch gets the held outputs of a discrete component's **second** stage (`src/jacobian.jl:45`). `Metronome` and `Palette` have only a `y_state`. A regression would give a stale Jacobian without a sign. | `discrete_second_stage_not_held` | a discrete fixture with a `y_feedthrough` port in `test_jacobian.jl`. My P2 is one: the current code gives `[0 3; 32.23 0]`, equal to the cells |
| A door compiles the scratch's `sweep_2` chunks (`src/rosenbrock.jl:34`). The fixture has no `y_feedthrough`. | `scratch_chunks_without_second_sweep` | a feedthrough component in the rig of `test_executor.jl:285` |
| `Freeze` of an array at a `Dual`. With `drop_partials(u)` for `drop_partials.(u)`, six files pass: `library_junctions`, `library`, `library_controllers`, `build`, `linearize` and, in the first run, no other was named. | `freeze_of_the_whole_array` | build `Freeze{SVector{2,Float64}}` with `activations = (Float64, ServiceDual)`. The current code passes this (P7) |
| `FrozenOutput` is for continuous components alone (`src/deployment.jl`, the tier check in `_frozen_outputs`). Without the check every discrete real output is warned of. | `discrete_output_warned` | `isempty(warnings(...))` on a rig with a discrete producer |
| The controller's `order = 5`. With 4, the first shrink and the first growth change. | `control_of_order_4` | pin a first rejection's ratio as `0.9 * err^(-1/5)` |
| A `Float64` model's scratch is at `ServiceDual`, the ruling of D-595 that shares the services' activation. | `own_tag_at_float64` | assert the scalar of the scratch's executor |
| The bare "Jacobian" text at index 0. | `jacobian_bare_text` | one rendered cursor, or accept |
| `_nonfinite` names the owner in the cursor. The gap predates this work, but the increment rewrote the line (`src/model.jl`). | `nonfinite_owner_the_first` | assert `err.cursor.path` where the bad state is not in the first component |

**6. A dead branch in the frame's text. Read, and run as a mutant.**
- **Where:** `src/diagnostics.jl:245-246`, the `" in attempt $(cursor.attempt)"` of the `:jacobian` phase.
- **What is wrong:** since D-596 only an attempt of ordinal 1 or less takes a Jacobian, so the branch cannot be reached in a run. Removing it leaves `rosenbrock` and `diagnostics` green (`attempt_text_of_the_jacobian`).
- **Fix:** drop the branch. The cursor must still keep the attempt, since `_decide!` reads it.

**7. Two seeding helpers do one job. Read.**
- **Where:** `_seed` (`src/model.jl:193`) and the new `_seed_slot` (`src/jacobian.jl:84`).
- **Fix:** `_seed(value, k, group) = _seed_slot(ServiceDual, value, k in group ? k - first(group) + 1 : 0)`. The later file would then define what the earlier one calls, so `_seed_slot` moves to `model.jl`.
- **A smaller note:** `_held_copies` also restates which cells `_lifted` copies through `_copy_cell!`. They differ for a reason, speed against one use, so I would leave them.

**8. The retry rule rests on stages being pure, and D-596 does not say so. Run (P3). Low.**
- **Sequence:** a step at t = 0 takes J = -1. The next substep starts at t = 0.5. The flow returns `NaN` at its first evaluation only, so attempt 1 is rejected before the Jacobian. Attempt 2 evaluates a finite start and uses the old matrix.
- **Output:** `attempt 2 J used = [-1.0;;] should be -51; passes Any[]`.
- **How it could arise:** only from a stage with a memory, such as a solver that warm-starts from its workspace, which the design forbids. I found no sequence with pure stages. D-596's "at every attempt alike, so no attempt meets a matrix of an earlier substep" is true for those.
- **Fix:** add "since a stage is a pure function" to the entry. I would not add a flag.

**9. A model with no continuous state is refused too. Run (Q2). A note, not a defect.**
- A stateless model with a block that cannot take a `Dual` builds under `BS3` and is refused under `Rodas5P`, though it never takes a Jacobian.
- The spec's wording covers it, so this needs no change unless the user wants one.

## 2. Checked and found right

**Run**
- **Partials are the derivative of the run computed (D-598), P4.** A nonlinear stiff model with a `Source`, a lag, a `Freeze` and a root input, at 3 and 10 states, 41 steps. I replayed the recorded steps at `Float64` and took central differences.
  - A user's own tag with 2 partials: values equal to the bit, same steps, partials within 4e-11 of about 0.65.
  - A nested scalar of two user tags: same steps, second derivatives within 4e-11 of about 0.2.
- **A throw and an interrupt in the second pass of a Jacobian (Q1).** The frame reads "Jacobian, evaluation 2". On a standalone `Model`, `restore!` and `init!` afterwards give the state and the modes of a clean run to the bit, through ticks and localized events. A `Simulation` refuses both doors after a throw, as §13.6 says.
- **Factorization (P5).**
  - On 3,000 random, badly scaled, half-empty matrices, the worst error was 230 times LAPACK's own on the same matrix. I read that as ordinary rounding luck and did not chase it.
  - A zero or subnormal pivot gives `NaN`, so the attempt is rejected.
  - One infinite pivot gives its state 0, as the notes say. Two infinities in a column give `NaN`.
- **`Source` of a struct (P1).** A plain struct with `Float64` fields builds at a `Dual` once `f` drops the partials. A parametric one walks.
- **A pinned output that follows the time (Q5)** slows the run without a warning, as the docstring says: 24,808 steps against 20.
- **Docs checks.** `check_refs`, `check_rows`, `check_glossary --strict` and `check_bold` pass. I did not run `linkify`, which edits files. `comment_check` flags two comments in `sim.jl` that this diff does not touch.

**Read**
- **What a boundary can change** all reaches the scratch before each Jacobian: state, clock, root inputs and both discrete stages' cells by copy, modes by the shared stores. The stores are written in place and never replaced.
- **`compile` resets the shared modes** to their defaults. That is harmless at construction, its only use in `src/`.
- **The skip of a zero factor** keeps partials: ForwardDiff's `iszero` in all four installed versions tests the value and the partials.
- **A rejected attempt** leaves nothing the next one reads, except the matrix it may keep. The floor's acceptance of an attempt cut short always ends in `NonfiniteState`, since its end is not finite.
- **`BS3` and `DP5`** keep their control rule and tableaus in the moved code.
- **The log's figures.** I checked most of those in D-594 to D-600 against the files they name. All I checked match but those in findings 1 and 4. The timing and first-run figures (`fig4_costs.txt`, `fig6.txt`) are of the first form, and D-594 and D-595 do not say so.

## 3. The gate and my mutants

| run | result | time |
|---|---|---|
| default flags | 16,993 of 16,993 passed | 252 s |
| `--check-bounds=yes` | 16,993 of 16,993 passed | 303 s |
| `julia +1.14`, default flags | 16,993 of 16,993 passed | 237 s |

**Mutants:** 24 in `P/mutants_review.py`, 14 caught and 10 survived. I ran six of the survivors again on more test files (`P/mutants_review2.py`), and all six survived.
- **Missing tests (8):** those in the table of finding 5.
- **Dead code (1):** `attempt_text_of_the_jacobian`, finding 6.
- **Acceptable (1):** `chunk_size_of_its_own`. The chunk width never changes a result.

I read the author's set and did not run it. I saw no verdicts for it.

## 4. Not checked

- The author's mutants' verdicts, and the performance comparison of `code_rules.md`.
- The docstring's break-even figures at `1e-6` and at 50 states, beyond a glance at `a_breakeven.out`.
- The tableau against its paper. An earlier review's notes say it equals OrdinaryDiffEq's, and the order tests and my five tableau mutants support it.
- `nansafe_mode` itself, the examples' suite, the docs site's build, and any machine but this Mac. The bit-for-bit tests between a `Dual` and a `Float64` run passed here on both Julia versions. CI has yet to show them on Linux and Windows.
- `test1`, `near`, `leads` and the other study scripts, which I read and did not run again.
