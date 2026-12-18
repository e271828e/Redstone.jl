#!/usr/bin/env python3
# The fixer's mutants, applied to <root>/src/sim.jl; restore from sim.jl.fixed.
#   default_ctors  the reviewer's, adapted: no inner constructor, Julia's default
#                  ones return, and an outer keyword method builds Simulation{M,ST}
#   positional     the positional Simulation(model, control, run) restored
import sys
root, which = sys.argv[1], sys.argv[2]
p = f"{root}/src/sim.jl"
s = open(p).read()
start = s.index("    # The only method that builds a simulation, so each one claims its model\n")
end_ = s.index("    end\nend\n", start) + len("    end\n")
inner = s[start:end_]
if which == "default_ctors":
    s = s.replace(inner, "")
    body = inner.split("\n", 3)[3]                       # after the comment and signature
    body = body.replace("        new{M,ST}(model,", "        Simulation{M,ST}(model,")
    body = body.replace("                  Control(", "                         Control(")
    body = "\n".join(l[4:] if l.startswith("    ") else l for l in body.split("\n"))
    outer = "function Simulation(model::M; join_timeout = 5.0) where {M<:Model{Float64}}\n" + body
    assert s.count("\"\"\"\nSimulation(::Model{Float64})\n") == 1
    s = s.replace("\"\"\"\nSimulation(::Model{Float64})\n", "\"\"\"\n" + outer)
elif which == "positional":
    extra = ("    function Simulation(model::M, control::Control, run::Run) where {M<:Model{Float64}}\n"
             "        ST = typeof(model.exec.table)\n"
             "        new{M,ST}(model, DataPlane{ST}(model.exec.act.layout), control, run)\n"
             "    end\n")
    s = s.replace(inner, inner + extra)
else:
    sys.exit(f"unknown mutant {which}")
open(p, "w").write(s)
print("applied", which)
