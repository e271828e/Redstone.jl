# C1 sweep: at every U site (innermost test frame), add `Δt_base = <frame expr>`
# right after the call's `Δt_frame = <expr>`. Reports sites it cannot place.
import sys, re, collections
root, summary = sys.argv[1], sys.argv[2]
only = set(sys.argv[3:])
sites = collections.defaultdict(list)
mixed = set()
cases = collections.defaultdict(set)
unsound = set()
for line in open(summary, encoding='utf-8'):
    case, loc = line.split()[0], line.split()[1]
    f, n = loc.rsplit(':', 1)
    cases[(f, int(n))].add(case)
    if case == 'U' and 'nothing' in line.split()[2]: unsound.add((f, int(n)))
for (f, n), cs in cases.items():
    if 'U' in cs:
        if only and f not in only: continue
        if (f, n) in unsound:
            mixed.add((f, n, 'UNSOUND-FRAME')); continue
        sites[f].append(n)
        if len(cs) > 1: mixed.add((f, n, ''.join(sorted(cs))))
def expr_end(text, i):
    depth = 0
    while i < len(text):
        c = text[i]
        if c in '([{': depth += 1
        elif c in ')]}':
            if depth == 0: return i
            depth -= 1
        elif c in ',;' and depth == 0: return i
        elif c == '\n' and depth == 0: return i
        i += 1
    return i
report = []
for f, lines in sites.items():
    path = f"{root}/{f}"
    src = open(path, encoding='utf-8').read().split('\n')
    done = 0
    for n in sorted(set(lines), reverse=True):
        placed = False
        for k in range(n - 1, min(n + 4, len(src))):
            row = src[k]
            if 'Δt_base' in row:
                placed = True; report.append(f"has-base {f}:{k+1}"); break
            m = re.search(r'Δt_frame\s*=\s*', row)
            if m:
                e = expr_end(row, m.end())
                expr = row[m.end():e].strip()
                src[k] = row[:e] + f", Δt_base = {expr}" + row[e:]
                placed = True; done += 1; break
            m = re.search(r'([;,(]\s*)Δt_frame(\s*[,)])', row)
            if m:
                src[k] = row[:m.end(1)] + "Δt_frame, Δt_base = Δt_frame" + row[m.start(2):]
                placed = True; done += 1; break
        if not placed: report.append(f"UNPLACED {f}:{n}")
    open(path, 'w', encoding='utf-8').write('\n'.join(src))
    report.append(f"edited {f}: {done}")
for m in sorted(mixed): report.append(f"MIXED {m}")
print('\n'.join(report))
