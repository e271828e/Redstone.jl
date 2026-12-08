# Reads the probe's timing.tsv and prints each file's time, its compile time and
# its body: the file's less its top-level testsets'. Usage: bodies.py <timing.tsv>
import csv, collections, sys
wall = collections.defaultdict(float); comp = collections.defaultdict(float)
sets = collections.defaultdict(float); sets_comp = collections.defaultdict(float); count = collections.Counter()
for r in csv.DictReader(open(sys.argv[1]), delimiter='\t'):
    parts = r['path'].split(' / ')
    if r['depth'] == '1':
        wall[parts[1]] = float(r['wall_s']); comp[parts[1]] = float(r['compile_s'])
    elif r['depth'] == '2':
        sets[parts[1]] += float(r['wall_s']); sets_comp[parts[1]] += float(r['compile_s']); count[parts[1]] += 1
print('file | time, s | compiling, s | body, s | body compiling, s | testsets')
for f in sorted(wall, key=lambda f: -wall[f]):
    print(f'{f} | {wall[f]:.1f} | {comp[f]:.1f} | {wall[f]-sets[f]:.1f} | {comp[f]-sets_comp[f]:.1f} | {count[f]}')
print(f'all | {sum(wall.values()):.1f} | {sum(comp.values()):.1f} | {sum(wall.values())-sum(sets.values()):.1f} | '
      f'{sum(comp.values())-sum(sets_comp.values()):.1f} | {sum(count.values())}')
