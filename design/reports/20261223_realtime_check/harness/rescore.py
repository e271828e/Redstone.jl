"""rescore.py <folder of rt4.jl's per-frame dumps>: counts late frames again, without rt4.jl's anchor errors.

rt4.jl guesses when the pacer moves its schedule, from a frame over five periods late. A wrong guess makes every frame
up to the next move read late by one constant amount. A frame gives that away when it reads late, yet its period is
exact, its compute normal and its thread never off its core, since a loop that is late skips its wait and catches up.
Between two moves, the median lateness of such frames is the error, and it is taken off the frames between them.
"""
import collections, csv, glob, os, re, statistics, sys

TOL, MOVE = 200, 5000   # µs: a late frame, and a debt the pacer gives up at 1 kHz
rows, changed = collections.defaultdict(lambda: [0, 0, 0]), []
for path in sorted(glob.glob(os.path.join(sys.argv[1], "*.csv"))):
    frames = [(int(r["frame"]), float(r["late_us"]), float(r["compute_us"]), float(r["off_us"])) for r in csv.DictReader(open(path))]
    if len(frames) < 10:
        continue
    typical = statistics.median(f[2] for f in frames if f[2] == f[2])
    cuts = [0] + [i for i, f in enumerate(frames) if f[1] > MOVE] + [len(frames)]
    counted, rescored = sum(f[1] > TOL for f in frames), 0
    for first, stop in zip(cuts, cuts[1:]):
        part = frames[first:stop]
        punctual = [f[1] for f, g in zip(part, part[1:])
                    if g[0] == f[0] + 1 and abs(g[1] - f[1]) < 40 and abs(f[2] - typical) < 60 and f[3] < 50]
        level = statistics.median(punctual) if len(punctual) >= 5 else 0
        error = level if level > TOL else 0
        # the frame that opens a part was scored before the move
        rescored += sum(f[1] - (error if i or first == 0 else 0) > TOL for i, f in enumerate(part))
    run = os.path.basename(path)[:-4]
    row = rows[re.sub(r"-\d+$", "", run)]
    row[0] += 1; row[1] += counted; row[2] += rescored
    if counted != rescored:
        changed.append((run, counted, rescored))

print(f"{'row':<28}{'runs':>6}{'counted':>9}{'rescored':>10}")
for name, (runs, counted, rescored) in rows.items():
    print(f"{name:<28}{runs:>6}{counted:>9}{rescored:>10}")
print("\nThe runs that change")
for run, counted, rescored in changed:
    print(f"{run:<28}{'':>6}{counted:>9}{rescored:>10}")
