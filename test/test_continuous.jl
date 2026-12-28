# --- the continuous skeleton fixture (increment 2) ----------------------------

function continuous_skeleton()
    @testset "the loop integrates the right trajectory" begin
        # Closed-loop reference: ẋ = (A - B k C) x + B k r, integrated exactly.
        ω, ζ, k, r = 2.0, 0.1, 4.0, 0.7
        A = SMatrix{2,2}(0.0, -ω^2, 1.0, -2ζ * ω)
        B = SVector(0.0, 1.0)
        Acl = A - B * k * SVector(1.0, 0.0)'
        exact(t) = exp(Acl * t) * (Acl \ (B * k * r)) - Acl \ (B * k * r)

        sim = Simulation(feedback_model(; k, ω, ζ); h_max = 1//1000)
        init!(sim, set(u = (ref = r,)))
        run!(sim; t_end = 2.0)

        # Tolerance, never `==` (D-163): RK4 truncation dominates at ~1e-12 here.
        @test state(sim, "plant").q ≈ exact(2.0) rtol = 1e-8
        @test signal(sim, "plant", :y) ≈ exact(2.0)[1] rtol = 1e-8
        # the table is consistent at the boundary: `power` is a fresh decode
        @test signal(sim, "plant", :power) ≈
              signal(sim, "ctl", :out) * exact(2.0)[2] rtol = 1e-8
    end

    @testset "a simulation owns one executor, and it is the one the loop runs (§9.2, §9.7)" begin
        sim = Simulation(feedback_model(); h_max = 1//100)
        executor = sim.model.executor
        @test executor isa Executor{Float64}
        @test sim.model isa Model{Float64}
        @test executor.act === activation(sim.model.deployment.build, Float64)  # the activation it was compiled from
        for name in keys(executor.bodies)                     # the loop's bodies, not a re-derivation
            @test phase_bodies(sim)[name] === executor.bodies[name]
        end

        # The evaluation entry points are the executor's; the `Simulation` forms
        # delegate to the one executor it owns, buffers and all.
        init!(sim, set(u = (ref = 0.5,)))
        evaluate!(sim.model)
        ẋ = copy(executor.ẋbuf)
        fill!(executor.ẋbuf, 0.0)
        evaluate!(executor)
        @test executor.ẋbuf == ẋ
        @test allocated_bytes(evaluate!, executor) == 0
    end

    @testset "gate 1: stepping does not allocate (§9.8)" begin
        sim = Simulation(feedback_model(); h_max = 1//1000)
        init!(sim, set(u = (ref = 0.0,)))
        integrate!(sim.model, 1e-3)
        @test allocated_bytes(integrate!, sim.model, 1e-3) == 0
        evaluate!(sim.model)
        @test allocated_bytes(evaluate!, sim.model) == 0
    end

    @testset "the whole continuous path is generic over the scalar (§7.2)" begin
        dual_model = Model(feedback_model(), D8; h_max = 1//1000)
        init!(dual_model, set(u = (ref = D8(0.7),)))
        steps!(dual_model, 50)                # `run!` to 0.05
        @test state(dual_model, "plant").q isa SVector{2,D8}
        @test ForwardDiff.value(signal(dual_model, "plant", :y)) != 0.0
    end

end

# --- stage-1 returns of store fields at runtime (§5.3, D-163) -----------------
# `build.jl`'s file owns the classification; what is asserted here is what the
# cells *hold* once the loop runs them — the store's own value, at every reader.

function continuous_state_return()
    @testset "a stage-1 port returning a store field carries the store, not an integration (§5.3, D-163)" begin
        # Non-default stores first, because the probe seed already wrote the
        # declared initials into these cells: only a value the seed could not
        # have left shows that boundary zero's `ESTABLISH` round ran
        # `y_state` over the authored stores.
        seeded = Simulation(fed(Motor(1.0), "M_load"); h_max = 1//100)
        init!(seeded, combine(at("c", set(x = (ω = 3.0,), m = (running = true,))),
                              set(u = (in = 0.0,))))
        @test signal(seeded, "c", :ω) == 3.0
        @test signal(seeded, "c", :running) === true

        sim = Simulation(fed(Motor(1.0), "M_load"); h_max = 1//100)
        # A root input must be covered at `init!` (§14.6, `UninitializedInputs`),
        # and `M_load = 0` is what makes the closed form below exact.
        init!(sim, set(u = (in = 0.0,)))
        # Boundary zero's `ESTABLISH` round ran `y_state` over the
        # authored stores.
        @test signal(sim, "c", :ω) == 0.0
        @test signal(sim, "c", :running) === false

        run!(sim; t_end = 0.5)
        # `running` flips at `t = 0.1` and `M_shaft` is 1 after it, so with
        # `J = 1` and `M_load = 0` the closed form is `ω(t) = max(t − 0.1, 0)`.
        # The tolerance is RK4's over the ramp, not the semantics' — the event is
        # non-localized and `h = 1//100` places 0.1 exactly on the grid, so the
        # crossing costs no localization error of its own.
        @test signal(sim, "c", :ω) ≈ 0.4 rtol = 1e-9
        @test signal(sim, "c", :running) === true
        # Bitwise, and the one place the suite may be: the claim is that the
        # cell *is* a copy of the store at the boundary, not a second
        # integration of it (D-163's stamp exception).
        @test signal(sim, "c", :ω) == state(sim, "c").ω
        @test signal(sim, "c", :running) === modes(sim, "c").running
        # A cell is a cell: the snapshot carries this one like any other (§11.2).
        @test signal(latest(sim), "c", :ω) == state(sim, "c").ω
        @test signal(latest(sim), "c", :running) === true
    end

    @testset "a loop closed through a state-vector port integrates like the scalar one (§5.3)" begin
        # `VectorPlant` returns its whole state vector from stage 1 and
        # `StateFeedback` reads it; `feedback_model` closes the same loop through
        # `Sum` and `Gain` with `ref = 0`. Both start off the origin — at
        # `q₀ = 0` and `ref = 0` both trajectories are identically zero and the
        # comparison is vacuous.
        q₀ = SVector(1.0, 0.0)
        vector_sim = Simulation(vector_feedback_model(; k = 4.0, q₀); h_max = 1//100)
        scalar_sim = Simulation(feedback_model(; k = 4.0, q₀); h_max = 1//100)
        init!(vector_sim)
        init!(scalar_sim, set(u = (ref = 0.0,)))
        run!(vector_sim; t_end = 2.0)
        run!(scalar_sim; t_end = 2.0)
        # The same RK4 steps on the same closed loop, so this is exact agreement
        # up to the order the two right-hand sides sum their terms in.
        @test signal(vector_sim, "plant", :q) ≈ state(scalar_sim, "plant").q rtol = 1e-12
        @test state(vector_sim, "plant").q ≈ state(scalar_sim, "plant").q rtol = 1e-12
    end
end

function test_continuous()
    continuous_skeleton()
    continuous_state_return()
end
