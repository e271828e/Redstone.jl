# Cold review notes: leaf locations (d5b1904b, 4a410a36)

## Milestone 0 (start)
- Worktree clean at d5b1904b. Parent of d5b1904b is 0da2fe22 (docs-only?), prompt says parent worktree at 4a410a36.
- Gate launched in background, log ../leaf_locations_review_probes/gate.log.
- Read prompt, code_rules.md, increment_rules pipeline, notes sec 1-3, 12-20.

## Milestone 1 (P01, P02, P04 done)
- P01 location vs gather on charter types, both activations: all OK. Names: NamedTuple fields "a b", "x.y", "1", "a[1]" print names that do not resolve (leaf_syntax / no_such_field). Candidate finding (D-510 "every name resolves").
- P02 seeds vs FD (own setter/oracle), fan-out c1,c2, widths 8/1/3, about, at("g"), Model: all OK. dup m[1,2][1] vs m[3][1] caught.
- P04 refusals: _fixed_part shapes OK for struct parents; tuple/NamedTuple parent names the structural tuple type as "fixing" ("`Tuple{Float64, Float64}` fixes the type of `[2]`") -> misleading diagnostic candidate. Pinned at fixed leaf names consumer OK. Pinned{Plain} is not a pin by the meet (walked = declared), so message is the whole-type clause; acceptable.
- function-typed leaf in a root input refused at build as IllegalPortType naming whole type "an opaque leaf" (pre-existing, out of scope).

## Milestone 2 (P03, P05, sweep, docs)
- P03 reads: every leaf+prefix of 6 port types by hand (model, sim, snapshot) and compiled: bad=0; zero-leaf parts read; series of sub-value/enum/opaque/function/tuple elt typed OK; discrete store unchanged OK; matrix and bare state reads + conditions at location OK; x list A,C vs FD OK; dup sites on x list caught.
- P02 extended: y0 compared OK; invariant type Anti seeded -> column is derivative wrt stored component (identity), matches 14.10.
- P05: NamedTuple field names "x.y", "a b", "v[1]" build; leaf_names prints them; none resolves (no_such_field / leaf_syntax). IllegalPortType position "a.b" too. -> finding (doc claim vs code), low.
- Sweep: only second counter is model.jl:1115-1123 `state(model, path)` summing nleaves for block offset beside layout.xblocks (pre-existing, block-level). model.jl:986-994 maps flat index -> name via leaf_names (inverse, walk order). build.jl:403-418/495 layout allocators; store.jl/leaves.jl generated builders; conditions/linearize/readers use _location/_state_location.
- Docs: no stale one-step / chain-in-type sentence in spec, code_map, docstrings. code_map "Both take their arguments unspecialized" ok-ish.
- P06 compile pins running (background); gate running. Mutants wait for both (gate's precompile subprocess risk).

## Milestone 3 (P06 order a)
- P06a: readers then log, then both again in one process: readers second run FAILS test_readers.jl:353 `!gathered(whole_addr)` (absolute pin, code_rules says deltas via specialization_counts). log pin (delta) passes twice. -> finding.
- Mutant scripts ready in probes/mutants (m1-m6 builder patches dry-run clean on commit; g1-g6, x1-x14 own). Runner run_mutant.sh. Wait for gate before mutating (gate may spawn subprocess loading src).
- Latency probe p07_latency.jl written; run after mutants, with parent worktree.

## Milestone 4 (gate, P06b)
- Gate: `JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl` on 1.13.3 (floor 1.13): 12192/12192, 13m33s, EXIT 0, log probes/gate.log. Dual sweep 163/63/118.
- P06b (log then readers, twice): same as a; readers second run fails :353.
- Mutant batch launched (probes/mutants/batch.sh, results.log).

## Milestone 5 (mutant batch 1)
- Red: m1 (readers:278..), m2 (linearize:545), m3 (linearize:569/581/582), m4 (readers:240.., linearize:528), m5 (linearize:516,719), m6 (readers:339,340,353; log:294,382), g1 (build:1208, leaves:276/277, readers:275), g2 (linearize:657..687, 834), g3b (linearize:582), g4a (precompile workload BoundsError), g4c (linearize:492), g5 (diagnostics:846,1470), x1, x2 (precompile workload), x3 (readers:315/316), x8, x9 (readers:306), x10, x11, x13, x14.
- SURVIVED: g3a (_fixed_part fixing part in the middle: payload from leaf parent), g6 (@nospecialize removed; accepted), x4 (conditions-only run; rerun with full route in batch2), x7 (tuple arm opaque check dropped).
- patch left src/*.orig files (fuzz backups); removed; tree clean.
- batch2: x4 full route, g4d (y list uses nominal offsets with seeded type).

## Milestone 6 (batch2, P08, latency launched)
- x4 (condition offset = block start) red in full route (trim:258.., linearize:274..); conditions file alone does not catch it (pre-existing gap, routed set catches).
- g4d (y list: nominal offsets, seeded type) red only at the package precompile workload (BoundsError), no named test.
- P08: Tuple{Float64,Symbol} port, t[1] -> :opaque_leaf on commit; under x7 -> MethodError getindex(::Tuple{Int64}, ::Nothing) (crash). x7 survivor = missing test.
- Parent worktree ../leaf_locations_review_parent at 4a410a36 (+Manifest). Latency p07_run.sh: warm-up then 6 alternating fresh processes per tree. Machine background load ~2.5 cores (Firefox, StorageManagement, Transmission), load avg ~4.1 on 10 cores; no peer julia seen at launch.

## Milestone 7 (latency done)
- p07_latency.out, 6 alternating fresh processes per tree. Medians commit vs parent: build 1.299 vs 1.289 s (commit slower in 5/6 pairs, +13 ms median pair diff, ranges overlap 1.276-1.344 vs 1.263-1.317); gather1 0.179 vs 0.187; gather2 0.0001 vs 0.0011; new sub-value 0.0082 vs 0.0011; series 0.102 vs 0.154; state reads st1 0.036 vs 0.042, st2 0.019 vs 0.020, st3 0.031 vs 0.034, st4 0.
- _state_location specializations: 2 before any state read, 2 after four reads over three chain types -> no compile per chain observed.
- Parent worktree removed.

## Milestone 8: report handed back. Findings F1-F8 as in the report. Nothing handed on.

## Delta check (8c65300a)
- Worktree moved to 8c65300a (clean). Delta mutants (results.log after "######## delta"): m6 red incl. test_readers:359 (F1 pin); x7 red readers:308,309,328; g3a2 (holder = length(chain)-1) red linearize:608,644; f2_no_stepback red linearize:608,641-643.
- p06_delta.log: readers twice in one process 466/466 both.
- p11.log: g4d redefined in session -> red linearize:817,818,829-831,925.
- p09.log: F2 fixtures flat/mount/pinned all name nearest struct + joined steps; root tuple/NT named whole.
- F9: unnarrowed name claim remains at log.md:12976 (D-276 annotation), code_map.md:895-896, src/leaves.jl:70 docstring.
