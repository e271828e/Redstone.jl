# Prototyper notes: identifier names

## Milestone 1 (src shape built, tests not yet touched)
- Baseline gate at the untouched tip runs from a copy: identifier_names_probes/tip, log gate_tip.log.
- New kind `IllegalName` (diagnostics.jl) replaces `FaceNameIllegal`: path, site (:child|:face|:contract|:store|:field), name, declaration, entry, position, declared.
- One predicate `is_identifier` (leaves.jl), shared by parse_leaf/parse_steps. Walker `misnamed_position` beside `unstorable_position`.
- Sites: `_named_child!` in `_children` (plain field, keyed container's field name, Symbol keys); `_check_face_names`; `check_contract_names`; new `check_store_names` (keys of x/s/m, walked fields of s/m values) called in `_walk!`; `place!` after the unstorable arm.
- `_check_transparent` refuses a Tuple container (reason :tuple on TransparentContainerUnknown, new field `reason`); `_container_fields` lists NamedTuple containers only.
- Readers: match_leaf/match_face/_field/_headless/_face_leaf gone; `_parsed_face` parses then supplies the bare head. Parse failure now carries no `field`.
- Passthrough default sep "_". Docstrings updated: declare.jl (u_types, y_types, input_wires, output_wires, transparent_container, x/s/m_init), passthrough helpers, Group, signal (model.jl), leaf_names.
- Probe: identifier_names_probes/probe_sites.jl (+ .log).
- Next: run suite, convert tests (60 passthrough calls, 25 var"..." dotted keys confirmed), add new tests, mutants, gate.

## Milestone 2 (tests converted, new tests written; run2 in flight)
- test_assembly: 61 dotted literals renamed (passthrough default `_`), explicit `sep` tests moved to `"__"`, three FaceNameIllegal testsets flipped, Pathological flips to IllegalName, new `assembly_identifier_names()`; aircraft_δe default-label check added.
- test_readers: DottedFaces/dotted_model/dotted_condition/wrapped_dotted -> ParsedFaces/parsed_model/parsed_condition/wrapped_parsed (faces left_brake, att_theta, pose, v); testset at :690 replaced by "a face selector parses its head"; signal testset adapted; D-510 promise testset added.
- test_build: new `build_field_names()`; test_diagnostics: kind list, rendering, messages flipped; test_descriptor and test_library: dut.k -> dut_k.
- Scripts kept in identifier_names_probes/scripts/ (mutants.py applies/restores mutants).

## Milestone 3
- Baseline gate at tip: 12202 pass (gate_tip.log).
- Routed subset green after one fix (run2/run3 logs).
- All 14 mutants red (mutants.log, mutant_*.txt, mutant_*.log). Longest-face mutant argued equivalent, not run.
- Gate on patch and examples' tests launched (gate_patch.log, examples_patch.log). Then probe_first_build.jl on tip copy and patch, quiet machine.

## Milestone 4 (done)
- Gate on patch green: 12277 pass (gate_patch.log); tip 12202. Examples: 344 pass (examples_patch.log).
- First build, fresh process, median of 5: tip 0.462 s, patch 0.462 s (first_build.log).
- Report handed back to the coordinator.
- D-511 round: D-418 replaced at 4 sites, D-511 added at leaves.jl:72,:128, readers.jl:984, test_readers.jl:691,:746; readers 481/481.
- §8.2 citation round: 9 sites changed, diagnostics/assembly/build green (run_cites.log).
