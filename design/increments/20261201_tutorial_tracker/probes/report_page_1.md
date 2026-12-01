## 1. What the worktree builds

**Files** (worktree `/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_4`; the patch is `tutorial_4_probes/prototype.patch`, 9 files, +834 −308, 1475 lines, saved after `git add -N docs/src/tutorial/tracker.md`; `prototype_model.patch` untouched):
- `docs/src/tutorial/tracker.md`: new, 363 lines, with 34 `PROSE:` lines.
- `docs/src/tutorial/autopilot.md`: +25 −9 (code edits and 3 PROSE lines).
- `docs/src/tutorial/engage.md`: +2 (1 PROSE line).
- `docs/src/tutorial/index.md`: +5 (2 install lines, the chapter's line, 1 PROSE line).
- `docs/make.jl`: +1 (`"9\\. A second controller, optional" => "tutorial/tracker.md"`).
- `docs/Project.toml`: +4 (ControlSystemsBase and StaticArrays, compat `"1"` each). I added them with `Pkg.add(...; preserve = PRESERVE_ALL)`, and the root Manifest is byte-identical (copy in `Manifest.before.toml`).
- `examples/test/test_longitudinal.jl`: +14 assertions. Nothing under `examples/src/` or `src/` changed.

**Gates**, all on Julia 1.13.3 with `--startup-file=no`:
- **Examples gate:** 329 of 329 pass (315 + 14), testset 39.3 s, wall 43.5 s (`gate_page1.log`).
- **Whole site:** green in 95.9 s wall. Every block ran and every `@ref` resolved. The only warning is Documenter's "could not auto-detect the building environment" (deploy skipped). Every page's `==` check against the package prints `true`, and none prints `false`.
- **Build time the page adds:** about 25 s. Uncontended named builds took 17.0 s for `trim` alone and 42.3 s for `tracker` alone. Once compiled, the runs are cheap: a 120 s climb takes 0.1 s and the 190 s tour 0.7 s, so compiling dominates.

Probes, notes and logs are in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_4_page_probes/`; the notes file is `notes_page.md`.

## 2. The page's outline

- **Title and sidebar.** The page is `tracker.md`, titled "A second controller". The sidebar label is "9\. A second controller, optional". Index line: "9. [A second controller](@ref): an LQR tracker beside the cascade, designed from the trim and the linearization, and a selection among three modes. Optional."
- **Imports.** The first block imports `Longitudinal, level_flight, longitudinal_taps, sensing, cascade, actuators, feedback_wires, sensor_multipliers, sensor_noise_psd, cruise`.

The page then runs as follows (# heading, PROSE, block → its output):

- **# A second controller**
  - PROSE intro.
- **## The design point**
  - Trim on `Longitudinal()` with `baseline = set()`, then `linearize(aircraft, longitudinal_taps())` → the printed `Linearization` (5 states, 2 inputs, 2 outputs, `A`, `B`, `C`, `D`).
- **## The gains**
  - `using ControlSystemsBase: lqr, Continuous`, `using StaticArrays: SMatrix`, `using LinearAlgebra: Diagonal`, then `lqr_gains` and `weights_by_label` whole, with the package's comment → `weights_by_label (generic function…)`.
  - `gains = lqr_gains(linearization); gains.K_fbk` → the 2×5 `SMatrix`.
- **## The design, checked** (evidence 1, K7)
  - `design_loop(linearization)`, the testset's helper, text for text: the continuous `LQRTracker`, `Pack`, `Unpack` → definition.
  - Simulation at 1//100, `init!`, `closed = linearize(loop, taps(... q_δe = get_state("lqr", "[1]"), q_δt = get_state("lqr", "[2]") ...))` → the printed 7-state `Linearization`.
  - `A_aug`, `B_aug`, `in_order`, `design`, `achieved`, `[design achieved]` → a 7×2 complex matrix.
  - `maximum(abs, achieved - design)` → `4.618527782440651e-14`.
  - `closed.D - closed.C * (closed.A \ closed.B)` → `[1.0 7.05539e-18; 0.0 1.0]`.
- **## The tracker**
  - `tracker(linearization)` whole, with its label check → definition.
- **## Three modes**
  - `@enum FlightMode MANUAL CASCADE TRACKER` and `mode_selection(solution)` whole → definition.
- **## The model**
  - `flight_modes` whole → definition.
  - `manual` → definition.
- **## The climb under each controller** (evidence 2)
  - `climb(model, condition)`, `under(mode) = override(manual(solution), set(u = (mode = mode,)))`, `by_cascade`, `by_tracker` → a `Series` with 48001 snapshots and columns h, V.
  - Figure: h and V. The tracker's flight is in color, the cascade's is black dashed, the references are dashed in each signal's color.
  - `figures(flight)` → `(cascade = (peak = 1050.0630463040648, V_excursion = 3.8990837465804873, within_1m_after = 24.37), tracker = (peak = 1052.2780390781302, V_excursion = 1.228023072532764, within_1m_after = 39.6675))`.
- **## Handing over**
  - `fly_tour!(sim, solution)` takes the writes as a tuple of `t => face => value`, steps with `step!(; t_plus)` and ends with `run!(; t_end = 190)`. The block ends on `sim` → `Simulation: stopped, frame 76000 at t = 190.0 … log: 65537 snapshots … warnings: none`.
  - `flight = series(...)` and the handover table → five `(t, mode = :SYMBOL, δe, δt)` rows: 30.2 CASCADE, 65.2 TRACKER, 120.2 CASCADE, 150.2 TRACKER, 180.2 MANUAL.
  - Figure: h over the whole tour against the stepped reference, and δe.
  - `window`, `largest_change` → `(tracker = 0.01572993594322336, cascade = 0.0024427427356098, tracker_surface = 0.0006998794625699342, cascade_surface = 0.00012607797377785224)`.
- **## Where this chapter ends**
  - `@repl`: `import RedstoneExamples`, then `climb(RedstoneExamples.flight_modes(...), override(RedstoneExamples.manual(solution), set(u = (mode = TRACKER,))))` → `ConditionResolution: root input `mode` takes RedstoneExamples.FlightMode, and the authored value is Main.TRACKER::Main.FlightMode, which does not convert (§14.3) …`.
  - The same call with `RedstoneExamples.TRACKER`, then `shipped.h == by_tracker.h` → `true`.
  - Displayed and not run: `import RedstoneExamples: flight_modes, manual`.

The page's functions match the package's text exactly, checked by `diff`: `lqr_gains`, `weights_by_label`, `tracker`, `mode_selection`, `flight_modes`, and the testset's `design_loop`. `manual` and the enum match by reading.

## 3. The readings

1. **File name and title.**
   - Reading: `tracker.md` and "A second controller", with the suggested sidebar label kept.
   - Rejected: `lqr.md` or `modes.md`. The tracker is the chapter's subject, as `engage.md` names its own.
   - Hunks that change: the file name, the `make.jl` line and the index line.
2. **What the page shows of `lqr_gains`' design.**
   - Reading: the weights appear in `lqr_gains`' signature, which is shown whole. The output is `K_fbk` only. The augmented system appears only in the eigenvalue check (`A_aug`, `B_aug`).
   - Rejected: ending on `gains`. The NamedTuple of three `SMatrix`es prints as one line about 400 characters long (`p01_page.out`). Also rejected: printing `A_aug` and `B_aug`.
   - Hunk: the second gains block's last line.
3. **ControlSystemsBase and StaticArrays.**
   - Reading: the docs environment gains both, and the index gains two `Pkg.add` lines. R8 names the package, and rule 14 asks for `lqr_gains` written whole. Chapter 4's rejection was for a black box beside a check; here `lqr` is the design.
   - Rejected: `import RedstoneExamples: lqr_gains` with no ControlSystemsBase. `SVector` would then still need StaticArrays or `import RedstoneExamples: SVector`, a name the package does not own.
   - Hunks: alternative C in `alt_blocks.md`, plus `docs/Project.toml` and `index.md`.
4. **The refusal shown.**
   - Reading: the page's own `TRACKER` passed to the shipped model's condition, at the shipped check. A reader who switches to the package will meet it, the message is the framework's, and it carries rule 22's one Julia sentence: an enum is a type of its module.
   - Rejected: `tracker`'s label check (alternative A in `alt_blocks.md`, message in `p03_refusals.out`), which is the page's own `throw` and already in view; `lqr_gains`' name check, for the same reason; and showing no refusal.
   - Hunks: the `@repl` block and two PROSE lines.
5. **The tracker's elevator noise.**
   - Reading: show it, with the tour figure's δe panel and a numbers block (0.0157 against 0.0024 at the command, 0.0007 against 0.00013 behind the actuator). The handover jumps are then judged against it. The figure shows the noise anyway, so silence would hide it.
   - Rejected: leaving it out.
   - Hunk: the `largest_change` block and its two PROSE lines.
6. **The figures.**
   - Reading: two figures. The climb (h and V, cascade black dashed as the comparison run) and the whole tour (h and δe).
   - Rejected: a zoom on one handover with the standby tracker black and solid by R31 (alternative B in `alt_blocks.md`; PNGs `figB_65.png`, `figB_120.png`, `figB_150.png`). Mid-climb the standby sits about 0.02 rad under the command, and the command then moves about 0.03 rad in the 0.1 s after 65.2 s. That reads as a bump even though the tick's jump is 0.0043. Also rejected: grey vertical lines at the handovers in the tour figure, which rule 18 does not provide for (`figC_tour.png`).
7. **The flights.**
   - Reading: the first prototyper's tour whole, as pinned: the pull, then C at 30, step at 60, T at 65 mid-climb, C at 120, T at 150, M at 180, to 190. Beside it, two climbs with the mode in the condition, the testset's `fly_modes`. Every handover kind appears, and every pin already existed or now exists.
   - Rejected: a tour-only page. Its step falls under the cascade and is handed over mid-climb, so it has no clean airspeed comparison. Also rejected: a shorter tour, which needs new pins and loses chapter 6's engage. Also rejected: staging the mode at t = 0, which moves the latch to 0.2 s and takes the figures off the pins.
8. **The check against the package.**
   - Reading: run it on the tracker climb, a 120 s run that compares h bit for bit.
   - Rejected: running it on the tour. The tour's writes carry the page's enum instances and would have to be rebuilt with the package's.
9. **The handover table's mode column.** It prints `Symbol(flight.mode[k])`. Raw instances print `Main.CASCADE` in the build.
10. **The shipped model's construction.** It is built inside the call, not bound in its own block. A block ending on a `Group` printed about 10 KB.
11. **Nothing under `examples/src/` changed.** The page could be written without a change there.

## 4. Edits to chapters 4 to 8

- **`autopilot.md` (chapter 5), code:**
  - Line 130: `sensor_noise_psd` gains `γ = 5.0e-9`.
  - Lines 137–149: `sensing` gains `γ_noise` (seed 13), `γ_meas`, the `γ` input and the `γ_meas` output. It now equals the package's function text for text.
  - Line 245: the root's wires gain `"plant/γ" => "sensing/γ"`.
  - Line 327: `quiet` gains `γ = 0.0`.
  - The printed refusal now lists 16 paths. Every other output equals the prose: rest 2e-10 / 4e-11 / 4e-12, peak 1050.0633, 24.3325, 3.92, late 0.0795 / 0.0235, noise 0.13218, shipped check `true`.
- **`autopilot.md`, PROSE lines left above unchanged sentences:**
  - Line 51: "changed by K2: the INS now measures the flight path angle `γ` beside the pitch angle `θ`; the sentence "the INS, measures the pitch angle four times slower" no longer says all it measures, and the paragraph should say why an INS gives `γ` (it gives the velocity vector) without naming chapter 9."
  - Line 103: "changed by K2: the constant below now holds five densities, `γ`'s at `θ`'s, so "The four densities below" no longer holds."
  - Line 263: "changed by K2: the refusal above now lists sixteen discrete components, the INS's `γ_noise` and `γ_meas` among them, so "fourteen" no longer holds."
- **`engage.md` (chapter 6):** no code change; it imports `sensing` and `feedback_wires`, and its outputs equal its prose. PROSE line at 119: "changed by K2: chapter 5's root now writes eleven shared wires, `"plant/γ" => "sensing/γ"` among them, and `feedback_wires` returns eleven, so "ten wires" no longer holds."
- **`index.md`:** PROSE line at 24, above "the environment that holds all four": the docs environment now holds six packages.
- **Checking the first prototyper's list:** nothing missed in code. Chapters 4, 7 and 8 need no edit: `approach.md` and `replay.md` cite no component or wire count. One loose end: autopilot.md line 105 calls the densities "the companion's", and the companion's section 4 does not yet list `γ`'s. That is the record's job.

## 5. New pins and their mutants

Eleven source mutants ran, each alone, through the first prototyper's driver adapted as `mutants_page.py`. Output is in `mutants_page_round{1,2,3}.out`, with logs under `mut/`. Line numbers are in `examples/test/test_longitudinal.jl`.

| Pin | Probed value | Mutant that turns it red |
|---|---|---|
| L744, `K_fbk` whole, atol 1e-6 | the probe's matrix | `qx_γ_weight` (γ excursion 0.05 → 0.04); also `r_δt_weight` |
| L782, all seven eigenvalues, atol 1e-3 | −23.5347, −3.6741 ± 0.9883i, −0.1585 ± 0.0955i, −0.0966 ± 0.0789i | `qx_γ_weight`, `r_δt_weight` |
| L839, cascade's peak on `flight_modes`, atol 0.005 | 1050.0630 | `cascade_h_Ki` (0.001 → 0.002). `cascade_h_Kp` leaves it green |
| L840, cascade's last time off by 1 m, atol 0.05 | 29.37 | `cascade_h_Kp`, `cascade_h_Ki`, `q_ctl_Kp`, `δe_lag_slower` |
| L889, δt jump at 120.2, atol 1e-3 | 7.209e-3 | `V_ctl_Kp` (0.2 → 0.3), `V_noise_up` (V psd ×4) |
| L890, δt jump at 150.2, atol 1e-3 | 8.158e-3 | `r_δt_weight` (δt excursion 0.3 → 0.2), `V_noise_up` |
| L893/894, jumps at 30.2, atol 5e-5 / 2e-4 | 6.28e-4, 1.059e-2 | `latch_at_ins`; L893 also `cascade_h_Kp` and `q_ctl_Kp` |
| L895/896, jumps at 180.2, atol 5e-4 / 1e-3 | 3.894e-3, 4.223e-3 | `latch_at_ins`; L895 also `tracker_reads_plant_θ` and `δe_lag_slower` |
| L917, tracker's jitter [115, 120), atol 1e-3 | 1.573e-2 | `qx_γ_weight` |
| L918, cascade's jitter [145, 150), atol 3e-4 | 2.443e-3 | `q_ctl_Kp` (−0.2 → −0.25) |
| L919/920, actuator's jitter, atol 1e-4 / 3e-5 | 7.00e-4, 1.26e-4 | `δe_lag_slower` (τ 0.05 → 0.1); L920 also `q_ctl_Kp` |

- **Where the pins sit:**
  - L889 to L896 join the handover testset.
  - L917 to L920 form a new testset: "chapter 9: in steady flight the tracker's elevator command moves by up to 0.016 rad between snapshots against the cascade's 0.0024, and 0.0007 rad against 0.00013 behind the actuator (§7.3)".
  - The 50 m step testset is renamed to add "against 1050.06 m … against 24.4 s".
- **Mutants that redden no new pin:** `tracker_Tt_005`, and `tracker_reads_plant_θ` for L917.

## 6. Numbers the outputs show that the prose is likely to cite

- **Block "The design point":**
  - x₀: θ 0.0199302. u₀: δe 0.0250582, δt 0.372337. y₀: 1000, 50. These are pinned by the trim testset.
  - A[h, γ] = 50.
- **`K_fbk`** (L744). Row δe: 0.00307881, −2.08471, −4.20342, −1.0186, −0.0235805. Row δt: 0.102546, 0.151034, −0.0196339, −0.000515958, 0.0141596.
- **Design loop:**
  - ẋ₀ at most 4.59e-12, pinned at ≤ 1e-9.
  - Eigenvalues −23.5347, −3.67406 ± 0.988314i, −0.158522 ± 0.0955103i, −0.0966295 ± 0.0788768i (L782).
  - Largest gap 4.6e-14, pinned at ≤ 1e-9.
  - DC gain: the identity, pinned.
- **Climb numbers block:**
  - Cascade: peak 1050.063 (L839), V excursion 3.899 (pinned), settled 24.37 s after the step (L840, as 29.37).
  - Tracker: peak 1052.278, V excursion 1.228, 39.6675 s after the step (as 44.667). All three were already pinned.
- **Handover table:**
  - Latch ticks at 30.2, 65.2, 120.2, 150.2 and 180.2, pinned exactly.
  - δe / δt jumps: −6.28e-4 / 1.059e-2, −4.29e-3 / −2.04e-2, −3.62e-3 / −7.21e-3, −7.55e-3 / 8.16e-3, 3.89e-3 / −4.22e-3. All pinned (L874–L896).
- **Noise block:** 0.01573, 0.002443, 0.000700, 0.000126 (L917–L920).
- **Shipped check:** `true`.
- **PROSE lines:** they cite only these numbers. I removed one time constant that no output shows.

## 7. Friction (R17), each with the call that showed it

1. **A staged write of the wrong type is dropped in silence.** The call was `stage!(sim, "mode" => CASCADE)` with the page's own enum on the shipped model. The run stays in `MANUAL` and `sim` shows `warnings: none` (`p04_staged_foreign.jl`). The same value in a condition is refused as `ConditionResolution` (`p03_refusals.out`). This is the most serious item.
2. **A `Group` prints its whole parametric type and every field.** A block ending on `RedstoneExamples.flight_modes(solution, linearization)` printed about 10 KB (`tracker_outputs1.txt`, block 20).
3. **`DiscreteLQRTracker` with `hold` and `tracking` wants vector flags per channel.** `engaged` and `saturation` must be `SVector`s, so the group needs `Fn{Bool, SVector{2, Bool}}(engaged -> SVector(engaged, engaged))` and `Constant(SVector{2, Int8}(0, 0))` (`tracker`).
4. **The tracker's gains must be `SMatrix`es, but `lqr` returns a `Matrix`.** So `lqr_gains` ends on three `SMatrix{size(K)...}(K)` conversions.
5. **The log thins past 65 536 snapshots, with only the count in view.** The tour has 76 000 frames and 65 537 snapshots. Over [0, 26.16) and [163.84, 190] the snapshots are 5 ms apart, and 2.5 ms apart between. This is by design (D-137). The page's jumps and jitter are unaffected: the selected commands change only at 5 ms ticks, and the jitter windows sit in the full-density span. But prose about "every snapshot" over the whole tour would be false.
6. **Enum names print with a `Main.` prefix** (`Main.CASCADE`, `Main.FlightMode`) in the build's NamedTuples and in the refusal. This is Julia's behavior, not Redstone's.

## 8. Not verified, and what is left

- **The coordinator's prose:** the 34 PROSE lines in tracker.md, 3 in autopilot.md, 1 in engage.md and 1 in index.md. The index's chapter line is mine, in the other entries' style.
- **Last edit after the build:** after the whole-site build I edited one PROSE line to drop the uncited time constant. That changes no output, and I did not rebuild after it.
- **Engage figures:** I did not look at chapter 6's figures after the edit, only its numbers, which are unchanged. Chapter 5's two figures are byte-stable in name (`autopilot-7ff3e7bf.png`, `autopilot-b582d896.png`), but I did not compare their pixels.
- **The mid-climb transient after 65.2 s** (about 0.03 rad within 0.1 s, `figB_65.png`) is not explained. The tick's jump is pinned, and the actuator's 0.1 s pin holds (≤ 1.5e-3). The page avoids showing the zoom and claiming more. If the prose calls the handover at 65.2 bumpless, `figB_65.png` argues against it; the safe claim is the tick's jump against the tracker's own noise.
- **Not touched:** chapter 9 at another rate, and the bypassed delays' algebraic loop. Both are K10's.
- **With the record:** companion section 4 (`γ`'s density, `closed_loop`), `code_map.md`, the roadmap's amendments, and the inspector's fixture.
- **The root Manifest** is local and unchanged. CI will resolve the two new docs deps from `docs/Project.toml`.

