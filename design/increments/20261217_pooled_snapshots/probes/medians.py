#!/usr/bin/env python3
# Medians [min, max] per tree of a first-use output: probes/medians.py <file>
import sys, statistics as st
rows = {}
for l in open(sys.argv[1]):
    p = l.split()
    try:
        vals = [float(x) for x in p[1:] if "=" not in x]
    except ValueError:
        continue
    if len(vals) >= 2:
        rows.setdefault(p[0], []).append(vals)
for k, v in rows.items():
    print(k, len(v), ["%.3f [%.3f, %.3f]" % (st.median(c), min(c), max(c)) for c in zip(*v)])
