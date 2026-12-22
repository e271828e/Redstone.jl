# per_run.py <results-root> <out.csv>: one line a run, from the RESULT lines and the per-frame dumps of the
# four passes r1 to r4. Cores 0 to 5 are the slow ones: the same compute takes about 1.44 times as long there.
# An episode is a late frame whose predecessor was not late. `off100` counts the periods, from one frame's
# start to the next, in which the loop's thread was off its core more than 100 us.
import collections, csv, statistics as st, sys
root, out = sys.argv[1:3]
passes = {'r1': ['tip', 'hot', 'sched', 'wake'], 'r2': ['spawn', 'sched80'], 'r3': ['place'], 'r4': ['calm']}
cols = ['pass', 'block', 'label', 'rep', 'device', 'busy', 'load', 'wake', 'spawn', 'frames', 'late200', 'episodes', 'late100',
        'late_max_us', 'slow_core_pct', 'moves_to_slow', 'compute_p50_us', 'off100', 'off_max_us', 'overruns', 'reanchors',
        'B_per_frame', 'gcs', 'full', 'gc_total_ms', 'pause_cb_p50_us', 'pause_cb_max_us', 'loop_tid', 'seen', 'prio']
with open(out, 'w', newline='') as f:
    w = csv.writer(f); w.writerow(cols)
    for p, blocks in passes.items():
        for b in blocks:
            seen = collections.Counter()
            for l in open(f'{root}/{p}/{b}.txt'):
                if not l.startswith('RESULT'): continue
                d = dict(kv.split('=', 1) for kv in l.split()[1:] if '=' in kv); lab = d['label']; seen[lab] += 1
                R = [(float(r['late_us']), float(r['compute_us']), float(r['off_us']), int(r['core']))
                     for r in csv.DictReader(open(f'{root}/{p}/frames/{b}-{lab}-{seen[lab]}.csv'))]
                d |= {'pass': p, 'block': b, 'rep': seen[lab], 'frames': len(R),
                      'late200': sum(x[0] > 200 for x in R), 'late100': sum(x[0] > 100 for x in R),
                      'episodes': (R[0][0] > 200) + sum(y[0] > 200 >= x[0] for x, y in zip(R, R[1:])),
                      'late_max_us': max(x[0] for x in R), 'slow_core_pct': round(100 * sum(x[3] < 6 for x in R) / len(R), 2),
                      'moves_to_slow': sum(y[3] < 6 <= x[3] for x, y in zip(R, R[1:])),
                      'compute_p50_us': st.median(x[1] for x in R if x[1] == x[1]),
                      'off100': sum(x[2] > 100 for x in R), 'off_max_us': max(x[2] for x in R)}
                w.writerow([d.get(c, '') for c in cols])
