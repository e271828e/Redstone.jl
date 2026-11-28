# Cold review notes: base tick sources (854c98d1, 7137d984)

## M1 reading done (2026-11-28)
- Read AGENTS.md, D-484, D-485, §9.2 passages, §13.9 body, App C DeploymentInvalid, g-dt_base, code_rules, both diffs, notes §2,4,9,11,14.
- Early observations: spec §9.2 Warnings says "the constructor logs it once at return"; code removed loop (R1).
- Lattice :range message for a derived Δt_base says "coarsen Δt_base or Δt_frame"; caller gave none.

## M2 conformance probe p01 done
- All cases conform (probes/p01_conformance.out): unanchored refuses with paths+grid; mixed refuses; anchored derives 1//150 at any frame; unsound frame does not suppress derivation or refusal; neither -> nothing, compact omits, descriptor omits dt_base; given kept in all three; anchor over continuous derives 1//20 with anchors counts; :derive -> :not_a_quantity; derivation logs nothing.
- Derived base tick refused by lattice (1//2^40 vs frame 1//3^25): :Δt_base :range, message says "coarsen Δt_base or Δt_frame" though no Δt_base was given and none coarser is admissible.
- warnings(::Deployment) docstring still says "The constructor also logged each warning once as it returned" (deployment.jl ~619); the loop is gone.
- code_map line 577 records an absence ("the :no_constraint arm and GridUtilization are gone") - history in a map.
- p02: 242 of 308 test hunks mechanical (keyword = old frame); one mechanical hunk with frame 1e-3 and Δt_base 1//500 (intended, refusal tests).

## M3 gates
- Core gate: 11093/11093 pass, 10m39s, exit 0 (probes/gate.out).
- Examples: 215/215 (probes/examples.out). Docs build: exit 0, only the deploy-skip warning (probes/docs.out).
- Mutant run launched: probes/run_mutants.sh baseline + all of mutants.py; summary in probes/mutants/summary.txt.

## M4 mutants (subset runs, baseline 4173/4173)
- Killed: m01-m05, m07-m17, m19 (precompile workload fails), m21, m22, m24-m26.
- m06 apply failed (string twice); rerun queued with full suite for m18/m20 survivors.
- Survivors on subset: m18 (lattice unit reads a given base with no rows), m20 (Float64(Rational{Int128}(D)*Δt_r)).
- p03: Float64(Rational{Int128}) is not the nearest float: 32892/200000 random wide samples differ; _nearest 0.
- p04 witness: Relative(2^54+5) at Δt_base = 1//10: nearest 1.801439850948199e15, mutant 1.8014398509481988e15.

## M5 final
- m06 killed (8 failures, derivation testsets' @test_logs).
- m18 and m20 survive the full gate, 11093/11093 each. Tree clean after every mutant.
- Report handed back.

## M6 delta check at f1176882
- F1, F2, F3, F5, F6 closed as proposed. m18 killed at test_discrete.jl:618 (lattice pin), m20 at :490, m14 and m17 at test_show.jl:359, one failure each. Tree clean.
