#!/usr/bin/env python3
"""Apply each mutant alone to the review worktree, run its routed tests under the
gate's flags, record the outcome, revert, and check the diff is empty.
Usage: run_mutants.py NAME [NAME ...]   (or 'all')"""
import subprocess, sys, os, time
sys.path.insert(0, os.path.dirname(__file__))
from mutants import MUTANTS

WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_review"
LOGS = os.path.join(os.path.dirname(__file__), "logs")
os.makedirs(LOGS, exist_ok=True)
FLAGS = ["julia", "-t", "auto", "--startup-file=no", "--check-bounds=yes", "--warn-overwrite=yes",
         "--depwarn=yes", "--project=test", "test/runtests.jl"]
ENV = dict(os.environ, JULIA_LOAD_PATH="@")

def git(*args):
    return subprocess.run(["git", *args], cwd=WT, capture_output=True, text=True).stdout

def run(name):
    m = MUTANTS[name]
    assert git("diff", "--stat") == "", "worktree dirty before " + name
    for path, old, new, count in m["edits"]:
        full = os.path.join(WT, path)
        src = open(full).read()
        n = src.count(old)
        assert n == count, f"{name}: {path}: expected {count} matches, found {n}"
        open(full, "w").write(src.replace(old, new))
    stat = git("diff", "--stat")
    log = os.path.join(LOGS, name + ".log")
    t0 = time.time()
    with open(log, "w") as fh:
        fh.write(f"# mutant {name}: {m['what']}\n# diff:\n{git('diff')}\n")
        fh.flush()
        rc = subprocess.run(FLAGS + m["tests"], cwd=WT, env=ENV, stdout=fh, stderr=subprocess.STDOUT).returncode
    for path, _, _, _ in m["edits"]:
        git("checkout", "--", path)
    after = git("diff", "--stat")
    out = open(log).read()
    fails = [l for l in out.splitlines() if ("Fail" in l or "Error" in l) and "|" in l]
    verdict = "SURVIVED" if rc == 0 else "RED"
    line = f"{name}: {verdict} rc={rc} {time.time()-t0:.0f}s diff-after-revert={'empty' if after == '' else 'DIRTY'}\n"
    with open(os.path.join(LOGS, "summary.txt"), "a") as fh:
        fh.write(line)
    print(line, end="", flush=True)
    assert after == "", "worktree dirty after " + name

names = sys.argv[1:]
if names == ["all"]:
    names = list(MUTANTS)
for n in names:
    run(n)
