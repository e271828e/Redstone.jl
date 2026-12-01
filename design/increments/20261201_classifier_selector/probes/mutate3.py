import sys
mutant, root = sys.argv[1], sys.argv[2]
T = root + "/src/tracer.jl"
edits = {
    "i1_member_catch_swallows_interrupt": [(
        "                (err isa InternalInvariant || err isa InterruptException) && rethrow()\n                :structural",
        "                err isa InternalInvariant && rethrow()\n                :structural")],
    "i2_guard_swallows_interrupt": [(
        "        (err isa InternalInvariant || err isa InterruptException) && rethrow()\n        cycle",
        "        err isa InternalInvariant && rethrow()\n        cycle")],
}[mutant]
s = open(T).read()
for old, new in edits:
    assert s.count(old) == 1, (mutant, old)
    s = s.replace(old, new)
open(T, "w").write(s)
