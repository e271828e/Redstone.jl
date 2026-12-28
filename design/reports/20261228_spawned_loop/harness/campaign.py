import random, subprocess, re, os
C = os.path.dirname(os.path.abspath(__file__)); OUT = f"{C}/out/campaign.txt"
rows = [(w, "idle", l, n) for w in ("root", "default", "int1", "int2") for l in ("0", "0.01") for n in (0, 3, 6)]
rows += [(w, "busy", "0", n) for w in ("default", "int2") for n in (0, 3, 6)] + [("sticky", "idle", "0", n) for n in (0, 3, 6)]
def good():
    ok = set()
    for l in open(OUT) if os.path.exists(OUT) else []:
        m = re.search(r"RESULT where=(\S+) root=(\S+) lead=(\S+) load=(\d+) rep=(\d+) .*others=0/0 at=", l)
        if m: ok.add((m[1], m[2], m[3], int(m[4]), int(m[5])))
    return ok
for attempt in range(3):                      # a failed or disturbed run is made again
    for rep in range(1, 7):
        order = rows[:]; random.Random(100 * attempt + rep).shuffle(order)
        for r in order:
            if (*r, rep) not in good(): subprocess.run([f"{C}/one.sh", OUT, *map(str, r), str(rep)])
print("good runs", len(good()), "of", 6 * len(rows))
