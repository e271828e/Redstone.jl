# Loads the worktree named by WT (its test project is the active one) with the suite's fixtures.
using Test, StaticArrays, LinearAlgebra, ForwardDiff, Redstone
const WT = ENV["WT"]
const TDIR = joinpath(WT, "test")
include(joinpath(TDIR, "imports.jl")); include(joinpath(TDIR, "fixtures.jl")); include(joinpath(TDIR, "utils.jl"))
const R = Redstone
