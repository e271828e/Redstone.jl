#!/usr/bin/env python3
"""Runs a set of mutants, or the named ones, against the tests that should catch them.
README.md says how a set is written and how to read the verdicts.
"""
import argparse, collections, concurrent.futures, fcntl, hashlib, json, os, pathlib, queue, re, runpy, shutil, signal
import subprocess, sys, tempfile, threading, time

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import trees

CACHE = trees.CACHE / "redstone-mutants"
PROGRESS = CACHE / "progress.txt"
JOBS = 6   # a mutant's process peaks near 1 GB, and one tested by `precompile` near 2
UNMUTATED_LIMIT = 1500   # seconds
SETTLED = ("caught", "survived")   # the verdicts that the same command does not run again
FIELDS = {"name", "edits", "tests", "script"}

# Runs the tests, then the script. The markers tell a mutant that never loaded from one that failed.
DRIVER = """
script, names = ARGS[1], ARGS[2:end]
started = time()
isempty(names) ? (@eval using Redstone) : include("test/RedstoneTests.jl")
println("MUTANT LOADED ", time() - started)
isempty(names) || RedstoneTests.runonly(names...)
isempty(script) || (println("MUTANT SCRIPT"); include(script))
println("MUTANT DONE")
"""

# files: the edited files whole, by path. key: the hash of what the job runs, so that a changed one runs again.
Job = collections.namedtuple("Job", "name files tests script key")


def read_set(path, names):
    """The jobs of a set, its edits applied to the checkout's files in memory. Every bad edit is reported."""
    wrong, jobs = [], []
    mutants = runpy.run_path(str(path))["MUTANTS"]
    listed = [m.get("name") for m in mutants]
    wrong += [f"{name}: named twice" for name in set(listed) if listed.count(name) > 1]
    wrong += [f"{name}: not in the set" for name in names if name not in listed]
    for m in mutants:
        name, tests, script = m.get("name"), m.get("tests", []), m.get("script", "")
        if set(m) - FIELDS or not name or not m.get("edits") or not (tests or script):
            wrong.append(f"{name}: needs a name, edits, and tests or a script, and takes nothing else")
            continue
        wrong += [f"{name}: no tests named {t}" for t in tests if not (trees.REPO / "test" / f"test_{t}.jl").exists()]
        if script:
            script = (path.parent / script).resolve()
            if not script.exists():
                wrong.append(f"{name}: no script {script}")
                continue
        files = {}
        for file, old, new, *count in m["edits"]:
            if file not in files and not (trees.REPO / file).is_file():
                wrong.append(f"{name}: no file {file}")
                continue
            text = files.get(file) or (trees.REPO / file).read_text()
            expected, found = (count or [1])[0], text.count(old)
            if found != expected or old == new:
                wrong.append(f"{name}: an edit of {file} " + ("changes nothing" if old == new else
                             f"matches {found} times, not {expected}: {old.strip().splitlines()[0][:80]}"))
            files[file] = text.replace(old, new)
        jobs.append(job(name, files, tests, script))
    if wrong:
        sys.exit("\n".join(["The set does not fit this checkout.", *wrong]))
    return [j for j in jobs if not names or j.name in names]


def job(name, files, tests, script):
    key = hashlib.sha256(json.dumps([files, tests, script and script.read_text()]).encode()).hexdigest()
    return Job(name, files, tests, str(script), key)


def verdict(code, out):
    """What a run shows, and where: the test that failed, or the first error."""
    failed = re.search(r": (?:Test Failed|Error During Test) at \S*?/test/(\w+\.jl:\d+)", out)
    error = re.search(r"^ERROR: .*", out, re.M)
    if code == -9 and "\nkilled after " in out:
        return "hung", out.rsplit("\n", 1)[1]
    if code < 0:
        return "died", f"signal {-code}"
    if "MUTANT LOADED" not in out:
        return "never ran", error.group()[:90] if error else f"exit {code}"
    if failed:
        return "caught", failed.group(1)
    if code == 0 and "MUTANT DONE" in out:
        return "survived", ""
    if "MUTANT SCRIPT" in out and code == 1:
        return "caught", "its script"
    return "died", f"exit {code} outside the tests"


class Run:
    """The state of a run, its slots and its progress file. A slot is a copy of the tree with a depot of its own."""

    def __init__(self, jobs, results, julia):
        self.jobs, self.results, self.julia = jobs, results, julia
        self.lock, self.slots = threading.Lock(), queue.Queue()
        self.title, self.lines, self.running, self.expected = "", [], {}, {}
        self.todo = 0

    def start(self, job, limit):
        slot = self.slots.get()
        began = time.time()
        with self.lock:
            self.running[job.name] = began
        tree = CACHE / f"slot{slot}" / "tree"
        before = {file: (tree / file).read_text() for file in job.files}
        try:
            for file, text in job.files.items():
                (tree / file).write_text(text)
            # The precompile workload costs 16 s and 1 GB, and only its own tests need it.
            (tree / "test" / "LocalPreferences.toml").write_text(
                f"[Redstone]\nprecompile_workload = {'true' if 'precompile' in job.tests else 'false'}\n")
            env = dict(trees.julia_env(tree.parent / "depot"), JULIA_TEST_FAILFAST="true")
            code, out = trees.run([self.julia, "-t", "auto", "--startup-file=no", "--check-bounds=yes", "--project=test",
                                   "-e", DRIVER, job.script, *job.tests], env, limit, cwd=tree)
        finally:
            for file, text in before.items():
                (tree / file).write_text(text)
            self.slots.put(slot)
        (self.results / f"{job.name}.txt").write_text(out)
        word, where = verdict(code, out)
        loaded = re.search(r"MUTANT LOADED (\S+)", out)
        return dict(name=job.name, key=job.key, verdict=word, where=where, seconds=time.time() - began,
                    loaded=float(loaded.group(1)) if loaded else 0.0)

    def phase(self, title, jobs, limit):
        """Run jobs, the longest expected first, and return their records."""
        self.title, self.lines, self.todo = title, [], len(jobs)
        jobs = sorted(jobs, key=lambda j: -self.expected.get(j.name, 0))
        records = []
        with concurrent.futures.ThreadPoolExecutor(self.jobs) as pool:
            waiting = {pool.submit(self.start, j, limit(j)) for j in jobs}
            left = {j.name for j in jobs}
            try:
                while waiting:
                    done, waiting = concurrent.futures.wait(waiting, timeout=1, return_when="FIRST_COMPLETED")
                    for future in done:
                        r = future.result()
                        with self.lock:
                            del self.running[r["name"]]
                        left.discard(r["name"])
                        records.append(r)
                        self.lines.append(line(r))
                        with open(self.results / "results.jsonl", "a") as io:
                            io.write(json.dumps(r) + "\n")
                        print(f"{len(records)} of {len(jobs)}  {line(r)}", flush=True)
                    self.progress(left)
            except BaseException:
                for future in waiting:
                    future.cancel()
                for p in list(trees.RUNNING):
                    trees.kill(p)
                raise
        return records

    def progress(self, left):
        with self.lock:
            running = dict(self.running)
        now = time.time()
        rest = {name: max(self.expected.get(name, 0) - (now - running.get(name, now)), 0) for name in left}
        text = f"{self.title}: {self.todo - len(left)} of {self.todo} done, {len(running)} running"
        if left and any(rest.values()):
            text += f", about {duration(max(sum(rest.values()) / self.jobs, *rest.values()))} left"
        text = [text, "", *self.lines, *(f"{'running':<10}{name:<32}{now - began:.0f} s" for name, began in running.items())]
        partial = PROGRESS.with_suffix(".partial")
        partial.write_text("\n".join(text) + "\n")
        partial.rename(PROGRESS)


def duration(seconds):
    return f"{seconds / 60:.0f} min" if seconds >= 90 else f"{seconds:.0f} s"


def line(r):
    word = "passed" if r["name"].startswith("unmutated ") and r["verdict"] == "survived" else r["verdict"]
    return f"{word:<10}{r['name']:<32}{r['seconds']:.0f} s  {r['where']}".rstrip()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("set", type=pathlib.Path)
    parser.add_argument("names", nargs="*")
    parser.add_argument("--jobs", type=int, default=JOBS)
    arguments = parser.parse_args()
    jobs = arguments.jobs
    mutants = read_set(arguments.set.resolve(), arguments.names)
    trees.need_manifest()
    for stop in (signal.SIGTERM, signal.SIGHUP):
        signal.signal(stop, lambda *_: sys.exit("stopped"))
    subprocess.Popen(["caffeinate", "-i", "-w", str(os.getpid())])

    CACHE.mkdir(parents=True, exist_ok=True)
    lock = open(CACHE / "lock", "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        print("Another run is going, and this one waits for its end.", flush=True)
        fcntl.flock(lock, fcntl.LOCK_EX)

    julia, version = trees.julia_binary()
    with tempfile.TemporaryDirectory() as scratch:
        tree, env = trees.working_tree(pathlib.Path(scratch))
        # `design/` stays out, so that a note or a set can change and the results still hold.
        entries = [e for e in trees.git("ls-tree", tree, env=env, text=True).splitlines() if not e.endswith("\tdesign")]
        setup = hashlib.sha256("\n".join([version, *entries]).encode())
        for file in (HERE / "run.py", HERE.parent / "trees.py", trees.REPO / "Manifest.toml"):
            setup.update(file.read_bytes())
        for i in range(jobs):
            shutil.rmtree(CACHE / f"slot{i}" / "tree", ignore_errors=True)
            trees.export(tree, env, CACHE / f"slot{i}" / "tree", [e.split("\t")[1] for e in entries])
    results = CACHE / setup.hexdigest()[:12]
    results.mkdir(exist_ok=True)
    file = results / "results.jsonl"
    known = {(r["name"], r["key"]): r for r in map(json.loads, open(file) if file.exists() else [])}
    settled = lambda j: known.get((j.name, j.key), {}).get("verdict") in SETTLED
    run = Run(jobs, results, julia)
    for i in range(jobs):
        run.slots.put(i)

    # The unmutated tree first, since a test already red there would catch everything.
    todo = [m for m in mutants if not settled(m)]
    checks = {f"unmutated {t}": job(f"unmutated {t}", {}, [t], "") for m in todo for t in m.tests}
    checks.update({f"unmutated {pathlib.Path(m.script).name}": job(f"unmutated {pathlib.Path(m.script).name}", {}, [], pathlib.Path(m.script))
                   for m in todo if m.script})
    checked = {name: known[(name, c.key)] for name, c in checks.items() if settled(c)}
    fresh = run.phase("The unmutated tree", [c for name, c in checks.items() if name not in checked], lambda _: UNMUTATED_LIMIT)
    checked.update({r["name"]: r for r in fresh})
    red = [r for r in checked.values() if r["verdict"] != "survived"]
    if red:
        sys.exit("\n".join([f"The unmutated tree fails, so no mutant ran. The logs are in {results}.", *map(line, red)]))

    for m in todo:
        parts = [checked[f"unmutated {t}"] for t in m.tests]
        parts += [checked[f"unmutated {pathlib.Path(m.script).name}"]] if m.script else []
        # One load, and each part's own time.
        run.expected[m.name] = max(r["loaded"] for r in parts) + sum(r["seconds"] - r["loaded"] for r in parts)
    records = {r["name"]: r for r in run.phase("Mutants", todo, lambda m: 60 + 3 * run.expected[m.name])}
    final = [records.get(m.name) or known[(m.name, m.key)] for m in mutants]
    final.sort(key=lambda r: r["verdict"] == "caught")
    counts = collections.Counter(r["verdict"] for r in final)
    print("", *map(line, final), "", ", ".join(f"{n} {word}" for word, n in counts.items()) + f". The logs are in {results}.", sep="\n")
    sys.exit(0 if set(counts) == {"caught"} else 1)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        sys.exit("stopped. The same command goes on from here.")
