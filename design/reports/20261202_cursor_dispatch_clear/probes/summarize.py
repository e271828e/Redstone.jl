# summarize.py <log>... : per variant, the spread of its compiled instances' median times.
import sys, statistics as st
rows = {}
for path in sys.argv[1:]:
    for line in open(path):
        if line.startswith("CASE"):
            f = line.split()
            rows.setdefault(f[1], []).append(float(f[5]))
base = st.mean(rows["v0"]) if "v0" in rows else None
print(f"{'variant':8} {'n':>3} {'mean':>7} {'sd':>5} {'min':>7} {'max':>7} {'sem':>5} {'vs v0':>7}")
for name, xs in sorted(rows.items()):
    sd = st.stdev(xs) if len(xs) > 1 else 0.0
    rel = f"{st.mean(xs)/base:7.4f}" if base else ""
    print(f"{name:8} {len(xs):3d} {st.mean(xs):7.1f} {sd:5.1f} {min(xs):7.1f} {max(xs):7.1f} {sd/len(xs)**0.5:5.1f} {rel}")
