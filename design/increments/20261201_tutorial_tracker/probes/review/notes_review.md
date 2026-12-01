# Cold review notes, tutorial increment 4

Worktree tutorial_4_review at 847a50ae. Gates launched in background (gate_examples.log, gate_docs.log).

## Milestones

- Read AGENTS.md, increment_rules 5-7, notes (charter = section 12).
- Gates: examples 337/337 49.8s; docs build EXIT 0, one warning (skipped deployment).
- r01: kink reading holds (cascade-only tour sinks to 1034.17 at 67.43 from max 1036.43 at 65.44; with tracker 1035.85 at 66.9). Tour log 2.5 ms over all windows the page reads; 5 ms at [0,~0.1) and [179,190].
- r02: DC gain is identity with K_fwd zeroed or tripled (integral action forces it); with K_int zeroed it is identity only with K_fwd. Page line 184-186 "The feedforward has its own check" is FALSE -> finding. Margins recomputed independently: 62.5/61.0/56.5 deg, GM inf/31.3/19.6 dB, wc 10.5 -> match study and companion.
- Page prose: six mid-sentence colons (lines 10, 38, 57, 196, 380, 450); chapters 1-8 have none -> rule 3.
- Page: tick (202), log (409), snapshot (458) unlinked; every earlier page links g-tick/g-snapshot -> rule 19.
- Test line 900 `t = by_tracker` breaks "t is time" naming rule.
- Opening says "chapter ends with one climb flown under each controller" but the tour follows.
- "The shorter formula" (line 95) refers to a formula the page never shows.
- K_fbk vs cascade gains: true only as elevator-per-measurement (theta: 1.92 vs 0.4 composed; theta_ctl Kp is 2.0).
- Companion "gain margin 31.3 dB and 19.6 dB" ambiguous (200 Hz, 50 Hz; inf continuous).
- r03: tracker's own climb saturates: tracker δe at -0.5 (u_raw -0.88) and δt at 1.0 at the step; cascade climb δt at 1.0 too. Mutants launched (mutants_review.py -> mutants_review.out).
- Page functions (lqr_gains, weights_by_label, enum, mode_selection, tracker, flight_modes, manual, design_loop) identical to package/test text; autopilot.md sensing and constant identical.
- Battery (check_refs, check_rows, check_glossary --strict, check_bold) green in the review worktree; Documenter refs all resolved (no warnings).
- Companion section 4 numbers match report_retune section 6 and design study row B; only the GM sentence is ambiguous.
- Kink sentence: "From there the tracker flies the rest of the climb" -- tracker already in command at 65.2, before the local max at 65.45.
- r04: companion's unpinned figures (late errors, C->T/T->C at 60 s and 10 s) reproduce.
- Mutant K_fwd_M22_only: red in lqr_gains, step, standby, robust; the continuous-loop testset (eigenvalues + DC gain) stays green, confirming the DC gain does not check the feedforward.
- Mutants (mine 7 + 3 spot-checks): all red; see mutants_review.out. Report handed back. Not covered: delay-margin recomputation, other seeds, all 29 record mutants.
- r05 (coordinator's follow-up on F1): steady-state gain refs -> integral states, -(closed.A \ closed.B)[6:7, :] (x_labels q_δe, q_δt): as designed 3.0e-18; K_fwd zeroed 0.109; tripled 0.218; K_fwd = M_22 0.101. Separates by ~16 orders. True on the linear design loop at the trim (q = 0 when K_fwd = M_22 + K M_12); on the plant with model error q is not zero.
- Delta check of 4abf785c: gates 339/339 (53.1 s), docs build EXIT 0 with only the deployment warning; new block prints -2.86e-18, -3.00e-18, 0, 0; tracker page check true. No connector colons left in tracker.md prose; tick/log/snapshot linked. Mutants K_fwd_M22_only and K_fwd_sign_flipped: red at the new pin (line 809, 0.1006 for M22) plus lqr_gains, step, standby, robust. r06: at the step (5.005 s) tracker δe on -0.5 for 0.1 s, u_raw -0.88; tracker climb throttle at 1 over [5.005, 6.4]; cascade climb throttle at 1 over [7.3, 9.5]. Companion sentence holds. Verdict: all fixed, nothing new beyond nits.
