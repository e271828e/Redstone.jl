#!/usr/bin/env python3
"""compare.py <old> <new> [first_run] [frame] [lateness] [--smoke] [--anyway]

Compares the performance of two revisions of Redstone on this machine. README.md
says what each part measures and how to read the tables. A revision is a git
revision, or `.` for the working tree with its uncommitted changes.
"""
import functools, hashlib, json, math, os, pathlib, shutil, signal, statistics, subprocess, sys, tempfile, time

HERE = pathlib.Path(__file__).resolve().parent
REPO = pathlib.Path(subprocess.check_output(["git", "-C", HERE, "rev-parse", "--show-toplevel"], text=True).strip())
OLDEST = "c961b321"   # the scripts call the API of this revision
TREES = ("old", "new")
CHANCE = 1 / 400   # a mark is this rare where nothing changed; six runs a tree reach it, five do not
SCENARIOS = ("small", "aircraft", "repeated", "distinct")
LATENESS = ("unwarmed", "event", "signal", "staging", "allocating", "waiting")

# part: the runs of a round, each a fresh process, then the rounds and Julia's threads
PARTS = {
    "first_run": ([("first_run.jl", s) for s in SCENARIOS], 10, "1"),
    "frame": ([("frame.jl", "25")], 8, "1"),
    "lateness": ([("lateness.jl", row, "5" if row == "unwarmed" else "20") for row in LATENESS], 6, "auto"),
}
SMOKE = {
    "first_run": ([("first_run.jl", s) for s in SCENARIOS], 1, "1"),
    "frame": ([("frame.jl", "2")], 1, "1"),
    "lateness": ([("lateness.jl", row, "1") for row in LATENESS], 1, "auto"),
}


def git(*args, **kw):
    return subprocess.run(["git", "-C", str(REPO), *args], check=True, stdout=subprocess.PIPE, **kw).stdout


def run(command, env, timeout):
    """Run a command in its own process group. The group alone is killed, on a timeout or a stop."""
    p = subprocess.Popen(command, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, start_new_session=True)
    try:
        out, _ = p.communicate(timeout=timeout)
        return p.returncode, out
    except subprocess.TimeoutExpired:
        os.killpg(p.pid, signal.SIGKILL)
        return -9, p.communicate()[0] + f"\nkilled after {timeout} s"
    except BaseException:
        os.killpg(p.pid, signal.SIGKILL)
        p.wait()
        raise


def refuse_a_busy_machine():
    julias = subprocess.run(["pgrep", "-x", "julia"], capture_output=True, text=True).stdout.split()
    if julias:
        sys.exit(f"A Julia process is running, pid {', '.join(julias)}. End it, or pass --anyway.")
    if "Battery Power" in subprocess.run(["pmset", "-g", "batt"], capture_output=True, text=True).stdout:
        sys.exit("The Mac is on battery. Plug it in, or pass --anyway.")


def resolve(rev, scratch):
    """The name of a revision's folder, the tree to export and git's environment for it."""
    try:
        commit = git("rev-parse", "--verify", "--quiet", ("HEAD" if rev == "." else rev) + "^{commit}", text=True).strip()
    except subprocess.CalledProcessError:
        sys.exit(f"git knows no revision {rev}.")
    if subprocess.run(["git", "-C", str(REPO), "merge-base", "--is-ancestor", OLDEST, commit]).returncode:
        sys.exit(f"{rev} does not descend from {OLDEST}, the oldest revision the tool supports.")
    if rev != ".":
        return commit[:10], commit, None
    # A throwaway index and object folder, so the repository's own are not written.
    objects = REPO / git("rev-parse", "--git-path", "objects", text=True).strip()
    (scratch / "objects").mkdir(exist_ok=True)
    env = dict(os.environ, GIT_INDEX_FILE=str(scratch / "index"), GIT_OBJECT_DIRECTORY=str(scratch / "objects"),
               GIT_ALTERNATE_OBJECT_DIRECTORIES=str(objects))
    git("read-tree", "HEAD", env=env)
    git("add", "-A", env=env)
    tree = git("write-tree", env=env, text=True).strip()
    return "tree_" + tree[:10], tree, env


def export(tree, env, folder):
    if folder.exists():
        return
    partial = folder.with_name(folder.name + ".partial")
    shutil.rmtree(partial, ignore_errors=True)
    partial.mkdir(parents=True)
    subprocess.run(["tar", "-x", "-C", str(partial)], input=git("archive", tree, env=env), check=True)
    shutil.copy(REPO / "Manifest.toml", partial)
    partial.rename(folder)


def measure(part, plan, work, results, julia, env, smoke):
    jobs, rounds, threads = plan
    path = results / f"{part}.jsonl"
    if smoke:
        path.unlink(missing_ok=True)
    done = [json.loads(line) for line in open(path)] if path.exists() else []
    have = {(r["round"], r["tree"], r["job"]) for r in done}
    # The trees take turns to go first, job by job and round by round.
    todo = [(r, tree, job) for r in range(1, rounds + 1) for j, job in enumerate(jobs)
            for tree in (TREES if (r + j) % 2 else TREES[::-1]) if (r, tree, " ".join(job)) not in have]
    if have:
        print(f"{part}: {len(have)} runs taken from {path}. Delete it to measure again.")
    dark = part == "lateness" and todo and not smoke
    t0, failed = time.time(), 0
    try:
        if dark:
            print(f"{part}: {len(todo)} runs. The display goes off until they end. Leave the machine alone.", flush=True)
            subprocess.run(["pmset", "displaysleepnow"])
            time.sleep(150)   # the window server settles
        for i, (r, tree, job) in enumerate(todo):
            if i == 0 or r != todo[i - 1][0]:
                print(f"{part}: round {r} of {rounds}", flush=True)
            load = os.getloadavg()[0]
            command = [julia, "-t", threads, "--startup-file=no", f"--project={work / tree / 'examples'}", str(HERE / job[0]), *job[1:]]
            code, out = run(command, env, 300)
            data = [line.split()[1:] for line in out.splitlines() if line.startswith("DATA ")]
            if code or not data:
                failed += 1
                with open(results / "failed.txt", "a") as io:
                    io.write(f"{tree} {' '.join(job)}, exit {code}\n{out}\n")
                print(f"FAILED: round {r}, {tree}, {' '.join(job)}. See {results / 'failed.txt'}. The same command runs it again.", flush=True)
                continue
            record = {"round": r, "tree": tree, "job": " ".join(job), "load": load,
                      "data": [(row, metric, float(value)) for row, metric, value in data]}
            done.append(record)
            with open(path, "a") as io:
                io.write(json.dumps(record) + "\n")
    finally:
        if dark:
            subprocess.run(["caffeinate", "-u", "-t", "2"])
    table(part, done, time.time() - t0 if todo else None)
    if failed:
        print(f"{failed} RUNS FAILED and are not in the table. See {results / 'failed.txt'}.", flush=True)
    return failed


def spread(values):
    return max(values) - min(values)


@functools.cache
def orders(m, n, k):
    """In how many orders of m old and n new runs exactly k pairs have the new run lower."""
    if k < 0 or m == 0 or n == 0:
        return int(k == 0)
    return orders(m - 1, n, k - n) + orders(m, n - 1, k)


def differs(old, new):
    """The rank-sum test: whether the pairs of an old and a new run go one way more often than chance explains."""
    m, n = len(old), len(new)
    lower = sum((b < a) + (b == a) / 2 for a in old for b in new)   # a tie is half a pair each way
    fewest = math.ceil(min(lower, m * n - lower))
    return 2 * sum(orders(m, n, k) for k in range(fewest + 1)) <= CHANCE * math.comb(m + n, m)


def table(part, records, seconds):
    values = {}
    for record in sorted(records, key=lambda r: r["round"]):
        for row, metric, value in record["data"]:
            values.setdefault((row, metric), {tree: [] for tree in TREES})[record["tree"]].append(value)
    show = lambda x: f"{x:.0f}" if x == int(x) else f"{x:.4g}"
    print(f"\n{part}{f', {seconds / 60:.1f} min' if seconds else ''}\n")
    print(f"{'row':<14}{'figure':<18}{'old':>9}{'new':>9}{'new/old':>9}{'spread old':>12}{'spread new':>12}{'runs':>7}  mark")
    for (row, metric), v in values.items():
        old, new = v["old"], v["new"]
        if not old or not new:
            print(f"{row:<14}{metric:<18}  no run of {'the old' if not old else 'the new'} tree succeeded")
            continue
        a, b = statistics.median(old), statistics.median(new)
        print(f"{row:<14}{metric:<18}{show(a):>9}{show(b):>9}{f'{b / a:.2f}' if a else '-':>9}{show(spread(old)):>12}{show(spread(new)):>12}"
              f"{f'{len(old)}+{len(new)}':>7}  {'*' if differs(old, new) else ''}")
    if records:
        loads = [r["load"] for r in records]
        print(f"\nload average {min(loads):.1f} to {max(loads):.1f}", flush=True)


def main():
    flags = {a for a in sys.argv[1:] if a.startswith("--")}
    words = [a for a in sys.argv[1:] if not a.startswith("--")]
    parts = words[2:] or list(PARTS)
    if len(words) < 2 or flags - {"--smoke", "--anyway"} or set(parts) - set(PARTS):
        sys.exit(__doc__)
    if "--anyway" not in flags:
        refuse_a_busy_machine()
    if not (REPO / "Manifest.toml").exists():
        sys.exit(f"{REPO} has no Manifest.toml. Resolve the project, or copy the main checkout's.")
    for stop in (signal.SIGTERM, signal.SIGHUP):
        signal.signal(stop, lambda *_: sys.exit("stopped"))
    subprocess.Popen(["caffeinate", "-i", "-w", str(os.getpid())])

    # The binary itself, since juliaup's launcher would stand between it and a kill.
    julia, version = subprocess.check_output(["julia", "--startup-file=no", "-e",
        "println(joinpath(Sys.BINDIR, \"julia\")); print(VERSION)"], text=True).splitlines()
    # Results hold for one set of scripts, one manifest and one Julia, so the folder's name carries all three.
    setup = hashlib.sha256(version.encode())
    for file in [*sorted(HERE.glob("*.jl")), HERE / "compare.py", REPO / "Manifest.toml"]:
        setup.update(file.read_bytes())

    cache = pathlib.Path(os.environ.get("XDG_CACHE_HOME", pathlib.Path.home() / ".cache")) / "redstone-bench"
    with tempfile.TemporaryDirectory() as scratch:
        resolved = [resolve(rev, pathlib.Path(scratch)) for rev in words[:2]]
        work = cache / "-".join([name for name, _, _ in resolved] + [setup.hexdigest()[:8]])
        for tree, (_, source, env) in zip(TREES, resolved):
            export(source, env, work / tree)
    print(f"old {words[0]}, new {words[1]}, in {work}", flush=True)
    results = work / ("smoke" if "--smoke" in flags else "results")
    results.mkdir(exist_ok=True)

    env = {k: v for k, v in os.environ.items() if not k.startswith("JULIA_")}
    depot = os.environ.get("JULIA_DEPOT_PATH", str(pathlib.Path.home() / ".julia") + ":")
    env.update(JULIA_DEPOT_PATH=f"{work / 'depot'}:{depot}", JULIA_LOAD_PATH="@", JULIA_PKG_OFFLINE="true")
    for tree in TREES:
        code, out = run([julia, "--startup-file=no", f"--project={work / tree / 'examples'}", "-e", "using Redstone, RedstoneExamples"], env, 900)
        if code:
            sys.exit(f"The {tree} tree does not load.\n{out}")
    failed = sum(measure(part, (SMOKE if "--smoke" in flags else PARTS)[part], work, results, julia, env, "--smoke" in flags)
                 for part in PARTS if part in parts)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        sys.exit("stopped. The same command goes on from here.")
