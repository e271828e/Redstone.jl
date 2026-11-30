#!/usr/bin/env python3
"""List the span ends where apply_proposals.py lost words.

usage: check_anchors.py
apply_proposals.py replaces whole lines, while a proposal's two quoted anchors
can start or end inside a line. This runs the merge's own parsing against the
spec at 1d355064, which the proposals' line numbers refer to, and lists every
applied span whose new text lacks the words that sat outside its anchors. It
found the thirteen ends that section 9 of the notes records. It writes only a
temporary copy of that spec.
"""
import os, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
base = subprocess.run(['git', 'show', '1d355064:design/spec.md'], capture_output=True, text=True, cwd=HERE).stdout
tmp = tempfile.NamedTemporaryFile('w', suffix='.md', delete=False); tmp.write(base); tmp.close()
src = open(os.path.join(HERE, 'apply_proposals.py')).read()
head = src.split('spans = [s for s in spans if LO <= s[1] <= HI]')[0]
for a, b in (("HERE = os.path.dirname(os.path.abspath(__file__))", f"HERE = {HERE!r}"),
             ("SPEC = os.path.normpath(os.path.join(HERE, '..', '..', 'spec.md'))", f"SPEC = {tmp.name!r}"),
             ("            spans.append((prio, a, z, lines, bid, name))",
              "            ANCH[(a, z, bid, name)] = q\n            spans.append((prio, a, z, lines, bid, name))")):
    assert head.count(a) == 1, a
    head = head.replace(a, b)
g = {'ANCH': {}}
sys.argv = ['apply_proposals.py', 'unused']
exec(compile(head, 'apply_proposals.py', 'exec'), g)
os.unlink(tmp.name)
spans, spec, norm, ANCH = g['spans'], g['spec'], g['norm'], g['ANCH']
bare, lost = [], []
for prio, a, z, lines, bid, name in sorted(spans, key=lambda s: s[1]):
    q = ANCH[(a, z, bid, name)]
    if not q: bare.append(f'{bid}@{a}'); continue
    old, new = norm(' '.join(spec[a-1:z])), norm(' '.join(lines))
    q0, q1 = norm(q[0][0]), norm(q[0][1])
    pre, suf = old[:old.find(q0)].strip(), old[old.rfind(q1) + len(q1):].strip()
    if pre and not new.startswith(pre[:25]): lost.append(f'{a}-{z} {bid} ({name}) head lost: "{pre}"')
    if suf and not new.endswith(suf[-25:]): lost.append(f'{a}-{z} {bid} ({name}) tail lost: "{suf}"')
print(f'{len(spans)} spans; {len(bare)} replace whole lines by design: {" ".join(bare)}')
print(f'{len(lost)} span ends whose words outside the anchor are not in the new text:')
print('\n'.join(lost))
