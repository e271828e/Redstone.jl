"""scatter.py <installs> <rounds> <repeats> <folder>: how much installs of one source differ in frame.jl."""
import json, math, os, pathlib, random, statistics as st, subprocess, sys, time
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[3] / "tools/bench"))
import compare
from concurrent.futures import ThreadPoolExecutor
from trees import export, julia_binary, julia_env, run
REV = "47f29232"
n, rounds, repeats, W = int(sys.argv[1]), int(sys.argv[2]), sys.argv[3], pathlib.Path(sys.argv[4])
W.mkdir(parents=True); log = W / "runs.jsonl"; rng = random.Random(20261227)
subprocess.Popen(["caffeinate", "-i", "-w", str(os.getpid())])
compare.refuse_a_busy_machine()
julia, version = julia_binary()
names = [f"i{k:02d}" for k in range(1, n + 1)]
command = lambda x, *a: [julia, "-t", "1", "--startup-file=no", f"--project={W / x / 'tree' / 'examples'}", *a]
t0 = time.time()
def install(x):                                   # one folder and one depot an install
    code, out = run(command(x, "-e", "using Redstone, RedstoneExamples; print(pkgdir(Redstone))"), julia_env(W / x / "depot"), 900)
    assert code == 0 and str(W / x) in out, out
for x in names:
    export(REV, None, W / x / "tree")
with ThreadPoolExecutor(4) as pool:               # the timing below stays one run at a time
    list(pool.map(install, names))
print(f"Julia {version}, {n} installs in {(time.time() - t0) / 60:.1f} min", flush=True)
images = lambda: {str(p): p.stat().st_mtime for x in names for p in (W / x / "depot").rglob("*.dylib") if p.is_file()}
before = images()
compare.refuse_a_busy_machine()
t0, records = time.time(), []
try:
    subprocess.run(["pmset", "displaysleepnow"]); time.sleep(20)
    for r in range(rounds):
        for x in rng.sample(names, n):            # a fresh random order each round
            load = os.getloadavg()[0]
            code, out = run(command(x, str(compare.HERE / "frame.jl"), repeats), julia_env(W / x / "depot"), 300)
            data = [l.split()[1:] for l in out.splitlines() if l.startswith("DATA ")]
            assert code == 0 and data, out
            records.append(dict(round=r, install=x, load=load, data=data))
            with open(log, "a") as io: io.write(json.dumps(records[-1]) + "\n")
finally:
    subprocess.run(["caffeinate", "-u", "-t", "2"])
print(f"{len(records)} runs in {(time.time() - t0) / 60:.1f} min, images unchanged: {images() == before}")
print(f"load {min(q['load'] for q in records):.1f} to {max(q['load'] for q in records):.1f}\n")
val = {(q["round"], q["install"], row, m): float(v) for q in records for row, m, v in q["data"]}
rows = [d[0] for d in records[0]["data"] if d[1] == "ns"]
print("most bytes a frame in any run:", max(v for k, v in val.items() if k[3] == "bytes"))
print(f"{'row':<12}{'median ns':>10}{'run sd %':>10}{'install sd %':>13}{'range of installs %':>21}{'chance':>9}  mark")
for row in rows:
    y = [[100 * math.log(val[r, x, row, "ns"]) for x in names] for r in range(rounds)]
    y = [[v - st.mean(q) for v in q] for q in y]                      # leaves out what a whole round shares
    means = lambda y: [st.mean(c) for c in zip(*y)]
    m = means(y); msa = rounds * sum(v * v for v in m) / (n - 1)
    mse = sum((v - m[i]) ** 2 for q in y for i, v in enumerate(q)) / ((n - 1) * (rounds - 1))
    ss = lambda y: sum(v * v for v in means(y))
    N, seen = 20000, ss(y)                        # shuffle the installs within each round
    p = (1 + sum(ss([rng.sample(q, n) for q in y]) >= seen - 1e-9 for _ in range(N))) / (N + 1)
    med = [st.median(val[r, x, row, "ns"] for r in range(rounds)) for x in names]
    print(f"{row:<12}{st.median(med):>10.0f}{mse ** .5:>10.2f}{max(msa - mse, 0) ** .5 / rounds ** .5:>13.2f}"
          f"{100 * (max(med) / min(med) - 1):>21.1f}{p:>9.4f}  {'*' if p <= compare.CHANCE else ''}", flush=True)
