# What docs/make.jl would do: one descriptor per chapter, by one plain JSON call.
push!(LOAD_PATH, joinpath(ARGS[1], "test"))   # JSON, from the workspace's test project
import JSON
import Redstone: build, Deployment, descriptor
import RedstoneExamples: Longitudinal
deployment = Deployment(build(Longitudinal()); Δt_frame = 1//100)
open(io -> JSON.json(io, descriptor(deployment)), ARGS[2], "w")
println(filesize(ARGS[2]), " bytes")
