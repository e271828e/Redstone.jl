import re, math, statistics as st
def parse(f, want):
    out = {}; scen = meth = None
    for line in open(f):
        line = line.rstrip()
        if line.startswith("=="): scen = line[3:].split("  (")[0]; continue
        m = re.match(r"\s+(BS3|DP5) at", line)
        if m: meth = m.group(1); continue
        m = re.match(r"\s+(\w+)\s+(\d+/.*)$", line)
        if m: var = m.group(1); continue
        m = re.match(r"\s+(raw|equal-error) %:\s+(.*)$", line)
        if m and var == want:
            out.setdefault((scen, meth), {})[m.group(1)] = [float(x) for x in m.group(2).split()]
    return out
d = {}
for f in ("out_vdp.txt", "out_multi.txt", "out_kepler.txt", "out_cuts.txt"): d.update(parse(f, "asif_clamped"))
for f in ("out_stress.txt", "out_slivers.txt"): pass
d.update(parse("out_stress.txt", "raw_reach10"))
s = parse("out_reach.txt", "raw_reach10")
for k in s:
    if "1e-7" in k[0] or "pairs" in k[0]: d[k] = s[k]
def group(name):
    if "1e-7" in name or "pairs" in name: return "slivers"
    if "Stiff" in name: return "stability-bound"
    if "h_max" in name or "no land_at" in name: return "no tick, no cut"
    if "land_at" in name: return "land_at cuts"
    return "ticks"
gm = lambda xs: math.exp(sum(math.log(x) for x in xs) / len(xs))
agg = {}
for (scen, meth), v in d.items():
    g = agg.setdefault((group(scen), meth), {"raw": [], "equal-error": []})
    for k in g: g[k] += [x for x in v[k] if not math.isnan(x)]
for (g, meth), v in sorted(agg.items()):
    r, e = v["raw"], v["equal-error"]
    print(f"{g:18s} {meth}  n={len(r):2d}  raw: geo-mean {gm(r):5.1f}  range {min(r):.0f}-{max(r):.0f}   equal-error: geo-mean {gm(e):5.1f}  median {st.median(e):5.1f}  range {min(e):.0f}-{max(e):.0f}")
