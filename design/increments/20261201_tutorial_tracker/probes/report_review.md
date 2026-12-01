# Cold review of increment 4: chapter 9, the tracker (782b18fd, 847a50ae)

The cold reviewer's report as it handed it back on 2026-12-01, and below it
its answer to the coordinator's one follow-up. Its scripts and outputs are
`review/` beside this file; the report names them by their place in its
scratch folder, `tutorial_4_review_probes/`. The line numbers are those of
`847a50ae`.

Both gates pass and every mutant I ran turned red. I found one false claim on the page, three breaks of the page and code rules, and several weaker points that need clearer prose. I changed nothing and committed nothing. The worktree `/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_4_review` is clean. Probes, logs and notes are in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_4_review_probes/`: `scripts/`, the `r0*.out` files, `mutants_review.out`, `mut/*.log` and `notes_review.md`.

## 1. The gates

Run on Julia 1.13.3 from the worktree root.

- **Examples' runner**, `julia --startup-file=no --project=examples -e 'using Pkg; Pkg.test()'`: 337 of 337 in 49.8 s (`gate_examples.log`).
- **Docs build**, `julia --startup-file=no --project=docs docs/make.jl`: exit 0. The only warning is Documenter's skipped deployment (`gate_docs.log`).
- **Page checks**: `design/tools/page_outputs.jl` over all nine tutorial pages. Each closing check prints `true` and none prints `false`.
- **Docs battery** (read-only tools), run from `design/`: `check_refs`, `check_rows`, `check_glossary --strict` and `check_bold` are all OK. I did not run `linkify` because it writes files.

## 2. Findings, most severe first

**F1. A false claim about what the DC-gain check proves (fault).** Verified by running.
- **Where:** `docs/src/tutorial/tracker.md`, lines 184–190: "The feedforward has its own check. In steady state each output must sit on its reference, so the DC gain … must be the identity."
- **What is wrong:** the design loop has integral action on both outputs. At steady state `q̇ = K_int (z_ref − z) = 0` with `K_int` 2×2 and invertible, so `z = z_ref` whatever `K_fwd` is. The check tests the integrators, not the feedforward. Nothing on the page tests `K_fwd`, since the eigenvalues do not depend on it either.
- **Evidence (`r02_dc_margins.out`):**

  | Design loop variant | DC gain |
  |---|---|
  | as designed | identity |
  | `K_fwd` zeroed | identity |
  | `K_fwd` tripled | identity |
  | `K_int` zeroed, `K_fwd` kept (q states not tapped) | identity |
  | `K_int` and `K_fwd` both zeroed | `[0 0; 0 0]` |

  The mutant `K_fwd_M22_only` leaves the continuous-loop testset (eigenvalues and DC gain) green. Only `K_fwd[2,2]` and the flight pins catch it.
- **The rule it breaks:** R24, "A check must hold". The check holds, but not for the reason the page gives.
- **Smallest fix:** credit the unit DC gain to the integral terms ("The integral terms have their own check …"). If the user wants the feedforward checked, the page could linearize the design loop with `K_int` zeroed and the q states left out of the taps. That gives the identity only with the right `K_fwd`, as row 4 of the table shows. This choice needs the user.

**F2. Colons used as connectors inside sentences (fault, rule 3).** Verified by reading and grep.
- **Where:** `tracker.md` lines 10, 38, 57, 196, 380 and 450.
- **Evidence:** outside code blocks, chapters 1 to 8 contain no such colon; this page has six.
- **Fix:** split each sentence. For example, line 450: "The kink near 66 s is the cascade's own. Its climb in the first figure has it too."

**F3. Glossary terms without their first link (fault, rule 19).** Verified by reading.
- **Where:** "tick" (line 202), "log" (line 409) and "snapshot" (line 458) are not linked.
- **Evidence:** `loop.md`, `autopilot.md`, `engage.md` and `approach.md` each link `g-tick` and `g-snapshot`. `approach.md` and `replay.md` link `g-log`.
- **Fix:** add the three `@ref` links at those first mentions.

**F4. `t` names a Simulation in the test file (fault, code rules naming).** Verified by reading.
- **Where:** `examples/test/test_longitudinal.jl` line 900, `t = by_tracker`.
- **Rule:** "one name, one meaning per file: `t` is time". The same file uses `t` as a time on line 941.
- **Fix:** use `by_tracker` directly, or name the local `flown`.

**W1. The opening misdescribes where the chapter ends (weakness, rule 6).** Verified by reading.
- **Where:** `tracker.md` lines 12–13: "The chapter ends with one climb flown under each controller."
- **What is wrong:** the handover tour and the noise comparison follow the climbs.
- **Fix:** "It flies one climb under each controller, then hands command among all three in one flight."

**W2. The flagged kink reading holds, but its last sentence misplaces the handover (weakness).** Verified by running (`r01_kink_thin.out`).
- **Evidence:**
  - With the cascade left in command, the tour's altitude peaks at 1036.43 m at 65.44 s and sinks to 1034.17 m at 67.43 s.
  - With the tracker in command from 65.2 s, the peak is the same (65.45 s) and the sink stops at 1035.85 m at 66.9 s.
  - The page's first figure shows the cascade's own top at 1036.8 m, 5.4 s after its step.
  - So the kink is the cascade's, and the tracker makes it shallower.
- **What is wrong:** "From there the tracker flies the rest of the climb" suggests the tracker takes over after the kink. It has been in command since 65.2 s, before the top. "At the same point" is also vague.
- **Suggested text:** "The kink near 66 s is the cascade's own. Its climb in the first figure turns at the same height, about 5 s after its step. The tracker, in command from 65.2 s, rounds it off and flies the rest of the climb."

**W3. The comparison of gains with the cascade is easy to misread (weakness).** Verified by reading.
- **Where:** `tracker.md` lines 457–458: "the entries of its first row are larger than the cascade's gains on the same measurements".
- **What is wrong:** the claim holds only for the gain from each measurement to the elevator through the whole cascade:
  - θ: 1.92 against 2.0 × 0.2 = 0.4
  - q: 0.43 against 0.2
  - h: 0.018 against 0.01 × 2.0 × 0.2 = 0.004
  - V and γ: the cascade's elevator gain is 0

  A reader who compares the θ entry with `θ_ctl`'s `Kp = 2.0` sees the reverse.
- **Fix:** "larger than the cascade's elevator per unit of the same measurement, 1.92 rad per rad of θ against 0.4".

**W4. "The shorter formula" names a formula the page never shows (weakness).** Verified by reading.
- **Where:** `tracker.md` line 95.
- **Fix:** "The usual formula for the feedforward inverts `A` …".

**W5. An ambiguous gain-margin sentence in the companion (weakness).** Verified by reading and running.
- **Where:** `design/companions/longitudinal_aircraft.md` lines 467–469: three phase margins are followed by "the gain margin 31.3 dB and 19.6 dB".
- **Evidence:** the two values are at 200 Hz and 50 Hz. The gain margin is infinite on the continuous law. My independent computation (`r02`) reproduces 62.5°, 61.0° and 56.5°, ∞, 31.3 dB and 19.6 dB, and a crossover at 10.5 rad/s.
- **Fix:** "and the gain margin 31.3 dB at 200 Hz and 19.6 dB at 50 Hz, infinite on the continuous law".

**W6. A nit.** `tracker.md` line 211 says "The function's first line therefore refuses …", but the check is the second line of the body. "Its opening lines" would fix it.

**Q1. Saturation in the climb (question for the user).** Verified by running (`r03_ranges.out`).
- **What I found:** in the tracker's own 50 m climb, both commands hit their limits at the step. The elevator command sits at −0.5 (`u_raw` reaches −0.88) and the throttle at 1.0. The cascade's throttle also reaches 1.0.
- **Why it matters:** the page compares airspeed excursions and checks the design only on the linear loop, and it never says the limits act.
- **The question:** should the climb section say this in one sentence? No ruling covers it. The limits are pinned: my mutants `tracker_δe_min_wider` and `tracker_δt_max_lower` both turn red.

**Q2. The log's snapshot count (question, low priority).** Verified by running.
- **What I found:** the tour's display prints "log: 65537 snapshots" for 76,000 frames, and the page says nothing. Every window the page reads ([115, 120), [145, 150) and the handovers at 30.2 to 150.2 s) sits where snapshots are 2.5 ms apart. They are 5 ms apart only near the start and over [179, 190]. The jump at 180.2 s is of a base-tick signal, so it is unaffected. The numbers are sound.
- **The question:** whether a sentence on the thinning is wanted (friction item 7 records it).

**A note on scope.** `autopilot.md` links the inspector's live demo. That demo still shows a sensing without γ, built from the inspector's pinned fixture. This is already out of scope by section 11, and the inspector's bullet is listed.

## 3. The mutants

Each ran alone on a scratch copy, through `scripts/mutants_review.py`. The driver deletes each copy after its run.

| Mutant | What it changes | Result |
|---|---|---|
| `K_fwd_M22_only` | `K_fwd = M_22` | red (7): the `lqr_gains` testset (`K_fwd[2,2]`), the 50 m step, standby, K11's robustness. The eigenvalue and DC-gain testset stays green (F1). |
| `tracker_δe_min_wider` | `u_min` −0.6 on the elevator | red (5): step, robustness |
| `tracker_δt_max_lower` | `u_max` 0.9 on the throttle | red (7): step, handovers, robustness |
| `mode_command_δe_init_zero` | `mode_selection`'s `command_δe` starts at 0 | red (6): rest under the three modes |
| `latch_init_CASCADE` | the latch starts at `CASCADE` | red (2): the latch's timing (the `selected == δe_pilot` window) |
| `throttle_never_engaged` | `engaged_pair` gives `(engaged, false)` | red (9): step (late errors), robustness |
| `cascade_engaged_unless_manual` | `cascade_engaged` is `!=(MANUAL)` | red (9): standby, handovers |
| `tracker_reads_plant_γ` (record's) | the tracker reads the plant's γ | red (2): only the jumps at 150.2 and 180.2 s, as the record says. It is the thinnest kill of the set. |
| `qx_V_weight` (record's) | V's weight changed | red (12), matching the record |
| `latch_at_ins` (page driver's) | the latch at the INS's multiplier | red (12): divisors, latch timing, handovers |

None survived.

## 4. Checked and found sound

**The model and the code:**
- **Rulings:** `longitudinal.jl` conforms to K1–K5, K8, K9 and K12. Every import in `RedstoneExamples.jl` is used.
- **Docstrings** match the code. The seeds read 3, 5, 13, 7, 11 and the deviations per sample are as stated.
- **Code rules:** the testset names state their property and cite a section. Apart from F4 I found nothing against them.
- **`lqr_gains`** matches `lqr_tracker.md` sections 2 and 3: `A_aug`, `B_aug`, `K_fwd = M_22 + K_x M_12`, and `K_int = K_ξ` with the sign of the tracker's law.

**The control design:**
- **Eigenvalue check:** the augmented system is right (`A_aug − B_aug [K_fbk K_int]`, similar to the loop with q states). The design and the linearized loop agree to 1.9e-14.
- **K12's margins** match the design study, by my own frequency-response calculation (`r02`). I did not recompute the delay margins.

**The page and its edits:**
- **Text identity:** every function the page shows is the package's or the test helper's text, character for character. So are `autopilot.md`'s `sensing` and `sensor_noise_psd`.
- **Numbers:** every number in the prose matches the built output and its pin. These include K_fbk's entries, 5e-12, 2e-14, the eigenvalues, 1.3/3.9, 1.32/3.90, 1052.64/1050.06, 31.1/24.4, 0.2 s, the jumps 0.0006/0.011/0.0025/0.0028/0.0058/0.020, 0.010/0.0024/0.0004/0.00013 and "about half".
- **Claims about the framework:** what `Select` takes for an enum, the latch's 0.2 s, what a standby controller tracks, and what `tracker` refuses all hold against the library code and the tests.
- **Value and not slope:** read from `p05b_ticks.out` (old weights) and from the retune report's figure under the new design. I did not rerun it.
- **Page rules:** row 9, R2, R8, R9, R19 with K2's exception, R24 (apart from F1), and R30 to R37 hold. Rules 6 to 18 and 20 to 23 hold apart from F2, F3 and W1. There is no `§` or `D-nnn` in the prose. Figure colors and axes follow rule 18.
- **K2's edits:** `autopilot.md`'s three sentences ("sixteen" = 5 noises + 5 measurements + 4 controllers + 2 limiters) and `engage.md`'s "eleven wires" are correct, and neither promises chapter 9. `index.md`'s "six" packages is correct. No stale "fourteen", "ten wires" or `closed_loop` remains outside the records.

**The companion and the records:**
- **Companion section 4:** every figure matches `report_retune.md` section 6 and the design study's row B. I reran the unpinned ones (`r04`): late errors of 0.080/0.024 and 0.051/0.008; at 60 s, 0.0037 and 2.3e-4 into the tracker and 0.0032 back to the cascade; mid-climb, 0.0135/0.018/6.7e-4 into the tracker and 3.6e-4/0.013 back.
- **Inventory** section 3, `pending.md` and the audit roadmap's index are consistent.

**The links:** the two GitHub anchors (`#2-the-equilibrium-reference-and-the-feedforward` and `#4-the-closed-loop`) and the five glossary anchors resolve.

## 5. Not covered

- **Record's mutants:** I did not rerun all 29, only the three spot-checks above.
- **Margins:** I did not recompute the delay margins (80 ms and 60 ms for the 50, 100 and 200 m steps), and I did not test K11's robustness on other noise seeds.
- **Value and not slope:** not re-probed under design B.
- **Builds and suite:** I made no second docs build. The main suite was out of scope and did not run.
- **Docstring rules:** not applied, since the examples export nothing.
- **Inspector:** I did not check the inspector repo or its fixture.

## The follow-up on F1

The coordinator asked whether the steady-state gain from the references to the tracker's two integral states, on the page's own `closed`, checks the feedforward. The reviewer's answer:

Yes, your third fix works. On the page's existing `closed`, the steady-state gain from the references to the integral states tests the feedforward. As designed it is about 1e-17 of the ~0.1 a wrong `K_fwd` gives: roughly 16 orders of magnitude apart. I changed nothing in the worktree, which is clean. The probe is `tutorial_4_review_probes/scripts/r05_q_steady.jl` and its output is `r05_q_steady.out`; the result is appended to `notes_review.md`.

**1. As designed.** The largest absolute entry is **3.0e-18**. The block is `[-2.9e-18 -3.0e-18; 0 0]`. On the same loop the rows for `h` and `V` give exactly the identity, as the DC-gain check already showed.

**2. With a wrong feedforward**, largest absolute entry:

| `K_fwd` | Largest entry |
|---|---|
| as designed | 3.0e-18 |
| zeroed | 0.109 |
| tripled | 0.218 |
| `M_22` only (my mutant) | 0.101 |

So the figure separates a right feedforward from a wrong one by about 16 orders of magnitude.

**3. Rows and expression.** `closed.x_labels[6:7]` is `(:q_δe, :q_δt)`, so the integral states are rows 6 and 7. `closed` is in scope at the DC-gain block, and the shortest expression on the page's own names is:

```julia
-(closed.A \ closed.B)[6:7, :]
```

It can stand as its own block after the DC gain, or replace it. The minus sign does not matter for a zero check, but it makes the value the true steady-state gain. The units are elevator radians and throttle fraction, per metre and per m/s.

**4. The statement is true, with one qualification.**
- **Why it holds:** in sections 2 and 3 of `lqr_tracker.md` the law is `u = u_trim + K_fwd Δz* − K_fbk Δx + q`. At steady state `Δx = M_12 Δz*` and `Δu = M_22 Δz*`. With `K_fwd = M_22 + K_fbk M_12`, those two give `q = 0`. Equivalently `ξ = 0`, since `q = −K_ξ ξ` and `K_ξ` is invertible.
- **The qualification:** it holds on the linear model about the trim, for a constant reference. That is exactly what `closed` is. On the nonlinear plant, or under model error or a disturbance, `q` settles away from zero; removing that error is the point of section 3.
- **Trims and sign:** it relies on the tracker's trims being the linearization's operating point, which they are (`x₀`, `u₀`, `y₀`). The sign convention does not matter for a zero.
- **What "integral state" holds:** the tracker's `q`, the integral term in the controls' units, one per control.

Suggested wording for the page: "On the linear model the feedforward alone holds each output on its reference, so the integral terms settle at zero."

## The check of the delta

The reviewer's report on `4abf785c`, "Fix increment 4's review findings", as it handed it back, with its context intact.

Every finding is fixed in `4abf785c`, both gates pass, and both feedforward mutants turn the new pin red. I found nothing new beyond two nits, neither a fault. The worktree is unchanged and clean, and the results are appended to `tutorial_4_review_probes/notes_review.md`.

**1. Findings against their fixes**
- **F1: fixed.**
  - The page credits the unit DC gain to the integral terms.
  - The new block prints `-2.86e-18 -3.00e-18; 0 0`, so "The block is zero to 3e-18" matches the built output.
  - The testset pins `closed.x_labels[6:7] == (:q_δe, :q_δt)` and a largest entry ≤ 1e-9.
  - The companion says the same.
- **F2: fixed.** The page's prose has no colon left as a connector.
- **F3: fixed.** "tick" (line 216), "log" (423) and "snapshot" (473) are each linked at their first mention.
- **F4: fixed.** `t = by_tracker` is gone, and `by_tracker` is used directly.
- **W1: fixed.** The opening now names both the climbs and the handover flight.
- **W2: fixed, and true.** The first figure's cascade climb tops out 5.4 s after its step and the tour's 5.44 s after its step (`r01`), so "about 5 s after its step" holds. "In command from 65.2 s" is right.
- **W3: fixed, and true.** On the proportional path the comparisons are 0.43 against 0.2 (q), 1.92 against 0.4 (θ) and 0.018 against 0.004 (h). For V and γ the cascade's chain gives zero.
- **W4: fixed.** The sentence now reads "The usual formula for the feedforward inverts `A`".
- **W5: fixed.** The companion now reads "infinite on the continuous law, 31.3 dB at 200 Hz and 19.6 dB at 50 Hz".
- **W6: fixed.** The sentence now reads "The function therefore opens by refusing".
- **Q1: done as ruled.** The companion's sentence holds against a new probe, `r06`:
  - The law asks for −0.88 at the step, at 5.005 s.
  - The tracker's elevator command sits on −0.5 for about 0.1 s.
  - The tracker's throttle is at 1 over [5.0, 6.4] s.
  - The cascade's throttle is at 1 over [7.3, 9.5] s. It reaches its limit later than the tracker's, but "as the cascade's does" claims only that it reaches 1, which holds.
  - "The eigenvalues above describe the loop only inside them" is fair. The eigenvalues come from the linear loop, and the limits bind at the step.
- **Q2: no change, as ruled.**

**2. Nits, neither a fault**
- The page reads "near 66 s" and "about 5 s after its step" off the figure, and the testset pins neither. Rule 17 counts a figure as output, so I see no breach.
- The test's new comment uses a colon. Rule 3 covers page prose, not test comments.

**3. Gates on 4abf785c**
- **Examples:** 339 of 339 in 53.1 s.
- **Docs build:** exit 0. Its one warning is Documenter skipping deployment. The tracker page's check against the package prints `true`. This build is the first to include "The block is zero to 3e-18", and it matches the output.

**4. Mutants**, each alone on a scratch copy:

| Mutant | Fails | New pin (line 809) | Also red |
|---|---|---|---|
| `K_fwd_M22_only` | 8 of 339 | evaluated 0.1006 ≤ 1e-9; the old DC-gain line still passes | `lqr_gains`, the 50 m step, standby, K11's robustness |
| `K_fwd_sign_flipped` (`M_22 − K_x M_12`), my choice | 8 of 339 | red at the same line | the same four testsets |

The new pin cannot pass for the wrong reason:
- A wrong `K_fwd` leaves the integral states nonzero, about 0.1 (`r05`).
- A reordered tap set is caught by the label check.
- A weight change keeps `K_fwd` consistent with `K_fbk`, so the pin rightly stays green while the other pins go red.
