#!/usr/bin/env python3
"""The delta check's mutants of 977c054b. Each copies ../delta_tip to mutants/<name> and applies
one textual edit, asserting the old text occurs exactly once."""
import os, shutil, sys
HERE = os.path.dirname(os.path.abspath(__file__))
TIP = os.path.join(os.path.dirname(HERE), "delta_tip")
DP, ROSTER = "src/dataplane.jl", "src/roster.jl"
RACE = "                push!(findings, OutOfClaimEntry(face, value, writer.faces, nothing))\n"
MUTANTS = {
    # F1 / D-494: no value check off the surface
    "d01_no_value_check_off_surface": [(DP,
        'declared = face_position === nothing ? _port_type(layout.addr[("", face)]) :',
        'declared = face_position === nothing ? Any :')],
    # ruling 5: the index rule
    "d02_index_rule": [(DP, "!any(r -> first(r) === face, layout.root_inputs)", "!haskey(claimed_by, face)")],
    # the race arm silent, then refused
    "d03_race_arm_silent": [(DP, RACE, "")],
    "d04_race_arm_refused": [(DP, RACE,
        "                push!(findings, ArgumentInvalid(call = :stage!, reason = :unknown_root_input, argument = face, value = value, vocabulary = Symbol[f for (f, _) in layout.root_inputs]))\n")],
    # a claimed face at staging takes the rest of its harness batch with it (F6)
    "d05_claimed_drops_batch": [(DP, "    foreach(d -> report_cell!(cell, d), findings)\n",
        "    foreach(d -> report_cell!(cell, d), findings)\n"
        "    device === nothing && site === :staging && !isempty(findings) && return nothing\n")],
    # the claimed entry carries the converted value, not the value as written
    "d06_claimed_carries_converted": [(DP, "ClaimedFaceEntry(face, incumbent, value, site)",
                                       "ClaimedFaceEntry(face, incumbent, converted, site)")],
    # reclaim! omits the layout
    "d07_reclaim_no_layout": [(ROSTER, "                                  layout, site = :renormalization)",
                               "                                  site = :renormalization)")],
    # the device arm skipped: a device's off-schema face reaches the harness arms
    "d08_device_arm_skipped": [(DP, "if face_position === nothing && device !== nothing\n",
                                "if face_position === nothing && device !== nothing && false\n")],
}
def make(name):
    dest = os.path.join(HERE, name)
    if os.path.exists(dest):
        shutil.rmtree(dest)
    shutil.copytree(TIP, dest, symlinks=True)
    for path, old, new in MUTANTS[name]:
        full = os.path.join(dest, path)
        text = open(full, encoding="utf-8").read()
        n = text.count(old)
        if n != 1:
            sys.exit(f"{name}: {path}: old text occurs {n} times")
        open(full, "w", encoding="utf-8").write(text.replace(old, new))
    print(dest)
if __name__ == "__main__":
    for name in (sys.argv[1:] or sorted(MUTANTS)):
        make(name)
