# The cost of ForwardDiff's `nansafe_mode`, over fresh processes that take turns. From the repo's root:
#   python3 <this folder>/cost.py [pairs a cache] [caches]
# Each cache is compiled anew, since one compiled copy can be slow by itself.
# The rule, set before any number. A figure is the ratio on/off of a pair of neighbouring processes.
#   - A cost counts where the middle half of the ratios lies above 1, and their median is above 1 by
#     more than twice the largest departure of a control's median. `control` is `BS3`, which runs no `Dual`.
#   - The docs call the preference cheap if no `run` costs more than 5%.
#   - A pair whose last columns differ did not do the same work, and the script stops.
import os, shutil, statistics, subprocess, sys, tempfile
here = os.path.dirname(os.path.abspath(__file__))
pairs, caches = (int(a) for a in (sys.argv[1:] + ["5", "2"][len(sys.argv) - 1:]))
julia = subprocess.check_output(["julia", "--startup-file=no", "-e", "print(Base.julia_cmd()[1])"], text=True)
home = os.path.expanduser("~/.julia")
prefs = os.path.join(here, "..", "conference", "prefs")
ratios, off_times = {}, {}

def process(mode, depot):
    env = dict(os.environ, JULIA_DEPOT_PATH=depot + ":", JULIA_PKG_OFFLINE="true",
               JULIA_LOAD_PATH="@:" + prefs + ":@stdlib" if mode == "on" else "@:@stdlib")
    out = subprocess.check_output([julia, "-t1", "--startup-file=no", "--project=test", here + "/cost.jl"], env=env, text=True)
    rows = [line.split() for line in out.splitlines()]
    assert rows and all(r[0] == mode for r in rows), "the preference did not take"
    return {(r[1], r[2]): (float(r[3]), r[4]) for r in rows}

for cache in range(caches):
    depot = tempfile.mkdtemp(prefix="nansafe_cost_")
    for shared in ("packages", "artifacts", "registries"):
        if os.path.isdir(os.path.join(home, shared)):
            os.symlink(os.path.join(home, shared), os.path.join(depot, shared))
    try:
        for mode in ("off", "on"):          # compiles, and is thrown away
            process(mode, depot)
        for k in range(pairs):
            got = {mode: process(mode, depot) for mode in (("off", "on") if k % 2 == 0 else ("on", "off"))}
            for key, (ns, tell) in got["off"].items():
                assert got["on"][key][1] == tell, f"{key}: the two runs differ"
                ratios.setdefault(key, []).append(got["on"][key][0] / ns)
                off_times.setdefault(key, []).append(ns)
    finally:
        for name in os.listdir(depot):      # the links first, so that nothing behind them is touched
            if os.path.islink(os.path.join(depot, name)):
                os.unlink(os.path.join(depot, name))
        shutil.rmtree(depot)

noise = max(abs(statistics.median(r) - 1) for (_, what), r in ratios.items() if what == "control")
print(f"{pairs} pairs on each of {caches} caches; the largest departure of a control's median: {100 * noise:.1f}%")
print(f"{'model':9}{'measure':11}{'off, ns':>10}{'median':>9}{'middle half':>18}  verdict")
for (model, what), r in ratios.items():
    low, mid, high = statistics.quantiles(r, n=4)
    verdict = "control" if what == "control" else "costs" if low > 1 and mid - 1 > 2 * noise else "gains" if high < 1 and 1 - mid > 2 * noise else "no cost seen"
    print(f"{model:9}{what:11}{statistics.median(off_times[model, what]):10.0f}{100 * (mid - 1):+8.1f}%{100 * (low - 1):+9.1f}% {100 * (high - 1):+7.1f}%  {verdict}")
