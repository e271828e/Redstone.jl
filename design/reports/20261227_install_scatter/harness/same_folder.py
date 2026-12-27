"""same_folder.py build <installs> <folder> | time <rounds> <repeats> <folder>: whether installs compiled one after
the other at one path differ in frame.jl. `build` compiles each at <folder>/live and moves it to <folder>/kept/<name>.
`time` moves an install back to that path for each of its runs."""
import hashlib, json, math, os, pathlib, random, statistics as st, subprocess, sys, time
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[3] / "tools/bench"))
import compare
from trees import export, julia_binary, julia_env, run
REV = "47f29232"
W = pathlib.Path(sys.argv[-1]); live, kept = W / "live", W / "kept"
subprocess.Popen(["caffeinate", "-i", "-w", str(os.getpid())])
julia, version = julia_binary()
command = lambda *a: [julia, "-t", "1", "--startup-file=no", f"--project={live / 'tree' / 'examples'}", *a]
images = lambda x: sorted(p for p in (kept / x / "depot").rglob("*.dylib") if p.is_file())

def build(n):
    kept.mkdir(parents=True); t0 = time.time()
    for k in range(1, n + 1):
        export(REV, None, live / "tree")
        code, out = run(command("-e", "using Redstone, RedstoneExamples; print(pkgdir(Redstone))"), julia_env(live / "depot"), 900)
        assert code == 0 and str(live) in out, out
        live.rename(kept / f"s{k:02d}")
    print(f"Julia {version}, {n} installs in {(time.time() - t0) / 60:.1f} min")
    for x in sorted(p.name for p in kept.iterdir()):
        print(x, *[f"{p.parent.name}/{p.name} {p.stat().st_size} {hashlib.sha256(p.read_bytes()).hexdigest()[:10]}" for p in images(x)])

def measure(rounds, repeats):
    names = sorted(p.name for p in kept.iterdir()); n = len(names); log = W / "runs.jsonl"; assert not log.exists() and not live.exists()
    state = lambda: {str(p): p.stat().st_mtime for x in names for p in images(x)}
    before, rng, records = state(), random.Random(20261229), []
    compare.refuse_a_busy_machine(); t0 = time.time()
    try:
        subprocess.run(["pmset", "displaysleepnow"]); time.sleep(20)
        for r in range(rounds):
            for x in rng.sample(names, n):
                load = os.getloadavg()[0]
                (kept / x).rename(live)
                try:
                    code, out = run(command(str(compare.HERE / "frame.jl"), repeats), julia_env(live / "depot"), 300)
                finally:
                    live.rename(kept / x)
                data = [l.split()[1:] for l in out.splitlines() if l.startswith("DATA ")]
                assert code == 0 and data, out
                records.append(dict(round=r, install=x, load=load, data=data))
                with open(log, "a") as io: io.write(json.dumps(records[-1]) + "\n")
    finally:
        subprocess.run(["caffeinate", "-u", "-t", "2"])
    print(f"{len(records)} runs in {(time.time() - t0) / 60:.1f} min, images unchanged: {state() == before}")
    print("load per run:", *[f"{q['load']:.1f}" for q in records])
    val = {(q["round"], q["install"], row, m): float(v) for q in records for row, m, v in q["data"]}
    print("most bytes a frame in any run:", max(v for k, v in val.items() if k[3] == "bytes"))
    print(f"{'row':<12}{'median ns':>10}{'run sd %':>10}{'install sd %':>13}{'range of installs %':>21}{'chance':>9}  mark")
    for row in [d[0] for d in records[0]["data"] if d[1] == "ns"]:
        y = [[100 * math.log(val[r, x, row, "ns"]) for x in names] for r in range(rounds)]
        y = [[v - st.mean(q) for v in q] for q in y]
        m = [st.mean(c) for c in zip(*y)]; msa = rounds * sum(v * v for v in m) / (n - 1)
        mse = sum((v - m[i]) ** 2 for q in y for i, v in enumerate(q)) / ((n - 1) * (rounds - 1))
        ss = lambda y: sum(sum(c) ** 2 for c in zip(*y))
        N, seen = 20000, ss(y)
        p = (1 + sum(ss([rng.sample(q, n) for q in y]) >= seen - 1e-9 for _ in range(N))) / (N + 1)
        med = [st.median(val[r, x, row, "ns"] for r in range(rounds)) for x in names]
        print(f"{row:<12}{st.median(med):>10.0f}{mse ** .5:>10.2f}{(max(msa - mse, 0) / rounds) ** .5:>13.2f}"
              f"{100 * (max(med) / min(med) - 1):>21.1f}{p:>9.4f}  {'*' if p <= compare.CHANCE else ''}", flush=True)
    for x in names: print("types_300", x, *[round(val[r, x, "types_300", "ns"]) for r in range(rounds)])

build(int(sys.argv[2])) if sys.argv[1] == "build" else measure(int(sys.argv[2]), sys.argv[3])
