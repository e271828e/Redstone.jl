# Cold review of tutorial increment 3 (974a49ae) — working notes

## Milestone 1: gates and reading
- Gates on 1.13.3 in worktree: docs build green, one warning (skipping deployment), 82 s (log docs_build.log);
  examples Pkg.test 268/268, 41 s (examples_test.log).
- Built outputs extracted to built/*.txt via extract.py.
- Numbers in prose checked against built outputs: all match their output (see findings for window mismatches).
- Candidate findings so far (to verify):
  1. engage.md L217 "lowers the elevator by 0.02 rad ... pitches the nose up": sign convention, decreasing δe is trailing edge up.
  2. engage.md L129-131 output face `h` used only by ch7: R19 / rule 15.
  3. autopilot.md L278-280 "The other columns are phases and offsets, all zero" — anchor and Dₐ columns are neither; anchors table A₀ unexplained; "rate scopes" undefined.
  4. engage.md L163-166 prediction rule vs message "checked exactly from their code" / "assumed from its declarations".
  5. engage.md L33-36 standby "ignores its error" vs L294-296 "proportional term passes on ... swing".
  6. autopilot.md L293-294 yf "spares the filter a jump" while θ_ctl's yf left at 0 and Kd = 0.
  7. autopilot.md L165-166 "two innermost loops" includes V_ctl.
  8. engage.md L303-304 throttle window 5..30 vs prose "From 8 s on".
  9. ch6 "stopped" for paused vs ch7 lifecycle :stopped — check lifecycle after step!.
  10. replay.md L115 "== which is equality to the bit".
  11. approach.md L246 why 160 s, why exclude last second.

## Milestone 2: probes (probe_claims.jl, log probe_claims.log)
- lifecycle after step! is `initialized`; after run! to t_end `stopped`. ch6/ch8 call the open, paused run "stopped"; ch7 loops on `!== :stopped` meaning ended. Confirmed clash.
- C6 holds: linear undelayed peak 0.079891 vs nonlinear 0.079909; Padé T/2 0.082050 vs discrete 0.081997; T gives 0.0844.
- ch6 throttle gap over [8,30) = [5,30) = 0.02553: window mismatch harmless, dropped.
- ch7 tracking error [100,160) 0.232, last second 0.099: the 160 s start and the last-second cut are the companion's, unexplained, harmless.
- log spacing 10/20 ms + final 6.8 ms: claim holds.
- DiscretePID y_direct does not read `v` (src/library.jl:2696-2701); v enters s_update only. Spec §5.4 stage-2 conservatism makes the cycle a build error anyway; the diagnostic says q_ctl "assumed from its declarations". engage.md L153-156 "the controller computes it from its inputs within the instant, the value to follow among them" is false of the code.
- DiscretePID standby: Kp term still acts when not engaged (gated_error zeroes only the integral's error). engage.md L35 "it ignores its error" overstated; L294-296 then says proportional term passes the swing.
- companion longitudinal_aircraft.md L333-337 says yf has no effect with Kd = 0; the page omits that.
- glossary anchors all resolve; companion anchors match headings on origin/master.

## Milestone 3: claims, links, rules
- Links: companions' anchors match headings on origin/master; GitHub pages 200. Inspector repo 200, cascade.png 200 (image/png),
  hosted ?example=autopilot_deployment: shell 200, examples/autopilot_deployment.json 200, its schedule matches ch5's
  (14 rows, D 1/4/20, scopes imu/ins/air_data), sensor ports read `signal` (C12, known). Files in web/.
- index.md install lines omit ComponentArrays, which ch3 and ch4 import (docs/Project.toml has it; examples does not).
- autopilot.md L278-283: "The other columns are phases and offsets, all zero" — anchor (A₀) and Dₐ columns are neither; "rate scopes" unlinked/undefined (glossary g-rate-scope exists).
- engage.md L129-131 output face h only for ch7: R19/rule 15.
- engage.md first block imports two names; five more RedstoneExamples names imported later (rule 9 / R30).
- approach.md L43 "fires when the number changes sign": spec §2.3 fires on not-holding -> holding (σ ≥ 0), one direction.
- replay.md L115 "==, which is equality to the bit": numeric equality.
- Row 5 feature list lacks the discrete primitive (s_init, y_direct) the page teaches; rule 7.
- Chapter links: only first reference per page linked, as in ch1-3; rule 19 says every.
- Mutants: driver mutants.py, logs mutant_logs/, results mutants.out. First batch did not run (zsh word split); rerun as mutants_driver2.log. S16 (src checkpoint boundary+1) red at :758.

## Milestone 4: figures viewed (all 9 except none), draft findings
- loop-0b41f3d4.png: continuous step crosses the reference near 4 s, sits ~0.001 rad below at 9 s (slow pole -0.052): "settles on it" overstated. probe_phase.jl to quantify (run after mutants finish; it loads RedstoneExamples).
- Draft findings order: (1) ch6 loop "why" false for DiscretePID; (2) "lowers the elevator"; (3) ch5 schedule columns/anchor/rate scope;
  (4) stopped vs :stopped; (5) "ignores its error"; (6) h face R19; (7) ComponentArrays install line; (8) "settles on it";
  (9) yf; (10) "changes sign"; (11) rule 9 imports ch6; (12) row 5 features; (13) weak pins (await O03/S11);
  (14) "two innermost"; (15) ξ row "1"; (16) fan-out spelling; (17) "== equality to the bit"; (18) chapter links rule 19; (19) 160 s window.
- probe_phase.log: θ − θ_ref = −0.0010 at 9 s, −0.0007 at 20 s, −0.0002 at 40 s ("settles on it" overstated). Phase pin can go red: CD0=k=0, Cmq=+5, Cmα=+0.3, Iyy=18000 wrap the phase; Cmδe sign flip makes it positive. Added O13 (Cmδe sign) and O14 (CD0 = 0) to mutants.py for a later run.

## Milestone 5: mutants done (mutants.out, mutant_logs/)
- All section-4 mutants red at their target pins (S01-S10, S12-S16), S16 src checkpoint boundary+1 red at :758 only.
- Survivors: S11 cascade Tt 0.05 and O03 Tt 0.03, 268/268. probe_Tt.log: engage δe jump 0.00063 -> 0.00085 (0.03) / 0.00088 (0.05),
  δt jump 0.0106 -> 0.0115; the page's headline number moves with the suite green. A closing check printing `false` does not fail the docs build either.
- Own mutants O01, O02, O04-O12 red. O13/O14 (phase pin) running (mutants_driver3.log).
- O13 (Cmδe sign) red at :419-:421, the phase pin and the delay margin among them; O14 (CD0 = 0) red at :418 and :421 (phase pin).
- Worktree clean at 974a49ae after all mutants. Report handed back.
