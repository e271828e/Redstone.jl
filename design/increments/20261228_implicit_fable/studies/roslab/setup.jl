using Pkg
Pkg.activate(joinpath(@__DIR__, "env"))
Pkg.add(["OrdinaryDiffEq", "OrdinaryDiffEqRosenbrock", "OrdinaryDiffEqFIRK", "ForwardDiff", "StaticArrays"])
Pkg.status()
