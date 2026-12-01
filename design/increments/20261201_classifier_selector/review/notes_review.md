# Cold review notes: the cycle classifier under a selector (c2fefa78)

## Milestone 1: setup and reading
- Worktree detached at c2fefa78; scratch copy `red_tree/` by rsync without .git.
- Gate launched in background -> gate.log.
- Read: record whole, code_rules whole, §13.8, D-491, diff of all 11 files.

## Milestone 2: behavior probes (r1_behaviors.out, r3_opaque.out)
- Sound: sampled member with Bool leaf (real, :sampled), one-instance enum, Bool face in cluster
  (untraceable -> held), bare Bool and bare enum mode stores, ws + hand-down + Bool&enum modes,
  Setting{Gear} nested in modes, mixed enum/Bool across inputs and modes (global, right pairing),
  NamedTuple face on loop -> member structural (ruling 7), InternalInvariant propagates,
  64 flags structural in 0.3 s. Empty mode store `(;)` is refused earlier (EmptyStore).
- FINDING: a branch on a Symbol face, or on a Bool inside an opaque face, reads artificial with
  the global clause naming "a number, the state or the time" -- neither applies (r3_opaque.out).
- Side: an opaque root input on a cycle member -> cell_layout throws IllegalPortType inside the
  guard -> cycle ships unclassified and the IllegalPortType is swallowed (pre-existing; r2).
- FINDING: README.md:115 prints the old "the rest checked exactly from their code".

## Milestone 3: mutant harness
- mutants.jl loads the suite once, evals a mutated block of src/tracer.jl (178-459) or
  src/diagnostics.jl (1019-1068) into Redstone, runs chosen test functions, restores.
- Baseline (cycles, diag, full library, full descriptor): 5686/5686 pass, 474 s.
- Library and descriptor narrowed to the relevant testsets (libsub, descsub) for speed.
- extra_tests.jl: candidate tests for survivors (sampled member with Bool, both orders;
  InternalInvariant through a member; NamedTuple face on loop -> structural).
- Battery run in the review worktree: linkify no diff, check_refs/rows/bold/glossary OK.

## Milestone 4: mutants run 1 (mutants_run1.summary, mutant_logs/)
- Killed by the suite: m01-m06c, m08, m09, m11, m13, m17, m20-m22, m27, d1-d5.
- Killed only by my extra tests (suite survivors): m10 member swallows InternalInvariant,
  m12 guard swallows InternalInvariant (pre-existing gap, now a spec sentence), m14 catch
  around evaluations only (ruling 7 unpinned), m15 sampled fallback at the probe's choice,
  m16 choice not copied (any sampled member with a Bool goes structural), m18 trace mode
  reset per combination.
- Survive everything: m07 Int count (a test would hang, acceptable), m17b first non-empty
  combination wins (needs a member routing two loop faces under different values),
  m19 modes substituted first (equivalent for Bool-only; mixed enum/Bool kills it),
  m24/m25 untraceable face/port hop not held (pre-existing, moved code),
  m26 tier check dropped (equivalent: the member catch makes a discrete member structural).

## Milestone 5: gate, runner, costs
- Gate: 11333/11333, 15m11s (under load from the mutant runs). Examples: Longitudinal 340/340.
- Extra tests also kill m17b (FlagPick with a and b both on the loop), m19 (MixedPick),
  m24 (Bool face from inside the cluster beside a traceable face).
- r4: SampledFlags{16} sampled at the cap 1.2-1.7 s (only all-true falls back).
- r6: one-instance enum leaves in modes: 256 of them take 18 s for ONE combination (arity of the
  splatted Iterators.product compiles); 64 take 2.2 s. Low: cap counts combinations, not arity.
- r5: SVector{N,Solo} root input -> MissingProbeValue in cell_layout inside the guard -> unclassified
  (pre-existing class, like r2's opaque root input).

## Milestone 6: chapter 9 and report
- Cure reverted in red_tree (restored after): Longitudinal 338/340, test_longitudinal.jl:838 and 839 red.
- Report handed back. Files for the fix verification: extra_tests.jl (candidate tests),
  mutant_defs.jl + mutants.jl (rerun with names), r1/r3/r4/r6 probes and .out files.

## Milestone 7: verification of e1d60c3b
- Worktree moved to e1d60c3b. Harness mutants2.jl (tracer 179-479, libsub 1053-1067),
  defs mutant_defs2.jl (m01-m03 adapted to the filter, clause text updated, extra tests off),
  logs mutant_logs2/, summary mutants_run2.summary.
- Every earlier survivor now dies on the suite alone: m10/m12 :440, m14 :429-430, m15 :493,
  m16/m18 :494, m17b :282, m19 :297, m24/m25 :391. New m28 (filter at collection only) :318.
  Survive: m07 (accepted), m26 (equivalent), m29 one-valued filter reverted (cost only, accepted).
- r7_delta.out: nested one-valued enums beside Bool/enum in a struct face and modes -> real/global;
  bare one-instance enum mode -> real/global; PhasePick message carries the new clause.
- Docs: D-343's annotation still lists "a number, the state or the time" (log.md:15530-15532).
  Pending bullet still says "cold review is next" (bookkeeping).
