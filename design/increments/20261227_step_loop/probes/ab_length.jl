# The new tree's own comparison: the step's length as shipped against the plain
# difference of its two clocks, over the cases of bits_run.jl. From the repo's root:
#   TREE=$PWD JULIA_LOAD_PATH="@:@stdlib" julia --startup-file=no --project=test <this file> <output>
# and compare its lines with those of bits_run.jl under CASES=4000.
include(joinpath(@__DIR__, "bits.jl"))
ENV["CASES"] = "4000"
@eval Rs @inline _fixed_length(clock::Clock, position::Position) =
    _seconds(_step_end(clock, position) - clock.t)
include(joinpath(@__DIR__, "bits_run.jl"))
