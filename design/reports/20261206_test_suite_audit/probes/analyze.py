# Reads the probe's two runs and prints the coverage filter's figures.
import csv, collections, sys

S = sys.argv[1]                               # the folder holding the probe's `timing/` and `cover/`

def unit_of(path):
    parts = path.split(' / ')
    if len(parts) >= 3:
        return ' / '.join(parts[1:3])          # file / top-level testset
    if len(parts) == 2:
        return parts[1] + ' / (file body)'
    return '(load)'

owners = {}
for line in open(S + '/cover/cov_owners.tsv'):
    i, path = line.rstrip('\n').split('\t', 1)
    owners[int(i)] = unit_of(path)
files = {}
for line in open(S + '/cover/cov_files.tsv'):
    i, path = line.rstrip('\n').split('\t', 1)
    files[int(i)] = path

instrumented = {}
for line in open(S + '/cover/cov_instrumented.tsv'):
    f, l, n = map(int, line.split('\t'))
    instrumented[(f, l)] = n

ran = collections.defaultdict(set)             # line -> units that ran it
for line in open(S + '/cover/cov_lines.tsv'):
    o, f, l = map(int, line.split('\t'))
    ran[(f, l)].add(owners[o])

wall = collections.defaultdict(float)
tests = collections.defaultdict(int)
for r in csv.DictReader(open(S + '/timing/timing.tsv'), delimiter='\t'):
    if r['depth'] == '2':
        u = unit_of(r['path'])
        wall[u] += float(r['wall_s'])
        tests[u] += int(r['tests'])

units = sorted(wall)                            # the top-level testsets
covered = [k for k in instrumented if k in ran]
print(f"instrumented lines {len(instrumented)}, run {len(covered)} ({100 * len(covered) / len(instrumented):.1f}%)")
load = sum(1 for k in covered if '(load)' in ran[k])
print(f"lines run at load, before any test: {load}")

lines_of = collections.defaultdict(set)
for k, us in ran.items():
    for u in us:
        lines_of[u].add(k)

unique = collections.Counter()
for k, us in ran.items():
    if len(us) == 1:
        unique[next(iter(us))] += 1

zero = [u for u in units if unique[u] == 0]
total_wall = sum(wall.values())
print(f"top-level testsets {len(units)}, wall {total_wall:.0f}s, assertions {sum(tests.values())}")
print(f"with no line of their own: {len(zero)} ({100 * len(zero) / len(units):.0f}%), wall {sum(wall[u] for u in zero):.0f}s, assertions {sum(tests[u] for u in zero)}")
for lo, hi in ((1, 5), (6, 20), (21, 10**9)):
    us = [u for u in units if lo <= unique[u] <= hi]
    print(f"with {lo}..{hi if hi < 10**9 else ''} own lines: {len(us)}, wall {sum(wall[u] for u in us):.0f}s")
print(f"lines run by exactly one testset: {sum(unique[u] for u in units)}; by exactly two: {sum(1 for us in ran.values() if len(us) == 2)}")

# greedy set cover over the lines the tests run
def greedy(score):
    need = {k for k in covered if '(load)' not in ran[k] and any(u in wall for u in ran[k])}
    chosen, remaining = [], set(units)
    while need:
        best = max(sorted(remaining), key=lambda u: score(len(lines_of[u] & need), wall[u]))
        gain = lines_of[best] & need
        if not gain:
            break
        chosen.append(best); remaining.discard(best); need -= gain
    return chosen
plain = greedy(lambda gain, w: gain)
cheap = greedy(lambda gain, w: gain / (w + 0.05))
print(f"greedy cover, most lines first: {len(plain)} testsets, wall {sum(wall[u] for u in plain):.0f}s")
print(f"greedy cover, most lines per second first: {len(cheap)} testsets, wall {sum(wall[u] for u in cheap):.0f}s")

print("\nper test file: testsets, with no own line, their wall, the file's wall, lines only this file runs")
by_file = collections.defaultdict(list)
for u in units:
    by_file[u.split(' / ')[0]].append(u)
file_lines = collections.defaultdict(set)
for k, us in ran.items():
    for u in us:
        file_lines[k].add(u.split(' / ')[0])
only = collections.Counter()
for k, fs in file_lines.items():
    fs = fs - {'(load)'}
    if len(fs) == 1 and '(load)' not in ran[k]:
        only[next(iter(fs))] += 1
for f, us in sorted(by_file.items(), key=lambda p: -sum(wall[u] for u in p[1])):
    z = [u for u in us if unique[u] == 0]
    print(f"{f:14s}{len(us):5d}{len(z):5d}{sum(wall[u] for u in z):8.1f}{sum(wall[u] for u in us):8.1f}{only[f]:6d}")

print("\ncostliest testsets with no line of their own: wall, assertions, name")
for u in sorted(zero, key=lambda u: -wall[u])[:30]:
    print(f"{wall[u]:6.1f}{tests[u]:6d}  {u[:120]}")

if '--dump' in sys.argv:
    with open(S + '/units.tsv', 'w') as out:
        out.write("wall_s\ttests\tlines\town_lines\tunit\n")
        for u in sorted(units, key=lambda u: -wall[u]):
            out.write(f"{wall[u]:.2f}\t{tests[u]}\t{len(lines_of[u])}\t{unique[u]}\t{u}\n")
