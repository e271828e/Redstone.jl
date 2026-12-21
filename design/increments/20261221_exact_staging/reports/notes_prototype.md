# Prototype notes, exact staging

- src edited: dataplane.jl, devices.jl, diagnostics.jl, sim.jl, bindings.jl. docs/src/api.md, test files.
- Finding: `_condition` returned Float32 inside the deadzone band and Float64 outside for a Float32 axis (probes/cond.jl). Fixed with `oftype`.
- Finding: `Symbol(key)` runs user code (print) for a key of the user's type.
- PortView.slot removed; PortView.addr has no reader left in src.
- test_roster D-498: LockWitness replaced by three deterministic parks.
- Contention probe (probes/contention.jl, contention_control.jl): a stage parked on the roster's lock allocates 0 B at its own call; 1000 parks, positive control works.
- Widths (probes/widths.out): 32 B0 both forms; 33 splatted 1376; literal 0 through 81, 1472 at 88, 1632 at 96. A splatted Vector/Dict allocates at any width.
- keys.jl: user code runs in Symbol(key) alone, never on a value.
- Audit of the whole suite (EntryTypeMismatch / type refusals logged): 10 occurrences, all intended by a test, so no device fixture stages a silently refused value.
- Examples: 344 pass. Mutants: probes/mutants.py, output probes/mutants.out.
- To do after the mutants: type-check-drop mutant by script on mutants/tree, timing (probes/first_stage.jl, two trees), decide the precompile line, full gate, examples again if src changes.
- Spec passages false: 6833-6845, 8593-8597, 9229-9245, 9327-9329, 9356-9365, 9392-9428, 9499-9501, 9522-9523, 9926-9929, 10179-10380, 12489-12492, 16783-16790, 16914-16917, 17632-17636, 17730-17734, 18681-18683, 18724-18727, TOC 75, link 19610.
- 2026-12-21, later: the coordinator reversed the reading on a pair that hides its value's type. It is refused. `_stage_findings!` compares `fieldtype(typeof(write), 2)`. Message branch in `_staging_remedy`. probes/partition.jl: 480 calls, 22 clean at 0 B, 458 with a finding, none outside.
- routed subset green after it: 2850 assertions in 7 files. Mutants relaunched on the final code.
- RULED: 32 pairs a call.
- Timing: with the statement 4.27 ms median, without 4.27, control without the workload's stage 106.3 (20 each, probes/first_stage.out). Statement removed. Specialization delta 0 / 0 / 1.
- Gate and examples on the final tree: probes/gate.out, examples2.out. Report sent.
- Final: addr removed, device-shim pin added (mutant no_workload_stage red), gate 13 824, examples 344, docs build no warning. Patch ../prototype.patch.
