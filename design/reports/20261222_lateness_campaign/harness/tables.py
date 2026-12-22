# tables.py <per_run.csv>: a table a block. Counts are summed over the repeats, other cells are min/median/max.
import collections, csv, statistics as st, sys
rows = collections.OrderedDict()
for r in csv.DictReader(open(sys.argv[1])): rows.setdefault((r['pass'], r['block']), collections.OrderedDict()).setdefault(r['label'], []).append(r)
def tri(rs, k, nd=0):
    v = sorted(float(r[k]) for r in rs if r[k] not in ('', 'NaN')); return "/".join(f"{x:.{nd}f}" for x in (v[0], st.median(v), v[-1])) if v else "none"
for (p, b), labs in rows.items():
    print(f"\n## {p}, {b}\n\n| row | runs | frames | late | late, each run | episodes | worst late, µs | overruns | on slow cores, % | off core > 100 µs | collections | median pause, µs | longest pause, µs | pause in all, ms | B a frame |\n|" + "---|" * 15)
    for lab, rs in labs.items():
        s = lambda k: sum(int(r[k]) for r in rs)
        print(f"| {lab} | {len(rs)} | {s('frames')} | {s('late200')} | {' '.join(r['late200'] for r in rs)} | {s('episodes')} | {tri(rs,'late_max_us')} | {s('overruns')} | {tri(rs,'slow_core_pct',1)} | {s('off100')} | {s('gcs')} | {tri(rs,'pause_cb_p50_us')} | {tri(rs,'pause_cb_max_us')} | {tri(rs,'gc_total_ms',1)} | {tri(rs,'B_per_frame')} |")
