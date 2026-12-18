#!/usr/bin/env python3
# Mutants of the folded constructor at 727b8ba1, applied to <root>/src/sim.jl.
#   default_ctors2      no inner constructor: the checked body becomes an outer
#                       keyword method, Julia's default constructors return
#   positional_restored a second inner method Simulation(model, control, run)
#   claim_dropped       the compare-and-swap that claims the model goes
#   claim_after_new     the compare-and-swap runs after `new`
import sys
root, which = sys.argv[1], sys.argv[2]
p = f"{root}/src/sim.jl"
s = open(p).read()
def sub(old, new):
    global s
    assert s.count(old) == 1, (which, old)
    s = s.replace(old, new)
start = s.index("    # The only method that builds a simulation")
end = s.index("    end\nend\n", start) + len("    end\n")
inner = s[start:end]
cas = ("        (@atomicreplace model.claimed false => true).success ||\n"
       "            throw(DiagnosticError(ArgumentInvalid(call = :Simulation, reason = :claimed,\n"
       "                                                  argument = :model)))\n")
newcall = ("        new{M,ST}(model, DataPlane{ST}(model.exec.act.layout),\n"
           "                  Control(Float64(join_timeout)), run)\n")
if which == "default_ctors2":
    s = s[:start] + s[end:]
    outer = inner.replace("new{M,ST}(", "Simulation{M,ST}(")
    sub("\nSimulation(::Model{Float64})\n", "\n" + outer)
elif which == "positional_restored":
    sub(inner, inner + "    Simulation(model::M, control::Control, run::Run) where {M<:Model{Float64}} =\n"
        "        new{M,typeof(model.exec.table)}(model, DataPlane{typeof(model.exec.table)}(model.exec.act.layout), control, run)\n")
elif which == "claim_dropped":
    sub(cas, "")
elif which == "claim_after_new":
    sub(cas, "")
    sub(newcall, "        sim = " + newcall.lstrip() + cas + "        sim\n")
else:
    sys.exit(f"unknown mutant {which}")
open(p, "w").write(s)
print("applied", which)
