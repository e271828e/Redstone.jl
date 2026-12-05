# mut.py: replace exactly one occurrence of `old` by `new` in a worktree file.
import sys
W = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/leaf_locations_review/"
def sub(path, old, new):
    s = open(W + path).read()
    n = s.count(old)
    if n != 1:
        sys.exit(f"{path}: {n} occurrences of {old!r}")
    open(W + path, "w").write(s.replace(old, new))
