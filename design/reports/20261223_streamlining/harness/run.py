#!/usr/bin/env python3
"""run.py <tree> <out_file> [repeats=3] [scenario ...]

Measures a tree (a checkout or an export with its Manifest.toml) and prints one
line per measurement: scenario, mode, metric, the minimum of the repeats, the
spread (max/min - 1), and the load averages the runs started under. The
repeats' raw values go to <out_file>.raw. One fresh process per scenario, mode
and repeat, one at a time, scenarios interleaved so a busy minute hits all.
"""
import os, subprocess, sys, re, collections, pathlib
here = pathlib.Path(__file__).resolve().parent
tree, out = pathlib.Path(sys.argv[1]).resolve(), pathlib.Path(sys.argv[2])
repeats = int(sys.argv[3]) if len(sys.argv) > 3 else 3
only = sys.argv[4:]
JOBS = [('package', 'cold'), ('small', 'cold'), ('small', 'iter'), ('aircraft', 'cold'), ('aircraft', 'iter'),
        ('service', 'cold'), ('repeated', 'cold'), ('repeated', 'iter'), ('distinct', 'cold'), ('distinct', 'iter')]
jobs = [j for j in JOBS if not only or j[0] in only]
home = os.path.expanduser('~')
env = {k: v for k, v in os.environ.items() if not k.startswith('JULIA_')}
env.update(JULIA_DEPOT_PATH=f'{here}/depot:{home}/.julia:', JULIA_LOAD_PATH='@:@stdlib',
           JULIA_MAX_NUM_PRECOMPILE_FILES='200', JULIA_NUM_THREADS='1', JULIA_PKG_OFFLINE='true')
if 'BENCH_FIRST' in os.environ: env['BENCH_FIRST'] = '1'
julia = ['julia', '--startup-file=no', f'--project={tree}/examples']
subprocess.run(julia + ['-e', 'using Redstone, RedstoneExamples'], env=env, check=True)   # fill the caches
values, loads = collections.OrderedDict(), collections.defaultdict(list)
raw = open(str(out) + '.raw', 'w')
for rep in range(repeats):
    for scenario, mode in jobs:
        load = os.getloadavg()[0]
        script = ['precompile.jl'] if scenario == 'package' else ['measure.jl', scenario, mode]
        done = subprocess.run(['caffeinate', '-i'] + julia + script, env=env, cwd=here, capture_output=True, text=True)
        if done.returncode:
            print(f'FAILED {scenario} {mode}: {done.stderr[:1500]}', file=sys.stderr); continue
        for line in done.stdout.splitlines():
            if line.startswith('DATA '):
                _, s, m, metric, value = line.split()
                values.setdefault((s, m, metric), []).append(value); loads[s, m, metric].append(load)
                raw.write(f'{s} {m} {metric} {value} rep={rep} load={load:.1f}\n')
        raw.flush()
with open(out, 'w') as f:
    for (s, m, metric), vs in values.items():
        if metric.startswith('hash'):
            best, spread = (vs[0], 'same') if len(set(vs)) == 1 else ('/'.join(vs), 'DIFFERS')
        else:
            xs = [float(v) for v in vs]; best = f'{min(xs):.5g}'
            spread = f'+{100 * (max(xs) / min(xs) - 1):.0f}%' if min(xs) > 0 else '-'
        ls = loads[s, m, metric]
        line = f'{s:9} {m:5} {metric:24} {best:>17} {spread:>7}  load {min(ls):.1f}-{max(ls):.1f}'
        print(line); f.write(line + '\n')
