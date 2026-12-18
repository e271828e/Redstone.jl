#!/usr/bin/env python3
# Apply one mutant of the table's type as a parameter to <root>/src.
#   plane_untyped      the plane's holder field loses its parameter
#   handle_untyped     the handle's holder field loses its parameter (the
#                      handle then cannot be built: `ST` is in no field)
#   handle_unparameterized  the handle carries no table type, as on the base
#   sim_abstract       the inner constructor types the table as `SignalTable`
#   published_untyped  the holder's `latest` loses the snapshot's parameter
#   handle_param_first the handle's table parameter moves first
#   record_dropped     the wait no longer records the publication it received
import sys
root, which = sys.argv[1], sys.argv[2]

def mutate(path, old, new):
    p = f"{root}/src/{path}"
    s = open(p).read()
    assert s.count(old) == 1, (which, old)
    open(p, "w").write(s.replace(old, new))

if which == "plane_untyped":
    mutate("roster.jl", "    published::Published{ST}        #", "    published::Published            #")
elif which == "handle_untyped":
    mutate("devices.jl", "    const published::Published{ST}\n", "    const published::Published\n")
elif which == "handle_unparameterized":
    mutate("devices.jl",
           "mutable struct DeviceHandle{B<:AbstractBinding,G<:Union{Nothing,Reader},ST<:SignalTable}",
           "mutable struct DeviceHandle{B<:AbstractBinding,G<:Union{Nothing,Reader}}")
    mutate("devices.jl", "    const published::Published{ST}\n", "    const published::Published\n")
elif which == "sim_abstract":
    mutate("sim.jl", "        ST = typeof(model.exec.table)\n", "        ST = SignalTable\n")
elif which == "published_untyped":
    mutate("dataplane.jl", "    @atomic latest::Union{Nothing,Snapshot{ST}}\n", "    @atomic latest::Union{Nothing,Snapshot}\n")
elif which == "handle_param_first":
    mutate("devices.jl",
           "mutable struct DeviceHandle{B<:AbstractBinding,G<:Union{Nothing,Reader},ST<:SignalTable}",
           "mutable struct DeviceHandle{ST<:SignalTable,B<:AbstractBinding,G<:Union{Nothing,Reader}}")
elif which == "record_dropped":
    mutate("devices.jl",
           "    snapshot === nothing || (handle.last_seen = max(handle.last_seen, snapshot.counter))\n", "")
else:
    sys.exit(f"unknown mutant {which}")
print("applied", which)
