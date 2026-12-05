# mut.py FILE OLD NEW: replace exactly one occurrence in the fix worktree.
import sys
W = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_fix/"
def sub(path, old, new):
    s = open(W + path).read()
    n = s.count(old)
    if n != 1:
        sys.exit(f"{path}: {n} occurrences of {old!r}")
    open(W + path, "w").write(s.replace(old, new))
