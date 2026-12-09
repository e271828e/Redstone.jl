# Which covered fixtures get a non-Float64 activation from the sweep alone.
import glob, collections, sys
covered = [l.strip() for l in open("B_census/covered.txt") if l.strip()]
seen = collections.defaultdict(lambda: collections.defaultdict(set))  # name -> status -> tags
for f in glob.glob("B_census/act_*.tsv"):
    for line in open(f):
        tag, scalar, status, root, leaves, levels = (line.rstrip("\n").split("\t") + [""] * 6)[:6]
        names = set()
        for lf in leaves.split(","):
            if lf: names.add(lf.rsplit(":", 1)[0])
        for lv in levels.split(","):
            if lv: names.add(lv)
        names.add(root)
        for n in names:
            if n.startswith("RedstoneTests."):
                seen[n.split(".", 1)[1]][status].add(tag + "@" + scalar)
only, elsewhere_ok, elsewhere_refused_only = [], [], []
for n in covered:
    ok_tags = {t for t in seen[n]["ok"] if not t.startswith("build:sweep@")}
    ref_tags = {t for t in seen[n]["refused"] if not t.startswith("build:sweep@")}
    if ok_tags: elsewhere_ok.append((n, sorted(ok_tags)))
    elif ref_tags: elsewhere_refused_only.append((n, sorted(ref_tags)))
    else: only.append(n)
print("covered", len(covered), "sweep-only", len(only), "elsewhere ok", len(elsewhere_ok), "elsewhere refused only", len(elsewhere_refused_only))
open("B_sweep_only.txt", "w").write("\n".join(only) + "\n")
with open("B_elsewhere.txt", "w") as io:
    for n, t in elsewhere_ok: io.write(n + "\t" + " ".join(t) + "\n")
    for n, t in elsewhere_refused_only: io.write(n + "\tREFUSED-ONLY " + " ".join(t) + "\n")
