# --- the library's sources (§13.7) ---------------------------------------------
# The constant, the time source, the step, the sequence and the noise, each
# built in a model and read off the snapshot. The models are built at top level,
# like the fixtures they reuse: `RealEntry` and `PinnedEntry` are
# test_build.jl's.

# A vector source of `t` into a vector integrator.
vector_source_model() =
    fed_by(Source{SVector{2, Float64}}(t -> SVector(sin(t), cos(t))), Integrator(x0 = SVector(0.0, 0.0)))

# A noise source as the root's one child `c`, under the given rates.
noise_model(noise; sample_times = (;)) = Group((; c = noise); sample_times = sample_times)

# A noise model run at `h = 1//100`: `out` read after each of `n` steps.
function noise_samples(model, n)
    sim = Simulation(model; h_max = 1//100, Δt_base = 1//100)
    init!(sim, set())
    [(step!(sim; t_plus = 1//100); signal(sim, "c")) for _ in 1:n]
end

# The mean of a sample, and its variance and kurtosis over its length.
function moments(samples)
    center = sum(samples) / length(samples)
    second = sum(sample -> (sample - center)^2, samples) / length(samples)
    fourth = sum(sample -> (sample - center)^4, samples) / length(samples)
    (mean = center, variance = second, kurtosis = fourth / second^2)
end

# A noise source driving an integrator.
noise_integrator_model() =
    Group((; n = GaussianWhiteNoise(seed = 1, σ = 1.0), i = Integrator()); local_wires = ("n/y" => "i/u",))

# A step into an integrator, which ramps from the instant the jump lands.
step_model(source; x0 = 0.0) = Group((; s = source, i = Integrator(x0 = x0)); local_wires = ("s/y" => "i/u",))

# The step's row of the events product.
step_events(model) = only(row for row in build(model).events.components if row.path == "s")

function test_library_sources()
    @testset "the stateless sources' phase bodies, at Float64 and at ServiceDual, and their quiet boundaries allocate nothing (§9.8)" begin
        for model in (fed_by(Source(sin), Integrator()), fed_by(Source(t -> 2 * sin(t)), Integrator()),
                      vector_source_model())
            sim = Simulation(model; h_max = 1//10)
            bodies_allocate_nothing(sim)
            bodies_allocate_nothing(Model(sim.model.deployment, ServiceDual))
            quiet_boundaries_allocate_nothing(sim, set())
        end
    end

    @testset "the noise models' phase bodies, at Float64 and at ServiceDual, allocate nothing (§9.8)" begin
        for model in (noise_model(GaussianWhiteNoise(seed = 42, σ = 1.0)),
                      noise_model(GaussianWhiteNoise(seed = 7, μ = SVector(1.0, -1.0), σ = SVector(1.0, 2.0))))
            @test build(model; activations = (Float64, ServiceDual)) isa Build
            sim = Simulation(model; h_max = 1//10, Δt_base = 1//10)
            bodies_allocate_nothing(sim)
            bodies_allocate_nothing(Model(sim.model.deployment, ServiceDual))
            quiet_boundaries_allocate_nothing(sim, set())
        end
    end

    @testset "the step model's phase bodies, at Float64 and at ServiceDual, and its quiet boundary allocate nothing (§9.8)" begin
        for localized in (true, false), (before, after) in ((0.0, 1.0), (SVector(0.0, 0.0), SVector(1.0, -1.0)))
            source = Step(t_step = 0.25, before = before, after = after, localized = localized)
            sim = Simulation(step_model(source; x0 = zero(before)); h_max = 1//10)
            bodies_allocate_nothing(sim)
            bodies_allocate_nothing(Model(sim.model.deployment, ServiceDual))
            quiet_boundaries_allocate_nothing(sim, set())
        end
    end

    @testset "the sequence model's phase bodies, at Float64 and at ServiceDual, and its quiet boundary allocate nothing (§9.8)" begin
        for localized in (true, false),
            levels in ((0.0, 1.0, -1.0, 2.0), (SVector(0.0, 0.0), SVector(1.0, -1.0), SVector(-1.0, 1.0), SVector(2.0, 0.0)))
            sequence = Sequence(times = (0.25, 0.45, 0.75), values = levels, localized = localized)
            sim = Simulation(step_model(sequence; x0 = zero(first(levels))); h_max = 1//10)
            bodies_allocate_nothing(sim)
            bodies_allocate_nothing(Model(sim.model.deployment, ServiceDual))
            quiet_boundaries_allocate_nothing(sim, set())
        end
    end

    @testset "the source publishes `f` at the grid time, and its output walks with the clock (§13.7, §7.2, D-312, D-313, D-600)" begin
        sim = Simulation(fed_by(Source(sin), Integrator()); h_max = 1//100)
        init!(sim, set())
        step!(sim; t_plus = 1)
        @test state(sim, "c") ≈ 1 - cos(1) atol = 1e-10
        @test signal(sim, "k") == sin(1.0)    # a stamp of the grid time at a step's end
        @test y_types(Source(sin)) == Float64
        @test typeof(Source(sin)) === Source{Float64, typeof(sin)}
        @test build(fed_by(Source(sin), Integrator()); activations = (Float64, ServiceDual)) isa Build
        vector_sim = Simulation(vector_source_model(); h_max = 1//100)
        init!(vector_sim, set())
        step!(vector_sim; t_plus = 1)
        @test isapprox(state(vector_sim, "c"), SVector(1 - cos(1), sin(1)); atol = 1e-10)
        @test build(vector_source_model(); activations = (Float64, ServiceDual)) isa Build
        start_sim = Simulation(single(Source(t -> 2t)); h_max = 1//10)
        init!(start_sim, set(); t0 = 1.0)
        @test signal(start_sim, "c") == 2.0
        # It feeds a pinned entry through a `Freeze` alone.
        feeding(source) = Group((; s = source, e = PinnedEntry()); local_wires = ("s/y" => "e/u",))
        @test only(diagnostics(failure(() -> build(feeding(Source(sin)))))) isa WalkingFaceAtFrozenEntry
        held = Group((; s = Source(sin), h = Freeze{Float64}()); local_wires = ("s/y" => "h/u",), output_wires = ("h/y" => "y",))
        @test build(feeding(held); activations = (Float64, ServiceDual)) isa Build
        # The partial of the clock reaches the output, and `drop_partials` stops it.
        for (f, slope) in ((sin, cos(0.5)), (t -> SVector(sin(t), t)[1], cos(0.5)), (t -> oftype(t, sin(drop_partials(t))), 0.0))
            model = Model(single(Source(f)), ServiceDual; h_max = 1//10)
            init!(model)
            model.executor.clock.t = _seed(0.5, 1, 1:8)
            evaluate!(model.executor)
            published = signal(model, "c")
            @test ForwardDiff.value(published) == sin(0.5) && ForwardDiff.partials(published, 1) == slope
        end
        integer_sim = Simulation(single(Source{Int}(t -> 1)); h_max = 1//10)
        init!(integer_sim, set())
        @test signal(integer_sim, "c") === 1
        @test Redstone.has_stage(y_state, Source(sin))
        @test !Redstone.has_stage(y_feedthrough, Source(sin))
    end

    @testset "the source refuses a value that is not a `V` (§9.5)" begin
        for source in (Source(t -> 1), Source(t -> 1f0), Source(t -> SVector(t, t)))
            err = failure(() -> build(single(source)))
            @test err isa DiagnosticError && only(diagnostics(err)) isa ConformanceFailure
        end
    end

    @testset "the Gaussian white noise is a pure function of its seed and tick, with the moments it claims (§7.3, §2.5, D-231, D-313)" begin
        sim = Simulation(noise_model(GaussianWhiteNoise(seed = 42, σ = 1.0)); h_max = 1//100, Δt_base = 1//100)
        init!(sim, set())
        @test signal(sim, "c") == Redstone.Library.gaussian(42, 0)
        @test Redstone.Library.gaussian(42, 0) ≈ 0.882248906222269 atol = 1e-12
        samples = [(step!(sim; t_plus = 1//100); signal(sim, "c")) for _ in 1:1000]
        @test samples == [Redstone.Library.gaussian(42, k) for k in 1:1000]
        # The store counts the ticks run, `t₀`'s included: the next sample's index.
        @test state(sim, "c") === UInt64(1001)
        sample_moments = moments(samples)
        @test abs(sample_moments.mean) < 0.1
        @test 0.9 < sqrt(sample_moments.variance) < 1.1
        # Replay reproduces the stream, and another seed is another stream.
        @test noise_samples(noise_model(GaussianWhiteNoise(seed = 42, σ = 1.0)), 10)[end] ===
              noise_samples(noise_model(GaussianWhiteNoise(seed = 42, σ = 1.0)), 10)[end]
        @test noise_samples(noise_model(GaussianWhiteNoise(seed = 43, σ = 1.0)), 10)[end] !=
              noise_samples(noise_model(GaussianWhiteNoise(seed = 42, σ = 1.0)), 10)[end]
        vector_noise = GaussianWhiteNoise(seed = 7, μ = SVector(1.0, -1.0), σ = SVector(1.0, 2.0))
        @test y_types(vector_noise) == SVector{2, Float64}
        vector_sim = Simulation(noise_model(vector_noise); h_max = 1//100, Δt_base = 1//100)
        init!(vector_sim, set())
        @test isapprox(signal(vector_sim, "c"), SVector(1.9884743323187353, -4.728511613462453); atol = 1e-12)
        # Three ticks on, `out` is sample 3, read over the sub-counters 6 and 7.
        for _ in 1:3
            step!(vector_sim; t_plus = 1//100)
        end
        @test signal(vector_sim, "c") ==
              SVector(1.0, -1.0) .+ SVector(1.0, 2.0) .* SVector(Redstone.Library.gaussian(7, 6), Redstone.Library.gaussian(7, 7))
        # A matrix is four components in column-major order: sample 3 reads the
        # sub-counters 12 to 15.
        matrix_noise = GaussianWhiteNoise(seed = 7, σ = SMatrix{2, 2}(1.0, 2.0, 3.0, 4.0))
        @test y_types(matrix_noise) == SMatrix{2, 2, Float64, 4}
        matrix_sim = Simulation(noise_model(matrix_noise); h_max = 1//100, Δt_base = 1//100)
        init!(matrix_sim, set())
        for _ in 1:3
            step!(matrix_sim; t_plus = 1//100)
        end
        @test signal(matrix_sim, "c") ==
              SMatrix{2, 2}(1.0, 2.0, 3.0, 4.0) .* SMatrix{2, 2}(ntuple(i -> Redstone.Library.gaussian(7, 11 + i), 4))
        # A scalar pairs with a vector, `μ` defaults to the scale's zero, and
        # `Float32` widens.
        @test GaussianWhiteNoise(seed = 1, σ = SVector(1.0, 2.0)) isa GaussianWhiteNoise{SVector{2, Float64}}
        @test GaussianWhiteNoise(seed = 1, σ = SVector(1.0, 2.0)).μ == SVector(0.0, 0.0)
        @test GaussianWhiteNoise(seed = 1, μ = SVector(1.0, 2.0), σ = 1.0).σ == SVector(1.0, 1.0)
        @test GaussianWhiteNoise(seed = 1, σ = 1f0) isa GaussianWhiteNoise{Float64}
        # The first output of a SplitMix64 seeded with zero.
        @test Redstone.Library.splitmix(0, 0) == 0xe220a8397b1dcdaf
        stream_moments = moments([Redstone.Library.gaussian(42, k) for k in 0:999_999])
        @test abs(stream_moments.mean) < 0.005
        @test abs(stream_moments.variance - 1) < 0.01
        @test abs(stream_moments.kurtosis - 3) < 0.05
        @test Redstone.has_stage(y_state, vector_noise)
        @test !Redstone.has_stage(y_feedthrough, vector_noise)
        @test build(noise_integrator_model(); activations = (Float64, ServiceDual)) isa Build
    end

    @testset "the noise's density form scales by the period (§7.3, §6.3)" begin
        # `psd = 4` reads `σ = 2 / sqrt(Δt)`: 20 at the base period and `sqrt(200)`
        # at twice it, where each sample is read at two base steps.
        for (rates, σ) in (((;), 20.0), ((c = Relative(2),), sqrt(200.0)))
            samples = noise_samples(noise_model(GaussianWhiteNoise(seed = 1, psd = 4.0); sample_times = rates), 20_000)
            @test abs(sqrt(moments(samples).variance) / σ - 1) < 0.03
        end
    end

    @testset "a `Constant` spells the zero contributor into either entry (§6.2, D-312)" begin
        @test y_types(Constant(0.0)) == Pinned{Float64}
        for consumer in (RealEntry(), PinnedEntry())
            model = Group((; k = Constant(0.0), e = consumer); local_wires = ("k/y" => "e/u",))
            @test build(model) isa Build
            @test build(model; activations = (Float64, ServiceDual)) isa Build
        end
    end

    @testset "the localized step jumps at the crossing (§2.3, §10.4, D-566)" begin
        sim = Simulation(step_model(Step(t_step = 0.25)); h_max = 1//10)
        init!(sim, set())
        step!(sim; t_plus = 0.2)
        @test signal(sim, "s") == 0.0 && state(sim, "i") == 0.0
        step!(sim; t_plus = 0.1)
        bracket_width = sim.model.deployment.localization_reltol * sim.model.deployment.h_max    # in time (§10.4)
        @test state(sim, "i") ≈ 0.05 atol = bracket_width
        @test signal(sim, "s") == 1.0
        @test step_events(step_model(Step(t_step = 0.25))).policies === (fire = :localized,)
    end

    @testset "the non-localized step jumps at the first boundary at or after `t_step` (§2.3, §10.4, D-566)" begin
        sim = Simulation(step_model(Step(t_step = 0.25, localized = false)); h_max = 1//10)
        init!(sim, set())
        step!(sim; t_plus = 0.2)
        @test signal(sim, "s") == 0.0
        step!(sim; t_plus = 0.1)
        @test state(sim, "i") == 0.0    # nothing lands inside the step
        @test signal(sim, "s") == 1.0
        step!(sim; t_plus = 0.1)
        @test state(sim, "i") ≈ 0.1 atol = 1e-12
        @test step_events(step_model(Step(t_step = 0.25, localized = false))).policies === (fire = :non_localized,)
    end

    @testset "a step at or before t₀ publishes `after` from boundary zero (§10.6)" begin
        for localized in (true, false), t_step in (0.0, -1.0)
            sim = Simulation(single(Step(t_step = t_step, localized = localized)); h_max = 1//10)
            init!(sim, set())
            @test modes(sim, "c") && signal(sim, "c") == 1.0
        end
    end

    @testset "the step switches a vector, and its keywords broadcast (§13.7)" begin
        @test y_types(Step(t_step = 1.0)) == Pinned{Float64}    # D-312
        source = Step(t_step = 0.25, before = SVector(0.0, 0.0), after = SVector(1.0, -1.0))
        sim = Simulation(single(source); h_max = 1//10)
        init!(sim, set())
        @test signal(sim, "c") == SVector(0.0, 0.0)
        step!(sim; t_plus = 0.3)
        @test signal(sim, "c") == SVector(1.0, -1.0)
        @test Step(t_step = 0.25, after = 2) isa Step{Float64, true}
        @test build(step_model(Step(t_step = 0.25)); activations = (Float64, ServiceDual)) isa Build
    end

    @testset "the sequence publishes its values between its breakpoints, each jump at its crossing or at the next boundary (§2.3, §10.4, D-566)" begin
        @test y_types(Sequence(times = (0.25,), values = (0.0, 1.0))) == Pinned{Float64}    # D-312
        h = 1//10
        bracket_width = Simulation(step_model(Step(t_step = 0.25)); h_max = h).model.deployment.localization_reltol * h    # in time (§10.4)
        # The values 0, 1, -1 and 2, switching at 0.25, 0.45 and 0.75: the
        # integral to 1.0 is 0.4 localized, and 0.3 from the boundaries 0.3, 0.5
        # and 0.8.
        for (localized, integral, atol) in ((true, 0.4, 3 * bracket_width), (false, 0.3, 1e-12))
            sequence = Sequence(times = (0.25, 0.45, 0.75), values = (0, 1, -1, 2), localized = localized)
            sim = Simulation(step_model(sequence); h_max = h)
            init!(sim, set())
            for (t_plus, out, passed) in ((2h, 0.0, 0), (h, 1.0, 1), (2h, -1.0, 2), (3h, 2.0, 3))
                step!(sim; t_plus = t_plus)
                @test signal(sim, "s") === out && modes(sim, "s") === passed
            end
            step!(sim; t_plus = 2h)
            @test state(sim, "i") ≈ integral atol = atol
            @test step_events(step_model(sequence)).policies === (advance = localized ? :localized : :non_localized,)
            @test build(step_model(sequence); activations = (Float64, ServiceDual, ProbeDual)) isa Build
        end
    end

    @testset "breakpoints observed at one boundary advance together: two inside one step, and those at or before t₀ (§10.4, §10.6)" begin
        h = 1//10
        bracket_width = Simulation(step_model(Step(t_step = 0.25)); h_max = h).model.deployment.localization_reltol * h    # in time (§10.4)
        # The values 0, 1 and 3, switching at 0.23 and 0.27, inside the step
        # from 0.2 to 0.3: localized, each lands at its crossing; non-localized,
        # both land on the boundary 0.3.
        for (localized, integral, atol) in ((true, 0.04 + 0.39, 2 * bracket_width), (false, 0.3, 1e-12))
            sim = Simulation(step_model(Sequence(times = (0.23, 0.27), values = (0, 1, 3), localized = localized)); h_max = h)
            init!(sim, set())
            step!(sim; t_plus = 3h)
            @test modes(sim, "s") === 2 && signal(sim, "s") === 3.0
            step!(sim; t_plus = h)
            @test state(sim, "i") ≈ integral atol = atol
        end
        # The breakpoints -1 and 0 are passed at boundary zero, and 0.5 later; a
        # lone breakpoint at t₀ is passed there too.
        for localized in (true, false)
            sim = Simulation(single(Sequence(times = (-1.0, 0.0, 0.5), values = (1, 2, 3, 4), localized = localized)); h_max = h)
            init!(sim, set())
            @test modes(sim, "c") === 2 && signal(sim, "c") === 3.0
            step!(sim; t_plus = 6h)
            @test modes(sim, "c") === 3 && signal(sim, "c") === 4.0
            at_start = Simulation(single(Sequence(times = (0.0,), values = (1, 2), localized = localized)); h_max = h)
            init!(at_start, set())
            @test modes(at_start, "c") === 1 && signal(at_start, "c") === 2.0
        end
    end

    @testset "the sequence at one breakpoint is the step, and it switches a vector (§13.7)" begin
        h = 1//10
        for localized in (true, false)
            step_sim = Simulation(step_model(Step(t_step = 0.25, localized = localized)); h_max = h)
            sequence_sim = Simulation(step_model(Sequence(times = (0.25,), values = (0.0, 1.0), localized = localized)); h_max = h)
            for sim in (step_sim, sequence_sim)
                init!(sim, set())
                step!(sim; t_plus = 5h)
            end
            @test state(sequence_sim, "i") === state(step_sim, "i")
        end
        sequence = Sequence(times = (0.25, 0.45), values = (SVector(0, 0), SVector(1.0, -1.0), SVector(2, 3)))
        @test y_types(sequence) == Pinned{SVector{2, Float64}}
        sim = Simulation(single(sequence); h_max = h)
        init!(sim, set())
        @test signal(sim, "c") === SVector(0.0, 0.0)
        for (t_plus, out) in ((3h, SVector(1.0, -1.0)), (2h, SVector(2.0, 3.0)))
            step!(sim; t_plus = t_plus)
            @test signal(sim, "c") === out
        end
        @test build(single(sequence); activations = (Float64, ServiceDual, ProbeDual)) isa Build
    end
end
