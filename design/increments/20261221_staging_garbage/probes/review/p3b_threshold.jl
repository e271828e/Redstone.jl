# p3b_threshold.jl: the width at which `_value_offsets` starts to allocate, the
# type held in a tuple so it is no argument of the measured call.
#   JULIA_LOAD_PATH="@" julia --project=test --startup-file=no ../review/p3b_threshold.jl
module P3b
include(joinpath(pwd(), "test", "repl.jl"))
using Test
include(joinpath(pwd(), "test", "utils.jl"))
lay = (NTuple{300,Float64}, 8)
f3(lay, positions) = Redstone._value_offsets(lay[1], lay[2], positions)
for n in (32, 64, 96, 100, 128, 150, 192, 256, 300)
    positions = ntuple(identity, n)
    f3(lay, positions)
    println(n, ": ", allocated_bytes(f3, lay, positions), " B")
end
end
