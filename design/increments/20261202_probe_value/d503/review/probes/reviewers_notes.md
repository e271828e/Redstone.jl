# Review notes: D-503/D-505 landing (8f757f2b), reviewer worktree at bdf17032

## Milestone 1: reading done
- Read AGENTS, code_rules, code_map entries, §9.3, §13.2 framing, App C entries, D-501/503/505, notes §2, §9-13.
- Code: probe_value fallback arm; _states_default = hasmethod && !which().isva; _call_default frames at P.
- Open questions to probe: which() ambiguity at zero args; partial UnionAll (Gain{N}() default); lift frame at nominal; Pinned remedy with several consumers; nested Tuple/NT/SVector; kw-varargs recursion; side effects.

## Milestone 2: probes (r01-r06)
- r01: ambiguity at zero args -> hasmethod false, which() never reached. Safe. Partial UnionAll default `Gain{N}()` and alias `Band1()` invisible to chain.
- r02: UnitPair{N}() partial default (normalizing ctor) -> silent NaN probe value (X1's class, outside D-503's "unparameterized name"). Band1 alias default -> MissingProbeValue :refused.
  Nested RQ in Tuple/NT/SVector take RQ(). Name's method called once per activation per occurrence (side effects repeat; value discarded when other type).
  Own vararg + name default -> name's. Supertype generic zero-arg -> own branch. Name's throw nested in Tuple/SVector framed at inner type, fine.
  Lift frame for a ctor that takes any scalar but refuses the value (default bypassing check via new): first remedy does not cure; Pinned does.
- r03: builder's c01 reproduces: direct `Vec3()` recursion not caught in a function.
- r04: Pinned on one of two consumers cures the lift throw.
- r06: `KVP(; kw...) = KVP(values(kw)...)` on the name: not vararg -> overflow; framed by synthesize_probe_value as "`probe_value(::Type{KVP{Float64}})` threw" (no such method exists). 3/3 deterministic, -t auto and -t 1. Before D-503 KVP{Float64} built from fields.

## Milestone 3: record checks, mutants launched
- Patch probe_value_d503.patch == commit 8f757f2b diff (modulo index/@@). 215/36 confirmed. Parent 48bc1e42 confirmed. Gate tail 11602, sweep 158/63/118, examples 344 match notes §13.
- mutants_results.txt matches notes §13's list. Round-1 lift-wording mutants (X11/X12) not rerun in final round; my C1 covers.
- Mutants launched: run_all.sh (Z00 control, A1-A9, B3-B5, C1, C2, B1, B2), one process each, separate depot.
- Candidate findings: partial-UnionAll default unseen (silent NaN); kw-splat recursion misframed as probe_value; lift remedy 1 narrow; spec/§13.2/AppC/code_map "constructor at the lift" wording vs A6.

## Milestone 4: runs done
- Routed (declare assembly build diagnostics leaves show descriptor), gate flags, worktree: 3522/3522 exit 0; build 555, diagnostics 1164; sweep 158/63/118.
- Mutants (mlogs/): Z00 green; A1-A8 red; A9 green (equivalent: wrapper===P implies own check already false); B1,B2 red (raw StackOverflowError in testset); B3 red; B4 green, B5 green (missing tests, confirmed by r07: Both(7.0)->Both(0.0), OwnVa(2.0)->OwnVa(0.0)); C1, C2 red.
