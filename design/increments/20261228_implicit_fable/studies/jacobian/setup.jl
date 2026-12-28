using Pkg
W="/Users/miguel/.julia/dev/Redstone.jl-worktrees/implicit_fable"
Pkg.activate(joinpath(@__DIR__,"env"))
Pkg.develop([PackageSpec(path=W), PackageSpec(path=joinpath(W,"examples"))])
Pkg.add(["BenchmarkTools","ForwardDiff","StaticArrays","LinearAlgebra"])
Pkg.precompile()
