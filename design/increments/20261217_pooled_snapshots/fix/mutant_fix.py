#!/usr/bin/env python3
# Apply one fixer's mutant to <root>. Usage: mutant_fix.py <root> <name>
import sys

def mutate(root, path, old, new):
    p = f"{root}/{path}"
    text = open(p).read()
    assert text.count(old) == 1, (path, old)
    open(p, "w").write(text.replace(old, new))

M = {
 # F1: latest(sim)'s skip compares the boundary ordinal
 "sim_take_by_boundary": [("src/sim.jl", "kept.counter != pooled.counter", "kept.boundary != pooled.boundary")],
 # F1: the take copies no frame index
 "take_keeps_frame": [("src/dataplane.jl", "    snapshot.t, snapshot.frame = source.t, source.frame\n", "    snapshot.t = source.t\n")],
 # F1: the take keeps its old pacer record
 "take_keeps_pacer": [("src/dataplane.jl", "    snapshot.status = FrameworkStatus(writers, source.status.pacer)\n",
                       "    snapshot.status = FrameworkStatus(writers, snapshot.status.pacer)\n")],
 # F1: with no snapshot free, the loop writes the first one anyway
 "install_no_fallback": [("src/roster.jl",
    "    push!(plane.pool, copy(snapshot))     # a detached handle's take holds one more\n    plane.next_pooled = length(plane.pool)\n",
    "    plane.next_pooled = 1\n")],
 # F2: latest(sim) without its lock
 "sim_take_unlocked": [("src/sim.jl", "    @lock plane.inspection begin\n        pooled = _hold!", "    begin\n        pooled = _hold!")],
 # F4: the three safepoints, each removed alone
 "binding_no_safepoint": [("src/devices.jl", "binding(handle::DeviceHandle) = (GC.safepoint(); handle.b)",
                           "binding(handle::DeviceHandle) = handle.b")],
 "stop_no_safepoint": [("src/devices.jl", "stop!(handle::DeviceHandle) = (GC.safepoint(); _request_stop!(handle.control, handle.who))",
                        "stop!(handle::DeviceHandle) = _request_stop!(handle.control, handle.who)")],
 "peek_no_safepoint": [("src/devices.jl", "    GC.safepoint()\n    if view.live", "    if view.live")],
 # 9: the simulation's slot left out of the scanned list
 "sim_slot_unscanned": [("src/roster.jl", "0, sim_hazard, [sim_hazard], ", "0, sim_hazard, HazardSlot{ST}[], ")],
 # 9, before the test: the same, against the race test as it stood
 "sim_slot_unscanned_old_test": [
    ("src/roster.jl", "0, sim_hazard, [sim_hazard], ", "0, sim_hazard, HazardSlot{ST}[], "),
    ("test/test_dataplane.jl", "        for hazard in [plane.sim_hazard; [handle.hazard for handle in handles]]   # each reader's own slot\n",
     "        for hazard in plane.hazards                          # the simulation's, then each handle's\n")],
 # 12: the count stored first again (accepted survivor by the ruling)
 "counter_first": [("src/dataplane.jl",
    "    snapshot.boundary = source.boundary\n",
    "    snapshot.boundary, snapshot.counter = source.boundary, source.counter\n"),
    ("src/dataplane.jl", "    snapshot.counter = source.counter   # last, so a throw above never makes a later take skip its copy\n", "")],
 # the door keeps snapshots of the old roster's shape (the prototyper's)
 "fill_keeps_shape": [("src/roster.jl", "        length(snapshot.status.writers) == n_writers ||\n            (plane.pool[i] = _blank_snapshot(table, build, n_writers))\n", "")],
 # 10: not a mutant; an assertion that every publication finds the door's length
 "status_length_check": [("src/sim.jl",
    "    no_task_state = (@atomic control.stopped) ? :none : :done\n    for (i, entry) in enumerate(roster)\n",
    "    no_task_state = (@atomic control.stopped) ? :none : :done\n"
    "    length(statuses) == length(roster) + 2 || (println(stderr, \"STATUS_LENGTH_MISMATCH \", length(statuses), \" \", length(roster)); flush(stderr); error(\"STATUS_LENGTH_MISMATCH\"))\n"
    "    for (i, entry) in enumerate(roster)\n")],
}

root, name = sys.argv[1], sys.argv[2]
if name == "sim_slot_unscanned_head_tests":   # the mutant against test_dataplane.jl as at cda71f94
    import shutil
    shutil.copy("/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots/fix/probes/test_dataplane_head.jl",
                f"{root}/test/test_dataplane.jl")
    name = "sim_slot_unscanned"
for (path, old, new) in M[name]:
    mutate(root, path, old, new)
print("applied", name)
