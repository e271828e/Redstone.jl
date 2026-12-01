# Each mutant: a copy of the worktree's tree with one replacement. Run from the probes folder.
import os, shutil, subprocess
WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/staged_write_refusal"
MUT = {
 "m1_no_unknown_arm": ("src/diagnostics.jl",
   '''    d.reason === :unknown_root_input &&
        return "`stage!` writes root inputs''',
   '''    false &&
        return "`stage!` writes root inputs'''),
 "m2_no_unconvertible_arm": ("src/diagnostics.jl",
   '''    d.reason === :unconvertible &&
        return "`stage!` writes root input''',
   '''    false &&
        return "`stage!` writes root input'''),
 "m3_record_before_throw": ("src/dataplane.jl",
   '''    any(d -> d isa ArgumentInvalid, findings) &&
        throw(DiagnosticError(Diagnostic[d for d in findings if d isa ArgumentInvalid]))
    foreach(d -> report_cell!(cell, d), findings)''',
   '''    foreach(d -> d isa ArgumentInvalid || report_cell!(cell, d), findings)
    any(d -> d isa ArgumentInvalid, findings) &&
        throw(DiagnosticError(Diagnostic[d for d in findings if d isa ArgumentInvalid]))'''),
 "m4_vocabulary_surface": ("src/dataplane.jl",
   "vocabulary = collect(Symbol, root_inputs)", "vocabulary = copy(writer.faces)"),
 "m5_fail_fast_single": ("src/dataplane.jl",
   "throw(DiagnosticError(Diagnostic[d for d in findings if d isa ArgumentInvalid]))",
   "throw(count(d -> d isa ArgumentInvalid, findings) == 1 ? DiagnosticError(only(d for d in findings if d isa ArgumentInvalid)) : DiagnosticError(Diagnostic[d for d in findings if d isa ArgumentInvalid]))"),
 "m6_stage_survivors_then_throw": ("src/dataplane.jl",
   '''    any(d -> d isa ArgumentInvalid, findings) &&
        throw(''',
   '''    any(d -> d isa ArgumentInvalid, findings) && any(mask) &&
        stage_batch!(writer, Batch(convert(typeof(writer.blank.staged), (staged...,)), (mask...,)))
    any(d -> d isa ArgumentInvalid, findings) &&
        throw('''),
 "m7_claim_index_rule": ("src/dataplane.jl",
   "elseif !(face in root_inputs)", "elseif !haskey(claimed_by, face)"),
 "m8_device_refuses": ("src/dataplane.jl",
   "push!(findings, device !== nothing ? EntryTypeMismatch(face, value, declared) :",
   "push!(findings, false ? EntryTypeMismatch(face, value, declared) :"),
}
for name, (path, old, new) in MUT.items():
    dest = os.path.join("mutants", name)
    if os.path.exists(dest): shutil.rmtree(dest)
    os.makedirs(dest)
    for item in ["src", "ext", "test", "examples", "docs"]:
        shutil.copytree(os.path.join(WT, item), os.path.join(dest, item))
    for item in ["Project.toml", "Manifest.toml"]:
        shutil.copy(os.path.join(WT, item), dest)
    p = os.path.join(dest, path)
    s = open(p).read()
    assert s.count(old) == 1, (name, old[:50])
    open(p, "w").write(s.replace(old, new))
    print(name, "ok")
