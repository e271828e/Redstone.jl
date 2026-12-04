#!/usr/bin/env python3
"""Apply each mutant alone to the fix worktree, run the routed tests under the
gate's flags, record what went red, restore the file, and check the diff's stat
equals the one before. Usage: run_mutants.py NAME [NAME ...] | all"""
import os, re, subprocess, sys, time

WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_fix"
HERE = os.path.dirname(os.path.abspath(__file__))
LOGS = os.path.join(HERE, "logs")
os.makedirs(LOGS, exist_ok=True)
FLAGS = ["julia", "-t", "auto", "--startup-file=no", "--check-bounds=yes", "--warn-overwrite=yes",
         "--depwarn=yes", "--project=test", "test/runtests.jl"]
ENV = dict(os.environ, JULIA_LOAD_PATH="@")
C = "src/conditions.jl"
R = ["readers", "conditions", "trim", "linearize"]

MUTANTS = {
    "G3a_pinned_after": ("F1: the pinned refusal moved after the conversion, into the catch", [
        (C, "    _seeded_into_pinned(typeof(entry.value), L, T) && return (false, nothing)\n    try\n"
            "        (true, convert(L, entry.value)::L)\n    catch err\n",
            "    try\n        (true, convert(L, entry.value)::L)\n    catch err\n"
            "        _seeded_into_pinned(typeof(entry.value), L, T) && return (false, nothing)\n")]),
    "G1a_assert_resolution": ("F2: drop U2's ::L at resolution", [
        (C, "        (true, convert(L, entry.value)::L)", "        (true, convert(L, entry.value))")]),
    "G1b_assert_hot": ("F2: drop U2's ::L in Authored's call", [
        (C, "        convert(L, value)::L", "        convert(L, value)")]),
    "R1_any_convert_methoderror": ("F3: any MethodError of convert is :unconvertible", [
        (C, "        err isa MethodError && err.f === convert && err.args === (L, entry.value) &&",
            "        err isa MethodError && err.f === convert &&")]),
    "R2_passes_resolution": ("F4: no pass-through at resolution", [
        (C, "        _passes_frame(err) && rethrow()\n        throw(_conversion_framing(err, L, entry.path",
            "        throw(_conversion_framing(err, L, entry.path")]),
    "R3_passes_hot": ("F4: no pass-through in Authored's call", [
        (C, "        _passes_frame(err) && rethrow()\n        throw(_conversion_framing(err, L, authored.path",
            "        throw(_conversion_framing(err, L, authored.path")]),
    "G2c_carries_bits": ("bits-leaf arm: _carries without it", [
        (C, "    isbitstype(V) && any(L -> L <: S, leaf_types(V))", "    false")]),
    "C2u_union_members": ("C2: a Union parameter not read through its members", [
        (C, "_parameter_carries(p::Union, ::Type{S}) where {S} =\n"
            "    any(member -> _parameter_carries(member, S), Base.uniontypes(p))",
            "_parameter_carries(p::Union, ::Type{S}) where {S} = false")]),
    "C2a_abstract_dual": ("C2: a UnionAll parameter, such as the abstract Dual, carries none", [
        (C, "_parameter_carries(p::UnionAll, ::Type{S}) where {S} = p <: S",
            "_parameter_carries(p::UnionAll, ::Type{S}) where {S} = false")]),
}

def git(*args):
    return subprocess.run(["git", *args], cwd=WT, capture_output=True, text=True).stdout

def run(name):
    what, edits = MUTANTS[name]
    before = git("diff", "--stat")
    saved = {}
    for path, old, new in edits:
        full = os.path.join(WT, path)
        src = open(full).read()
        saved.setdefault(path, src)
        n = src.count(old)
        assert n == 1, f"{name}: {path}: expected 1 match, found {n}"
        open(full, "w").write(src.replace(old, new))
    log = os.path.join(LOGS, name + ".log")
    t0 = time.time()
    try:
        with open(log, "w") as fh:
            fh.write(f"# mutant {name}: {what}\n# diff against the fix:\n")
            for path, old, new in edits:
                fh.write(f"# {path}\n# - {old!r}\n# + {new!r}\n")
            fh.flush()
            rc = subprocess.run(FLAGS + R, cwd=WT, env=ENV, stdout=fh, stderr=subprocess.STDOUT).returncode
    finally:
        for path, src in saved.items():
            open(os.path.join(WT, path), "w").write(src)
    after = git("diff", "--stat")
    out = open(log).read()
    red = sorted(set(re.findall(r"(?:Test Failed|Error During Test) at (\S+)", out)))
    red = [r.replace(WT + "/", "") for r in red]
    verdict = "SURVIVED" if rc == 0 else "RED"
    line = (f"{name}: {verdict} rc={rc} {time.time()-t0:.0f}s stat-after={'equal' if after == before else 'DIFFERENT'}"
            f" red-at={','.join(red) if red else '-'}\n")
    with open(os.path.join(LOGS, "summary.txt"), "a") as fh:
        fh.write(line)
    print(line, end="", flush=True)
    assert after == before, "diff stat changed after " + name

names = sys.argv[1:]
if names == ["all"]:
    names = list(MUTANTS)
for n in names:
    run(n)
