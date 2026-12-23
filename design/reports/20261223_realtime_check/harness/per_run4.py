# per_run4.py <out-dir> [out.csv]: one line a run and a table a block, from the RESULT lines and the per-frame dumps.
# A frame is late past 200 us. An episode is a late frame whose predecessor was not late. Cores 0 to 5 are the slow ones.
# `first` is the lateness the pacer counted at its worst, which holds a first frame's, that the dump's own anchor can hide.
import collections, csv, glob, os, statistics as st, sys
root = sys.argv[1]; rows = []
for f in sorted(glob.glob(f'{root}/?.txt')):
    block = os.path.basename(f)[0]; seen = collections.Counter()
    for l in open(f):
        if not l.startswith('RESULT'): continue
        d = dict(kv.split('=', 1) for kv in l.split()[1:] if '=' in kv); lab = d['label']; seen[lab] += 1
        R = [(float(r['late_us']), float(r['off_us']), int(r['core'])) for r in csv.DictReader(open(f'{root}/frames/{block}-{lab}-{seen[lab]}.csv'))]
        d |= {'block': block, 'rep': seen[lab], 'late200': sum(x[0] > 200 for x in R), 'late1000': sum(x[0] > 1000 for x in R),
              'episodes': (R[0][0] > 200) + sum(y[0] > 200 >= x[0] for x, y in zip(R, R[1:])),
              'slow_core_pct': round(100 * sum(x[2] < 6 for x in R) / len(R), 1), 'off100': sum(x[1] > 100 for x in R)}
        rows.append(d)
cols = ['block', 'label', 'rep', 'frames', 'late200', 'episodes', 'late1000', 'late_max_us', 'late_p999_us', 'peak_debt_us', 'overruns', 'reanchors', 'compiled_ms',
        'B_per_frame', 'gcs', 'full', 'gc_total_ms', 'pause_cb_p50_us', 'pause_cb_max_us', 'heap_mb', 'compute_p50_us', 'slow_core_pct', 'off100', 'trips', 'stages', 'sig_reads', 'seen', 'hits', 'prio']
if len(sys.argv) > 2:
    w = csv.writer(open(sys.argv[2], 'w', newline='')); w.writerow(cols); [w.writerow([d.get(c, '') for c in cols]) for d in rows]
tri = lambda rs, k, n=0: (lambda v: '/'.join(f'{x:.{n}f}' for x in (v[0], st.median(v), v[-1])) if v else '-')(sorted(float(r[k]) for r in rs if r.get(k, 'NaN') != 'NaN'))
by = collections.OrderedDict()
for d in rows: by.setdefault(d['block'], collections.OrderedDict()).setdefault(d['label'], []).append(d)
for b, labs in by.items():
    print(f'\n## block {b}\n\n| row | runs | frames | late | late, each run | episodes | worst late, µs | overruns | peak debt, µs | compiled, ms | B a frame | collections | longest pause, µs | slow cores, % |\n|' + '---|' * 14)
    for lab, rs in labs.items():
        s = lambda k: sum(int(r[k]) for r in rs)
        print(f"| {lab} | {len(rs)} | {s('frames')} | {s('late200')} | {' '.join(str(r['late200']) for r in rs)} | {s('episodes')} | {tri(rs, 'late_max_us')} | {s('overruns')} | {tri(rs, 'peak_debt_us')} | {tri(rs, 'compiled_ms', 1)} | {tri(rs, 'B_per_frame')} | {s('gcs')} | {tri(rs, 'pause_cb_max_us')} | {tri(rs, 'slow_core_pct')} |")
