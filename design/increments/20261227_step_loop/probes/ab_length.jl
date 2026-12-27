# The new tree's own comparison: the step's length as shipped against the plain
# difference of its two clocks, over the cases of bits_run.jl. Run with TREE = the new tree.
include(joinpath(@__DIR__, "bits.jl"))
ENV["CASES"] = "4000"
@eval Rs @inline _fixed_length(clock::Clock, position::Position, t_end) = _seconds(t_end - clock.t)
include(joinpath(@__DIR__, "bits_run.jl"))
