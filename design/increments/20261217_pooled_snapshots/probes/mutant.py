#!/usr/bin/env python3
# Apply one mutant of the pooled publication to <root>/src.
import sys
root, which = sys.argv[1], sys.argv[2]

def mutate(path, old, new):
    p = f"{root}/src/{path}"
    s = open(p).read()
    assert s.count(old) == 1, (which, old)
    open(p, "w").write(s.replace(old, new))

M = {
 # the loop's scan ignores every hazard slot
 "scan_ignores_hazards": ("roster.jl", "(@atomic :sequentially_consistent hazard.held) === snapshot && return true",
                          "false && return true"),
 # the scan may pick the snapshot `latest` names
 "scan_picks_latest": ("roster.jl", "candidate === snapshot || _named(", "_named("),
 # the take names its snapshot without loading `latest` again
 "hold_no_reload": ("dataplane.jl", "        current === snapshot && return snapshot\n", "        return snapshot\n"),
 # the take never names its snapshot
 "hold_names_nothing": ("dataplane.jl", "        @atomic :sequentially_consistent hazard.held = snapshot\n", ""),
 # the take never clears its slot
 "take_keeps_slot": ("dataplane.jl", "    @atomic :release hazard.held = nothing\n    snapshot\nend", "    snapshot\nend"),
 # the take lends the pooled snapshot in place
 "take_lends": ("dataplane.jl", "    @atomic :release hazard.held = nothing\n    snapshot\nend", "    @atomic :release hazard.held = nothing\n    pooled\nend"),
 # copy shares the status vector
 "copy_shares_writers": ("dataplane.jl", "FrameworkStatus(copy(snapshot.status.writers), snapshot.status.pacer)",
                         "FrameworkStatus(snapshot.status.writers, snapshot.status.pacer)"),
 # latest(sim) without its lock
 "sim_take_unlocked": ("sim.jl", "    @lock plane.inspection begin\n        pooled = _hold!", "    begin\n        pooled = _hold!"),
 # latest(sim) copies at every call
 "sim_take_always_copies": ("sim.jl", "if kept === nothing || kept.counter != pooled.counter", "if true"),
 # latest(sim) returns the pooled snapshot
 "sim_take_lends": ("sim.jl", "kept = plane.inspected = copy(pooled)", "kept = pooled"),
 # attach! registers no slot for the handle
 "attach_no_slot": ("sim.jl", "    push!(plane.hazards, hazard)\n", ""),
 # the door fills one snapshot fewer
 "pool_short": ("roster.jl", "length(plane.roster) + 3", "length(plane.roster) + 2"),
 # the door keeps snapshots of the old roster's shape
 "fill_keeps_shape": ("roster.jl", "        length(snapshot.status.writers) == n_writers ||\n            (plane.pool[i] = _blank_snapshot(table, build, n_writers))\n", ""),
 # publication allocates a status vector
 "status_allocates": ("sim.jl", "FrameworkStatus(_status!(snapshot.status.writers, sim, roster),",
                      "FrameworkStatus(copy(_status!(snapshot.status.writers, sim, roster)),"),
 # the loop reads latest(sim) for the stop hit
 "stop_hit_public": ("sim.jl", "    snapshot = _published(sim)\n    flags", "    snapshot = latest(sim)\n    flags"),
}
if which not in M:
    sys.exit(f"unknown mutant {which}")
mutate(*M[which])
print("applied", which)
