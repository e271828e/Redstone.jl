#!/usr/bin/env python3
# Apply one reviewer's mutant to <root>/src. Usage: mutant_review.py <root> <name>
import sys

def mutate(root, path, old, new):
    p = f"{root}/src/{path}"
    text = open(p).read()
    assert text.count(old) == 1, (path, old)
    open(p, "w").write(text.replace(old, new))

M = {
 # the publication's status vector is not resized (the door's size alone)
 "status_no_resize": [("sim.jl", "    resize!(statuses, length(roster) + 2)       # the door's length, so it allocates nothing\n", "")],
 # the take empties its slot before it copies
 "take_releases_early": [("dataplane.jl",
    "    pooled.counter == snapshot.counter || capture_snapshot!(snapshot, pooled)\n    @atomic :release hazard.held = nothing\n",
    "    @atomic :release hazard.held = nothing\n    pooled.counter == snapshot.counter || capture_snapshot!(snapshot, pooled)\n")],
 # latest(sim) empties its slot before it copies
 "sim_take_releases_early": [("sim.jl",
    "        kept = plane.inspected\n        if kept === nothing || kept.counter != pooled.counter\n            kept = plane.inspected = copy(pooled)\n        end\n        @atomic :release hazard.held = nothing\n",
    "        @atomic :release hazard.held = nothing\n        kept = plane.inspected\n        if kept === nothing || kept.counter != pooled.counter\n            kept = plane.inspected = copy(pooled)\n        end\n")],
 # the loop scans the slots before it stores `latest`
 "install_scan_first": [("roster.jl",
    "    @atomic :sequentially_consistent plane.published.latest = snapshot\n    for (i, candidate) in enumerate(plane.pool)\n        candidate === snapshot || _named(plane.hazards, candidate) || return (plane.next_pooled = i; nothing)\n    end\n",
    "    for (i, candidate) in enumerate(plane.pool)\n        candidate === snapshot || _named(plane.hazards, candidate) || return (plane.next_pooled = i; @atomic :sequentially_consistent plane.published.latest = snapshot; nothing)\n    end\n    @atomic :sequentially_consistent plane.published.latest = snapshot\n")],
 # the take's skip compares the boundary ordinal, not the publication count
 "take_skips_by_boundary": [("dataplane.jl", "    pooled.counter == snapshot.counter || capture_snapshot!", "    pooled.boundary == snapshot.boundary || capture_snapshot!")],
 # latest(sim)'s skip compares the boundary ordinal
 "sim_take_by_boundary": [("sim.jl", "kept.counter != pooled.counter", "kept.boundary != pooled.boundary")],
 # the take keeps its old pacer record
 "take_keeps_pacer": [("dataplane.jl", "    snapshot.status = FrameworkStatus(writers, source.status.pacer)\n", "    snapshot.status = FrameworkStatus(writers, snapshot.status.pacer)\n")],
 # the take copies no time
 "take_keeps_time": [("dataplane.jl", "    snapshot.t, snapshot.frame = source.t, source.frame\n", "    snapshot.frame = source.frame\n")],
 # the take copies no frame index
 "take_keeps_frame": [("dataplane.jl", "    snapshot.t, snapshot.frame = source.t, source.frame\n", "    snapshot.t = source.t\n")],
 # with no snapshot free, the loop writes the first one anyway
 "install_no_fallback": [("roster.jl", "    push!(plane.pool, copy(snapshot))     # a detached handle's take holds one more\n    plane.next_pooled = length(plane.pool)\n", "    plane.next_pooled = 1\n")],
 # the slot's store is a release, not sequentially consistent
 "hold_store_release": [("dataplane.jl", "        @atomic :sequentially_consistent hazard.held = snapshot\n", "        @atomic :release hazard.held = snapshot\n")],
 # copy shares the table
 "copy_shares_table": [("dataplane.jl", "             capture_table(snapshot.table), snapshot.build,", "             snapshot.table, snapshot.build,")],
 # latest(sim) uses the last slot, a handle's once one is attached
 "sim_take_last_slot": [("sim.jl", "    hazard = first(plane.hazards)\n", "    hazard = last(plane.hazards)\n")],
 # delta: latest(sim) without its lock
 "sim_take_unlocked": [("sim.jl", "    @lock plane.inspection begin\n        pooled = _hold!", "    begin\n        pooled = _hold!")],
 # delta: binding passes no safepoint
 "binding_no_safepoint": [("devices.jl", "binding(handle::DeviceHandle) = (GC.safepoint(); handle.b)", "binding(handle::DeviceHandle) = handle.b")],
 # delta: the simulation's slot is left out of the scanned list
 "sim_slot_unscanned": [("roster.jl", "Snapshot{ST}[], 0, sim_hazard, [sim_hazard],", "Snapshot{ST}[], 0, sim_hazard, HazardSlot{ST}[],")],
 # delta2: the door keeps snapshots of the old roster's shape
 "fill_keeps_shape": [("roster.jl", "        length(snapshot.status.writers) == n_writers ||\n            (plane.pool[i] = _blank_snapshot(table, build, n_writers))\n", "")],
}

root, name = sys.argv[1], sys.argv[2]
for (path, old, new) in M[name]:
    mutate(root, path, old, new)
print("applied", name)
