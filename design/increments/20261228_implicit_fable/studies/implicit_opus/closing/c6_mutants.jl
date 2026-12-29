# the suite's `implicit` file with the time not displaced, then with my cure
using Redstone, ForwardDiff
include("c6_override.jl")
include(joinpath(pwd(),"test","RedstoneTests.jl"))
TD[]=parse(Float64,ARGS[1]); SPREAD[]=ARGS[2]=="spread"
RedstoneTests.runonly("implicit")
