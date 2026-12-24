# The test that would have caught it, on any tree: `julia --project=<tree>/test firstuse_test.jl <tree>`.
using Test
include(joinpath(ARGS[1], "test", "RedstoneTests.jl"))
@eval RedstoneTests begin
    # Samples the process's compile time at every boundary, its first at boundary zero.
    const COMPILE_NS = UInt64[]
    struct CompileSampler <: AbstractComponent end
    x_init(::CompileSampler) = (q = 0.0,)
    y_types(::CompileSampler) = (q = Float64,)
    y_state(::CompileSampler, (; x)) = (q = x.q,)
    x_deriv(::CompileSampler, _) = (push!(COMPILE_NS, Base.cumulative_compile_time_ns()[1]); (q = 1.0,))
    struct LateTrip{G} <: AbstractComponent end
    x_init(::LateTrip) = (q = -0.35,)
    m_init(::LateTrip) = (n = 0,)
    y_types(::LateTrip) = (n = Int,)
    y_state(::LateTrip, (; m)) = (n = m.n,)
    x_deriv(::LateTrip, _) = (q = 1.0,)
    trip(_, (; x, m)) = (x = (q = x.q - 10.0,), m = (n = m.n + 1,))
    state_events(::LateTrip{Bool}) = (trip = StateEvent((_, (; x)) -> x.q >= 0.0, trip),)
    state_events(::LateTrip{Float64}) = (trip = StateEvent((_, (; x)) -> x.q, trip),)
    function test_first_use()
        @testset "a door compiles every chunk the loop calls, so no frame of the first run compiles, a first event's included (§9.7, D-544)" begin
            for G in (Bool, Float64)
                sim = Simulation(Group((; late = LateTrip{G}(), sampler = CompileSampler())); Δt_frame = 1//10)
                Base.cumulative_compile_timing(true)
                init!(sim)
                isdefined(Redstone, :_run_chunk) && (counts = specialization_counts((Redstone._run_chunk,)))
                empty!(COMPILE_NS); run!(sim; t_end = 1.0)
                Base.cumulative_compile_timing(false)
                @test modes(sim, "late").n == 1
                @test first(COMPILE_NS) == last(COMPILE_NS)
                isdefined(Redstone, :_run_chunk) && @test specialization_counts((Redstone._run_chunk,)) == counts
            end
        end
    end
end
RedstoneTests.test_first_use()
