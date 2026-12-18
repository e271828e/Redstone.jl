#!/usr/bin/env python3
# Apply (or with --revert, undo) the cure: the door-time `DataPlane` methods
# take the plane `@nospecialize`d, under `Base.@nospecializeinfer`.
import sys
root = sys.argv[1]
revert = "--revert" in sys.argv
EDITS = [
    ("src/roster.jl", "function _claim(plane::DataPlane, layout::Layout,",
                      "Base.@nospecializeinfer function _claim(@nospecialize(plane::DataPlane), layout::Layout,"),
    ("src/roster.jl", "function reclaim!(plane::DataPlane, layout::Layout,",
                      "Base.@nospecializeinfer function reclaim!(@nospecialize(plane::DataPlane), layout::Layout,"),
    ("src/roster.jl", "function _writer_schemas(plane)\n",
                      "Base.@nospecializeinfer function _writer_schemas(@nospecialize(plane))\n"),
    ("src/roster.jl", "function _compile_drains!(plane, table, trc, inherited_count::Int)\n",
                      "Base.@nospecializeinfer function _compile_drains!(@nospecialize(plane), table, trc, inherited_count::Int)\n"),
    ("src/roster.jl", "# when it publishes. The table and the trace stay off the plane (code_rules.md).\n",
                      "# when it publishes. The table and the trace stay off the plane (code_rules.md).\n"
                      "# The methods a door or a run's start calls take it unspecialized, so a\n"
                      "# new table type compiles none of them again.\n"),
    ("src/sim.jl", "function _report_log_memory!(plane::DataPlane, run_log::RunLog,",
                   "Base.@nospecializeinfer function _report_log_memory!(@nospecialize(plane::DataPlane), run_log::RunLog,"),
    ("src/sim.jl", "function report_thread_budget!(plane::DataPlane, roster::Vector{RosterEntry},",
                   "Base.@nospecializeinfer function report_thread_budget!(@nospecialize(plane::DataPlane), roster::Vector{RosterEntry},"),
    ("src/sim.jl", "_register_tasks!(plane::DataPlane, entries::Vector{RosterEntry},",
                   "Base.@nospecializeinfer _register_tasks!(@nospecialize(plane::DataPlane), entries::Vector{RosterEntry},"),
]
for path, old, new in EDITS:
    if revert:
        old, new = new, old
    p = f"{root}/{path}"
    s = open(p).read()
    assert s.count(old) == 1, (path, old)
    open(p, "w").write(s.replace(old, new))
print("reverted" if revert else "applied", "the cure")
