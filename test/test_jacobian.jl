# --- the state Jacobian in mid-run (§10.2, §14.10) --------------------------------
# A backend's Jacobian is `linearize`'s `A`, from a scratch that the run keeps in step.
# The oracle builds its scratch anew at each call, and so shares none of the copies.

@enum Gait STANCE SWING

# A discrete source of one held leaf of each kind a table keeps, each new at every tick.
struct Metronome <: AbstractComponent end
s_init(::Metronome) = (n = 0,)
y_types(::Metronome) = (level = Float64, odd = Bool, count = Int, gait = Gait)
y_state(::Metronome, (; s)) = (level = 0.3 * s.n, odd = isodd(s.n), count = s.n, gait = isodd(s.n) ? SWING : STANCE)
s_update(::Metronome, (; s)) = (n = s.n + 1,)

# A discrete reader, which freezes the root input it shares with a continuous consumer.
struct Sampler <: AbstractComponent end
s_init(::Sampler) = (last = 0.0,)
u_types(::Sampler) = (r = Float64,)
s_update(::Sampler, (; u)) = (last = u.r,)

# A flow whose Jacobian has one entry for each value that a boundary can change, so a
# stale one shows in its own entry: `x[1]`'s row reads the six inputs, one a column, and
# `x[2]`'s the two modes, the clock and the state. Ten states take two seeded passes.
# The event toggles both modes where `x[1]` rises through 0.5.
struct Everything <: AbstractComponent end
x_init(::Everything) = SVector(0.0, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1.0)
m_init(::Everything) = (gain = 1.0, open = false)
u_types(::Everything) = (drive = Float64, frozen = Float64, level = Float64, odd = Bool, count = Int, gait = Gait)
y_types(::Everything) = (first = Float64,)
y_state(::Everything, (; x)) = (first = x[1],)
function x_deriv(::Everything, (; x, m, u, t))
    row₁ = 2.0 + u.drive * x[2] + u.frozen * x[3] + u.level * x[4] + (u.odd ? 2.0 : 3.0) * x[5] +
           u.count * x[6] + (u.gait === STANCE ? 4.0 : 5.0) * x[7]
    row₂ = m.gain * x[8] + (m.open ? 1.5 : 2.5) * x[9] + sin(t) * x[10] - x[2]^3
    vcat(SVector(row₁, row₂), SVector(ntuple(i -> -x[i+2] * x[i+1], Val(8))))
end
everything_guard(::Everything, (; x)) = x[1] - 0.5
everything_handler(::Everything, (; m)) = (m = (gain = m.gain + 1.0, open = !m.open),)
state_events(::Everything) =
    (toggle = StateEvent(everything_guard, everything_handler; localized = true),)

everything_rig() = Group((; c = Everything(), beat = Metronome(), tap = Sampler());
    input_wires = ("drive" => "c/drive", "frozen" => ("c/frozen", "tap/r")),
    local_wires = ("beat/level" => "c/level", "beat/odd" => "c/odd", "beat/count" => "c/count",
                   "beat/gait" => "c/gait"))
everything_deployment() = Deployment(everything_rig(); h_max = 1//20, Δt_base = 1//10)
everything_taps() = taps(x = NamedTuple(Symbol(:x, i) => get_state("c", "x[$i]") for i in 1:10))
start_values(T = Float64) = set(u = (drive = T(0.7), frozen = 0.4))

# A discrete source of a cell with several leaves of one kind and of one with leaves of
# two kinds, each new at every tick.
const Mixture = @NamedTuple{first::Float64, on::Bool, last::Float64}
struct Palette <: AbstractComponent end
s_init(::Palette) = (n = 0,)
y_types(::Palette) = (gains = SVector{3,Float64}, mixture = Mixture)
y_state(::Palette, (; s)) = (gains = SVector(1.0, 2.0, 3.0) .+ 10s.n,
                             mixture = (first = 4.0 + 10s.n, on = isodd(s.n), last = 5.0 + 10s.n))
s_update(::Palette, (; s)) = (n = s.n + 1,)

# A linear flow whose Jacobian has one entry for each leaf of those cells and of a vector
# root input, and one for its mode.
struct Blend <: AbstractComponent end
x_init(::Blend) = zero(SVector{6,Float64})
m_init(::Blend) = (gear = 1.0,)
u_types(::Blend) = (gains = SVector{3,Float64}, mixture = Mixture, aim = SVector{2,Float64})
y_types(::Blend) = Float64
y_state(::Blend, (; x)) = x[1]
x_deriv(::Blend, (; x, m, u)) =
    SVector(u.gains[1] * x[1] + u.gains[2] * x[2] + u.gains[3] * x[3] + u.mixture.first * x[4] +
            (u.mixture.on ? 6.0 : 7.0) * x[5] + u.mixture.last * x[6],
            u.aim[1] * x[1] + u.aim[2] * x[2] + m.gear * x[3], -x[3], -x[4], -x[5], -x[6])
blend_rig() = Group((; palette = Palette(), a = Blend(), b = Blend());
    input_wires = ("aim" => ("a/aim", "b/aim"),),
    local_wires = ("palette/gains" => "a/gains", "palette/gains" => "b/gains",
                   "palette/mixture" => "a/mixture", "palette/mixture" => "b/mixture"))

# A state whose flow has no derivative where `edge` puts it, and throws below.
struct Brink <: AbstractComponent end
x_init(::Brink) = 1.0
y_types(::Brink) = Float64
y_state(::Brink, (; x)) = x
x_deriv(::Brink, (; x)) = x > 0 ? -x : throw(DomainError(ForwardDiff.value(x), "below the brink"))

function test_jacobian()
    @testset "the Jacobian equals `linearize`'s `A` to the bit from boundary zero through ticks, a drain, an event, an overlay and a restore (§10.2, §14.10, D-595)" begin
        sim = Simulation(everything_deployment())
        (; deployment, executor) = sim.model
        jacobian = StateJacobian(deployment, executor)      # one plan, for the whole run
        in_step() = copy(state_jacobian!(jacobian, executor)) == linearize(sim, everything_taps()).A
        init!(sim, start_values())
        @test in_step()
        start = copy(jacobian.matrix)
        @test start[1, 2:7] == [0.7, 0.4, 0.0, 3.0, 0.0, 4.0]
        step!(sim; steps = 2)
        @test in_step() && sim.model.executor.clock.t == 0.1
        @test jacobian.matrix[1, 4:7] == [0.3, 2.0, 1.0, 5.0]       # the tick's four cells
        # off the boundary a tick wrote, at a clock and a state of its own
        step!(sim)
        @test in_step()
        # a drain writes both kinds of root input
        stage!(sim, "drive" => -1.5); stage!(sim, "frozen" => 2.5)
        step!(sim)
        @test in_step() && jacobian.matrix[1, 2:3] == [-1.5, 2.5]
        # the event toggles the modes
        step!(sim; t_until = 0.6)
        @test modes(sim, "c") == (gain = 2.0, open = true)
        @test in_step() && jacobian.matrix[2, 8:9] == [2.0, 1.5]
        cp = checkpoint(sim)
        overlay!(sim, at("c", set(m = (gain = 7.0,), x = SVector{10}(range(0.1, 0.4; length = 10)...))))
        @test in_step() && jacobian.matrix[2, 8] == 7.0
        restore!(sim, cp)
        @test in_step() && jacobian.matrix[2, 8] == 2.0
    end

    @testset "the Jacobian follows every leaf of a vector and of a mixed cell, and every component that shares a mode type (§9.4, §10.2, D-595)" begin
        model = Model(blend_rig(); h_max = 1//20, Δt_base = 1//10)
        jacobian = StateJacobian(model.deployment, model.executor)
        init!(model, combine(set(u = (aim = SVector(8.0, 9.0),)),
                             at("a", set(m = (gear = 2.0,))), at("b", set(m = (gear = 3.0,)))))
        # the two flows' first two rows, over their own six states
        rows() = (state_jacobian!(jacobian, model.executor); (jacobian.matrix[1:2, 1:6], jacobian.matrix[7:8, 7:12]))
        expected(first_row, gear) = [first_row'; 8.0 9.0 gear 0.0 0.0 0.0]
        @test rows() == (expected([1.0, 2.0, 3.0, 4.0, 7.0, 5.0], 2.0), expected([1.0, 2.0, 3.0, 4.0, 7.0, 5.0], 3.0))
        steps!(model, 2)
        @test rows() == (expected([11.0, 12.0, 13.0, 14.0, 6.0, 15.0], 2.0), expected([11.0, 12.0, 13.0, 14.0, 6.0, 15.0], 3.0))
    end

    @testset "a model at a `Dual`, the service's or another, has the Jacobian of its values (§9.4, §14.10, D-595, D-598)" begin
        deployment = everything_deployment()
        nominal = Model(deployment)
        init!(nominal, start_values())
        reference = state_jacobian!(StateJacobian(deployment, nominal.executor), nominal.executor)
        for T in (ServiceDual, D8, ForwardDiff.Dual{Nothing,D8,2})
            model = Model(deployment, T)
            init!(model, start_values(T))
            jacobian = StateJacobian(deployment, model.executor)
            @test state_jacobian!(jacobian, model.executor) == reference
            # partials on the state and a root input change nothing
            seed(value) = T(value) + ForwardDiff.Dual{ForwardDiff.tagtype(T)}(zero(ForwardDiff.valtype(T)),
                ntuple(_ -> one(ForwardDiff.valtype(T)), ForwardDiff.npartials(T))...)
            init!(model, start_values(seed))
            map!(seed, model.executor.xbuf, model.executor.xbuf)
            @test state_jacobian!(jacobian, model.executor) == reference
        end
    end

    @testset "the Jacobian leaves the model as it was and allocates nothing, at Float64 and at ServiceDual (§9.8, §10.2, D-595)" begin
        deployment = everything_deployment()
        for T in (Float64, ServiceDual)
            model = Model(deployment, T)
            init!(model, start_values(T))
            steps!(model, 3)
            (; executor) = model
            jacobian = StateJacobian(deployment, executor)
            state_jacobian!(jacobian, executor)
            before = checkpoint(model)
            ẋ = copy(executor.ẋbuf)
            @test allocated_bytes(state_jacobian!, jacobian, executor) == 0
            after = checkpoint(model)
            @test after.x == before.x && after.m == before.m && after.t === before.t && executor.ẋbuf == ẋ
            @test all(isequal(a, b) for (a, b) in zip(after.table.blocks, before.table.blocks))
        end
    end

    @testset "a throw in the scratch is framed at its component by the model's cursor (§13.4, D-595)" begin
        rig = Group((; a = Expo(-1.0), b = Brink()))
        model = Model(rig; h_max = 1//10)
        jacobian = StateJacobian(model.deployment, model.executor)
        model.executor.xbuf[2] = -1.0
        @test_throws DomainError state_jacobian!(jacobian, model.executor)
        (; cursor) = model.executor
        @test (cursor.comp, Redstone._fn_name(cursor.fn)) == (2, :x_deriv)
    end
end
