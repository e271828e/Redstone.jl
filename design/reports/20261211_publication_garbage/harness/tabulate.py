# tabulate.py <final_matrix.txt> : one table per configuration, one row per variant.
# Counts and lateness are given as min/median/max over the repeats.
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
names = {'base': 'baseline', 'A_gate': 'A, gate', 'B_log': 'B', 'C_pool': 'C', 'BC': 'B + C', 'BCA_gate': 'B + C + A, gate'}
for c in cfgs:
    print(f"\n**`log={c[0]} device={c[1]} busy={c[2]}`**\n")
    print("| variant | B per frame | collections | full | longest pause, ms | lateness p99.9, µs | worst lateness, µs | frames over 200 µs | overruns | re-anchors | heap, MB |")
    print("|---|---|---|---|---|---|---|---|---|---|---|")
    for lab in names:
        rs = rows.get(c + (lab,), [])
        if not rs: continue
        tri = lambda key: "/".join("{:.0f}".format(x) for x in sorted(f(r.get(key, '-')) for r in rs))
        med = lambda key: "{:.0f}".format(st.median([f(r.get(key, '-')) for r in rs]))
        pm = [f(r['pause_max_ms']) for r in rs if 'pause_max_ms' in r]
        print(f"| {names[lab]} | {med('B_per_frame')} | {tri('gcs')} | {tri('full')} | {('%.2f' % max(pm)) if pm else 'none'} | {tri('late_p999_us')} | {tri('late_max_us')} | {tri('late_over_tol')} | {tri('overruns')} | {tri('reanchors')} | {med('heap_mb')} |")
