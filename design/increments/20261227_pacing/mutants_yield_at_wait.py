# The yield in a wait that is all spin: the faults that its pins should turn red.

CONTROL = "src/control.jl"
SPIN = "    elseif rostered\n        yield()\n"

MUTANTS = [
    dict(name="spinning_wait_serves_no_device", tests=["devices"],
         edits=[(CONTROL, SPIN, "")]),
    dict(name="spinning_wait_yields_without_devices", tests=["devices"],
         edits=[(CONTROL, SPIN, "    else\n        yield()\n")]),
]
