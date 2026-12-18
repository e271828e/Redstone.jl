# tabulate.py <matrix.txt>: one table per configuration, one row per tree, each cell
# min/median/max over the repeats. After the report's harness/tabulate.py.
import collections, statistics as st, sys
rows = collections.defaultdict(list)
for l in open(sys.argv[1]):
    if not l.startswith('RESULT'): continue
    d = dict(kv.split('=', 1) for kv in l.split()[1:])
    rows[(d['log'], d['device'], d['busy'], d['label'])].append(d)
f = lambda v: float(v) if v not in ('-', 'NaN') else float('nan')
cfgs = []
for k in rows:
    if k[:3] not in cfgs: cfgs.append(k[:3])
cols = [('B_per_frame', 'B a frame', 0), ('gcs', 'collections', 0), ('full', 'full', 0),
        ('pause_max_ms', 'longest pause, ms', 2), ('heap_mb', 'live heap, MB', 0),
        ('late_p999_us', 'lateness p99.9, µs', 0), ('late_max_us', 'worst lateness, µs', 0),
        ('late_over_tol', 'frames over 200 µs', 0), ('overruns', 'overruns', 0), ('reanchors', 're-anchors', 0)]
for c in cfgs:
    print(f"\nlog={c[0]} device={c[1]} busy={c[2]}\n")
    print("| tree | n | " + " | ".join(h for _, h, _ in cols) + " |")
    print("|---|---|" + "---|" * len(cols))
    for lab in ('base', 'wt'):
        rs = rows.get(c + (lab,), [])
        if not rs: continue
        def tri(key, nd):
            v = sorted(f(r[key]) if key in r else (0.0 if key == 'pause_max_ms' else float('nan')) for r in rs)
            return "/".join(("{:.%df}" % nd).format(x) for x in (v[0], st.median(v), v[-1]))
        print(f"| {lab} | {len(rs)} | " + " | ".join(tri(k, nd) for k, _, nd in cols) + " |")
