module Redstone

using StaticArrays, LinearAlgebra, ForwardDiff
import Mmap
using Base.ScopedValues: ScopedValue, with
using PrecompileTools: @setup_workload, @compile_workload

# model.jl to linearize.jl are the model layer (D-317). A file in it names no
# `Simulation` in a signature, so it comes before sim.jl.
include("diagnostics.jl")
include("leaves.jl")
include("declare.jl")
include("assembly.jl")
include("structure.jl")
include("table.jl")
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
include("jacobian.jl")
include("stepper.jl")
include("rosenbrock.jl")
include("step.jl")
include("trim.jl")
include("linearize.jl")
include("sim.jl")
include("show.jl")
include("descriptor.jl")
include("library.jl")
include("precompile.jl")

end # module Redstone
