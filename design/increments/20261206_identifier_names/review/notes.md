# Cold review notes: identifier names (D-511), commits 01d91bf2 + 36ec1dba

## M1 (start): read prompt, code_rules, increment_rules, D-511, D-510, annotations, notes s1-2, src diff
- Gate launched in background -> probes/gate.log (julia 1.13.3 = floor 1.13).
- Doctests: one jldoctest only (src/assembly.jl Group docstring, prefix=""); docs/make.jl runs doctest only on whole-site build. Plan: Documenter.doctest(Redstone) in docs env.
- Candidate observations so far (to probe):
  * store key misnamed + IllegalStoreField/IllegalStateLeaf value -> two refusals for one entry? (check_store_names checks name before value)
  * input entry of inner primitive not placed; _walking_leaf prints leaf_names(entry P)
  * place! declaration for root input is :root_input (not a declaration name)
  * IllegalName :field message at top level repeats name and position
  * test_readers.jl:743 asserts !isdefined(match_leaf) (test of absence)

## M2: probes reach / D-510 / readers (probes/*.jl, *.log)
- probe_reach.log: alias root input, tuple>SArray>struct port, nested NT in s, Group(g; children), inner input fed by misnamed producer: all refused correctly.
  * two-ways: face "a b" twice -> 2 identical IllegalName + FaceNameCollision; s key "q r" with Vector value -> IllegalStoreField + IllegalName (2 for one entry); x key "q r" Int -> IllegalStateLeaf + IllegalName; port key misnamed + misnamed field type -> key only (structure barrier).
  * transparent NamedTuple field var"my units" builds (by D-511, not a segment) -- but sample_times sugar keys on that field name (spec 8.7 l.4652). To probe var"a/b".
  * sample_times probe used a bare 0.1 -> RatesViolation (my error), redo.
- probe_d510.log: 51 leaves over exotic types (nested tuples, SArray of tuples, SMatrix, FieldVector, NT with θ/end/x′, enum, Bool, Int, s with tuple/NT/Symbol, bare x) all resolve, names unique. Nonfinite bare-x names "x[i]" resolve.
- probe_readers.log: parse behaviour as D-511 says on input/output face, mounted, binding, tap. Non-identifier headed address now :leaf_syntax (was unknown face) -- covered by D-511 "A parse failure names no face".

## M3: doctests, sweep, edges
- Doctests: probes/run_doctests.jl (Documenter.doctest(Redstone; manual=true), DocTestSetup as make.jl) -> 1/1 pass, probes/doctests.log. Only one jldoctest in the tree (Group docstring).
- Sweep hits (stale): src/assembly.jl:99 comment (bare keys `"key"`, `"1"`; line 103 "must name a container field"); src/assembly.jl:386 `resolve` docstring ("go by their bare keys, `"1"` or `"left"`"). pending.md bullet stage stale ("prototype is launched"). Nothing in docs/, examples/, README.
- probe_edges.log: transparent field var"a/b" / var"my units" with sample_times sugar keyed on it BUILDS (D-511 exempts the field; spec 8.7 sugar keys on it). place!: leafless+misnamed and StopFlag-nested+misnamed -> IllegalName (precedence undocumented, harmless). Descriptor of IllegalName / :tuple failures valid against schema.
- Mutant runner: probes/mutants/mutants_review.py (38 mutants: 14 builder + 24 own); summary -> probes/mutants/summary.log. Waiting for gate before running.

## M4: gate green
- Gate (exact code_rules command, julia 1.13.3): Redstone 12277/12277, exit 0, probes/gate.log, 12m20s. Tree clean after.
- Launched in background: examples instantiate + Pkg.test (probes/examples.log), then all 38 mutants (probes/mutants/summary.log, runner.log). Do not edit the tree while it runs. If interrupted, `git checkout -- src` in the worktree and check `git status --short`.

## M5: examples, mutants
- Examples: Pkg.test RedstoneExamples, Longitudinal 344/344, exit 0 (probes/examples.log).
- Mutants (probes/mutants/summary.log): builder's 14 all RED. Own 24: 21 RED; SURVIVED on routed subset: r_transparent_field_checked, r_store_key_no_continue, r_headless_syntax_old_order. Re-running these three on wide sets (w_*) in background -> summary.log.
- Tree clean after the sweep.

## M6: survivors confirmed on wide sets; report drafted
- w_transparent_field_checked, w_store_key_no_continue, w_headless_syntax_old_order all SURVIVED on wide sets. Tree clean.
- Findings: F1 headless syntax order untested; F2 transparent field unchecked though sample_times sugar keys on it + untested exemption; F3 stale resolve docstring + assembly.jl:99/103 comment; F4 two refusals per store entry / duplicate face diags, untested continue; F5 place! precedence undocumented for leafless/StopFlag; F6 pending bullet stale; F7 message wording; F8 !isdefined test; F9 :root_input declaration.

## M7: delta verification at c33b7534 (docs 75d1d603, 93842047)
- Worktree detached at c33b7534. Mutants v_transparent_exempt (test_assembly.jl:1775), v_headless_syntax_old_order (test_readers.jl:749), v_store_key_no_continue (test_build.jl:3001) all RED; tree clean.
- probe_f2_verify.log: var"a/b" transparent field -> IllegalName (:child, "a/b"); `units` transparent with sugar builds (paths x, y); misspelled sugar key -> RatesViolation :unknown_child.
