# The mutants of change 1, `required` and `DeviceDeparted`.
MUTANTS = [
    dict(name="optional_by_default", tests=["devices"],
         edits=[("src/sim.jl", "                 required::Bool = true)", "                 required::Bool = false)")]),
    dict(name="crash_reads_returned", tests=["devices"],
         edits=[("src/devices.jl", "            how = :crashed\n", "")]),
    dict(name="failed_init_reads_crashed", tests=["devices"],
         edits=[("src/sim.jl", "DeviceDeparted(_who(entry), :init_failed)", "DeviceDeparted(_who(entry), :crashed)")]),
    dict(name="any_departure_stops", tests=["devices"],
         edits=[("src/devices.jl", "entry.required && _request_departure!", "_request_departure!")]),
    dict(name="any_failed_init_stops", tests=["devices"],
         edits=[("src/sim.jl", "elseif entry.required\n", "elseif true\n")]),
    dict(name="departure_as_requested_stop", tests=["devices"],
         edits=[("src/devices.jl", "DeviceDeparted(handle.writer.who, how)", "ControlRequestedStop(handle.writer.who)")]),
    dict(name="crash_flag_flipped", tests=["devices"],
         edits=[("src/devices.jl", "DeviceCrash(err, entry.required)", "DeviceCrash(err, !entry.required)")]),
    dict(name="label_without_the_device", tests=["show"],
         edits=[("src/show.jl", '_source_detail(source::DeviceDeparted) = ", $(source.device) $(source.how)"\n', "")]),
]
