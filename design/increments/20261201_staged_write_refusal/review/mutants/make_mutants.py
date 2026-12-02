#!/usr/bin/env python3
"""The cold review's mutants of 850274ae. Each copies ../tip to mutants/<name> and
applies one textual edit, asserting the old text occurs exactly once."""
import os, shutil, sys

HERE = os.path.dirname(os.path.abspath(__file__))
TIP = os.path.join(os.path.dirname(HERE), "tip")

DP = "src/dataplane.jl"
SIM = "src/sim.jl"
ROSTER = "src/roster.jl"

UNKNOWN_ARM = """            elseif !(face in root_inputs)
                push!(findings, ArgumentInvalid(call = :stage!, reason = :unknown_root_input,
                                                argument = face, value = value,
                                                vocabulary = collect(Symbol, root_inputs)))
"""
THROW = """    any(d -> d isa ArgumentInvalid, findings) &&
        throw(DiagnosticError(Diagnostic[d for d in findings if d isa ArgumentInvalid]))
    foreach(d -> report_cell!(cell, d), findings)
"""
UNCONV = """            push!(findings, device !== nothing ? EntryTypeMismatch(face, value, declared) :
                            ArgumentInvalid(call = :stage!, reason = :unconvertible,
                                            argument = face, value = value, related = declared))
"""

MUTANTS = {
    # the refusal of each fault
    "m01_unknown_not_refused": [(DP, UNKNOWN_ARM, "")],
    "m02_unconvertible_recorded": [(DP, UNCONV,
        "            push!(findings, EntryTypeMismatch(face, value, declared))\n")],
    # the whole call refused: the survivors staged before the throw
    "m03_survivors_staged": [(DP, THROW,
        """    if any(d -> d isa ArgumentInvalid, findings)
        any(mask) && stage_batch!(writer, Batch(convert(typeof(writer.blank.staged), (staged...,)), (mask...,)))
        throw(DiagnosticError(Diagnostic[d for d in findings if d isa ArgumentInvalid]))
    end
    foreach(d -> report_cell!(cell, d), findings)
""")],
    # nothing recorded: the recordable findings written before the throw
    "m04_recorded_before_throw": [(DP, THROW,
        """    foreach(d -> report_cell!(cell, d), (d for d in findings if !(d isa ArgumentInvalid)))
    any(d -> d isa ArgumentInvalid, findings) &&
        throw(DiagnosticError(Diagnostic[d for d in findings if d isa ArgumentInvalid]))
""")],
    # the vocabulary: the harness surface, then the unclaimed root inputs
    "m05_vocabulary_surface": [(DP, "vocabulary = collect(Symbol, root_inputs)))",
                                "vocabulary = copy(writer.faces)))")],
    "m06_vocabulary_unclaimed": [(DP, "vocabulary = collect(Symbol, root_inputs)))",
        "vocabulary = Symbol[f for f in root_inputs if !haskey(claimed_by, f)]))")],
    # the carrier: a single refusal fail-fast
    "m07_carrier_failfast": [(DP,
        "        throw(DiagnosticError(Diagnostic[d for d in findings if d isa ArgumentInvalid]))",
        "        throw(let r = Diagnostic[d for d in findings if d isa ArgumentInvalid]; "
        "length(r) == 1 ? DiagnosticError(only(r)) : DiagnosticError(r) end)")],
    # the device path left recording: its unconvertible value refused, then its out-of-claim face
    "m08_device_unconvertible_refused": [(DP, UNCONV,
        """            push!(findings, ArgumentInvalid(call = :stage!, reason = :unconvertible,
                                            argument = face, value = value, related = declared))
""")],
    "m09_device_outofclaim_refused": [(DP,
        """            if device !== nothing
                push!(findings, OutOfClaimEntry(face, value, writer.faces, incumbent))
            elseif !(face in root_inputs)""",
        """            if !(face in root_inputs)""")],
    # ruling 5: judge "names no root input" by the claim index
    "m10_index_rule": [(DP, "            elseif !(face in root_inputs)\n",
                        "            elseif incumbent === nothing\n")],
    # the race arm: dropped unrecorded, then refused
    "m11_race_arm_silent": [(DP,
        "                push!(findings, OutOfClaimEntry(face, value, writer.faces, nothing))\n", "")],
    "m12_race_arm_refused": [(DP,
        "                push!(findings, OutOfClaimEntry(face, value, writer.faces, nothing))\n",
        "                push!(findings, ArgumentInvalid(call = :stage!, reason = :unknown_root_input, argument = face, value = value, vocabulary = collect(Symbol, root_inputs)))\n")],
    # a claimed face refused too (option E)
    "m13_claimed_refused": [(DP,
        "                push!(findings, ClaimedFaceEntry(face, incumbent, value, site))\n",
        "                push!(findings, ArgumentInvalid(call = :stage!, reason = :unknown_root_input, argument = face, value = value, vocabulary = collect(Symbol, root_inputs)))\n")],
    # the callers' root inputs: reclaim! omits them; stage! passes the surface
    "m14_reclaim_no_root_inputs": [(ROSTER,
        "                                  root_inputs = Symbol[f for (f, _) in layout.root_inputs],\n", "")],
    "m15_stage_surface_as_root_inputs": [(SIM,
        "                       root_inputs = sim.model.deployment.build.structure.root_inputs)",
        "                       root_inputs = harness.faces)")],
    # a claimed face at staging takes the rest of its harness batch with it
    "m17_claimed_drops_batch": [(DP, "    foreach(d -> report_cell!(cell, d), findings)\n",
        "    foreach(d -> report_cell!(cell, d), findings)\n"
        "    device === nothing && site === :staging && !isempty(findings) && return nothing\n")],
    # the payload: the declared type swapped for the value's
    "m16_related_value_type": [(DP, "argument = face, value = value, related = declared))",
                                "argument = face, value = value, related = typeof(value)))")],
}

def make(name):
    edits = MUTANTS[name]
    dest = os.path.join(HERE, name)
    if os.path.exists(dest):
        shutil.rmtree(dest)
    shutil.copytree(TIP, dest, symlinks=True)
    for path, old, new in edits:
        full = os.path.join(dest, path)
        with open(full, encoding="utf-8") as f:
            text = f.read()
        n = text.count(old)
        if n != 1:
            sys.exit(f"{name}: {path}: old text occurs {n} times")
        with open(full, "w", encoding="utf-8") as f:
            f.write(text.replace(old, new))
    print(dest)

if __name__ == "__main__":
    for name in (sys.argv[1:] or sorted(MUTANTS)):
        make(name)
