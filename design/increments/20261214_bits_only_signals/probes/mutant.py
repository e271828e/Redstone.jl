#!/usr/bin/env python3
"""Run one mutant on a scratch copy of the worktree.

usage: mutant.py NAME
The copy lives in probes/mut/NAME, never in the worktree; the log in
probes/mut/NAME.log. Each mutant is a list of exact replacements, each
asserted to match once, and the test files it routes.
"""
import os, subprocess, sys

PROBES = os.path.dirname(os.path.abspath(__file__))
WT = os.path.normpath(os.path.join(PROBES, "..", "wt"))
sys.path.insert(0, PROBES)
from mutant_defs import MUTANTS
from mutant_defs_519 import MUTANTS as MUTANTS_519
MUTANTS = {**MUTANTS, **MUTANTS_519}

def main(name):
    edits, files = MUTANTS[name]
    copy = os.path.join(PROBES, "mut", name)
    os.makedirs(copy, exist_ok=True)
    subprocess.run(["rsync", "-a", "--delete", "--exclude", ".git", "--exclude", "design",
                    WT + "/", copy + "/"], check=True)
    for path, old, new in edits:
        full = os.path.join(copy, path)
        text = open(full).read()
        n = text.count(old)
        assert n == 1, f"{name}: {path}: {n} matches for {old!r}"
        open(full, "w").write(text.replace(old, new))
    env = dict(os.environ, JULIA_LOAD_PATH="@", REDSTONE_TEST_WORKERS=os.environ.get("W", "2"))
    cmd = ["julia", "-t", "auto", "--startup-file=no", "--check-bounds=yes",
           "--warn-overwrite=yes", "--depwarn=yes", "--project=test", "test/runtests.jl", *files]
    with open(os.path.join(PROBES, "mut", name + ".log"), "w") as log:
        r = subprocess.run(cmd, cwd=copy, env=env, stdout=log, stderr=subprocess.STDOUT)
    print(name, "exit", r.returncode)

if __name__ == "__main__":
    for name in sys.argv[1:]:
        main(name)
