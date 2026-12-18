#!/usr/bin/env python3
# The reviewer's mutants, applied to <root>/src; restore with git checkout.
#   stop_abstract       _stop_hit asserts the abstract Snapshot only
#   barrier_restored    the wait's function barrier comes back, as on the base
#   default_ctors       no inner constructor: Julia's default ones return, and
#                       the keyword constructor builds Simulation{M,ST} itself
#   handle_st_middle    the handle's table parameter sits between B and G
#   publish_unasserted  publish!'s re-read loses its ::Snapshot assertion (C13)
#   record_no_max       the wait records snapshot.counter without the max
#   plane_ctor_any      the plane's holder is built as Published{ST} but the
#                       plane's field is Published{<:SignalTable}
import sys
root, which = sys.argv[1], sys.argv[2]

def mutate(path, old, new):
    p = f"{root}/src/{path}"
    s = open(p).read()
    assert s.count(old) == 1, (which, old)
    open(p, "w").write(s.replace(old, new))

if which == "stop_abstract":
    mutate("sim.jl", "    snapshot = latest(sim)\n    flags = getfield",
           "    snapshot = latest(sim)::Snapshot\n    flags = getfield")
elif which == "barrier_restored":
    mutate("devices.jl",
           "    snapshot === nothing || (handle.last_seen = max(handle.last_seen, snapshot.counter))\n",
           "    snapshot === nothing || _record_received!(handle, snapshot)\n")
    mutate("devices.jl", "# --- the panel kit (§11.7, D-270) -",
           "@noinline _record_received!(handle::DeviceHandle, snapshot::Snapshot) =\n"
           "    (handle.last_seen = max(handle.last_seen, snapshot.counter); nothing)\n\n"
           "# --- the panel kit (§11.7, D-270) -")
elif which == "default_ctors":
    mutate("sim.jl",
           "    # The one constructor. It reads the table's type off the model, so no\n"
           "    # simulation pairs a model with another table's type.\n"
           "    function Simulation(model::M, control::Control, run::Run) where {M<:Model{Float64}}\n"
           "        ST = typeof(model.exec.table)\n"
           "        new{M,ST}(model, DataPlane{ST}(model.exec.act.layout), control, run)\n"
           "    end\n", "")
    mutate("sim.jl", "    Simulation(model, Control(Float64(join_timeout)), run)\n",
           "    ST = typeof(table)\n"
           "    Simulation{typeof(model),ST}(model, DataPlane{ST}(model.exec.act.layout),\n"
           "                                 Control(Float64(join_timeout)), run)\n")
elif which == "handle_st_middle":
    mutate("devices.jl",
           "mutable struct DeviceHandle{B<:AbstractBinding,G<:Union{Nothing,Reader},ST<:SignalTable}",
           "mutable struct DeviceHandle{B<:AbstractBinding,ST<:SignalTable,G<:Union{Nothing,Reader}}")
elif which == "publish_unasserted":
    mutate("sim.jl", "    log!(run.log, (@atomic :monotonic sim.data_plane.published.latest)::Snapshot)\n",
           "    log!(run.log, (@atomic :monotonic sim.data_plane.published.latest))\n")
elif which == "record_no_max":
    mutate("devices.jl",
           "(handle.last_seen = max(handle.last_seen, snapshot.counter))\n",
           "(handle.last_seen = snapshot.counter)\n")
elif which == "plane_ctor_any":
    mutate("roster.jl", "    published::Published{ST}        #", "    published::Published{<:SignalTable} #")
else:
    sys.exit(f"unknown mutant {which}")
print("applied", which)
