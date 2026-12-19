# tabulate2.py <matrix.txt>: one table per configuration, one row per tree. A cell is
# min/median/max over the repeats, and a count marked "sum" is summed over them.
import collections, statistics as st, sys
rows = collections.defaultdict(list)
for l in open(sys.argv[1]):
    if not l.startswith('RESULT'): continue
    d = dict(kv.split('=', 1) for kv in l.split()[1:])
    rows[(d['device'], d['busy'], d['frames'], d['label'])].append(d)
f = lambda v: float(v) if v not in ('-', 'NaN') else float('nan')
cfgs = []
for k in rows:
    if k[:3] not in cfgs: cfgs.append(k[:3])
cols = [('B_per_frame', 'B a frame', 0), ('gcs', 'collections', 0), ('pause_cb_max_us', 'longest pause, µs', 0),
        ('late_p999_us', 'lateness p99.9, µs', 0), ('late_max_us', 'worst lateness, µs', 0),
        ('late_over_tol', 'frames over 200 µs', 0), ('overruns', 'overruns', 0)]
sums = [('gc_cover', 'collections under way at a scheduled start'), ('late_cover', 'late, a pause over its start'),
        ('late_prev', 'late, a pause in the period before'), ('late_chain', 'late after a late frame'), ('late_other', 'late, other')]
for c in cfgs:
    print(f"\ndevice={c[0]} busy={c[1]} frames={c[2]}\n")
    print("| tree | n | " + " | ".join(h for _, h, _ in cols) + " | " + " | ".join(h + ", sum" for _, h in sums) + " | collections by tenth of the period, sum |")
    print("|---|---|" + "---|" * (len(cols) + len(sums) + 1))
    for lab in ('base', 'wt'):
        rs = rows.get(c + (lab,), [])
        if not rs: continue
        def tri(key, nd):
            v = sorted(x for x in (f(r.get(key, 'NaN')) for r in rs) if x == x)
            return "/".join(("{:.%df}" % nd).format(x) for x in (v[0], st.median(v), v[-1])) if v else "none"
        hist = [sum(int(r['gc_phase'].split(',')[b]) for r in rs) for b in range(10)]
        print(f"| {lab} | {len(rs)} | " + " | ".join(tri(k, nd) for k, _, nd in cols) + " | "
              + " | ".join(str(sum(int(r[k]) for r in rs)) for k, _ in sums) + " | " + " ".join(map(str, hist)) + " |")
