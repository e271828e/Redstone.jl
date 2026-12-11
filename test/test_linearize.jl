# --- the linearization service (§14.10; increment 54) ------------------------------
# The tap set, its collecting resolution with the four tap refusals, the seeded
# passes of `width` directions over D-213's two-half scratch world, and the
# returned value checked against the closed forms. The fixtures live at top
# level for `code_rules.md`'s local-scope reason; `PEND_G_L` and `PEND_C` are
# test_trim.jl's, `resume_condition` test_lifecycle.jl's, `LeafPose`
# test_readers.jl's, `ClockStamp` test_build.jl's, `StrictPair` test_conditions.jl's.

# The labeled form's testsets at the end of the file: once the suite loads
# ComponentArrays, its extension is loaded for every file, so the testsets
# above never call `labeled` (D-475).
using ComponentArrays: ComponentMatrix, ComponentVector

# The walkthrough's model: a sum of two root inputs drives the pendulum's
# torque, and two faces leave the root, one of them the sum's feedthrough.
lin_pend() = Group((; s = Sum(), c = Pendulum()); local_wires = ("s/e" => "c/u",),
                   input_wires = ("τ" => "s/a", "d" => "s/b"),
                   output_wires = ("c/θ" => "θ", "s/e" => "u_eff"))
lin_point(θ = 0.3) = combine(at("c", condition(Pendulum(); θ = θ)),
                             set(u = (τ = PEND_G_L * sin(θ), d = 0.0)))
# The same model at any state `x = [θ, ω]` and root input `u = [τ, d]`, in the
# taps' order, for the difference quotients.
lin_point_at(x, u) = combine(at("c", condition(Pendulum(); θ = x[1], ω = x[2])),
                             set(u = (τ = u[1], d = u[2])))
lin_taps() = taps(x = (θ = get_state("c", :θ), ω = get_state("c", :ω)),
                  u = (τ = get_input("", :τ), d = get_input("", :d)),
                  y = (θ = get_output("", :θ), u_eff = get_output("", :u_eff)))

# The same model initialized at its trim point, for the refusals that need a
# legal call around them.
lin_pend_sim() = (sim = Simulation(lin_pend(); Δt_frame = 1//10); init!(sim, lin_point()); sim)

# A vector state, a vector root input and a vector face, closed through
# `u = -k·qin₁`.
lin_vector() = Group((; p = VectorPlant(), fb = StateFeedback(2.0));
                     local_wires = ("fb/u" => "p/u",), input_wires = ("qin" => "fb/q",),
                     output_wires = ("p/q" => "q", "p/power" => "power"))
lin_vector_point() = combine(at("p", set(x = (q = SVector(0.1, 0.2),))),
                             set(u = (qin = SVector(0.5, 0.0),)))

# A root input whose one consumer declares its entry `Pinned`.
lin_pinned() = Group((; g = PinnedGain(), c = Pendulum());
                     local_wires = ("g/out" => "c/u",), input_wires = ("τ" => "g/e",))

# An accumulator whose update alone reads its pinned input `e`, marked
# `NoFeedthrough` over the pin, and its output `x + a` driving the pendulum.
struct MarkedPinnedSum <: AbstractComponent end
x_init(::MarkedPinnedSum) = 0.0
u_types(::MarkedPinnedSum) = (a = Float64, e = NoFeedthrough{Pinned{Float64}})
y_types(::MarkedPinnedSum) = Float64
y_feedthrough(::MarkedPinnedSum, (; x, u)) = x + u.a
x_deriv(::MarkedPinnedSum, (; u)) = u.e
lin_marked_pinned() = Group((; g = MarkedPinnedSum(), c = Pendulum());
                            local_wires = ("g/y" => "c/u",), input_wires = ("free" => "g/a", "τ" => "g/e"))

# The pendulum's torque held by a discrete producer: `sampled_pend` again.
lin_sampled() = Group((; ctl = DiscreteAccumulator(1.0), c = Pendulum());
                      local_wires = ("ctl/u" => "c/u",), input_wires = ("in" => "ctl/e",))
lin_sampled_point() = combine(at("ctl", set(s = (acc = 4.0,))),
                              at("c", condition(Pendulum(); θ = asin(4.0 / PEND_G_L))),
                              set(u = (in = 0.0,)))

# The pendulum's closed form at θ₀, the walkthrough's section 2.
lin_closed_A(θ = 0.3) = [0 1; -PEND_G_L*cos(θ) -PEND_C]

# A root input whose type has no walked type (§8.2): a `FieldVector`, a struct
# to the selectors (D-507), whose bound refuses every scalar but a float, kept
# at `Float64` by its consumer's `Pinned`. A `UnionAll`, so the `Dual` sweep
# never sees it.
struct BoundedPair{T<:AbstractFloat} <: FieldVector{2,T}
    v::T
    w::T
end
probe_value(::Type{BoundedPair{Float64}}) = BoundedPair(1.0, 1.0)
struct Decaying{P} <: AbstractComponent end
x_init(::Decaying) = (x = 1.0,)
u_types(::Decaying{P}) where {P} = (k = Pinned{P},)
y_types(::Decaying) = (y = Float64,)
y_state(::Decaying, (; x)) = (y = x.x,)
x_deriv(::Decaying, (; x, u)) = (x = -u.k[1] * x.x,)

# A `FieldVector` whose constructor counts its calls at a `Dual`, and a consumer
# whose entry walks: the store lifts the root input with no constructor. Both
# `UnionAll`s, so the `Dual` sweep never sees them.
const DUAL_CONSTRUCTIONS = Ref(0)
struct CountedPair{T} <: FieldVector{2,T}
    a::T
    b::T
    function CountedPair{T}(a, b) where {T}
        T <: ForwardDiff.Dual && (DUAL_CONSTRUCTIONS[] += 1)
        new{T}(a, b)
    end
end
CountedPair(a::T, b::T) where {T} = CountedPair{T}(a, b)
probe_value(::Type{CountedPair{Float64}}) = CountedPair(1.0, 0.0)
struct Drifting{P} <: AbstractComponent end
x_init(::Drifting) = (x = 1.0,)
u_types(::Drifting{P}) where {P} = (k = P,)
y_types(::Drifting) = (y = Float64,)
y_state(::Drifting, (; x)) = (y = x.x,)
x_deriv(::Drifting, (; x, u)) = (x = u.k.b - u.k.a * x.x,)

# A continuous component whose derivative reads the clock, `q̇ = -t·q² + u`, so
# a linearization at the wrong time reads another slope.
struct TimedDecay <: AbstractComponent end
x_init(::TimedDecay) = (q = 1.0,)
u_types(::TimedDecay) = (u = Float64,)
y_types(::TimedDecay) = (q = Float64,)
y_state(::TimedDecay, (; x)) = (q = x.q,)
x_deriv(::TimedDecay, (; x, u, t)) = (q = -t * x.q^2 + u.u,)

# A matrix state, `ṁ = M·m` with `M = [-1 0; 0.5 -2]`, so
# `∂ṁ[i,j]/∂m[k,l] = M[i,k]·δ(j,l)`: a tap's column shows which entry it seeded.
struct MatrixDecay <: AbstractComponent end
x_init(::MatrixDecay) = (m = SMatrix{2,2}(1.0, 2.0, 3.0, 4.0),)
y_types(::MatrixDecay) = (m11 = Float64,)
y_state(::MatrixDecay, (; x)) = (m11 = x.m[1, 1],)
x_deriv(::MatrixDecay, (; x)) = (m = SMatrix{2,2}(-1.0, 0.5, 0.0, -2.0) * x.m,)

# A consumer of a struct-typed root input, for the `u` list's `.name` step.
struct PoseConsumer <: AbstractComponent end
x_init(::PoseConsumer) = (q = 0.0,)
u_types(::PoseConsumer) = (pose = LeafPose{Float64},)
y_types(::PoseConsumer) = (q = Float64,)
y_state(::PoseConsumer, (; x)) = (q = x.q,)
x_deriv(::PoseConsumer, (; x, u)) = (q = u.pose.v[1] - x.q,)

# A consumer of a matrix root input, `q̇ = 2·w[1,2] + 5·w[2,1] − q`, so a tap's
# `B` column shows which entry it seeded.
struct MatrixConsumer <: AbstractComponent end
x_init(::MatrixConsumer) = (q = 0.0,)
u_types(::MatrixConsumer) = (w = SMatrix{2,2,Float64,4},)
y_types(::MatrixConsumer) = (q = Float64,)
y_state(::MatrixConsumer, (; x)) = (q = x.q,)
x_deriv(::MatrixConsumer, (; x, u)) = (q = 2.0 * u.w[1, 2] + 5.0 * u.w[2, 1] - x.q,)

# A root input holding a struct inside a struct, a tuple, a `NamedTuple` and a
# `FieldVector`, read by a consumer whose rate weighs one leaf of each by its own
# coefficient, so a seed's `B` column shows which slot it entered (§14.10).
struct DeepInput{T}
    pose::LeafPose{T}
    t::Tuple{T,T}
    nt::NamedTuple{(:a, :b),Tuple{T,T}}
    fv::CountedPair{T}
end
probe_value(::Type{DeepInput{Float64}}) =
    DeepInput(probe_value(LeafPose{Float64}), (0.0, 0.0), (a = 0.0, b = 0.0), CountedPair(0.0, 0.0))
deep_input() = DeepInput(LeafPose(SVector(1.0, 2.0, 3.0), SMatrix{2,2}(4.0, 5.0, 6.0, 7.0)),
                         (8.0, 9.0), (a = 10.0, b = 11.0), CountedPair(12.0, 13.0))
struct DeepConsumer <: AbstractComponent end
x_init(::DeepConsumer) = (q = 0.0,)
u_types(::DeepConsumer) = (deep = DeepInput{Float64},)
y_types(::DeepConsumer) = (q = Float64,)
y_state(::DeepConsumer, (; x)) = (q = x.q,)
x_deriv(::DeepConsumer, (; x, u)) =
    (q = 2 * u.deep.pose.v[2] + 3 * u.deep.pose.m[1, 2] + 5 * u.deep.t[2] + 7 * u.deep.nt.b +
         11 * u.deep.fv.a - x.q,)

# A normalizing `FieldVector`, s01_read_effects' case, and a pass-through of its
# components: a seed that ran its constructor would project the direction, so
# the `D` block would be no identity (§14.10, D-507).
struct UnitTriple{T} <: FieldVector{3,T}
    a::T
    b::T
    c::T
    function UnitTriple{T}(a, b, c) where {T}
        m = sqrt(a^2 + b^2 + c^2)
        new{T}(a / m, b / m, c / m)
    end
end
UnitTriple(a::T, b::T, c::T) where {T} = UnitTriple{T}(a, b, c)
StaticArrays.similar_type(::Type{<:UnitTriple}, ::Type{T}, ::Size{(3,)}) where {T} = UnitTriple{T}
probe_value(::Type{UnitTriple{Float64}}) = UnitTriple(1.0, 0.0, 0.0)
struct TripleReader <: AbstractComponent end
x_init(::TripleReader) = nothing
u_types(::TripleReader) = (v = UnitTriple{Float64},)
y_types(::TripleReader) = (a = Float64, b = Float64, c = Float64)
y_feedthrough(::TripleReader, (; u)) = (a = u.v.a, b = u.v.b, c = u.v.c)

# A parametric struct with a field fixed at `Float64` and one at `Float32`, and
# `test_leaves.jl`'s `UnitFV`, whose `Float64` fields no type parameter carries:
# leaves that do not follow the scalar, or are no `Float64` (§14.10).
struct FixedField{T}
    v::T
    c::Float64
    s::Float32
end
probe_value(::Type{FixedField{Float64}}) = FixedField(0.0, 0.0, 0.0f0)
probe_value(::Type{UnitFV}) = UnitFV()
struct HeldReader{P} <: AbstractComponent end
x_init(::HeldReader) = (q = 0.0,)
u_types(::HeldReader{P}) where {P} = (h = P,)
y_types(::HeldReader) = (q = Float64,)
y_state(::HeldReader, (; x)) = (q = x.q,)
x_deriv(::HeldReader, (; x, u)) = (q = held_lead(u.h) - x.q,)
held_lead(h::FixedField) = h.v + h.c
held_lead(h::UnitFV) = h.x

# Leaves fixed at `Float64` inside a tuple, a `NamedTuple` and an `SArray` of
# tuples, which take their types from their parts, so the struct that fixes
# each is `FixedInside` itself; and a `FixedField{Float64}` in the middle of a
# chain, which `FixedMiddle` fixes (§14.10, D-510).
struct FixedMiddle{T}
    p::FixedField{Float64}
    q::T
end
struct FixedInside{T}
    t::Tuple{T,Float64}
    nt::NamedTuple{(:a, :b),Tuple{T,Float64}}
    arr::SVector{2,Tuple{T,Float64}}
    o::FixedMiddle{T}
end
probe_value(::Type{FixedInside{Float64}}) =
    FixedInside((0.0, 0.0), (a = 0.0, b = 0.0), SVector((0.0, 0.0), (0.0, 0.0)),
                FixedMiddle(FixedField(0.0, 0.0, 0.0f0), 0.0))
held_lead(h::FixedInside) = h.t[1] + 2 * h.o.q

# An output whose leaf eltypes change between activations: `Float64` fields
# fixed between fields at the scalar, so at a `Dual` its leaves split between two
# buffers and each leaf's slot moves. `v = 2q`, `w = (3u, 5q + 7u)`.
struct FixedMix{T}
    v::T
    c::Float64
    w::SVector{2,T}
    d::Float64
end
struct MixEmitter <: AbstractComponent end
x_init(::MixEmitter) = (q = 0.5,)
u_types(::MixEmitter) = (u = Float64,)
y_types(::MixEmitter) = (o = FixedMix{Float64},)
y_feedthrough(::MixEmitter, (; x, u)) =
    (o = FixedMix(2 * x.q, 0.25, SVector(3 * u.u, 5 * x.q + 7 * u.u), 1.5),)
x_deriv(::MixEmitter, (; x, u)) = (q = u.u - x.q,)

# A level filling at a unit rate from 0.8, and a comparator reporting whether it
# is above 0.5: a `y` tap on a `Bool` leaf.
lin_tank() = Group((; k = Constant(1.0), i = Integrator(x0 = 0.8), c = Comparator(threshold = 0.5));
                   local_wires = ("k/y" => "i/u", "i/y" => "c/u"))

# Two linearizations field for field: the value holds matrices, so `==` on the
# struct would compare them by identity.
same_linearization(left, right) =
    all(getfield(left, f) == getfield(right, f) for f in fieldnames(Linearization))

# The walkthrough's model wrapped at `rig`, its two root inputs and its two faces
# handed through under names of the wrapper's own, for the tap set mounted with
# `at` (§14.10): a rebase that skipped the export chain would name a face the
# root does not have.
rig_lin_pend() = Group((; rig = lin_pend()); input_wires = ("torque" => "rig/τ", "gust" => "rig/d"),
                       output_wires = ("rig/θ" => "angle", "rig/u_eff" => "drive"))

# The throws of model code inside a linearization (§13.4, §14.10). `FloorLag`'s
# output is refused below -10 and its derivative is not a real number below 0,
# so an `about` point at -20 fails the round and one at -1 the first pass.
# `ShyState` is cut by an interrupt once its own state is seeded, which with
# `width = 1` and `shy` the second `x` tap is the second pass.
struct FloorLag <: AbstractComponent end
x_init(::FloorLag) = (v = 1.0,)
u_types(::FloorLag) = (u = Float64,)
y_types(::FloorLag) = (v = Float64,)
y_state(::FloorLag, (; x)) = (v = x.v ≥ -10 ? x.v : throw(DomainError(x.v, "below the floor")),)
x_deriv(::FloorLag, (; x, u)) = (v = sqrt(x.v) - u.u,)

struct ShyState <: AbstractComponent end
x_init(::ShyState) = (w = 1.0,)
y_types(::ShyState) = (w = Float64,)
y_state(::ShyState, (; x)) = (w = x.w,)
x_deriv(::ShyState, (; x)) = (w = shy_rate(x.w),)
shy_rate(w::Float64) = -w
shy_rate(w::ForwardDiff.Dual) = iszero(ForwardDiff.partials(w)) ? -w : throw(InterruptException())

shy_world() = Group((; lag = FloorLag(), shy = ShyState()); input_wires = ("in" => "lag/u",))
shy_taps() = taps(x = (v = get_state("lag", :v), w = get_state("shy", :w)), u = (;), y = (;))

function test_linearize()
    @testset "a throw of model code in the round or a pass is a `StepError` under host `:linearize` (§13.4, §14.10)" begin
        at_lag(v) = combine(set(u = (in = 0.0,)), at("lag", set(x = (v = v,))))
        for (v, frame) in ((-20.0, CursorFrame("lag", :y_state, :round, 1)),
                           (-1.0, CursorFrame("lag", :x_deriv, :evaluation, 1)))
            model = Model(shy_world(); Δt_frame = 1//10)
            err = failure(() -> linearize(model, shy_taps(); about = at_lag(v), t0 = 1//4))
            @test err isa StepError{DomainError}
            @test err.host === :linearize && err.boundary == 0 && err.t == 0.25
            @test err.cursor == frame
            @test model.status === :built
        end
        # The default form names the checkpoint's frame, counts the passes, and
        # leaves the model as it was.
        model = Model(shy_world(); Δt_frame = 1//10)
        init!(model, at_lag(1.0))
        frames!(model, 2)
        before = checkpoint(model)
        err = failure(() -> linearize(model, shy_taps(); width = 1))
        @test err isa StepError{InterruptException}
        @test err.host === :linearize && err.boundary == 2 && err.t == 0.2
        @test err.cursor == CursorFrame("shy", :x_deriv, :evaluation, 2)
        @test model.status === :consistent
        after = checkpoint(model)
        @test after.x == before.x && after.t == before.t && same_table(after.table, before.table)
        sim = Simulation(shy_world(); Δt_frame = 1//10)
        init!(sim, at_lag(1.0))
        @test failure(() -> linearize(sim, shy_taps(); width = 1)) isa StepError{InterruptException}
        @test lifecycle(sim) === :initialized
        # At a width holding both taps the one pass seeds `shy`.
        @test failure(() -> linearize(model, shy_taps())).cursor ==
              CursorFrame("shy", :x_deriv, :evaluation, 1)
    end

    @testset "the pendulum linearizes to its closed form, exact to round-off (§14.10)" begin
        sim = Simulation(lin_pend(); Δt_frame = 1//10)
        init!(sim, lin_point())
        linearization = linearize(sim, lin_taps())
        @test isapprox(linearization.A, lin_closed_A(); atol = 1e-12)
        @test isapprox(linearization.B, [0 0; 1 -1]; atol = 1e-12)
        @test isapprox(linearization.C, [1 0; 0 0]; atol = 1e-12)
        @test isapprox(linearization.D, [0 0; 1 -1]; atol = 1e-12)
        @test linearization.ẋ₀[1] == 0.0 && abs(linearization.ẋ₀[2]) < 1e-12         # a trim point, not assumed
        @test linearization.x₀ == [0.3, 0.0]
        @test linearization.u₀ == [PEND_G_L * sin(0.3), 0.0]
        @test linearization.y₀ == [0.3, linearization.u₀[1]]
        @test linearization.x_labels == (:θ, :ω) && linearization.u_labels == (:τ, :d) && linearization.y_labels == (:θ, :u_eff)
        # The plain form, plain arrays (D-475).
        @test all(getfield(linearization, f) isa Vector{Float64} for f in (:ẋ₀, :x₀, :u₀, :y₀))
        @test all(getfield(linearization, f) isa Matrix{Float64} for f in (:A, :B, :C, :D))
        @test size(linearization.A) == (2, 2) && size(linearization.B) == (2, 2) &&
              size(linearization.C) == (2, 2) && size(linearization.D) == (2, 2)
    end

    @testset "every column of A, B, C and D matches a central difference taken through `about` (§14.10)" begin
        # Each quotient reads the value parts ẋ₀ and y₀ of two linearizations a
        # step apart, never a partial.
        # Off trim, so ∂ω̇/∂θ = -g_l·cos θ is read where it differs from the trim
        # point's. The quotient's truncation error is h²/6·g_l ≈ 1.6e-10 on that
        # entry and zero on the rest, which are linear; its round-off is about
        # ε·|ẋ₀|/h ≈ 1e-10. A sign or a seeding error moves an entry by O(1).
        sim = Simulation(lin_pend(); Δt_frame = 1//10)
        x₀, u₀ = [0.3, 0.2], [0.4, 0.1]
        linearized_at(x, u) = linearize(sim, lin_taps(); about = lin_point_at(x, u))
        linearization = linearized_at(x₀, u₀)
        @test linearization.x₀ == x₀ && linearization.u₀ == u₀
        h = 1e-5
        for k in 1:2
            δ = [i == k ? h : 0.0 for i in 1:2]
            plus, minus = linearized_at(x₀ + δ, u₀), linearized_at(x₀ - δ, u₀)
            @test isapprox((plus.ẋ₀ - minus.ẋ₀) / 2h, linearization.A[:, k]; atol = 1e-8)
            @test isapprox((plus.y₀ - minus.y₀) / 2h, linearization.C[:, k]; atol = 1e-8)
            plus, minus = linearized_at(x₀, u₀ + δ), linearized_at(x₀, u₀ - δ)
            @test isapprox((plus.ẋ₀ - minus.ẋ₀) / 2h, linearization.B[:, k]; atol = 1e-8)
            @test isapprox((plus.y₀ - minus.y₀) / 2h, linearization.D[:, k]; atol = 1e-8)
        end
    end

    @testset "the default operating point is the checkpoint, and the sim is untouched (§14.10, D-274)" begin
        sim = Simulation(lin_pend(); Δt_frame = 1//10)
        init!(sim, lin_point())
        run!(sim; t_end = 0.3)
        before, snapshot = checkpoint(sim), latest(sim)

        # On a continuous model nothing is held, so a point authored from what
        # the checkpoint shows agrees with it.
        at_rest = combine(at("c", set(x = state(sim, "c"))),
                          set(u = (τ = signal(sim, "", :τ), d = signal(sim, "", :d))))
        linearization = linearize(sim, lin_taps())
        @test same_linearization(linearization, linearize(sim, lin_taps(); about = at_rest, t0 = before.state.t))

        after = checkpoint(sim)
        @test after.state.x == before.state.x && after.state.s == before.state.s && after.state.m == before.state.m &&
              after.state.prior == before.state.prior && same_table(after.state.table, before.state.table)
        @test (after.state.t, after.frame, after.boundary, after.state.t₀) ==
              (before.state.t, before.frame, before.boundary, before.state.t₀)
        @test after.state.deployment === before.state.deployment &&
              all(getfield(after.state.layout, f) == getfield(before.state.layout, f)
                  for f in fieldnames(typeof(before.state.layout)))
        @test latest(sim) === snapshot && lifecycle(sim) === :stopped
    end

    @testset "`linearize` on a standalone model reads its own checkpoint (§14.10, D-319)" begin
        model = Model(lin_pend(); Δt_frame = 1//10)
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} linearize(model, lin_taps()))
        @test d.op === :linearize && d.status === :built && d.legal == [:consistent]
        @test linearize(model, lin_taps(); about = lin_point()) isa Linearization

        init!(model, lin_point())
        linearization = linearize(model, lin_taps())
        @test isapprox(linearization.A, lin_closed_A(); atol = 1e-12)
        @test isapprox(linearization.B, [0 0; 1 -1]; atol = 1e-12)
        @test isapprox(linearization.C, [1 0; 0 0]; atol = 1e-12)
        @test isapprox(linearization.D, [0 0; 1 -1]; atol = 1e-12)

        # Three frames on, the default point is the model's own checkpoint, and
        # the query leaves it as it was.
        frames!(model, 3)
        before = checkpoint(model)
        at_rest = combine(at("c", set(x = state(model, "c"))),
                          set(u = (τ = signal(model, "", :τ), d = signal(model, "", :d))))
        @test same_linearization(linearize(model, lin_taps()),
                                 linearize(model, lin_taps(); about = at_rest, t0 = before.t))
        after = checkpoint(model)
        @test after.x == before.x && after.s == before.s && after.m == before.m &&
              after.prior == before.prior && same_table(after.table, before.table)
        @test (after.t, after.t₀) == (before.t, before.t₀)
        @test after.deployment === before.deployment &&
              all(getfield(after.layout, f) == getfield(before.layout, f)
                  for f in fieldnames(typeof(before.layout)))

        # The query is a read, so a model a simulation has claimed still answers.
        claimed = Model(lin_pend(); Δt_frame = 1//10)
        sim = Simulation(claimed)
        @test linearize(claimed, lin_taps(); about = lin_point()) isa Linearization
        @test lifecycle(sim) === :built
    end

    @testset "the default form's frozen cells are the checkpoint's held cells (§14.10, D-213, D-274)" begin
        sim = Simulation(lin_sampled(); Δt_frame = 1//10, Δt_base = 1//10)
        init!(sim, resume_condition())
        step!(sim; frames = 3)
        # at rest the store is one tick ahead of the cell it publishes (D-273)
        @test state(sim, "ctl").acc != signal(sim, "ctl", :u)
        linearization = linearize(sim, taps(x = (θ = get_state("c", :θ), ω = get_state("c", :ω)),
                                            y = (u = get_output("ctl", :u),)))
        @test linearization.y_labels == (:u,) && linearization.y₀[1] === signal(sim, "ctl", :u)
    end

    @testset "the default form linearizes at the checkpoint's own time (§14.10, D-274)" begin
        sim = Simulation(fed(TimedDecay(), "u"); Δt_frame = 1//10)
        init!(sim, set(u = (in = 0.0,)); t0 = 0.2)
        step!(sim; frames = 3)
        t, q = sim.model.exec.clock.t, state(sim, "c").q
        @test t ≈ 0.5
        linearization = linearize(sim, taps(x = (q = get_state("c", :q),)))
        @test linearization.ẋ₀[1] ≈ -t * q^2 && linearization.A ≈ [-2t * q;;]
    end

    @testset "`about` is legal in built and mid-frame, where the default form is refused (§14, D-274)" begin
        sim = Simulation(lin_pend(); Δt_frame = 1//10)
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} linearize(sim, lin_taps()))
        @test d.op === :linearize && d.status === :built && d.legal == [:initialized, :stopped]

        linearization = linearize(sim, lin_taps(); about = lin_point())
        @test isapprox(linearization.A, lin_closed_A(); atol = 1e-12) &&
              isapprox(linearization.B, [0 0; 1 -1]; atol = 1e-12) &&
              isapprox(linearization.C, [1 0; 0 0]; atol = 1e-12) && isapprox(linearization.D, [0 0; 1 -1]; atol = 1e-12)
        @test lifecycle(sim) === :built

        # The default operating point carries its own time, so a `t0` beside it
        # would be silently ignored: refused instead.
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} linearize(sim, lin_taps(); t0 = 1.0))
        @test d.call === :linearize && d.reason === :t0_without_about && d.argument === :t0
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} linearize(sim, lin_taps(); about = lin_point(), width = 0))
        @test d.reason === :nonpositive_width && d.value == 0

        # `running` is the §11.3 freeze for both forms, as in test_trim. Both ends
        # of the run are test-controlled.
        running_sim = Simulation(armed(); Δt_frame = 1//100)
        init!(running_sim, set(u = (in = 0.0,)))
        attach!(running_sim, TailProbe(), NoClaim())   # a rostered device makes the loop yield every
                                                # frame (§12.2), so the spin gets its turn on one thread
        task = Threads.@spawn run!(running_sim; t_end = 3.0e5)
        while lifecycle(running_sim) !== :running && !istaskdone(task)   # a missed start fails below, never hangs
            yield()
        end
        by_default = carried(@test_throws DiagnosticError{ServiceLifecycle} linearize(running_sim, taps()))
        by_about = carried(@test_throws DiagnosticError{ServiceLifecycle} linearize(running_sim, taps(); about = set()))
        stage!(running_sim, "in" => 1.0)
        wait(task)
        @test by_default.op === :linearize && by_default.status === :running &&
              by_default.legal == [:initialized, :stopped]
        @test by_about.status === :running && by_about.legal == [:built, :initialized, :stopped]

        # A `t*` stop leaves the clock inside the frame: the default form inherits
        # `checkpoint`'s refusal, and `about` is legal there as anywhere `init!` is.
        tripped = Simulation(overloaded(); Δt_frame = 1//10)
        init!(tripped)
        run!(tripped; t_end = 5.0)
        d = carried(@test_throws DiagnosticError{CheckpointMidFrame} linearize(tripped, taps()))
        @test d.t_frame == 0.4 && d.frame == 4
        @test linearize(tripped, taps(); about = set()) isa Linearization
    end

    @testset "an `about` time that is not exact is refused before any evaluation, as `init!` refuses it (§14.10, D-457)" begin
        # `1e-4` is a float whose exact value `Rational{Int}` cannot hold.
        sim = Simulation(lin_pend(); Δt_frame = 1//10)
        for bad in (π, 1e-4, "0.3", NaN)
            d = carried(@test_throws DiagnosticError{ArgumentInvalid} linearize(
                sim, lin_taps(); about = lin_point(), t0 = bad))
            @test d.call === :linearize && d.reason === :range && d.argument === :t0 &&
                  d.value === bad
        end
        @test lifecycle(sim) === :built
    end

    @testset "the width groups the directions and never changes the answer (§14.10, D-272)" begin
        sim = Simulation(lin_pend(); Δt_frame = 1//10)
        init!(sim, lin_point())
        results = [linearize(sim, lin_taps(); width = w) for w in (1, 3, LINEARIZE_WIDTH)]
        for linearization in results
            @test isapprox(linearization.A, lin_closed_A(); atol = 1e-12) &&
                  isapprox(linearization.B, [0 0; 1 -1]; atol = 1e-12) &&
                  isapprox(linearization.C, [1 0; 0 0]; atol = 1e-12) && isapprox(linearization.D, [0 0; 1 -1]; atol = 1e-12)
        end
        # Bitwise: each partial is the same arithmetic whatever slot it rides in.
        @test same_linearization(results[1], results[2]) && same_linearization(results[2], results[3])
    end

    @testset "the default width's activation is pre-materializable, and a custom width keys its own (§9.7, D-272)" begin
        materialized = build(lin_pend(); activations = (Float64, LinearizeDual))
        @test haskey(materialized.activations, LinearizeDual)
        sim = Simulation(materialized; Δt_frame = 1//10)
        init!(sim, lin_point())
        before = Set(keys(materialized.activations))
        linearize(sim, lin_taps())
        @test Set(keys(materialized.activations)) == before            # no activation at the call
        linearize(sim, lin_taps(); width = 3)
        @test setdiff(Set(keys(materialized.activations)), before) == Set([ForwardDiff.Dual{LinearizeTag,Float64,3}])
    end

    @testset "indexed taps on vector leaves, on both sides (§14.10, D-276)" begin
        # ω = 2, ζ = 0.1, k = 2: `u = -k·qin₁ = -1`, `power = u·q₂`, so
        # ∂power/∂q₂ = u and ∂power/∂qin₁ = -k·q₂.
        sim = Simulation(lin_vector(); Δt_frame = 1//10)
        init!(sim, lin_vector_point())
        linearization = linearize(sim, taps(x = (q1 = get_state("p", "q[1]"), q2 = get_state("p", "q[2]")),
                                u = (qin1 = get_input("", "qin[1]"), qin2 = get_input("", "qin[2]")),
                                y = (q1 = get_output("", "q[1]"), q2 = get_output("", "q[2]"),
                                     power = get_output("", :power))))
        @test isapprox(linearization.A, [0 1; -4 -0.4]; atol = 1e-12)
        @test isapprox(linearization.B, [0 0; -2 0]; atol = 1e-12)
        @test isapprox(linearization.C, [1 0; 0 1; 0 -1.0]; atol = 1e-12)
        @test isapprox(linearization.D, [0 0; 0 0; -0.4 0]; atol = 1e-12)
        @test linearization.x_labels == (:q1, :q2) && linearization.u_labels == (:qin1, :qin2)
        @test linearization.x₀ == [0.1, 0.2] && linearization.u₀ == [0.5, 0.0]
        @test linearization.y_labels == (:q1, :q2, :power) && linearization.y₀[3] == -0.2
    end

    @testset "a matrix leaf's `[k,l]` tap seeds the entry its linear `[k]` names (§14.10, D-276)" begin
        sim = Simulation(single(MatrixDecay()); Δt_frame = 1//10)
        init!(sim)
        by_indices = linearize(sim, taps(x = (m11 = get_state("c", "m[1,1]"), m21 = get_state("c", "m[2,1]"),
                                              m12 = get_state("c", "m[1,2]"), m22 = get_state("c", "m[2,2]"))))
        by_linear = linearize(sim, taps(x = (m1 = get_state("c", "m[1]"), m2 = get_state("c", "m[2]"),
                                             m3 = get_state("c", "m[3]"), m4 = get_state("c", "m[4]"))))
        @test isapprox(by_indices.A, kron(Matrix(1.0I, 2, 2), [-1 0; 0.5 -2]); atol = 1e-12)
        @test isapprox(by_indices.A[:, 3], [0, 0, -1, 0.5]; atol = 1e-12)     # `m[1,2]`'s column
        @test by_indices.A == by_linear.A                                    # column for column
        @test by_indices.x_labels == (:m11, :m21, :m12, :m22) && by_indices.x₀ == [1.0, 2.0, 3.0, 4.0]
        # One entry is one site, whichever spelling names it.
        d = only(diagnostics(failure(() -> linearize(sim, taps(
            x = (a = get_state("c", "m[1,2]"), b = get_state("c", "m[3]")))))))
        @test d.reason === :duplicate_site && d.label === :b && d.duplicate_of === :a
    end

    @testset "a matrix root input's `[k,l]` and linear `[k]` taps name one seed site (§14.10, D-276)" begin
        sim = Simulation(fed(MatrixConsumer(), "w"); Δt_frame = 1//10)
        about = set(u = (in = SMatrix{2,2}(1.0, 2.0, 3.0, 4.0),))
        state_taps = (q = get_state("c", :q),)
        d = only(diagnostics(failure(() -> linearize(sim, taps(
            x = state_taps, u = (a = get_input("", "in[1,2]"), b = get_input("", "in[3]"))); about = about))))
        @test d.reason === :duplicate_site && d.label === :b && d.duplicate_of === :a
        linearization = linearize(sim, taps(x = state_taps, u = (a = get_input("", "in[1,2]"),
                                                                  b = get_input("", "in[2,1]"))); about = about)
        @test isapprox(linearization.B, [2.0 5.0]; atol = 1e-12)
    end

    @testset "a seed enters a `Float64` leaf at any depth of a root input, by `.name` and index steps, at the default point and under `about` (§14.10, §14.4)" begin
        # A struct in a struct, a tuple's element, a `NamedTuple`'s field and a
        # `FieldVector`'s field, each seeded at its one slot: the column is the
        # leaf's own coefficient, and no constructor runs.
        deep_taps = taps(x = (q = get_state("c", :q),),
                         u = (v2 = get_input("", "in.pose.v[2]"), m12 = get_input("", "in.pose.m[1,2]"),
                              t2 = get_input("", "in.t[2]"), b = get_input("", "in.nt.b"),
                              a = get_input("", "in.fv.a")))
        sim = Simulation(fed(DeepConsumer(), "deep"); Δt_frame = 1//10)
        init!(sim, set(u = (in = deep_input(),)))
        DUAL_CONSTRUCTIONS[] = 0
        for linearization in (linearize(sim, deep_taps),
                              linearize(sim, deep_taps; about = set(u = (in = deep_input(),))))
            @test isapprox(linearization.B, [2.0 3.0 5.0 7.0 11.0]; atol = 1e-12)
            @test linearization.u₀ == [2.0, 6.0, 9.0, 11.0, 12.0]
            @test isapprox(linearization.A, [-1.0;;]; atol = 1e-12)
        end
        @test DUAL_CONSTRUCTIONS[] == 0
    end

    @testset "a seed is one store into one slot and runs no constructor: a `FieldVector` by field, a normalizing one in either order (§14.10, D-507)" begin
        # `ẋ = b - a·x` at `x = 1`: the columns are -1 and 1.
        sim = Simulation(fed(Drifting{CountedPair{Float64}}(), :k); Δt_frame = 1//10)
        init!(sim, set(u = (in = CountedPair(2.0, 0.5),)))
        DUAL_CONSTRUCTIONS[] = 0
        linearization = linearize(sim, taps(x = (x = get_state("c", :x),),
                                            u = (a = get_input("", "in.a"), b = get_input("", "in.b"))))
        @test DUAL_CONSTRUCTIONS[] == 0
        @test isapprox(linearization.B, [-1.0 1.0]; atol = 1e-12) && linearization.u₀ == [2.0, 0.5]
        # A seed perturbs one stored component and nothing restores the invariant,
        # so a pass-through of a normalizing type reads the identity, whatever
        # the order of the taps.
        sim = Simulation(fed(TripleReader(), :v); Δt_frame = 1//10)
        init!(sim, set(u = (in = UnitTriple(0.6, 0.8, 0.0),)))
        y_taps = (a = get_output("c", :a), b = get_output("c", :b), c = get_output("c", :c))
        forward = linearize(sim, taps(u = (a = get_input("", "in.a"), b = get_input("", "in.b")), y = y_taps))
        backward = linearize(sim, taps(u = (b = get_input("", "in.b"), a = get_input("", "in.a")), y = y_taps))
        @test forward.D == [1.0 0.0; 0.0 1.0; 0.0 0.0]
        @test backward.D == [0.0 1.0; 1.0 0.0; 0.0 0.0]
    end

    @testset "a leaf that does not follow the scalar is refused naming the type that fixes it, as are a real of another type and a sub-value that is no scalar (§14.10, D-510)" begin
        # `FixedField{T}` fixes `c` at `Float64`, so the seeded cell's `c` stays
        # `Float64` and the refusal names the step into it; `v` follows and seeds.
        sim = Simulation(fed(HeldReader{FixedField{Float64}}(), :h); Δt_frame = 1//10)
        init!(sim, set(u = (in = FixedField(1.0, 2.0, 3.0f0),)))
        state_taps = (q = get_state("c", :q),)
        linearization = linearize(sim, taps(x = state_taps, u = (v = get_input("", "in.v"),)))
        @test isapprox(linearization.B, [1.0;;]; atol = 1e-12)
        err = failure(() -> linearize(sim, taps(x = state_taps,
                                                u = (c = get_input("", "in.c"), s = get_input("", "in.s"),
                                                     whole = get_input("", :in)))))
        by_label = Dict(d.label => d for d in diagnostics(err))
        @test length(by_label) == 3 && all(d -> d isa TapResolution && d.tap === :u, values(by_label))
        @test by_label[:c].reason === :unseedable && by_label[:c].field === :in &&
              by_label[:c].step == ".c" && by_label[:c].declared === FixedField{Float64} &&
              isempty(by_label[:c].pinning)
        @test by_label[:s].reason === :unseedable && by_label[:s].declared === Float32 &&
              isempty(by_label[:s].step)
        @test by_label[:whole].reason === :vector_tap && by_label[:whole].declared === FixedField{Float64}
        # A tuple, a `NamedTuple` and an `SArray` fix nothing, so a slot fixed in
        # one names the struct that holds it and the steps from that struct; a
        # part fixed in the middle of a chain names its own holder and step.
        sim = Simulation(fed(HeldReader{FixedInside{Float64}}(), :h); Δt_frame = 1//10)
        inside = FixedInside((1.0, 2.0), (a = 3.0, b = 4.0), SVector((5.0, 6.0), (7.0, 8.0)),
                             FixedMiddle(FixedField(9.0, 10.0, 11.0f0), 12.0))
        init!(sim, set(u = (in = inside,)))
        linearization = linearize(sim, taps(x = state_taps, u = (t1 = get_input("", "in.t[1]"),
                                                                 q = get_input("", "in.o.q"))))
        @test isapprox(linearization.B, [1.0 2.0]; atol = 1e-12) && linearization.u₀ == [1.0, 12.0]
        err = failure(() -> linearize(sim, taps(x = state_taps,
                                                u = (t2 = get_input("", "in.t[2]"), b = get_input("", "in.nt.b"),
                                                     arr = get_input("", "in.arr[1][2]"),
                                                     pv = get_input("", "in.o.p.v")))))
        by_label = Dict(d.label => d for d in diagnostics(err))
        @test length(by_label) == 4 && all(d -> d isa TapResolution && d.reason === :unseedable &&
                                                d.field === :in && isempty(d.pinning), values(by_label))
        @test by_label[:t2].declared === FixedInside{Float64} && by_label[:t2].step == ".t[2]"
        @test by_label[:b].declared === FixedInside{Float64} && by_label[:b].step == ".nt.b"
        @test by_label[:arr].declared === FixedInside{Float64} && by_label[:arr].step == ".arr[1][2]"
        @test by_label[:pv].declared === FixedMiddle{Float64} && by_label[:pv].step == ".p"
        # No type parameter carries `UnitFV`'s fields, so its whole cell keeps its type.
        sim = Simulation(fed(HeldReader{UnitFV}(), :h); Δt_frame = 1//10)
        init!(sim, set(u = (in = UnitFV(),)))
        d = only(diagnostics(failure(() -> linearize(sim, taps(x = state_taps, u = (x = get_input("", "in.x"),))))))
        @test d isa TapResolution && d.reason === :unseedable && d.field === :in &&
              isempty(d.step) && d.declared === UnitFV && isempty(d.pinning)
    end

    @testset "the default operating point lifts a root input to the seeded cell leaf by leaf, calling no constructor (§14.10, §7.1, D-507)" begin
        # `LeafPose` has no `convert` between its scalar instantiations, and
        # none is needed: the checkpoint's value enters the seeded cell as the
        # layout's lift enters a probe value.
        pose_sim = Simulation(fed(PoseConsumer(), "pose"); Δt_frame = 1//10)
        pose = LeafPose(SVector(0.75, 0.0, 0.0), SMatrix{2,2}(1.0, 0.0, 0.0, 1.0))
        init!(pose_sim, set(u = (in = pose,)))
        state_taps = (q = get_state("c", :q),)
        linearization = linearize(pose_sim, taps(x = state_taps))
        @test linearization.ẋ₀ ≈ [0.75] && linearization.A ≈ [-1.0;;]
        # A `FieldVector` root input is lifted with no call of its constructor
        # at the `Dual`.
        sim = Simulation(fed(Drifting{CountedPair{Float64}}(), :k); Δt_frame = 1//10)
        init!(sim, set(u = (in = CountedPair(2.0, 0.5),)))
        DUAL_CONSTRUCTIONS[] = 0
        linearization = linearize(sim, taps(x = (x = get_state("c", :x),)))
        @test DUAL_CONSTRUCTIONS[] == 0
        @test linearization.ẋ₀ ≈ [0.5 - 2.0] && linearization.A ≈ [-2.0;;]
    end

    @testset "under `about` a constant enters the seeded cell through the store's lift, or its declared type's conversion (§14.10, §14.3, D-509, D-507)" begin
        # The constant is the cell's declared type: written as it is and lifted.
        pose_sim = Simulation(fed(PoseConsumer(), "pose"); Δt_frame = 1//10)
        pose = LeafPose(SVector(0.75, 0.0, 0.0), SMatrix{2,2}(1.0, 0.0, 0.0, 1.0))
        linearization = linearize(pose_sim, taps(x = (q = get_state("c", :q),)); about = set(u = (in = pose,)))
        @test linearization.ẋ₀ ≈ [0.75] && linearization.A ≈ [-1.0;;]
        sim = Simulation(fed(Drifting{CountedPair{Float64}}(), :k); Δt_frame = 1//10)
        DUAL_CONSTRUCTIONS[] = 0
        linearization = linearize(sim, taps(x = (x = get_state("c", :x),));
                                  about = set(u = (in = CountedPair(2.0, 0.5),)))
        @test DUAL_CONSTRUCTIONS[] == 0
        @test linearization.ẋ₀ ≈ [0.5 - 2.0] && linearization.A ≈ [-2.0;;]
        # A constant of another type, an `SVector` or a `Vector`, converts at the
        # declared `Float64` type, which a constructor typed on its scalar takes.
        for k in (SVector(2.0, 0.5), [2.0, 0.5])
            strict_sim = Simulation(fed(Drifting{StrictPair{Float64}}(), :k); Δt_frame = 1//10)
            linearization = linearize(strict_sim, taps(x = (x = get_state("c", :x),));
                                      about = set(u = (in = k,)))
            @test linearization.ẋ₀ ≈ [0.5 - 2.0] && linearization.A ≈ [-2.0;;]
        end
    end

    @testset "the frozen discrete tier holds, and its cell is the established one (§14.10, D-213, D-197)" begin
        sim = Simulation(lin_sampled(); Δt_frame = 1//10, Δt_base = 1//10)
        state_taps = (θ = get_state("c", :θ), ω = get_state("c", :ω))
        linearization = linearize(sim, taps(x = state_taps); about = lin_sampled_point())
        @test linearization.x_labels == (:θ, :ω)
        @test abs(linearization.ẋ₀[2]) < 1e-12            # the held torque is the authored 4.0, not the probe's zero
        @test isapprox(linearization.A, lin_closed_A(asin(4.0 / PEND_G_L)); atol = 1e-12)
        @test size(linearization.B) == (2, 0) && size(linearization.C) == (0, 2)

        # A discrete store is no `x` tap: the tier is frozen in the pass.
        d = only(diagnostics(failure(() -> linearize(sim, taps(x = (acc = get_state("ctl", :acc),)); about = lin_sampled_point()))))
        @test d isa TapResolution && d.reason === :discrete_state && d.path == "ctl" &&
              d.field === :acc && d.tap === :x

        # A root input read by the discrete tier alone pins by the meet: a
        # discrete consumer's entries pin wholesale (§6.1, §8.2), so its cell is
        # `Float64` at every activation and a seed has nowhere to go. The
        # consumer is named with its tier, since there is no entry to promote.
        d = only(diagnostics(failure(() -> linearize(sim, taps(x = state_taps, u = (in = get_input("", :in),)); about = lin_sampled_point()))))
        @test d isa TapResolution && d.reason === :unseedable && d.pinning == [("ctl", :discrete, Float64)]
    end

    @testset "the pinned root input is refused naming its consumer and its pinned entry, a `NoFeedthrough` over it stripped (§8.2, §14.10, D-168, D-263)" begin
        sim = Simulation(lin_pinned(); Δt_frame = 1//10)
        d = only(diagnostics(failure(() -> linearize(sim, taps(u = (τ = get_input("", :τ),)); about = set(u = (τ = 0.0,))))))
        @test d isa TapResolution && d.reason === :unseedable && d.field === :τ && d.tap === :u
        @test d.pinning == [("g", :continuous, Pinned{Float64})] && d.declared === Float64
        # The consumers named are the refused root input's own, here the second's.
        second_pinned = Group((; h = Gain(1.0), g = PinnedGain(), c = Pendulum());
                              local_wires = ("g/out" => "c/u",), input_wires = ("free" => "h/e", "τ" => "g/e"))
        sim = Simulation(second_pinned; Δt_frame = 1//10)
        d = only(diagnostics(failure(() -> linearize(sim, taps(u = (τ = get_input("", :τ),));
                                                     about = set(u = (free = 0.0, τ = 0.0))))))
        @test d isa TapResolution && d.reason === :unseedable && d.field === :τ &&
              d.pinning == [("g", :continuous, Pinned{Float64})]
        # A `NoFeedthrough` over the pin is no part of the pinning, so the
        # refusal names the entry below it (§8.2).
        sim = Simulation(lin_marked_pinned(); Δt_frame = 1//10)
        d = only(diagnostics(failure(() -> linearize(sim, taps(u = (τ = get_input("", :τ),));
                                                     about = set(u = (free = 0.0, τ = 0.0))))))
        @test d isa TapResolution && d.reason === :unseedable && d.field === :τ &&
              d.pinning == [("g", :continuous, Pinned{Float64})]
        # A `FieldVector` root input is a struct (§14.4, D-507): its component takes a
        # `.name` step and no index step, and a pinned one is refused by field
        # naming its consumer (D-506).
        sim = Simulation(fed(Decaying{BoundedPair{Float64}}(), :k); Δt_frame = 1//10)
        init!(sim, set(u = (in = BoundedPair(1.0, 0.0),)))
        d = only(diagnostics(failure(() -> linearize(sim, taps(x = (x = get_state("c", :x),),
                                                               u = (in = get_input("", "in.v"),))))))
        @test d isa TapResolution && d.reason === :unseedable && d.field === :in && isempty(d.step) &&
              d.declared === BoundedPair{Float64} &&
              d.pinning == [("c", :continuous, Pinned{BoundedPair{Float64}})]
        d = only(diagnostics(failure(() -> linearize(sim, taps(x = (x = get_state("c", :x),),
                                                               u = (in = get_input("", "in[1]"),))))))
        @test d isa ReadResolution && d.reason === :not_indexable && d.declared === BoundedPair{Float64}
    end

    @testset "resolution collects every tap violation into one refusal (§14.10, §13.1)" begin
        sim = Simulation(lin_vector(); Δt_frame = 1//10)
        init!(sim, lin_vector_point())
        err = failure(() -> linearize(sim, taps(x = (a = get_state("p", :q), b = get_deriv("p", "q[1]")),
                                                u = (c = get_output("", "q[1]"), d = get_input("", :nope)),
                                                y = (e = get_state("p", "q[1]"), f = get_output("", :q),
                                                     g = get_input("", :qin)))))
        @test err isa DiagnosticError && length(diagnostics(err)) == 7            # the full list, one throw
        # The unknown root input is the read's own refusal, the rest the tap set's (D-406).
        @test all(d -> d isa (d.label === :d ? ReadResolution : TapResolution), diagnostics(err))
        by_label = Dict(d.label => d for d in diagnostics(err))
        @test sort(collect(keys(by_label))) == [:a, :b, :c, :d, :e, :f, :g]
        @test by_label[:a].reason === :vector_tap && by_label[:a].declared == SVector{2,Float64}
        @test by_label[:b].reason === :tap_kind && by_label[:b].list === :x && by_label[:b].tap === :x
        @test by_label[:c].reason === :tap_kind && by_label[:c].list === :u && by_label[:c].tap === :y
        @test by_label[:d].reason === :undeclared && by_label[:d].candidates == [:qin]
        @test by_label[:e].reason === :tap_kind && by_label[:e].list === :y
        @test by_label[:f].reason === :vector_tap
        @test by_label[:g].reason === :tap_kind && by_label[:g].list === :y && by_label[:g].tap === :u

        # An index on a `Float64` state is the read side's own refusal (D-276).
        d = only(diagnostics(failure(() -> linearize(lin_pend_sim(), taps(x = (θ = get_state("c", "θ[1]"),))))))
        @test d isa ReadResolution && d.reason === :not_indexable && d.declared === Float64 &&
              d.step == "[1]"
    end

    @testset "two seeds at one site are refused naming the earlier label, and a y tap may repeat (§14.10)" begin
        sim = lin_pend_sim()
        err = failure(() -> linearize(sim, taps(x = (a = get_state("c", :ω), b = get_state("c", :ω)),
                                                u = (τ = get_input("", :τ), again = get_input("", :τ)))))
        by_label = Dict(d.label => d for d in diagnostics(err))
        @test sort(collect(keys(by_label))) == [:again, :b]                    # the later tap, each list
        @test by_label[:b].reason === :duplicate_site && by_label[:b].duplicate_of === :a &&
              by_label[:b].tap === :x
        @test by_label[:again].reason === :duplicate_site && by_label[:again].duplicate_of === :τ &&
              by_label[:again].tap === :u

        # A vector leaf's site is its component: two components are two sites.
        vector_sim = Simulation(lin_vector(); Δt_frame = 1//10)
        init!(vector_sim, lin_vector_point())
        d = only(diagnostics(failure(() -> linearize(vector_sim, taps(
            x = (q1 = get_state("p", "q[1]"), q2 = get_state("p", "q[2]"), again = get_state("p", "q[1]")))))))
        @test d.reason === :duplicate_site && d.label === :again && d.duplicate_of === :q1 && d.leaf == "q[1]"

        # A root input's leaf has one slot, whatever spells it: the key is the
        # location, never the spelling (§14.10, D-272).
        deep_sim = Simulation(fed(DeepConsumer(), "deep"); Δt_frame = 1//10)
        init!(deep_sim, set(u = (in = deep_input(),)))
        d = only(diagnostics(failure(() -> linearize(deep_sim, taps(
            x = (q = get_state("c", :q),),
            u = (m12 = get_input("", "in.pose.m[1,2]"), m3 = get_input("", "in.pose.m[3]"),
                 m21 = get_input("", "in.pose.m[2,1]")))))))
        @test d.reason === :duplicate_site && d.label === :m3 && d.duplicate_of === :m12 && d.tap === :u

        # A `y` row is a read, not a seed.
        linearization = linearize(sim, taps(x = (θ = get_state("c", :θ),), y = (a = get_output("", :θ), b = get_output("", :θ))))
        @test linearization.C[1, :] == linearization.C[2, :] && isapprox(linearization.C, [1.0; 1.0;;]; atol = 1e-12)
        @test linearization.y_labels == (:a, :b) && linearization.y₀ == [0.3, 0.3]
    end

    @testset "a `y` tap on a leaf that is not a `Float64` reads as a float (§14.10, D-475)" begin
        sim = Simulation(lin_tank(); Δt_frame = 1//100)
        init!(sim, set())
        @test signal(sim, "c", :y) === true
        linearization = linearize(sim, taps(x = (level = get_state("i"),),
                                            y = (level = get_output("i", :y), above = get_output("c", :y))))
        @test linearization.y₀ isa Vector{Float64}
        @test linearization.y₀[1] === 0.8 && linearization.y₀[2] === 1.0
        @test linearization.C == [1.0; 0.0;;]                    # the `Bool` row is zero
    end

    @testset "a `y` tap reads a `Real` the walk stores whole as a float, the one opaque leaf with a tap (§14.10, D-514)" begin
        sim = Simulation(Group((; k = Constant(1.0), i = Integrator(x0 = 0.8), b = Constant(big"1.5"),
                                  r = Constant(big(1) // 3), v = Constant(SVector(big"1.5", big"2.5")));
                               local_wires = ("k/y" => "i/u",)); Δt_frame = 1//100)
        init!(sim, set())
        linearization = linearize(sim, taps(x = (level = get_state("i"),),
                                            y = (level = get_output("i", :y), b = get_output("b", :y),
                                                 r = get_output("r", :y))))
        @test linearization.y₀ isa Vector{Float64}
        @test linearization.y₀ == [0.8, 1.5, Float64(big(1) // 3)]
        @test linearization.C == [1.0; 0.0; 0.0;;]               # a pinned leaf's rows are zero
        # An `SArray` of them is an opaque leaf no step enters, so it has no tap.
        d = only(diagnostics(failure(() -> linearize(sim, taps(x = (level = get_state("i"),),
                                                                 y = (v = get_output("v", :y),))))))
        @test d isa TapResolution && d.reason === :vector_tap && d.declared === SVector{2,BigFloat}
    end

    @testset "a `y` tap reads its leaf at the seeded activation's location, where the port's leaf eltypes differ from the nominal ones (§14.10, D-510)" begin
        # At `q = 0.5`, `u = 2`: the fixed leaves read their values with zero rows.
        sim = Simulation(fed(MixEmitter()); Δt_frame = 1//10)
        init!(sim, set(u = (in = 2.0,)))
        linearization = linearize(sim, taps(x = (q = get_state("c", :q),), u = (u = get_input("", :in),),
                                            y = (v = get_output("c", "o.v"), c = get_output("c", "o.c"),
                                                 w1 = get_output("c", "o.w[1]"), w2 = get_output("c", "o.w[2]"),
                                                 d = get_output("c", "o.d"))))
        @test isapprox(linearization.C, [2.0; 0.0; 0.0; 5.0; 0.0;;]; atol = 1e-12)
        @test isapprox(linearization.D, [0.0; 0.0; 3.0; 7.0; 0.0;;]; atol = 1e-12)
        @test isapprox(linearization.y₀, [1.0, 0.25, 6.0, 16.5, 1.5]; atol = 1e-12)
    end

    @testset "a seed is free past 32 partials, in or out of its pass's group (§14.10, §9.8)" begin
        T = ForwardDiff.Dual{LinearizeTag, Float64, 33}
        seed = _seed(T, 1.5, 3)
        @test ForwardDiff.value(seed) === 1.5
        @test ForwardDiff.partials(seed).values === ntuple(j -> Float64(j == 3), 33)
        @test iszero(ForwardDiff.partials(_seed(T, 1.5, 0)))
        # The type is written out inside a function: one passed as an argument
        # reaches the call as a `DataType`, and the result comes back boxed.
        seed_at = (v, j) -> _seed(ForwardDiff.Dual{LinearizeTag, Float64, 33}, v, j)
        seed_at(1.5, 3)
        @test allocated_bytes(seed_at, 1.5, 3) == 0
    end

    @testset "the tap set is a type, and the misuses are directives (§14.2, D-272)" begin
        d = carried(@test_throws DiagnosticError{ReadSetMisuse} taps(x = 2.0))
        @test d.reason === :not_a_tap_list && d.label === :x
        d = carried(@test_throws DiagnosticError{ReadSetMisuse} taps(x = (a = 2.0,)))
        @test d.reason === :not_a_selector && d.label === :a
        @test taps() isa Taps                                 # every list may be empty
        d = carried(@test_throws DiagnosticError{ReadSetMisuse} at("", taps(x = (θ = get_state("c", :θ),))))
        @test d.reason === :empty_prefix                      # through the read sets' lift (D-278)

        d = carried(@test_throws DiagnosticError{ArgumentInvalid} linearize(lin_pend_sim(), (x = (;),)))
        @test d.call === :linearize && d.reason === :not_a_tap_set && d.argument === :taps
        dual = Model(lin_pend(), D8; Δt_frame = 1//10)
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} linearize(dual, lin_taps()))
        @test d.call === :linearize && d.reason === :non_nominal && startswith(d.value, "Model{")
    end

    @testset "the two table selectors read a component through the leaf address (§14.4, D-276)" begin
        sim = Simulation(lin_vector(); Δt_frame = 1//10)
        init!(sim, lin_vector_point())
        reader = _compile_reads(reads(a = get_input("", "qin[2]"), b = get_output("", "q[1]")), sim.model.deployment.build)
        @test gather_reads(reader, sim.model.exec) === (a = 0.0, b = 0.1)
        # The trailing index is retired: no selector takes a third argument.
        @test_throws MethodError get_input("", :qin, 1)
    end

    @testset "a mounted tap set linearizes what the flat world does (§14.10, D-277)" begin
        flat = linearize(Simulation(lin_pend(); Δt_frame = 1//10), lin_taps(); about = lin_point())
        mounted = linearize(Simulation(rig_lin_pend(); Δt_frame = 1//10), at("rig", lin_taps());
                            about = at("rig", lin_point()))
        @test same_linearization(mounted, flat)                  # the labels included
    end

    @testset "a `u` tap takes `get_input` at any path: one whose chain lands on a root input seeds it, one a component feeds is refused (§14.10, D-516, D-517)" begin
        flat = linearize(Simulation(lin_pend(); Δt_frame = 1//10), lin_taps(); about = lin_point())
        # The sum's ports by path land on the root inputs `τ` and `d`, and the
        # `y` list reads the producers by path.
        by_port = linearize(Simulation(lin_pend(); Δt_frame = 1//10),
                            taps(x = (θ = get_state("c", :θ), ω = get_state("c", :ω)),
                                 u = (τ = get_input("s", :a), d = get_input("s", :b)),
                                 y = (θ = get_output("c", :θ), u_eff = get_output("s", :e)));
                            about = lin_point())
        @test same_linearization(by_port, flat)
        # An assembly's faces by path, below the root: the rig's inputs land on
        # the root inputs `torque` and `gust`.
        by_face = linearize(Simulation(rig_lin_pend(); Δt_frame = 1//10),
                            taps(x = (θ = get_state("rig/c", :θ), ω = get_state("rig/c", :ω)),
                                 u = (τ = get_input("rig", :τ), d = get_input("rig", :d)),
                                 y = (θ = get_output("rig", :θ), u_eff = get_output("rig", :u_eff)));
                            about = at("rig", lin_point()))
        @test same_linearization(by_face, flat)
        # An input a component feeds, named by its path, lands on that port.
        d = only(diagnostics(failure(() -> linearize(lin_pend_sim(), taps(u = (u = get_input("c", :u),))))))
        @test d isa TapResolution && d.reason === :internally_wired && d.tap === :u && d.mount == ""
        @test (d.path, d.field, d.producer, d.selector) == ("c", :u, ("s", :e), "get_input(\"c\", :u)")
    end

    @testset "the tap refusals at a mount: the pinning meet, the wired face, the kind (§14.10, D-277, D-516)" begin
        # The meet sees the root input the chain landed on, and the consumer it
        # names is the mount itself.
        sim = Simulation(lin_pinned(); Δt_frame = 1//10)
        d = only(diagnostics(failure(() -> linearize(sim, at("g", taps(u = (e = get_input("", :e),)));
                                                     about = set(u = (τ = 0.0,))))))
        @test d isa TapResolution && d.reason === :unseedable && d.mount == "g"
        @test d.field === :τ && d.pinning == [("g", :continuous, Pinned{Float64})]

        # A face fed by a component lands on its port, which a seed cannot write.
        d = only(diagnostics(failure(() -> linearize(lin_pend_sim(), at("c", taps(u = (u = get_input("", :u),)))))))
        @test d isa TapResolution && d.reason === :internally_wired && d.mount == "c" && d.tap === :u
        @test d.field === :u && d.producer == ("s", :e) && d.selector == "get_input(\"\", :u)"

        # The kind check reads the selector as authored.
        d = only(diagnostics(failure(() -> linearize(lin_pend_sim(), at("c", taps(x = (f = get_output("", :θ),)))))))
        @test d isa TapResolution && d.reason === :tap_kind && d.mount == "c"
        @test d.list === :x && d.tap === :y
    end

    @testset "a bare discrete consumer pins a root input by the meet, read in its declared shape (§14.10, D-437)" begin
        pair = Group((; int = Integrator(), del = UnitDelay(0.0)); input_wires = ("u" => ("int/u", "del/u"),))
        sim = Simulation(pair; Δt_frame = 1//10, Δt_base = 1//10)
        init!(sim, set(u = (u = 0.0,)))
        d = only(diagnostics(failure(() -> linearize(sim, taps(x = (x = get_state("int"),),
                                                              u = (u = get_input("", :u),))))))
        @test d isa TapResolution && d.reason === :unseedable && d.field === :u
        @test d.pinning == [("del", :discrete, Float64)]
    end

    @testset "the `about` form's clock is boundary zero's at `t0`, the float nearest it from any origin (§14.10, D-456, D-457, D-458)" begin
        # `q̇ = -t·q² + u` at `q = 1` and `u = 0` reads `-t`. The origin's parts
        # pass `2^53`, where `Float64(t₀)` lands an ulp off the nearest float.
        t₀ = 684943219091290305//514823562239077262
        model = Model(fed(TimedDecay()); Δt_frame = 1//10)
        linearization = linearize(model, taps(x = (q = get_state("c", :q),));
                                  about = set(u = (in = 0.0,)), t0 = t₀)
        init!(model, set(u = (in = 0.0,)); t0 = t₀)
        @test linearization.ẋ₀[1] === -model.exec.clock.t === -1.330442639634298
        @test Float64(t₀) != 1.330442639634298
        # The nominal half runs every discrete output stage, and the seeded half
        # takes its frozen cells from there (D-213): a stamp of the clock reads
        # the nominal half's clock, the same float.
        stamped = Model(Group((; c = TimedDecay(), s = ClockStamp()); input_wires = ("in" => "c/u",),
                              output_wires = ("s/stamp" => "stamp",)); Δt_frame = 1//10, Δt_base = 1//10)
        linearization = linearize(stamped, taps(x = (q = get_state("c", :q),),
                                                y = (stamp = get_output("", :stamp),));
                                  about = set(u = (in = 0.0,)), t0 = t₀)
        @test linearization.y₀[1] === -linearization.ẋ₀[1] === 1.330442639634298
    end

    @testset "the labeled form holds the same arrays under the tap labels (§14.10, D-475)" begin
        sim = Simulation(lin_pend(); Δt_frame = 1//10)
        init!(sim, lin_point())
        plain = linearize(sim, lin_taps())
        linearization = labeled(plain)
        @test linearization isa Linearization
        @test all(getfield(linearization, f) isa ComponentVector{Float64} for f in (:ẋ₀, :x₀, :u₀, :y₀))
        @test all(getfield(linearization, f) isa ComponentMatrix{Float64} for f in (:A, :B, :C, :D))
        # The values by position; `==` on a component vector also compares the labels.
        @test all(collect(getfield(linearization, f)) == getfield(plain, f) for f in (:ẋ₀, :x₀, :u₀, :y₀))
        @test all(getfield(linearization, f) == getfield(plain, f) for f in (:A, :B, :C, :D))
        @test (linearization.x_labels, linearization.u_labels, linearization.y_labels) ==
              (plain.x_labels, plain.u_labels, plain.y_labels)
        @test plain.A isa Matrix{Float64}                                # the plain value is untouched
        # Each array on its own axes, read at entries a swap of two axes would move.
        @test propertynames(linearization.x₀) == propertynames(linearization.ẋ₀) == (:θ, :ω)
        @test propertynames(linearization.u₀) == (:τ, :d) && propertynames(linearization.y₀) == (:θ, :u_eff)
        @test linearization.x₀.θ == 0.3 && linearization.u₀.τ == plain.u₀[1]
        @test linearization.y₀.u_eff == plain.y₀[2] && linearization.ẋ₀.ω == plain.ẋ₀[2]
        @test linearization.A[:ω, :θ] == plain.A[2, 1] && linearization.A[:θ, :ω] == 1.0
        @test linearization.B[:ω, :d] == plain.B[2, 2] == -1.0
        @test linearization.C[:u_eff, :θ] == plain.C[2, 1] && linearization.C[:θ, :θ] == 1.0
        @test linearization.D[:u_eff, :τ] == plain.D[2, 1] == 1.0
        @test linearization.A[(:θ, :ω), (:ω,)] == plain.A[:, 2:2]
        # A value labeled already is labeled again the same way.
        twice = labeled(linearization)
        @test same_linearization(twice, linearization)
        @test all(typeof(getfield(twice, f)) === typeof(getfield(linearization, f)) for f in fieldnames(Linearization))
        # An empty list labels to an empty array, its vector a plain one.
        bare = labeled(linearize(sim, taps(x = (θ = get_state("c", :θ), ω = get_state("c", :ω)))))
        @test bare.y₀ isa Vector{Float64} && isempty(bare.y₀) && bare.u₀ isa Vector{Float64}
        @test size(bare.C) == (0, 2) && bare.C[:, :ω] == Float64[] && size(bare.D) == (0, 0)
        @test bare.D isa Matrix{Float64}                                 # both its lists empty
    end

    @testset "without ComponentArrays, `labeled` names the package (§14.10, D-475)" begin
        # The suite has the extension loaded, so the hint stays silent here, and
        # a child process without it shows the hint, on `labeled`'s error alone.
        err = try labeled(1) catch err; err end
        @test err isa MethodError && !occursin("comes from the ComponentArrays package", sprint(showerror, err))
        script = "using Redstone; for call in (() -> Redstone.labeled(1), () -> identity(1, 2)); " *
                 "try call() catch err; println(sprint(showerror, err)) end; end"
        output = read(`$(Base.julia_cmd()) --project=$(Base.active_project()) -e $script`, String)
        @test occursin("no method matching labeled(::Int64)", output)
        @test occursin("no method matching identity(::Int64, ::Int64)", output)
        @test count("`labeled` comes from the ComponentArrays package — load it with " *
                    "`import ComponentArrays` beside Redstone", output) == 1
    end
end
