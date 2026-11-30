#!/usr/bin/env python3
"""Compare design/spec.md with itself at a base commit, subsection by subsection.

usage: verify_subsections.py BASE
Prints one manifest row per changed subsection: its line range in the working
spec and the changed line ranges inside it. Then prints every D-citation,
glossary link, section citation and bold span a changed subsection lost or
gained. A lost D-citation or glossary link is a finding until explained.
It writes nothing. The sweep's base was 08d983a2.
"""
import collections, os, re, subprocess, sys
BASE = sys.argv[1]
ROOT = subprocess.run(['git', 'rev-parse', '--show-toplevel'], capture_output=True, text=True,
                      cwd=os.path.dirname(os.path.abspath(__file__))).stdout.strip()
git = lambda *a: subprocess.run(['git', *a], capture_output=True, text=True, cwd=ROOT).stdout
old = git('show', f'{BASE}:design/spec.md').split('\n')
new = open(os.path.join(ROOT, 'design', 'spec.md')).read().split('\n')
HEAD = re.compile(r'^(#{2,3}) ((?:\d+\.\d+|\d+\.|Appendix [A-D]\.|[A-D]\.\d+)\S*) ')

def sections(lines):
    end = next(i for i, l in enumerate(lines) if l.startswith('<!-- citation link definitions'))
    secs = collections.OrderedDict(); cur = 'front'; secs[cur] = [1, []]
    fence = False
    for i, l in enumerate(lines[:end]):
        if l.startswith('```'): fence = not fence
        m = None if fence else HEAD.match(l)
        if m:
            cur = m.group(2).rstrip('.'); secs[cur] = [i + 1, []]
        secs[cur][1].append(l)
    return secs

so, sn = sections(old), sections(new)
assert list(so) == list(sn), 'the two outlines differ: a heading was added, removed or renumbered'
hunks = []
for m in re.finditer(r'(?m)^@@ -\d+(?:,\d+)? \+(\d+)(?:,(\d+))? @@', git('diff', '-U0', BASE, '--', 'design/spec.md')):
    a, n = int(m.group(1)), int(m.group(2) or 1)
    hunks.append((a, a + max(n, 1) - 1, n == 0))
PATS = {'D': r'\[D-\d+\]\[d-\d+\]', 'gloss': r'\]\(#(g-[a-z0-9_-]+)\)', 'sec': r'\]\[(s[0-9A-Z-]+)\]'}
flat = lambda t: re.sub(r'\s+', ' ', t)
rows, rep = [], []
for k in so:
    to, tn = '\n'.join(so[k][1]), '\n'.join(sn[k][1])
    if to == tn: continue
    a = sn[k][0]; z = a + len(sn[k][1]) - 1
    hs = ', '.join(f'del@{x}' if dl else (f'{x}-{y}' if y > x else str(x)) for x, y, dl in hunks if a <= x <= z)
    rows.append(f'§{k} | lines {a}-{z} | changed: {hs}')
    for name, pat in PATS.items():
        bo, bn = collections.Counter(re.findall(pat, to)), collections.Counter(re.findall(pat, tn))
        if bo != bn: rep.append(f'§{k} {name}: lost {dict(bo - bn)} gained {dict(bn - bo)}')
    bo = collections.Counter(re.findall(r'\*\*(.+?)\*\*', flat(to)))
    bn = collections.Counter(re.findall(r'\*\*(.+?)\*\*', flat(tn)))
    rep += [f'§{k} bold lost: {b}' for b in bo - bn] + [f'§{k} bold gained: {b}' for b in bn - bo]
print(f'{len(rows)} changed subsections of {len(so)}; "del@N" marks a pure deletion just before line N')
print('\n'.join(rows))
print('\nlost and gained, by subsection:')
print('\n'.join(rep) if rep else 'none')
