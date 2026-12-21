# The two pins alone, in one process: julia --project=test --startup-file=no run_pins.jl
include(joinpath(pwd(), "test", "RedstoneTests.jl"))
using Test
@testset "pins" begin
    RedstoneTests.test_roster()
    RedstoneTests.trace_replay_loop()
end
