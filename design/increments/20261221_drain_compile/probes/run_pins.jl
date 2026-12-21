# The two pins, in one process. ARGS "replay" runs the replay loop's tests alone.
include(joinpath(pwd(), "test", "RedstoneTests.jl"))
using Test
@testset "pins" begin
    "replay" in ARGS || RedstoneTests.test_roster()
    RedstoneTests.trace_replay_loop()
end
