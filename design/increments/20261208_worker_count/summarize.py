# Reads each run's log and samples and prints one row a run.
import collections, re, sys, glob, os
P = os.path.dirname(os.path.abspath(__file__))
PAGE = 16384 / 2**30                                  # GiB a page on this machine
print('run | workers | gate, s | startup, s | peak worker, GiB | peak sum, GiB | least free+inactive, GiB | '
      'peak compressor, GiB | peak swap, GiB | foreign julia samples | others\' CPU, mean % | slowest')
for line in open(P + '/runs.txt'):
    tag = line.split()[0]
    log = open(f'{P}/{tag}.log').read()
    if 'Redstone:' not in log: continue               # the timing probe, read by bodies.py
    gate = re.search(r'in \d+ files and ([\d.]+) s', log).group(1)
    startup = re.search(r'after ([\d.]+) s of startup', log).group(1)
    workers = re.search(r'on (\d+) workers', log).group(1)
    slowest = re.search(r'Slowest, from its call to its result: (.*)', log).group(1)
    peak = collections.defaultdict(float); total = collections.defaultdict(float)
    free = []; comp = []; swap = []; other = []; foreign = 0
    for row in open(f'{P}/{tag}.mem'):
        f = row.split('\t')
        if f[1] == 'sys':
            free.append((int(f[3]) + int(f[4]) + int(f[5])) * PAGE); comp.append(int(f[6]) * PAGE)
            swap.append(float(f[7]) / 1024); other.append(float(f[8]))
        elif f[1] == 'worker':
            gib = int(f[3]) / 2**20
            peak[f[2]] = max(peak[f[2]], gib); total[f[0]] += gib
        elif f[1] == 'foreign':
            foreign += 1
    print(f'{tag} | {workers} | {gate} | {startup} | {max(peak.values()):.2f} | {max(total.values()):.2f} | '
          f'{min(free):.2f} | {max(comp):.2f} | {max(swap):.2f} | {foreign} | {sum(other)/len(other):.0f} | {slowest}')
