import sys, re, collections
path = sys.argv[1]
sites = collections.defaultdict(set)   # (case, file, line) -> set(frame values / moves)
for raw in open(path, encoding='utf-8'):
    parts = [p.strip() for p in raw.rstrip('\n').split(' | ')]
    if len(parts) < 3: continue
    case = parts[0]
    frame = parts[1].replace('frame=', '')
    moved = parts[2] if case == 'A' else ''
    frames = parts[-1].split(' <- ') if parts[-1] else []
    if not frames: 
        continue
    f = re.sub(r'.*/instr_tree/', '', frames[0])
    file, line = f.rsplit(':', 1)
    sites[(case, file, int(line))].add(frame + (' ' + moved if moved else ''))
for key in sorted(sites):
    print(key[0], f"{key[1]}:{key[2]}", ';'.join(sorted(sites[key])))
