## 1. What changed in the worktree

I changed three files in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_4` and committed nothing.

- **`examples/src/longitudinal.jl`**: two lines. `lqr_gains`' default `qx` is now `(V = 5.0, γ = 0.1, θ = 0.1, q = 0.5, h = 20.0)`, both in the function signature and in the docstring's signature line. No other docstring line there states the excursions.
- **`examples/test/test_longitudinal.jl`**: +44 lines net.
  - The imports gain `sensor_multipliers`, `import Redstone: Relative` and `Delay`.
  - `fly_modes` takes a `model` keyword. Its default is the old body's `flight_modes(solution, linearization; noise_psd)`.
  - Two top-level helpers are new: `with_command_delay` and `tracker_at`.
  - The K11 testset is new, and the moved pins are updated (section 2).
- **`docs/src/tutorial/tracker.md`**: one line changed and 28 added. The `lqr_gains` default now matches the package's text exactly; a block comparison confirms that `lqr_gains`, `weights_by_label` and `tracker` are identical in both. The 28 lines are 14 `PROSE:` paragraphs, each followed by a blank line.
- **Patch**: `tutorial_4_probes/prototype.patch` now holds the worktree's `git diff`: 9 files, +1035 −313, 1682 lines. Before I started, it equaled the worktree's diff (kept as `tutorial_4_retune_probes/before.patch`).

**Gates**
- **Examples gate**: green, 337 of 337 in 46.4 s (`gate1.log`). That is 329 + 8 new assertions. Chapters 4 to 8 did not move: I edited none of their pins and all pass.
- **Whole site**: green, exit 0 (`build_site.log`). The one warning is Documenter skipping deployment. The tracker page's outputs equal the named build's. Every tutorial page's equality check prints `true`.

## 2. Pins that moved

All values are probed on design B (`p01_pins.out`, `p02_robust.out`). Each keeps its old form and tolerance. Where the form is a bound, I kept the old bound-to-probe ratio of about 1.5.

| Testset | Pin | Old | New | Tolerance |
|---|---|---|---|---|
| lqr_gains | K_fbk[1,3] | -4.203418995374915 | -1.92266690011287 | atol 1e-6 |
| lqr_gains | K_fwd[2,2] | 0.1112565144470926 | 0.109202537906548 | atol 1e-6 |
| lqr_gains | K_int[1,1] | -0.001895083272317787 | -0.0018540891409854 | atol 1e-9 |
| lqr_gains | K_fbk whole | row δe (0.00308, -2.0847, -4.2034, -1.0186, -0.02358); row δt (0.10255, 0.15103, -0.01963, -0.00052, 0.01416) | row δe (0.0098854181, -1.4266125627, -1.9226669001, -0.4326236927, -0.0181086746); row δt (0.1004478200, 0.1305915226, -0.0335987217, -0.0021386110, 0.0150382503) | atol 1e-6 |
| lqr_gains | keyword order free | qx (h 20, q 0.2, θ 0.05, γ 0.05, V 5) | (h 20, q 0.5, θ 0.1, γ 0.1, V 5) | `==` |
| lqr_gains | permuted difference (comment) | 1.9e-13 | 3.2e-14 | atol 1e-9 (unchanged) |
| design loop | eigenvalues | -23.5347, -3.6741±0.9883i, -0.1585±0.0955i, -0.0966±0.0789i | -6.7117±3.4808i, -2.9693, -0.2027±0.0946i, -0.1166±0.0882i | atol 1e-3 (λs[1] is now -6.7117-3.4808i) |
| design loop | design vs achieved (comment) | 4.6e-14 | 1.9e-14 | ≤ 1e-9 |
| rest by mode | tracker drift (comment) | 2.7e-10 | 2.1e-10 | ≤ 1e-6 |
| 50 m step | tracker peak | 1052.278 | 1052.642 | atol 0.003 |
| 50 m step | last snapshot off by 1 m | 44.667 s | 36.128 s | atol 0.05 |
| 50 m step | late h, late V (bounds kept) | 0.0570 m, 0.0061 m/s | 0.0512 m, 0.0077 m/s | ≤ 0.09, ≤ 0.01 |
| 50 m step | tracker V excursion | 1.2280 | 1.3210 | atol 0.02 |
| 50 m step | testset name | 1.23 m/s, 1052.28 m, 39.7 s | 1.32 m/s, 1052.64 m, 31.1 s | |
| standby | tracker δe gap [15,60) | 0.0180, bound 0.027 | 0.0112, bound 0.017 | bound |
| standby | tracker δt gap [15,60) | 0.0167, bound 0.025 | 0.0172, bound 0.026 | bound |
| standby | cascade q_ctl δe [15,60) | 0.0206, bound 0.03 | 0.0108, bound 0.016 | bound |
| standby | cascade V_ctl δt [15,60) | 0.0189, bound 0.03 | 0.0168, bound 0.025 | bound |
| standby | back under 0.1 (comment) | 5.055 s | 5.05 s | windows unchanged; [5.06,60) reads 0.0885 < 0.1 |
| handovers | δe jump at 65.2 | 4.289e-3 | 2.540e-3 | atol 5e-4 |
| handovers | δt jump at 65.2 | 2.036e-2 | 2.032e-2 | atol 2e-3 |
| handovers | δe jump at 120.2 | 3.625e-3 | 2.775e-3 | atol 5e-4 |
| handovers | δe jump at 150.2 | 7.551e-3 | 5.821e-3 | atol 5e-4 |
| handovers | δt jump at 120.2 | 7.209e-3 | 7.068e-3 | atol 1e-3 |
| handovers | δt jump at 150.2 | 8.158e-3 | 8.380e-3 | atol 1e-3 |
| handovers | δe jump at 180.2 | 3.894e-3 | 1.871e-3 | atol 5e-4 |
| handovers | δt jump at 180.2 | 4.223e-3 | 4.193e-3 | atol 1e-3 |
| handovers | actuator after each handover | 9.0e-4, bound 1.5e-3 | 6.35e-4, bound 1.0e-3 | bound |
| handovers | scale comment [115,120) | 1.57e-2 | 1.04e-2 | |
| jitter | tracker selected [115,120) | 1.573e-2 | 1.035e-2 | atol 1e-3 |
| jitter | tracker actuator [115,120) | 7.00e-4 | 4.36e-4 | atol 1e-4 |
| jitter | testset name | 0.016, 0.0007 | 0.010, 0.00044 | |

These pins did not move: every cascade pin on chapter 9's model (1050.0630, 29.37, 3.8991, the jitters 2.443e-3 and 1.26e-4), the latch instants, the jumps at 30.2 (6.28e-4 and 1.059e-2), the bypass cycle and the DC gain.

## 3. The new testset for K11

Its name: "chapter 9: the tracker's design is robust, so the 50 m step settles with 20 ms of command delay before the actuators, and with the tracker at the INS's multiplier (§6.3, §13.7)".

**How it builds the variants.** Two top-level helpers in the test file add no name to the package:
- `with_command_delay(model, solution, n_ticks)` adds `delay_δe` and `delay_δt` as `Delay(K = n_ticks, v0 = trim)`. It rewires `selection/δe → actuators/δe_cmd` (and the δt wire) through them, using `Group(model; children, local_wires)`.
- `tracker_at(model, multiplier)` replaces the tracker child with `Group(model.children.tracker; sample_times = (lqr = Relative(multiplier),))`.

Both variants fly through `fly_modes(...; model = variant)`.

**What it pins:**
- The schedule: each delay row's Δt is 0.005, so four ticks make 20 ms, and `tracker/lqr`'s Δt at the INS multiplier is 0.02.
- For the delayed variant and the INS variant:
  - the last snapshot off by 1 m, at 36.050 and 36.110 s (atol 0.05);
  - altitude within 0.09 m from 75 s on (probes 0.0513 and 0.0489);
  - the elevator's swing behind the actuator over [90, 120) ≤ 0.02 rad (probes 0.0125 and 0.0116).

**Mutant verdict.** The `qx_old_weights` mutant (γ and θ at 0.05, q at 0.2) turns it red. All six flight assertions fail: the last off-by-1 m snapshot is at 120.0 s in both variants, and the swing is 0.356 and 0.311 rad. The mutant also reddens the gains, eigenvalue, step, standby, handover and jitter testsets.

Margin context, from one seed:
- **Design B:** settles with 20, 40, 60 and 80 ms of delay.
- **Old weights:** settle with 5 ms and cycle at 10 ms and at 20 ms.
- **Tracker at the air data's multiplier (10 Hz):** settles under B (late h 0.058 m, `p05_rates.out`).

## 4. The mutants

- **Model driver** (`mutants.py`, `qx_V_weight` moved to B's entries, `qx_old_weights` added): 18 of 18 red. `tracker_reads_plant_γ` now reddens only the jumps at 150.2 and 180.2, no longer the peak. `γ_from_θ` is still the structural red: the build is refused, 87 of 94 pass.
- **Page driver** (`mutants_page.py`, `qx_γ_weight` moved to γ 0.1 → 0.08): 11 of 11 red.
- **No survivor.** Each page pin still has a mutant that reddens it, with one change. The tracker-jitter pin (line 961, 1.035e-2 at atol 1e-3) stays green under its old dedicated mutant, `qx_γ_weight`. That mutant moves the jitter by less than 1e-3 now. The pin is still reddened by `qx_old_weights`, `γ_seed_shared`, `K_int_negated` and `selects_swapped`.
- The new, tighter bounds each redden under at least one mutant:
  - 894: `qx_old_weights`, `tracker_Tt_2`, `tracker_Tt_005`
  - 895: `V_ctl_Kp`, `tracker_always_engaged`
  - 901 and 902: `flags_swapped`, `selects_swapped`, `K_int_negated`, plus `V_noise_up` on 902
  - 952: `tracker_Tt_2`, `tracker_always_engaged`

Logs are under `tutorial_4_retune_probes/mut_model/` and `mut_page/`.

## 5. The PROSE lines in `tracker.md`

Each is its own paragraph, directly above the paragraph that holds the sentence. Line numbers are as the file stands now.

- **7**: "holds the airspeed within 1.2 m/s …": now 1.3 m/s (1.32); the cascade's 3.9 is unchanged.
- **58**: "The values are the aircraft's companion's": not yet true. The companion's section 4 still lists γ and θ at 0.05 and q at 0.2. The two examples in the sentence, 5 m/s and 0.2 rad, are unchanged.
- **108**: elevator entries on γ, θ and q are now −1.43, −1.92 and −0.43 (were −2.08, −4.20, −1.02), and on h −0.018 (was −0.024).
- **110**: throttle entries are now 0.100 per m/s and 0.131 per rad of γ (were 0.103, 0.151).
- **188**: the columns agree to 2e-14 (1.9e-14), was 5e-14.
- **190**: there is no fast real mode any more. The loop has a fast pair at −6.71 ± 3.48i, a real mode at −2.97, and slow pairs at −0.20 ± 0.09i and −0.12 ± 0.09i.
- **372**: the airspeed's direction changed. It dips 1.3 m/s (to 48.68 at 7.1 s), then rises 0.4 above (50.42 at 23.4 s). The next sentence still holds: the climb is smooth, overshoots 2.6 m and settles later, 31.1 s against 24.4 s.
- **387**: within 1.32 m/s (was 1.23); the cascade's 3.90 is unchanged.
- **389**: the peak is 1052.64 m and settling takes 31.1 s (were 1052.28 and 39.7). The tracker still peaks higher and settles later, by 6.8 s where it was 15.3 s.
- **440**: the elevator jumps between the controllers are now 0.0025, 0.0028 and 0.0058 rad (were 0.0043, 0.0036, 0.0076). The throttle's 0.020 at 65.2 s is unchanged and still the largest.
- **469**: "From 65 s the climb continues at the tracker's pace" was already off before the retune. After 65.2 s the altitude sinks 0.47 m, to 1035.85 at 66.9 s, before it climbs again. Under the old weights it sank 0.95 m (`p04_tour_kink.out`). The paragraph's elevator claims hold.
- **489**: up to 0.010 rad (was 0.016); the cascade's 0.0024 is unchanged.
- **491**: behind the actuator 0.0004 (0.00044) and 0.00013 (was 0.0007).
- **493**: the largest jump is 0.0058 rad at 150.2 s, 0.56 of the tracker's 0.010, so still about half.

These claims I checked and left unflagged:
- ẋ₀ is zero to 5e-12 (4.59e-12).
- The cascade's airspeed falls almost 4 m/s.
- The tracker overshoots and the cascade settles first.
- The throttle moves most at 65.2 s.
- Each `K_fbk` elevator entry still exceeds the cascade's effective proportional gain on the same measurement: q 0.43 vs 0.2, θ 1.92 vs 0.4, h 0.018 vs 0.004.
- The value-not-slope claim after 65.2 s: the tick's jump is 0.0025, then the command moves −0.026 over 0.1 s.
- The elevator is noisy from 65 to 120 s and from 150 to 180 s, and quiet between.

I did not touch the two `PROSE:` paragraphs already in the last section, now at lines 504 and 512.

## 6. The companion's figures on design B

Section 5 of the first prototyper's report is not on disk: `notes_prototyper.md` has milestones only. I rebuilt the table from each figure `longitudinal_aircraft.md` section 4 quotes. "Old weights" is the K6 model, from the first prototyper's `p05`/`p06`/`p11` outputs. All figures have noise on (`p05_handovers.out`, `p06_standby.out`, `p11_pullup.out`, `p01_pins.out`).

| Companion figure (old `closed_loop`) | Old weights, chapter 9 model | Design B |
|---|---|---|
| Excursions γ, θ 0.05; q 0.2 | same | γ, θ 0.1; q 0.5 |
| Standby tracker peak 0.43 rad right after the step | 0.527 at 5.01 s | 0.527 at 5.01 s |
| Back under 0.1 within 60 ms | 5.055 s | 5.05 s |
| Standby tracker within 0.034 over the climb after 0.5 s | 0.049 over [5.5,60) | 0.033 |
| Within 0.015 after 10 s | 0.021 over [10,60); 0.018 over [15,60) | 0.0129; 0.0112 |
| Standby tracker δt | 0.051 over [5.5,60); 0.017 over [15,60) | 0.052; 0.017 |
| Altitude and airspeed loops within about 0.015 once settled | h_ctl 0.0077, V_ctl 0.0189 | 0.0078, 0.0168 |
| Pitch-rate and attitude loops a few hundredths off | q_ctl 0.0206, θ_ctl 0.0279 | 0.0108, 0.0277 |
| C→T at 60 s steady: elevator 3.45e-4, below the cascade's 5.05e-4 | command 3.8e-3 (sic), actuator 3.48e-4 | command 3.70e-3 / δt 2.68e-3, actuator 2.27e-4 |
| (same row, continued) | cascade's actuator jitter 1.13e-4 | cascade's 1.13e-4. Not below it now, and it was not under the old weights either |
| C→T at 10 s mid-climb: 1.1e-2, actuator 1.5e-3 | 2.22e-2, actuator 9.22e-4 | 1.35e-2 / δt 1.77e-2, actuator 6.74e-4 |
| Tour C→T at 65.2 mid-climb / 150.2 steady | 4.29e-3 / 7.55e-3 | 2.54e-3 / 5.82e-3; actuator 6.35e-4 / 2.47e-4 |
| Hand-back to the cascade at 10 s: 2.3e-3 | 1.94e-3 / δt 1.26e-2 | 3.64e-4 / δt 1.27e-2 |
| Hand-back to the cascade at 60 s steady | 5.26e-3 | 3.21e-3; tour 120.2: 2.78e-3 |
| Hand-back during the pull-up at 7 s: ~0.09 rad, standby 0.15 behind, ~0.1 s to catch up | 0.0211, cascade gap 0.115, within 0.01 at 7.315 s | 0.0049, gap 0.0455, within 0.01 at 7.2025 s |
| C→T during the pull-up at 7 s | 0.0331, tracker gap 0.049, 7.25 s | 0.0277, gap 0.033, 7.25 s |
| Hand-back to the pilot, tour 180.2 | 3.89e-3 / 4.22e-3 | 1.87e-3 / 4.19e-3 |
| T→M at 60 s steady / 10 s mid-climb | 7.16e-3 / δt 0.362 | 3.37e-3 / δt 0.413 |
| M→T at 30 s steady | 6.9e-3 (7.19e-3) | 5.48e-3, actuator 2.85e-4 |
| Rest at trim, 60 s, noise off | tracker 2.7e-10 m, cascade 2.5e-10, manual 9.2e-9 | 2.1e-10, 2.5e-10, 9.2e-9 |
| Step: held within 0.1 m by 80 s | tracker 0.057, cascade 0.0795 | 0.0512, 0.0795 |
| Cascade no overshoot, tracker about 2 m | 0.063 / 2.28 m | 0.063 / 2.64 m |
| Airspeed: ~4 m/s cascade, ~1 m/s tracker | 3.90 / 1.23 | 3.90 / 1.32 (now a dip) |
| After 80 s within 0.02 m/s | tracker 0.0061, cascade 0.0235 | 0.0077, 0.0235. The cascade breaks the 0.02 claim under both designs |
| Within 1 m after the step | tracker 39.7 s, cascade 24.4 s | 31.1 s, 24.4 s |

The "(sic)" marks the K4 ruling's figures, which came from the old `p05` run.

## 7. Not verified, and what is left

**Not verified**
- The K11 testset and the margins rest on one noise seed. I probed delays only up to 80 ms and only the 50 m step; the study used 50, 100 and 200 m.
- I did not rebuild the inspector's fixtures.

**Handed on**
- `longitudinal_aircraft.md` section 4 still lists the old excursions. The `lqr_gains` docstring's "from `longitudinal_aircraft.md` section 4" and the page's line-58 sentence hold only once that section is updated.
- K3's grounds for rejecting the other rates are stale under B. Its notes say the tracker diverges at the air data's multiplier and limit-cycles at the INS's. Under B both settle: late h 0.058 and 0.049 m, figures close to the IMU's. The ruling itself, the IMU's multiplier, stands as charged.
- The first-prototyper and page-agent notes still cite K6-era figures. They are untouched, as they are read-only for me.
- My notes are in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_4_retune_probes/notes_retune.md`, with every probe and log beside them.
