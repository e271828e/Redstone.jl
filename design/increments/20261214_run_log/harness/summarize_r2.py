# Summarize measure_r2.sh's output: per label and configuration, each repeat's
# figures joined by '/', with the load average before and after each run.
import sys, collections, statistics
rows = collections.OrderedDict(); cfg = None; load = None
keys = ['gcs', 'full', 'heap_mb', 'B_per_frame', 'pause_max_ms', 'late_p999_us', 'late_max_us', 'late_over_tol', 'renders', 'reports']
for l in open(sys.argv[1]):
    w = l.split()
    if l.startswith('LOAD '):
        load = w[2]; cfg = ' '.join(w[6:-1]); continue
    if l.startswith('LOADAFTER'):
        rows[cfg][-1][1] += '>' + w[2]; continue
    if l.startswith('FAILED'):
        print('FAILED', l.strip()); continue
    if not l.startswith('RESULT'): continue
    kv = dict(x.split('=', 1) for x in w[1:] if '=' in x)
    rows.setdefault(cfg, []).append([kv, load])
for k, v in rows.items():
    print(k)
    print('   ', ' '.join(f"{key}={'/'.join(r[0].get(key, '-') for r in v)}" for key in keys if any(key in r[0] for r in v)),
          '| load1=' + ' '.join(r[1] for r in v))
    print('    median gcs', statistics.median(int(r[0]['gcs']) for r in v), 'heap', statistics.median(int(r[0]['heap_mb']) for r in v))
