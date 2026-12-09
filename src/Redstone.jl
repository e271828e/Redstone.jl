module Redstone

using StaticArrays, LinearAlgebra, ForwardDiff
using Base.ScopedValues: ScopedValue, with
using PrecompileTools: @setup_workload, @compile_workload

# The model layer, model.jl to linearize.jl, sits between the executor layer and
# the runtime (D-317). A file that names a `Model` in a signature comes after
# model.jl, and one that names no `Simulation` in a signature comes before sim.jl.
include("leaves.jl")
include("diagnostics.jl")
include("declare.jl")
include("assembly.jl")
include("structure.jl")
include("store.jl")
include("executor.jl")
include("build.jl")
include("readers.jl")
include("deployment.jl")
include("dataplane.jl")
include("checkpoint.jl")
include("trace.jl")
include("roster.jl")
include("bindings.jl")
include("control.jl")
include("devices.jl")
include("conditions.jl")
include("model.jl")
include("stepper.jl")
include("frame.jl")
include("trim.jl")
include("linearize.jl")
include("sim.jl")
include("show.jl")
include("descriptor.jl")
include("library.jl")
include("precompile.jl")

end # module Redstone
