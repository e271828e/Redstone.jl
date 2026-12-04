# The renderings the new assertions pin, printed whole.
module F02
const WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_fix/test"
include(joinpath(WT, "repl.jl"))
using Test
include(joinpath(WT, "utils.jl"))
import Redstone: message
println(message(TapResolution(label = :r, selector = "get_output(\"a/b\", :pose)", reason = :vector_tap,
                              tap = :y, path = "a/b", field = :pose, declared = Pose3)))
println(message(MissingProbeValue(face = :pilot, declared = ComplexF64, reason = :wrong_type,
                                  inner = ComplexF64, observed = Float64)))
println(message(ConformanceFailure(path = "a/b", what = "y_state", reason = :field_type, shape = :ports,
                                   field = :terrain, observed = OffsetField{Float64},
                                   declared = OffsetField{D8}, activation = D8)))
println(message(ConformanceFailure(path = "a/b", what = "y_state", reason = :field_type, shape = :ports,
                                   field = :q, observed = D8, declared = Float64, activation = D8)))
println(message(IllegalPortType(path = "a/b", site = :port, name = :y, declared = Char,
                                reason = :primitive, position = "")))
end
