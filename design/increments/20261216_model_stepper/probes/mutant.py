#!/usr/bin/env python3
# Apply one restore mutant to <root>/src/model.jl: m3 after the stretch,
# m4 inside it after settled!, m5 before it.
import sys
root, which = sys.argv[1], sys.argv[2]
p = f"{root}/src/model.jl"
s = open(p).read()
line = "        restore_stepper!(model.stepper, model_state.stepper)\n"
assert s.count(line) == 1
s = s.replace(line, "")
head = """    @atomic :release model.consistent = false   # the door's first write (D-527)
    _hosted(model, k, :restore) do model      # a restore runs no component
"""
settle = """        settled!(hooks)               # the restored boundary's snapshot (§11.2, §12.6)
    end
    @atomic :release model.consistent = true
"""
assert s.count(head) == 1 and s.count(settle) == 1
if which == "m3":
    s = s.replace(settle, settle.replace("    end\n", "    end\n    restore_stepper!(model.stepper, model_state.stepper)\n"))
elif which == "m4":
    s = s.replace(settle, settle.replace("        settled!(hooks)               # the restored boundary's snapshot (§11.2, §12.6)\n",
        "        settled!(hooks)               # the restored boundary's snapshot (§11.2, §12.6)\n        restore_stepper!(model.stepper, model_state.stepper)\n"))
elif which == "m5":
    s = s.replace(head, head.replace("    _hosted(", "    restore_stepper!(model.stepper, model_state.stepper)\n    _hosted("))
open(p, "w").write(s)
print("applied", which)
