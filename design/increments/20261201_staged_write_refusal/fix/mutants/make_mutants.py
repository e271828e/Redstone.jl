#!/usr/bin/env python3
"""The fixer's mutants of the review fixes. Each copies the worktree's package folders and
root files to mutants/<name> and applies one textual edit, asserting the old text
occurs exactly once. m10, m11, m12 and m17 are the reviewer's, adapted to fix 1's shape."""
import os, shutil, sys

HERE = os.path.dirname(os.path.abspath(__file__))
TREE = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/staged_write_refusal"
COPY = ["src", "test", "ext", "docs", "examples", "Project.toml", "Manifest.toml"]
DP = "src/dataplane.jl"
RACE = "                push!(findings, OutOfClaimEntry(face, value, writer.faces, nothing))\n"

MUTANTS = {
    # fix 1: a harness face off the surface has its value left unchecked
    "f1_no_value_check": [(DP, 'face_position === nothing ? _port_type(layout.addr[("", face)]) :',
                           "face_position === nothing ? Any :")],
    # ruling 5: judge "names no root input" by the claim index
    "m10_index_rule": [(DP,
        "        elseif face_position === nothing && !any(r -> first(r) === face, layout.root_inputs)\n",
        "        elseif face_position === nothing && get(claimed_by, face, nothing) === nothing\n")],
    # the race arm: dropped unrecorded, then refused
    "m11_race_arm_silent": [(DP, RACE, "")],
    "m12_race_arm_refused": [(DP, RACE,
        "                push!(findings, ArgumentInvalid(call = :stage!, reason = :unknown_root_input, "
        "argument = face, value = value, vocabulary = Symbol[f for (f, _) in layout.root_inputs]))\n")],
    # a claimed face at staging takes the rest of its harness batch with it
    "m17_claimed_drops_batch": [(DP, "    foreach(d -> report_cell!(cell, d), findings)\n",
        "    foreach(d -> report_cell!(cell, d), findings)\n"
        "    device === nothing && site === :staging && !isempty(findings) && return nothing\n")],
}

def make(name):
    dest = os.path.join(HERE, name)
    if os.path.exists(dest):
        shutil.rmtree(dest)
    os.makedirs(dest)
    for item in COPY:
        src = os.path.join(TREE, item)
        (shutil.copytree if os.path.isdir(src) else shutil.copy2)(src, os.path.join(dest, item))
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
