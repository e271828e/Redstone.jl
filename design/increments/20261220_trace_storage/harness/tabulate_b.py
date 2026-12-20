# tabulate_b.py <out>: one row per run and a min/median/max line per label, then
# the page-end lines of the trace-on rows.
import collections, statistics as st, sys
rows = collections.defaultdict(list); pages = []
for l in open(sys.argv[1]):
    if l.startswith('RESULT'):
        d = dict(kv.split('=', 1) for kv in l.split()[1:]); rows[d['label']].append(d)
    elif l.startswith('PAGES') or l.startswith('FAULTS'):
        pages.append(l.rstrip())
cols = ['gcs', 'full', 'gc_total_ms', 'pause_cb_max_us', 'heap_mb', 'B_per_frame', 'late_p999_us',
        'late_max_us', 'late_over_tol', 'overruns', 'stages', 'frames']
print('| label | rep | ' + ' | '.join(cols) + ' |'); print('|---|---|' + '---|' * len(cols))
for lab in ('wt_on', 'wt_off', 'base'):
    for i, r in enumerate(rows.get(lab, []), 1):
        print(f'| {lab} | {i} | ' + ' | '.join(r.get(c, '-') for c in cols) + ' |')
print()
f = lambda v: float(v) if v not in ('-', 'NaN', 'nan') else float('nan')
for lab in ('wt_on', 'wt_off', 'base'):
    rs = rows.get(lab, [])
    if not rs: continue
    tri = lambda c: '/'.join('%g' % x for x in (lambda v: (v[0], st.median(v), v[-1]))(sorted(f(r.get(c, 'nan')) for r in rs)))
    print(f'{lab} min/median/max: ' + '; '.join(f'{c} {tri(c)}' for c in ('gcs', 'gc_total_ms', 'pause_cb_max_us', 'heap_mb', 'late_max_us', 'late_over_tol')))
print()
for l in pages: print(l)
