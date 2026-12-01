## 1. What the worktree builds

The worktree is `/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_4`, detached at `9b33047a`. Nothing is committed, and its `git diff` is saved as `tutorial_4_probes/prototype.patch`. The diff touches 3 files, +403 and −299 lines.

- **`examples/src/longitudinal.jl` (571 lines)**
  - `closed_loop` and `trimmed` are removed.
  - `lqr_gains` takes its weights by name through the helper `weights_by_label`.
  - New names: `@enum FlightMode MANUAL CASCADE TRACKER`, `mode_selection(solution)`, `tracker(linearization)`, `flight_modes(solution, linearization; noise_psd)` and `manual(solution)`.
  - Per the user's lean on seam 2, the INS now measures γ:
    - `sensing` gains the input `γ`, the children `ins/γ_noise` (seed 13) and `ins/γ_meas`, and the output `γ_meas`.
    - `sensor_noise_psd` becomes `(q, θ, γ = 5.0e-9, h, V)`.
    - `feedback_wires` gains `"plant/γ" => "sensing/γ"`.
  - The `longitudinal_taps` docstring named `closed_loop`'s tracker. It now names chapter 9's `tracker`.
- **`examples/src/RedstoneExamples.jl`**: imports `Fn` and `Select`, and drops `SumJunction` and `Junction`, which the removal left unused. `Source` and `Step` were already unused at the tip; I left them and mention them here.
- **`examples/test/test_longitudinal.jl` (908 lines)**: the closed loop's helper and its 6 testsets are gone, chapters 5 to 7's pins are extended, and 8 testsets for chapter 9 are added.

**Gate: green, 313 of 313.** The testset takes 40.8 s and the whole run 45.3 s wall (`gate2.log`). The tip read 270 of 270 at 34.8 s (`gate_baseline.log`, 55.5 s wall including a 16 s precompile).
- Two docstring-only edits came after that gate run. The mutant runs used copies taken after them, and every one counts 313 tests.
- Allocations through `phase_bodies` are 0 B on all four bodies (`p08_tour.out`). The model also builds under `(Float64, LinearizeDual)` (`p01_build.out`, `p08_tour.out`).

## 2. The readings

All probes are in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_4_probes/`.

**Seam 1, the names.**
- **Built:**
  - The enum is `FlightMode` with `MANUAL`, `CASCADE` and `TRACKER`. Wires read `"select_δe/MANUAL"`, `"select_δe/CASCADE"`, `"select_δe/TRACKER"`, and the root input is `mode`.
  - The group function is `mode_selection(solution)`, kept under the child name `selection`, so the paths stay chapter 6's: `"selection/δe"`, `"selection/δe_prev"`, `"selection/latch"`.
  - The tracker group is `tracker(linearization)`, child `tracker`, with its leaf `lqr`. Its paths are `"tracker/lqr"` and `"tracker/δe"`.
  - The root is `flight_modes(solution, linearization)` and its initial condition `manual(solution)`.
- **Alternative B:**
  - The enum `Controller` with `PILOT`, `CASCADE`, `LQR`. Wires read `"select_δe/PILOT"` and `"select_δe/LQR"`, and the root input is `controller`. `PID` cannot be an instance, because the module imports `Library.PID`.
  - The group function `selector(solution)`.
  - The tracker as `lqr_controller(linearization)` with its leaf `tracker`, giving `"lqr_controller/tracker"`, as `closed_loop` had it.
  - The root `two_autopilots`, with the initial condition `in_hand(solution)`.
- **Alternative C, from your message: keep `closed_loop` for the root and `trimmed` for the initial condition.**
  - In favor: the inspector's fixture `closed_loop.json` and the records keep a name.
  - Against: the signature changes from `(solution, gains)` to `(solution, linearization)`, every model since chapter 4 is a closed loop so the name says nothing about chapter 9, and older records citing `closed_loop` would then point to a different model.
  - Against `trimmed`: every chapter's initial condition is at trim, and this one starts in `MANUAL`, as `hand_flown` does.
- **What changes under B or C:** renames only, in the five definitions, the wires and the testset. No figure moves.

**Seam 2, what the tracker reads.**
- **Built, per the user's lean:** the INS measures γ beside θ. The density is 5.0e-9 rad² s, the same as θ's, which gives 0.0005 rad per sample at 50 Hz. The probed std is 0.0005023.
- **Why the INS:** an INS gives the velocity vector, and γ comes from it, so the INS fits better than the air data system.
- **Seeds:** the noise draws depend only on the seed and the tick count (`gaussian(seed, k)`). No other noise stream moves, and the plant of chapters 5 to 8 is untouched, since nothing there reads `γ_meas`.
- **Rejected alternatives:**
  - γ read from the plant: the hunk is `alt_gamma_from_plant.patch` (the whole draft diff), with its figures in `alt_gamma_from_plant_figures.txt`.
  - The γ column of `K_fbk` zeroed: the figures look better (peak 1050.12, settles in 19.8 s), but the controller is then no longer the LQR design.
- **What the measured state costs**, on the 50 m step under the tracker, noise on (`p02_state_rate.out`, `p06_standby.out`):

| Tracker reads | Peak | Late h after 75 s | Late V | V excursion | Elevator jitter |
|---|---|---|---|---|---|
| True state | 1052.327 | 0.0441 m | 0.0008 m/s | 1.225 m/s | 2.8e-10 |
| Measured, γ from the plant | 1052.271 | 0.0585 m | 0.0058 m/s | 1.232 m/s | 2.0e-2 |
| Measured, γ from the INS (built) | 1052.278 | 0.0570 m | 0.0061 m/s | 1.228 m/s | 2.1e-2 |

  - With every noise off, the built model peaks at 1052.323 with a jitter of 3.0e-6.
  - The jitter comes from `K_fbk`: noise on h alone gives 1.5e-2, on q 1.2e-2, on θ 1.0e-2, on V 2.8e-4 (`p04_noise_share.out`).
  - The elevator command's std is 4.9e-3 rad. Behind the actuator its largest change is 9.9e-4 against the cascade's 1.5e-4.
- **What moves in chapters 5 to 8:**
  - Pins that moved:
    - Unanchored components 14 → 16, and the testset's title "fourteen" → "sixteen".
    - The divisor dictionaries gain `sensing/ins/γ_noise` and `sensing/ins/γ_meas` at 4.
    - The noise-off equality gains `(:γ_meas, :γ, 50)`.
    - The per-sample deviations gain γ.
    - The correlation check covers five draws and ten pairs; the largest is still −0.057 (IMU against altitude).
  - Unchanged: the trace's schemas (the root inputs did not change), and the rest, climb, approach and replay figures (bit-identical; every old pin passes as it was).
  - `feedback_wires` gains one wire.
  - **Page lines that no longer match (listed, not edited):**
    - `autopilot.md`:
      - 52–55: the INS measures the pitch angle only.
      - 102–106: "The four densities".
      - 126: the constant.
      - 128–147: the page's own `sensing`.
      - 236–247: the page's ten wires, which lack `plant/γ`; once its `sensing` gains γ they are refused as unconnected.
      - 258: "fourteen", and the printed refusal now lists 16 paths.
      - 320: `quiet` lacks γ, so a `sensing` that reads `noise_psd.γ` fails.
    - `engage.md` 120: "ten wires" in `feedback_wires`, now eleven.
    - `approach.md` and `replay.md` still match. Their checks against the package compare the plant, which is unchanged.

**Seam 3, the tracker's rate.**
- **Built:** the IMU's multiplier, 200 Hz.
- **Rejected:** the INS's multiplier and the air data's.
  - At 50 Hz every variant limit-cycles: the elevator's std is 0.33 to 0.35 rad and the late h error 1.4 to 11.8 m. The cause is the actuators' rate limiters at the base tick behind a 50 Hz command.
    - `closed_loop` from the tip flies its 50 Hz tracker cleanly under every deployment (1052.31).
    - Moving our limiters to 50 Hz restores the same figure, 1052.313 (`p03_old_loop.out`), and 1052.318 with the noise on (`p06`). But that changes chapter 5's `actuators`.
  - At 10 Hz the loop diverges even with the limiters at 10 Hz: the late h error is 34 to 64 m.
- **Hunk:** one line, `sample_times = (lqr = Relative(sensor_multipliers.imu),)`.

**Seam 4, the standby and the handovers.** All six handovers, in steady flight and mid-maneuver (`p05_handovers_default.out`), and the tour flight (`p08_tour.out`). The verdict: clean between the two controllers.

- **Steady flight, noise on** (jump in the selected elevator / throttle command, then the elevator's largest change behind the actuator):

| Handover | Elevator command | Throttle command | Behind the elevator actuator |
|---|---|---|---|
| Cascade → tracker | 3.8e-3 | 2.4e-3 | 3.5e-4 |
| Tracker → cascade | 5.8e-3 | 7.7e-5 | 7.8e-5 |
| Pilot → tracker | 6.9e-3 | 1.9e-3 | 4.4e-4 |
| Pilot → cascade | 6.3e-4 | 1.06e-2 | — (chapter 6's figures) |

- **Mid-climb, handover staged at 10 s:** cascade → tracker 2.15e-2 elevator, 1.8e-2 throttle, 9.5e-4 behind the actuator; tracker → cascade 2.1e-3 and 1.26e-2.
- **Hand-backs to the pilot** jump by the gap between the controller's command and the pilot's, up to 0.59 on the throttle mid-climb. That is by design, not a standby lag.
- **Standby lags, noise on** (`p06_standby.out`):
  - The standby tracker, while the cascade flies the step, peaks 0.527 rad off at 5.01 s and is back under 0.1 at 5.055 s. Its largest gap is 0.049 over [5.5, 60), 0.021 over [10, 60) and 0.018 over [15, 60); on the throttle 0.017.
  - The standby cascade, while the tracker flies, over [15, 60): q_ctl 0.0206, V_ctl 0.0189, h_ctl against θ_meas 0.0077, θ_ctl against q_meas 0.0279.
  - While the pilot flies, over [8, 30): cascade 0.0048 elevator and 0.0255 throttle; tracker 0.0231 and 0.0117.
- **`Tt` stays 0.02 s.**
  - The tracker's `Tt` does not change its engage jump: 6.9e-3, 8.5e-3 and 9.4e-3 at `Tt` = 0.02, 0.005 and 0.
  - The jump into the tracker comes from the fresh air data sample stepping its `K_fbk` term on h (−0.0236 rad/m). That sample arrives on the latch's own tick.
- **Latch: kept at the air data's multiplier, one latch for every controller.**
  - Rejected: the latch at 1. It shrinks the jumps into the tracker (pilot → tracker 1.5e-4, cascade → tracker 4.7e-4) but raises tracker → cascade on the throttle to 6.2e-3, and a staged mode would no longer reach every controller on one tick.
  - The latch at 4 gives mixed figures (`p05_handovers_latch4.out`).
- **Each controller's `engaged`:** two `Fn{FlightMode, Bool}` components inside `mode_selection` publish one-hot flags. The tracker group widens its flag into a 2-vector with `Fn{Bool, SVector{2, Bool}}`.

**Seam 5, the ground.** As you leaned: the model stands at `piloted`'s level, with no `GroundContact` and no output faces.

**Seam 6, the gains.** Every gain, weight and `Tt` is kept. No figure forced a change.

**Seam 7, what the page needs from the package** (`p07_eigen.out`).
- The continuous `LQRTracker` on the plant, linearized with taps on the tracker's state (`get_state("lqr", "[1]")` and `"[2]"`), gives eig(A_aug − B_aug K) to 4.6e-14:
  - −23.5347
  - −3.6741 ± 0.9883i
  - −0.1585 ± 0.0955i
  - −0.0966 ± 0.0789i
- The DC gain from the references to (h, V) is the identity.
- It needs no name in the package: about 12 lines of `Group` and a tap set. They are the testset helpers `design_loop` and `design_taps`, so the pin exists and the page can build the loop by hand.
- Alternative: ship it as a package name, for example a continuous tier of `tracker`. The hunk would be that helper moved into `longitudinal.jl`.
- The airspeed-excursion evidence works: 1.228 m/s under the tracker against 3.899 m/s under the cascade.

**Further readings:**
- **Pack order.** The order of the tracker's packed vectors is fixed by hand to `longitudinal_taps()`'s labels. Alternative: build the pack wires from `linearization.x_labels`, at the cost of a page that is harder to read.
- **Trims.** The trims pass as the linearization's `x₀`, `u₀` and `y₀` directly; the tracker converts a plain vector.

## 3. The measurements

| Figure | Value | Script |
|---|---|---|
| Rest at trim, noise off, 60 s: MANUAL / CASCADE / TRACKER | 9.2e-9 / 2.5e-10 / 2.7e-10 m | p08_tour |
| Step under the cascade: peak, within 1 m, late h / V, V excursion | 1050.063, 24.37 s after the step, 0.0795 / 0.0235, 3.899 | p06_standby |
| Step under the tracker, same figures | 1052.278, 39.67 s after the step, 0.0570 / 0.0061, 1.228 | p06_standby |
| Step under the tracker, noise off | 1052.323, V excursion 1.215 | p06_standby |
| Standby tracker: peak, back under 0.1, gap over [15, 60) | 0.527 at 5.01 s, 5.055 s, 0.018 | p06_standby |
| Tour: latch times | 30.2, 65.2, 120.2, 150.2, 180.2 s | p08_tour |
| Tour jumps, elevator / throttle / actuator: cascade → tracker mid-climb | 4.29e-3 / 2.04e-2 / 9.0e-4 | p08_tour |
| Tour jumps: tracker → cascade at 120.2 s | 3.63e-3 / 7.21e-3 / 9.3e-5 | p08_tour |
| Tour jumps: cascade → tracker at 150.2 s | 7.55e-3 / 8.16e-3 / 3.4e-4 | p08_tour |
| Tour jumps: tracker → pilot | 3.89e-3 / 4.22e-3 | p08_tour |
| Handover during the pull-up, staged at 7 s: tracker → cascade | 0.0211, actuator 2.5e-3, catches up at 7.315 s | p11_pullup |
| Same, cascade → tracker | 0.0331, actuator 1.2e-3, catches up at 7.25 s | p11_pullup |
| Eigenvalue match, DC gain | 4.6e-14, identity | p07_eigen |
| `lqr_gains` on a permuted tap set | gains permuted to within 1.9e-13 | p09_gains |
| γ noise per sample | 0.0005023 rad | p08_tour |
| Gate: count, testset time, wall | 313/313, 40.8 s, 45.3 s | gate2.log |

## 4. The pins and their mutants

`mutants.py` ran 16 source mutants, each alone on a copy of the worktree (`mutants.out`, logs under `mut/`). **All 16 turned red; none survived.**

| Testset (pinned values) | Mutants that turn it red |
|---|---|
| `lqr_gains` by name: three gain entries, permuted-tap gains, free keyword order, three `ArgumentError`s | weights by position; name check removed; `K_int` negated; V weight 4 |
| Continuous loop: eigenvalues ≤ 1e-9 from the design, λ₁ and the slowest pair, DC gain | `K_int` negated |
| Rest under the three modes, ≤ 1e-6 | `x_trim` off by 1 m; `flight_modes` dropping `noise_psd` |
| Bypassed delays: one `AlgebraicCycle`, 7 members | built as probed (the classification is not pinned, see section 6) |
| Step (tracker 1052.278 ± 0.003, within 1 m at 44.667 s, late ≤ 0.09 / 0.01, V excursion 1.228, cascade's 3.899) | tracker at the INS's rate; `Tt` 2; reading the plant's γ; flags swapped; selects swapped; γ seed shared; γ density up; V weight; `K_int` |
| Standby gaps (≤ 0.027, ≤ 0.025, 0.03, 0.03, 0.012, 0.04, and the peak window) | tracker always engaged; `Tt` 2; flags swapped; selects swapped; INS rate |
| Latch timing and which command is selected between handovers | latch at the default rate; selects swapped |
| Handover jumps (three pinned exactly, every jump bounded, actuator ≤ 1.5e-3) | latch default; plant γ; always engaged; seed; density; others |
| Chapters 5 to 9: no anchor, divisors | tracker at the INS's rate; latch default |
| Chapter 5: γ's deviation and five-way correlation | γ seed shared; γ density up |
| Unanchored count 16, noise-off γ equality | γ from θ, which leaves `γ` unwired, so every model using `sensing` refuses to build: a structural red |

Note on the plant-γ mutant: it turns red only on the tightened peak tolerance (the plant-γ run peaks at 1052.271) and on the handover jumps.

## 5. The companion's closed-loop figures, now and on the new model

| `longitudinal_aircraft.md` section 4 says | New model |
|---|---|
| Every discrete component at 50 Hz, `Tt` one period | Rates 200 / 50 / 10 Hz, `Tt` 0.02 s (0.22 of the gap closed per tick at 200 Hz) |
| Standby within about 0.015 once the fast part is over | Tracker 0.018 over [15, 60); cascade loops 0.0206 / 0.0189 |
| Pitch-rate and attitude loops a few hundredths off | 0.0206 and 0.0279 |
| Standby tracker within 0.034 over the climb after 0.5 s | 0.049 over [5.5, 60) |
| Standby tracker peaks at 0.43 rad | 0.527 at 5.01 s |
| Back under 0.1 within 60 ms | 5.055 s, 55 ms after the step |
| Within 0.015 after 10 s | 0.021 |
| Steady switch at 60 s: 3.45e-4, below 5.05e-4 of jitter | Actuator 3.5e-4. That is above the cascade's 1.1e-4 jitter behind the actuator and below the tracker's 6.4e-4 |
| Switch at 10 s: command 1.1e-2, actuator 1.5e-3 | 2.15e-2 and 9.5e-4 |
| Hand-back at 10 s: 2.3e-3 | 2.1e-3 |
| Hand-back at 7 s: about 0.09 rad, about 0.1 s to catch up | 0.0211, catches up in 0.115 s |
| Held within 0.1 m by 80 s; cascade no overshoot, tracker about 2 m | Late errors after 75 s: 0.0795 m and 0.0570 m; tracker overshoot 2.28 m |
| Airspeed strays about 4 vs 1 m/s | 3.899 vs 1.228 m/s |
| Within 0.02 m/s after 80 s | 0.0235 (cascade), 0.0061 (tracker) |
| 0.3 m altimeter noise | Chapter 5's sensing |

## 6. Friction (R17)

1. **Possible framework issue, unruled: the bypassed-delay cycle is classified `:artificial` under `Select`.**
   - Through a `Switch` (chapter 6) the same wiring gives two `:real` cycles. Through `Select` it gives one cycle, classified `:artificial`.
   - Its dead hops are each Select's `CASCADE → y` and `TRACKER → y` (`p10_bypass.out`). The global tracer reads `Select` at its nominal mode, `MANUAL`, where those inputs are dead.
   - The cycle closes once the mode is `CASCADE` or `TRACKER`, and an `:artificial` verdict invites the escape hatch. `code_rules.md` says "a cycle through a discrete stage-2 component is … `:real` … never `:artificial`"; this is a counterexample.
   - Call: `build(Group(flight_modes(...); local_wires = undelayed))`.
   - This touches `src/`, so it is out of my charge. The testset leaves the classification unpinned.
2. **No `@nospecialize` issue, but an unexpected break.** A rate limiter at the base tick behind a slower tracker turns a 50 Hz design into a limit cycle. Nothing warns of it. This is a modeling trap, not an API one. Call: the tracker at `Relative(4)`.
3. **The enum's instances share the module's namespace.** An instance named `PID` collides with the imported `Library.PID`.
4. **`lqr_gains` by name** is settled by this increment.

## 7. Not verified, and what is left

- I did not build or edit any page, and did not run the docs build.
- I did not rerun the gate after the final two docstring edits (the tracker's pack sentence and `longitudinal_taps`). The mutant runs, taken from copies made after those edits, each count 313 tests.
- The compile-latency split was not measured.
- The cold review's floor gate was not run.
- I did not explain why `Switch` and `Select` classify the cycle differently beyond the tracer's dead-hop report.
- The record's prose and the companions are yours to write. `examples_inventory.md` section 3 and `longitudinal_aircraft.md` section 4 both still describe `closed_loop` and a four-measurement `sensing`.
- Notes: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_4_probes/notes_prototyper.md`, with five milestones.

