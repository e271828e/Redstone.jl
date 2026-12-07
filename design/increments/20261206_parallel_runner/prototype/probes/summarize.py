#!/usr/bin/env python3
# Summarize one run: wall, CPU, assertions, peak RSS per julia process, peak total RSS, min available memory.
import sys, re, collections
P = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/parallel_runner_probes/"
for label in sys.argv[1:]:
    err = open(P + label + ".err").read()
    m = re.search(r"([\d.]+) real\s+([\d.]+) user\s+([\d.]+) sys", err)
    real, user, sys_ = map(float, m.groups())
    rss_max = re.search(r"(\d+)\s+maximum resident", err).group(1)
    log = open(P + label + ".log").read()
    tot = re.search(r"Redstone: (\d+) assertions, (\d+) passed, (\d+) failed, (\d+) errored, (\d+) broken", log) \
       or re.search(r"Redstone\s+\|\s+(\d+)\s+(\d+)", log)
    cpu = {}; peak = collections.defaultdict(int); total_by_t = collections.defaultdict(int); avail = []
    for line in open(P + label + ".mem"):
        f = line.split()
        if len(f) < 4: continue
        if f[1] == "MEM": avail.append(float(f[2])); continue
        t, pid, ppid, rss = f[0], f[1], f[2], int(f[3])
        peak[pid] = max(peak[pid], rss); total_by_t[t] += rss
        if ":" in f[4]:
            parts = f[4].replace("-", ":").split(":")
            secs = 0.0
            for x in parts: secs = secs * 60 + float(x)
            cpu[pid] = secs
    workers = sorted(((v / 2**20, k) for k, v in peak.items()), reverse=True)
    print(f"{label}: wall {real:.0f} s, CPU {user+sys_:.0f} s ({(user+sys_)/real:.2f} cores), "
          f"assertions {tot.groups() if tot else None}, "
          f"peak RSS per process GiB {[round(w,2) for w,_ in workers[:8]]}, "
          f"peak summed RSS {max(total_by_t.values())/2**20:.2f} GiB, min free+inactive {min(avail):.2f} GiB, "
          f"time's maxrss of driver {int(rss_max)/2**30:.2f} GiB")
    if cpu: print(f"  sampled CPU over all julia processes {sum(cpu.values()):.0f} s; per process {sorted([round(v) for v in cpu.values()], reverse=True)}")
    started = re.search(r"after ([\d.]+) s of startup", log)
    if started: print(f"  startup {started.group(1)} s")
