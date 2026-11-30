#!/usr/bin/env python3
"""Merge the proposal files of this folder and apply them to a copy of the spec.

usage: apply_proposals.py OUTDIR [LO-HI]
With LO-HI, only the spans that start in that line range are applied. Since a
span shifts the lines below it, a chapter-by-chapter application runs from the
last range to the first, each run against the spec as it then stands.
Writes OUTDIR/spec_proposed.md and OUTDIR/spec_proposed.diff, and prints what
was applied, superseded or skipped. It never writes to the repository.
Files are read in rising priority. A later file's block supersedes an earlier
block with the same id, and a later span supersedes any earlier span it overlaps.
"""
import re, subprocess, sys, os
HERE = os.path.dirname(os.path.abspath(__file__))
SPEC = os.path.normpath(os.path.join(HERE, '..', '..', 'spec.md'))
ORDER = ['A', 'B', 'D', 'E', 'F1', 'F2', 'S12_5', 'APP', 'logdebts_fixes', 'notation', 'coordinator']
out_dir = sys.argv[1]
LO, HI = (map(int, sys.argv[2].split('-')) if len(sys.argv) > 2 else (1, 10**9))
spec = open(SPEC).read().split('\n')
norm = lambda s: re.sub(r'\s+', ' ', s.replace('\\"', '"')).strip()
END = r'(?=^lost:|^note:|^old: |^## |^# PART|^# RULINGS|^# UNCLEAR|^== |^citations:|^fallback|^---|^\([a-e]\) |^Dropped by|\Z)'
spans = []   # (prio, a, z, new_lines, block_id, file)
log = []
for prio, name in enumerate(ORDER):
    path = os.path.join(HERE, f'proposals_{name}.txt')
    if not os.path.exists(path):
        log.append(f'missing file: proposals_{name}.txt'); continue
    text = open(path).read()
    for block in re.split(r'(?m)^(?=## )', text):
        head = block.split('\n', 1)[0]
        m = re.match(r'## (\S+(?: D-\d+)?)', head)
        if not m: continue
        bid = m.group(1)
        if bid.startswith(('log', 'companion', 'notes')) or '| keep' in head or '| stands' in head: continue
        if bid.startswith(('new-', 'N-', 'E-', 'fix-')): bid = f'{name}:{bid}'
        if re.search(r'(?m)^## (P\d{3}) ', block) and name in ('notation',):
            spans = [s for s in spans if s[4] != bid]          # a revised block supersedes by id
        parts = re.split(r'(?m)^old: ', block)[1:]
        hm = re.match(r'## §12\.5 \| lines (\d+)-(\d+)', head)
        if hm and not parts:
            parts = [f'{hm.group(1)}-{hm.group(2)}\n' + block.split('\n', 1)[1]]
        for p in parts:
            pm = re.match(r'(\d+)(?:-(\d+))?\s*(.*)', p)
            if not pm: continue
            a = int(pm.group(1)); z = int(pm.group(2) or a)
            nm = re.search(r'(?ms)^new:\n(.*?)' + END, p)
            new = (nm.group(1) if nm else '').rstrip('\n')
            if not new.strip() or new.strip().startswith('(deleted'):
                log.append(f'skip {bid} {a}-{z}: no replacement text'); continue
            q = re.findall(r'"((?:[^"\\]|\\.)*)"\s*…\s*"((?:[^"\\]|\\.)*)"', pm.group(3).split('\n')[0])
            old = norm(' '.join(spec[a-1:z]))
            if q and not (norm(q[0][0]) in old and norm(q[0][1]) in old):
                log.append(f'skip {bid} {a}-{z}: anchor not found in those lines'); continue
            lines = [] if new.strip() == '<delete>' else new.split('\n')
            for s in [s for s in spans if not (s[2] < a or s[1] > z)]:
                log.append(f'{bid} {a}-{z} ({name}) supersedes {s[4]} {s[1]}-{s[2]} ({s[5]})')
                spans.remove(s)
            spans.append((prio, a, z, lines, bid, name))
spans = [s for s in spans if LO <= s[1] <= HI]
out = spec[:]
for prio, a, z, lines, bid, name in sorted(spans, key=lambda s: -s[1]):
    out[a-1:z] = lines
os.makedirs(out_dir, exist_ok=True)
dst = os.path.join(out_dir, 'spec_proposed.md')
open(dst, 'w').write('\n'.join(out))
diff = subprocess.run(['git', 'diff', '--no-index', '--no-color', '-U2', SPEC, dst], capture_output=True, text=True).stdout
open(os.path.join(out_dir, 'spec_proposed.diff'), 'w').write(diff)
print('\n'.join(log))
print(f'applied {len(spans)} spans; diff: {diff.count(chr(10)+"@@ ")} hunks, '
      f'+{len(re.findall(r"(?m)^[+][^+]", diff))} -{len(re.findall(r"(?m)^-[^-]", diff))}')
BAD = (r'Flight\.jl|FlightCore|FlightPhysics|FlightApps|f_ode!|f_step!|f_init!|f_periodic!|user_callback!|Subsampled|'
       r'SavingCallback|SimControl|io_lock|assign!|assign_input!|SimulationTermination|InputMappingError|compact_backtrace|'
       r'LostBalance|robot2d|LinearizedSS|[XUY]StateSpace|AbstractTrimState|TrimState|SystemsInitializer|θ_constraint|'
       r'StrutGeometry|c172\w*|C172\w*|Cessna\w*|T16000M\w*|XPlane\w*|AirData|\bFRC\b|(?:piston|network|sim|control)\.jl')
end = next(i for i, l in enumerate(out) if l.startswith('<!-- citation link definitions'))
left = [(i + 1, m.group(0)) for i, l in enumerate(out[:end]) for m in [re.search(BAD, l)] if m]
print('predecessor names left before the link definitions:', left)
SUB = r'\b(?:q_eb|q_nb|ω_eb_b|v_eb_b|r_eb_e|θ_nb|f_c_c|ω_ic_c|a_ib_b|α_ib_b|t_bc)\b'
sec = ''; where = {}
for i, l in enumerate(out[:end]):
    h = re.match(r'#{2,3} (\d+\.\d+|\d+\.|Appendix [A-D]|[A-D]\.\d+)', l)
    if h: sec = h.group(1)
    if re.search(SUB, l): where.setdefault(sec, []).append(i + 1)
print('subscripted notation left, by subsection:', {k: len(v) for k, v in where.items()})
