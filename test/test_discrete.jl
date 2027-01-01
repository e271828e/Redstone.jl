# --- the discrete tier: one rate, then several (§6.3) -------------------------
# §6.3 is "Rates down the hierarchy", and the single-rate case is its D₀ = 1,
# Φ₀ = 0 corner — which is why the ZOH proof runs twice in this file. Once at one
# rate, where the closed form is the plain sampled-data recursion and the only
# claim is that the hold is real; and once at several, where the same reference
# closes only if the gate admits a component at exactly its own ticks, the hold
# spans the sub-ticks and off-tick boundaries, and the bundle's `Δt` is the
# compiled schedule's. Read them in that order.

function discrete_one_rate()
    @testset "the sampled loop matches the exact ZOH discretization" begin
        # The reference is the hybrid system solved exactly: over each interval the
        # plant is linear with a *constant* input, so its transition is
        # `q[k+1] = Ad q[k] + Bd s[k]` with `Ad = exp(A Δt)`, and the controller
        # advances by its own recursion. Nothing here matches unless the hold is
        # real — a mid-step re-run of `ctl` would move `u` inside the interval and
        # break the closed form.
        kI, ω, ζ, Δt, r, n_samples = 3.0, 2.0, 0.1, 0.02, 0.7, 100
        A = SMatrix{2,2}(0.0, -ω^2, 1.0, -2ζ * ω)
        B = SVector(0.0, 1.0)
        Ad = exp(A * Δt)
        Bd = A \ ((Ad - I) * B)

        q, s = SVector(0.0, 0.0), 0.0
        for _ in 1:n_samples
            q, s = Ad * q + Bd * s, s + kI * Δt * (r - q[1])
        end
        snext = s + kI * Δt * (r - q[1])   # the update boundary n_samples itself performs

        sim = Simulation(sampled_loop(; kI, ω, ζ); h_max = 1//50, Δt_base = 1//50)   # h_max = Δt: one rate, one step per tick
        init!(sim, set(u = (ref = r,)))
        run!(sim; t_end = n_samples * Δt)

        # The tolerance is RK4's, not the semantics': the reference integrates
        # exactly where the loop takes one RK4 step per sample, which at `ωΔt` this
        # size leaves ~1e-8 relative. A violated hold moves `u` mid-interval and
        # costs ~1e-3, so the margin still separates the two by orders of magnitude.
        @test state(sim, "plant").q ≈ q rtol = 1e-6
        # The cell holds `s[n_samples]` — the output stage ran at this boundary — while
        # the store already holds `s[n_samples+1]`. That gap *is* the sampled-data
        # ordering: output stages before updates, within one boundary (§6.3).
        @test signal(sim, "ctl", :u) ≈ s rtol = 1e-6
        @test state(sim, "ctl").acc ≈ snext rtol = 1e-6
    end

    @testset "the ZOH holds by compile-time absence (§10.5)" begin
        sim = Simulation(sampled_loop(); h_max = 1//50, Δt_base = 1//50)
        init!(sim, set(u = (ref = 1.0,)))    # excite the loop, or nothing moves at all

        # Structural: the interior variants carry continuous entries only, so there
        # is no gating test on the hot path — the hold is not implemented, it is
        # the absence of any way to change the cell.
        @test length(walked(sim.model.executor.bodies.sweep_1, :interior)) == 1    # plant only
        @test length(walked(sim.model.executor.bodies.sweep_1)) == 2               # plus ctl
        @test isempty(walked(sim.model.executor.bodies.ticks, :interior))
        @test length(walked(sim.model.executor.bodies.ticks)) == 1

        # Semantic: a step is made of interior evaluations, so the discrete cell
        # cannot move across one, while the continuous table does. Run a few
        # boundaries first — the loop starts at rest with `u` held at zero, so the
        # very first interval moves nothing at all.
        run!(sim; t_end = 0.1)
        u₀, y₀ = signal(sim, "ctl", :u), signal(sim, "plant", :y)
        @test u₀ != 0.0
        integrate!(sim.model, 0.02)
        @test signal(sim, "ctl", :u) == u₀   # untouched: never gathered, never written
        @test signal(sim, "plant", :y) != y₀
    end

end

function discrete_frozen_activation()
    @testset "the discrete tier is frozen at a non-nominal activation (§7.2)" begin
        # The plant's input walks and is wired to a discrete `Float64` cell:
        # a lawful arrival, embedded as a zero-partial. `ctl`'s stages are outside
        # this activation's executable set, so they do not run at all — boundary
        # zero's wide gate included (D-205 admits entries, and a frozen component
        # has none). `init!` establishes its cell once at `Float64` from the
        # authored `s` (D-481), and the cell holds that value for the whole run.
        dual_model = Model(sampled_loop(), D8; h_max = 1//50, Δt_base = 1//50)
        @test isempty(walked(dual_model.executor.bodies.ticks))
        @test length(walked(dual_model.executor.bodies.sweep_1)) == 1          # plant only; ctl frozen
        @test signal(dual_model, "ctl", :u) isa Float64

        init!(dual_model, set(u = (ref = 0.0,)))
        steps!(dual_model, 2)                                # `run!` to 0.04
        @test state(dual_model, "plant").q isa SVector{2,D8}
        @test signal(dual_model, "ctl", :u) == 0.0              # established from `acc = 0`, then held
    end
end

# --- `init!` at a non-nominal scalar (§9.4, §14.5, D-481) ----------------------
# A frozen component's stages never run at a `Dual`, so its cells hold what
# `init!`'s nominal half established from the model's authored state.

# A hold feeding a relaxation `ẋ = u - x` from `x = 1`: the root input `r` only
# the hold reads, so its tier pins it at `Float64`.
frozen_pair() = Group((; zoh = ZOH(), lag = BareAccumulator());
                      local_wires = ("zoh/out" => "lag/u",), input_wires = ("r" => "zoh/in",))

# Two holds, each reading a walking value through a continuous stage: the state
# of `lag`, and the root input `e` through `neg`. A root input that only a
# discrete component reads is pinned, and a `Dual` value at it is refused.
walking_holds() = Group((; lag = BareAccumulator(), hold = ZOH(), neg = Negator(), echo = ZOH());
                        local_wires = ("lag/y" => "hold/in", "neg/y" => "echo/in"),
                        input_wires = ("r" => "lag/u", "e" => "neg/u"))

"A continuous pass-through that throws `Exploded` on an input past 1."
struct Fuse <: AbstractComponent end
x_init(::Fuse) = nothing
u_types(::Fuse) = (u = Float64,)
y_types(::Fuse) = (y = Float64,)
y_feedthrough(::Fuse, (; u)) = u.u > 1 ? throw(Exploded()) : (y = u.u,)

# The fuse reads the hold, so it throws only once the hold holds the root input.
fused_hold() = Group((; zoh = ZOH(), fuse = Fuse());
                     local_wires = ("zoh/out" => "fuse/u",), input_wires = ("r" => "zoh/in",))

# A hold behind a continuous stage-2 reader, which boundary zero evaluates from
# the cell the nominal half has just established.
negated_hold() = Group((; zoh = ZOH(), neg = Negator());
                       local_wires = ("zoh/out" => "neg/u",), input_wires = ("r" => "zoh/in",))

# An offset hold, not due at `t₀` (`Φ₀ = 1`), beside one that is: boundary zero
# publishes both all the same (D-205).
offset_holds() = Group((; zoh = ZOH(), base = ZOH()); sample_times = (; zoh = Relative(2, 1)),
                       input_wires = ("r" => ("zoh/in", "base/in"),))

# A hold reading a rotor's cosine, which boundary zero projects onto the unit
# circle before any output stage runs.
rotor_hold() = Group((; rot = Rotor(), zoh = ZOH()); local_wires = ("rot/c" => "zoh/in",))

# A hold reading a state whose projection throws `Detonated` at `q ≥ 0.5`.
primed_hold() = Group((; p = Primer(0.5), zoh = ZOH()); local_wires = ("p/q" => "zoh/in",))

function discrete_frozen_init()
    nested = ForwardDiff.Dual{Nothing,ForwardDiff.Dual{Nothing,Float64,1},1}
    @testset "at a `Dual`, `init!` establishes a frozen cell as the `Float64` model's boundary zero does (§9.4, §14.5, D-481)" begin
        for T in (Float64, D8, nested)
            model = Model(frozen_pair(), T; h_max = 1//10, Δt_base = 1//10)
            @test signal(model, "zoh", :out) === 0.0            # the probe's product, before `init!`
            init!(model, set(u = (r = 2.0,)))
            @test signal(model, "zoh", :out) === 2.0
            T === nested && continue
            evaluate!(model)
            @test ForwardDiff.value(model.executor.ẋbuf[1]) ≈ 1.0   # 2 - 1, never 0 - 1
            steps!(model, 10)
            @test ForwardDiff.value(state(model, "lag")) ≈ 2 - exp(-1) rtol = 1e-6
        end
        # Boundary zero's own sweep reads the established cell, so a continuous
        # reader of it publishes from the authored value.
        model = Model(negated_hold(), D8; h_max = 1//10, Δt_base = 1//10)
        init!(model, set(u = (r = 2.0,)))
        @test ForwardDiff.value(signal(model, "neg", :y)) == -2.0
        # A hold not due at `t₀` is established all the same, as at `Float64`.
        for T in (Float64, D8)
            model = Model(offset_holds(), T; h_max = 1//10, Δt_base = 1//10)
            init!(model, set(u = (r = 2.0,)))
            @test signal(model, "zoh", :out) === 2.0 && signal(model, "base", :out) === 2.0
        end
        # A model with no discrete component has nothing to establish.
        model = Model(fed(BareAccumulator()), D8; h_max = 1//10)
        init!(model, set(u = (in = 2.0,)))
        @test model.consistent
        @test ForwardDiff.value(signal(model, "c", :y)) == 1.0
    end

    @testset "the nominal round takes each walking value alone, and leaves the model's partials (§9.4, D-481)" begin
        directions = ForwardDiff.Partials(ntuple(Float64, 8))
        model = Model(walking_holds(), D8; h_max = 1//10, Δt_base = 1//10)
        init!(model, combine(at("lag", set(x = D8(3.0, directions))),
                             set(u = (r = D8(2.0, directions), e = D8(5.0, directions)))))
        @test signal(model, "hold", :out) === 3.0
        @test signal(model, "echo", :out) === -5.0
        @test state(model, "lag") === D8(3.0, directions)
        @test signal(model, "neg", :y) === D8(-5.0, -directions)
    end

    @testset "the nominal round reads the authored `s`, `m` and clock (§9.4, §14.5, D-481)" begin
        sampled = Model(sampled_loop(), D8; h_max = 1//50, Δt_base = 1//50)
        init!(sampled, combine(at("ctl", set(s = (acc = 2.0,))), set(u = (ref = 0.0,))))
        @test signal(sampled, "ctl", :u) === 2.0
        geared = Model(Group((; gm = GearMode(), hold = ZOH()); local_wires = ("gm/y" => "hold/in",)),
                       D8; h_max = 1//10, Δt_base = 1//10)
        init!(geared, at("gm", set(m = (gear = down,))))
        @test signal(geared, "hold", :out) === 1.0
        stamp_model = Model(single(ClockStamp()), D8; h_max = 1//10, Δt_base = 1//10)
        init!(stamp_model; t0 = 1//4)
        @test signal(stamp_model, "c", :stamp) === 0.25
    end

    @testset "the nominal half projects `x` as boundary zero does, so a frozen cell agrees with the projected state (§9.4, §14.5, D-481)" begin
        # Authored off the unit circle at `(2, 0)`, the rotor projects to `(1, 0)`.
        off_circle = at("rot", set(x = (r = SVector(2.0, 0.0),)))
        for T in (Float64, D8)
            model = Model(rotor_hold(), T; h_max = 1//10, Δt_base = 1//10)
            init!(model, off_circle)
            @test signal(model, "zoh", :out) === 1.0
            @test ForwardDiff.value(signal(model, "rot", :c)) == signal(model, "zoh", :out)
        end
    end

    @testset "a throw in the nominal half is boundary zero's `StepError`, framed as at `Float64` (§13.4, §14.5, D-481)" begin
        cases = ((fused_hold, set(u = (r = 2.0,)), Exploded,
                  CursorFrame("fuse", :y_feedthrough, :round, 1)),
                 (primed_hold, at("p", set(x = (q = 1.0,))), Detonated,
                  CursorFrame("p", :x_projection, :project, 0)))
        for (world, condition, cause, cursor) in cases, T in (Float64, D8)
            model = Model(world(), T; h_max = 1//10, Δt_base = 1//10)
            err = failure(() -> init!(model, condition; t0 = 1//4))
            @test !model.consistent
            @test err isa StepError{cause}
            @test err.host === :boundary_zero && err.t_entry == 0.25 && err.t == 0.25
            @test err.cursor == cursor
        end
    end
end

# --- the rate fold and the schedule it produces (§8.7, §9.1, §9.2) ------------

# An undeclared container's twin of the `Group` in the fold above: the same two children
# under the same two declarations, keyed by the composite name D-211 leaves
# untouched.
struct OpaqueRoster{K <: NamedTuple, R <: NamedTuple} <: AbstractComponent
    kids::K
    rates::R
end
local_wires(::OpaqueRoster) = ()
sample_times(comp::OpaqueRoster) = comp.rates

# A bare container key over a tuple of elements: one `Absolute` entry, applied
# to every element by §8.7's sugar, establishes one anchor (§9.1).
struct AnchoredBank <: AbstractComponent
    units::NTuple{2,TickCounter}
    clock::TickCounter
end
local_wires(::AnchoredBank) = ()
sample_times(::AnchoredBank) = (units = Absolute(1//10, 1//150), clock = Absolute(1//500))

function discrete_rate_fold()
    @testset "the fold validates with path attribution (§8.7, §9.1)" begin
        rated(rates) = Group((; c = TickCounter()); sample_times = rates)

        err = failure(() -> build(rated((; c = 2))))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa RatesViolation && d.reason === :value_vocabulary && d.key === :c &&
              d.value == 2

        for (rates, reason) in (((; c = Relative(0)),               :multiplier),
                                ((; c = Relative(2, 2)),            :phase),
                                ((; c = Absolute(0)),               :period),
                                ((; c = Absolute(1//50, 1//40)),    :offset))
            err = failure(() -> build(rated(rates)))
            @test err isa DiagnosticError
            d = only(diagnostics(err))
            @test d isa RatesViolation && d.reason === reason && d.key === :c
        end

        # A key names an immediate child, and nothing else: a stray name and a deep
        # key meet the same rule.
        for key in (:nav, Symbol("c/x"))
            err = failure(() -> build(rated(NamedTuple{(key,)}((Relative(2),)))))
            @test err isa DiagnosticError
            d = only(diagnostics(err))
            @test d isa RatesViolation && d.reason === :unknown_child && d.key === key &&
                  d.candidates == ["c"]
        end

        # A key on a continuous child is the Δt-on-continuous error at declaration
        # time: keys name discrete or scope children (§8.7).
        err = failure(() -> build(Group((; c = Gain(1.0)); input_wires = ("in" => "c/e",),
                                        sample_times = (; c = Relative(2)))))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa RatesViolation && d.reason === :continuous_child && d.key === :c

        # A bare container field name applies one declaration to every element.
        sim = Simulation(Group((; c1 = TickCounter(), c2 = TickCounter());
                               sample_times = (; children = Relative(2, 1))); h_max = 1//10, Δt_base = 1//10)
        rows = sim.model.deployment.schedule.rows
        @test length(rows) == 2
        @test all(e.D == 2 && e.Φ == 1 for e in rows)
    end

    @testset "a divisor composed past `Int` is refused at the inner key, never wrapped (§9.1, D-459)" begin
        # `Relative(D_inner)` inside `Relative(D_outer)` composes the multiplier
        # `D_inner·D_outer`. Past `Int` it wrapped to a wrong divisor, to 0 or
        # below; now the inner key is refused as `:range`, alone.
        nested(D_outer, D_inner) =
            Group((; g = Group((; a = TickCounter()); sample_times = (; a = Relative(D_inner))));
                  sample_times = (; g = Relative(D_outer)))
        for (D_outer, D_inner) in ((2^32 + 1, 2^32 + 1), (2^32, 2^32), (2^62, 3))
            d = only(diagnostics(failure(() -> build(nested(D_outer, D_inner)))))
            @test d isa RatesViolation && d.reason === :range && d.path == "g" &&
                  d.key === :a && d.value === Relative(D_inner)
        end
        # A bare container key composes once per element, and its one entry is
        # refused once.
        bank = Group((; g = Group((; c1 = TickCounter(), c2 = TickCounter(), c3 = TickCounter());
                                  sample_times = (; children = Relative(2^32 + 1))));
                     sample_times = (; g = Relative(2^32 + 1)))
        d = only(diagnostics(failure(() -> build(bank))))
        @test d isa RatesViolation && d.reason === :range && d.path == "g" &&
              d.key === :children && d.value === Relative(2^32 + 1)
        # Two keys of one scope are two entries, each refused once.
        pair = Group((; g = Group((; a = TickCounter(), b = TickCounter());
                                  sample_times = (; a = Relative(2^32 + 1), b = Relative(2^32 + 1))));
                     sample_times = (; g = Relative(2^32 + 1)))
        @test sort([(d.path, d.reason, d.key) for d in diagnostics(failure(() -> build(pair)))]) ==
              [("g", :range, :a), ("g", :range, :b)]
        # Just inside `Int` the multiplier composes exactly, its phase with it.
        @test Tuple(only(build(nested(2^31, 2^31)).structure.components).timing) == (0, 2^62, 0)
        phased = Group((; g = Group((; a = TickCounter()); sample_times = (; a = Relative(2^31, 2^31 - 1))));
                       sample_times = (; g = Relative(2^31, 2^31 - 1)))
        @test Tuple(only(build(phased).structure.components).timing) ==
              (0, 2^62, (2^31 - 1) + (2^31 - 1) * 2^31)
        # A rate its own check refuses composes nothing, so a multiplier or a
        # phase that would also overflow is refused once, by its own reason.
        for (D_inner, Φ_inner, reason) in ((-2^62, 0, :multiplier), (2, 2^62, :phase))
            bad = Group((; g = Group((; a = TickCounter());
                                     sample_times = (; a = Relative(D_inner, Φ_inner))));
                        sample_times = (; g = Relative(4)))
            d = only(diagnostics(failure(() -> build(bad))))
            @test d isa RatesViolation && d.reason === reason &&
                  d.value == (reason === :phase ? Φ_inner : D_inner)
        end
    end

    @testset "bare rate keys drive the grid the composite ones did (§8.7, D-211)" begin
        bare = Simulation(Group((; a = TickCounter(), b = TickCounter());
                                sample_times = (; a = Relative(2), b = Relative(3, 1))); h_max = 1//10, Δt_base = 1//10)
        opaque = Simulation(OpaqueRoster((a = TickCounter(), b = TickCounter()),
                                         (; var"kids/a" = Relative(2),
                                            var"kids/b" = Relative(3, 1))); h_max = 1//10, Δt_base = 1//10)
        bare_rows, opaque_rows =
            bare.model.deployment.schedule.rows, opaque.model.deployment.schedule.rows
        @test [(e.D, e.Φ) for e in bare_rows] == [(2, 0), (3, 1)]
        @test [(e.D, e.Φ) for e in bare_rows] == [(e.D, e.Φ) for e in opaque_rows]
        @test paths(bare.model.deployment.build.structure) == ["a", "b"] &&
              paths(opaque.model.deployment.build.structure) == ["kids/a", "kids/b"]
    end

    # The schedule the fold produces: the design document's own worked example, and the
    # hyperperiod it lays out.
    @testset "the worked example compiles to the design document's pairs (§9.2)" begin
        # Three discrete components under two scopes, deployed at Δt_base = 2 ms:
        # inner (1, 0), outer (5, 2), gnss (10, 0) — §9.2's table, exactly.
        sim = Simulation(MultiRate(); h_max = 1//500, Δt_base = 1//500)
        deployment = sim.model.deployment
        @test deployment.h_max === deployment.Δt_base === 1//500   # exact (D-454)
        @test [(e.path, e.D, e.Φ) for e in deployment.schedule.rows] ==
              [("fcs/inner", 1, 0), ("fcs/outer", 5, 2), ("gnss", 10, 0)]
        @test [e.Δt for e in deployment.schedule.rows] ≈ [0.002, 0.01, 0.02]

        # The gate is structural: the interior variants carry no discrete entry, the
        # boundary variants gate every one of them, and nothing else.
        @test isempty(walked(sim.model.executor.bodies.sweep_2, :interior))
        @test gated(sim.model.executor.bodies.sweep_2) == 3
        @test gated(sim.model.executor.bodies.sweep_1) == 0            # the ramp is continuous
    end

    @testset "the hyperperiod chart is readable off the cells (§6.3)" begin
        # The ramp makes every sample carry its acquisition time (1 + t), so each
        # cell says when its owner last ticked — the chart's dots, and the
        # deterministic aging of the stagger, in the design document's own numbers.
        sim = Simulation(MultiRate(); h_max = 1//500, Δt_base = 1//500)
        init!(sim)                                       # boundary zero: Φ₀ = 0 is due
        @test signal(sim, "fcs/inner", :out) == 1.0
        @test signal(sim, "gnss", :out) == 1.0

        step!(sim; steps = 2)                           # base tick 2: outer's first tick
        @test signal(sim, "fcs/inner", :out) ≈ 1.004       # fresh at every tick
        @test signal(sim, "fcs/outer", :out) == 1.0        # gnss's k = 0 sample: two ticks old
        step!(sim; steps = 5)                           # base tick 7
        @test signal(sim, "fcs/outer", :out) == 1.0        # the same sample, seven ticks old
        @test signal(sim, "gnss", :out) == 1.0             # gnss itself holds until k = 10
        step!(sim; steps = 3)                           # base tick 10
        @test signal(sim, "gnss", :out) ≈ 1.02             # its second tick
        run!(sim; t_end = 12 * 0.002)
        @test signal(sim, "fcs/outer", :out) ≈ 1.02        # re-aged two ticks at k = 12
    end

    @testset "relative scopes compose affinely; anchors sever (§6.3, §9.1)" begin
        # Under a scope at Relative(2, 1): D₀(i) = Dₛ(i)·D₀(s), Φ₀(i) = Φ₀(s) + Φₛ(i)·D₀(s).
        inner_group = Group((; a = TickCounter(), b = TickCounter());
                            sample_times = (; a = Relative(1), b = Relative(5, 2)))
        sim = Simulation(Group((; f = inner_group);
                               sample_times = (; f = Relative(2, 1))); h_max = 1//100, Δt_base = 1//100)
        @test [(e.D, e.Φ) for e in sim.model.deployment.schedule.rows] == [(2, 1), (10, 5)]

        # Neither has Φ₀ = 0, so boundary zero admits neither; over base ticks 1…10,
        # `a` ticks at the odd indices and `b` at 5 alone.
        init!(sim)
        @test state(sim, "f/a") === (n = 0,)
        run!(sim; t_end = 10 * 0.01)
        @test state(sim, "f/a") === (n = 5,)
        @test state(sim, "f/b") === (n = 1,)

        # An anchor severs: a relative child of an anchored subtree composes against
        # the anchor, not the enclosing grid — D₀ = 3·D₀(A₁) with D₀(A₁) = (1//50)/(1//500).
        gps = Group((; rx = TickCounter());
                    sample_times = (; rx = Relative(3)))
        sim = Simulation(Group((; gps = gps);
                               sample_times = (; gps = Absolute(1//50))); h_max = 1//500,
                         Δt_base = 1//500)
        @test [(e.D, e.Φ) for e in sim.model.deployment.schedule.rows] == [(30, 0)]

        # Under a scope at Relative(5, 2), D₀(s) = 5 differs from Φ₀(s) + 1 = 3, so
        # the phase law scales Φₛ(i) by D₀(s): Φ₀ = 2 + 1·5 = 7.
        phased_group = Group((; c = TickCounter()); sample_times = (; c = Relative(3, 1)))
        sim = Simulation(Group((; f = phased_group);
                               sample_times = (; f = Relative(5, 2))); h_max = 1//100, Δt_base = 1//100)
        @test [(e.D, e.Φ) for e in sim.model.deployment.schedule.rows] == [(15, 7)]
    end
end

# --- deployment binding, and the gate at run time (§6.3, §9.1, §9.2) ----------

function discrete_artifact()
    # The artifact deployment binding produces (§9.1, §9.2, D-254): the build plus
    # the grid parameters, scalar-free, carrying the typed `Schedule`. A
    # `Model` materializes it, and the two convenience forms compose the two.
    @testset "the Deployment is the artifact the grid parameters fix (§9.1, D-254)" begin
        multirate_build = build(MultiRate())
        deployment = Deployment(multirate_build; h_max = 1//500, Δt_base = 1//500)
        @test deployment isa Deployment
        @test deployment.h_max === deployment.Δt_base === 1//500   # exact (D-454)
        # the default algorithm, event parameters and attempt budget (D-442, D-446)
        @test deployment.algorithm == RK4() && deployment.h_min === nothing &&
              deployment.firing_budget == 4 && deployment.attempt_budget == 7 &&
              deployment.localization_budget == 8 &&
              deployment.localization_reltol == 1e-6 && deployment.localization_abstol === nothing
        # a width in seconds replaces the relative one, and the two part (§10.4)
        in_seconds = Deployment(multirate_build; h_max = 1//500, Δt_base = 1//500,
                                localization_abstol = 1e-9)
        @test in_seconds.localization_reltol === nothing &&
              in_seconds.localization_abstol === 1e-9 && in_seconds != deployment
        # the very build, never a reconstruction
        @test deployment.build === multirate_build
        # The root's form calls `build` first and binds the same keywords (§9.2).
        from_root = Deployment(MultiRate(); h_max = 1//500, Δt_base = 1//500)
        @test from_root == deployment && from_root.build isa Build
        @test from_root.build !== multirate_build

        # The typed schedule: the §9.2 worked example's rows, each with the anchor
        # it resolved against (0 is the base grid) and the `sample_times` links met
        # on the way down. `MultiRate` declares `fcs = Relative(1)` and
        # `gnss = Absolute(1//50)`, and `FCS` declares `inner = Relative(1)` and
        # `outer = Relative(5, 2)`.
        rows = deployment.schedule.rows
        @test [(row.path, row.D, row.Φ) for row in rows] ==
              [("fcs/inner", 1, 0), ("fcs/outer", 5, 2), ("gnss", 10, 0)]
        @test [row.Δt for row in rows] ≈ [0.002, 0.01, 0.02]
        @test [row.anchor for row in rows] == [0, 0, 1]
        @test [[(l.scope, l.key) for l in row.rates] for row in rows] ==
              [[("", :fcs), ("fcs", :inner)],
               [("", :fcs), ("fcs", :outer)],
               [("", :gnss)]]
        @test rows[3].rates[1].entry isa Absolute
        @test rows[2].rates[2].entry == Relative(5, 2)

        # The per-component gates the executor compiles over are derived from
        # the rows at `compile` (D-261) and hold every tier: `src` is continuous,
        # so it carries (1, 0, 0.0) between the discrete rows.
        D, Φ, Δt = _gates(deployment.schedule, multirate_build.structure)
        @test D == [1, 1, 5, 10] && Φ == [0, 0, 2, 0]
        @test Δt ≈ [0.0, 0.002, 0.01, 0.02]

        # One scope row per assembly an explicit key opened — `fcs` here — resolved
        # by the same multiply-add its members use, off the structure's own timing.
        scope = only(multirate_build.structure.scopes)
        @test (scope.path, scope.key, Tuple(scope.timing)) == ("fcs", :fcs, (0, 1, 0))
        @test only(deployment.schedule.scopes) == ScopeEntry("fcs", :fcs, 0, 1, 0)

        # A completed constructor carries its warnings; there is no producer here.
        @test warnings(deployment) == Diagnostic[]
    end

    @testset "a row's `Δt` is the float nearest its exact period, whatever base tick binds it (§9.2, D-454)" begin
        # Three base ticks of `1//10`: the nearest float to `3//10` is `0.3`, where
        # three times the float of `1//10` is `0.30000000000000004`.
        thirds = Deployment(build(Group((; a = TickCounter()); sample_times = (; a = Relative(3))));
                            h_max = 1//10, Δt_base = 1//10)
        @test only(thirds.schedule.rows).Δt === 0.3
        # An anchor at `3//10` reads one float at either base tick that binds it.
        anchored = build(Group((; a = TickCounter()); sample_times = (; a = Absolute(3//10))))
        @test [only(Deployment(anchored; h_max = 1//10, Δt_base = Δt_base).schedule.rows).Δt
               for Δt_base in (1//10, 3//10)] == [0.3, 0.3]
        # A count whose exact product with the base tick's numerator leaves `Int`:
        # `(3·2^60 + 1)·3//10`, against the probed nearest float. The bound is
        # coarse, since a run counts the steps up to the next due instant.
        wide = Deployment(build(Group((; a = TickCounter()); sample_times = (; a = Relative(3 * 2^60 + 1))));
                          h_max = 3 * 2^56 // 10, Δt_base = 3//10)
        @test only(wide.schedule.rows).Δt === 1.0376293541461623e18
        # A count past `2^53` at `1//10`, where converting the exact `Int128`
        # product reads an ulp below the probed nearest float.
        past = Deployment(build(Group((; a = TickCounter()); sample_times = (; a = Relative(2^54 + 5))));
                          h_max = 2^50 // 10, Δt_base = 1//10)
        @test only(past.schedule.rows).Δt === 1.801439850948199e15
    end

    @testset "two deployments compare as values; the build is not compared (§12.7)" begin
        multirate_build = build(MultiRate())
        deployment = Deployment(multirate_build; h_max = 1//500, Δt_base = 1//500)
        @test deployment == Deployment(multirate_build; h_max = 1//500, Δt_base = 1//500) &&
              hash(deployment) == hash(Deployment(multirate_build; h_max = 1//500, Δt_base = 1//500))
        # Each compared field moves the trajectory, so each one differing severs.
        @test deployment != Deployment(multirate_build; h_max = 1//500, Δt_base = 1//250)
        @test deployment != Deployment(multirate_build; h_max = 1//250, Δt_base = 1//250)
        @test deployment != Deployment(multirate_build; h_max = 1//500, Δt_base = 1//500, algorithm = Heun())
        @test deployment != Deployment(multirate_build; h_max = 1//500, Δt_base = 1//500, firing_budget = 8)
        @test deployment != Deployment(multirate_build; h_max = 1//500, Δt_base = 1//500, localization_reltol = 1e-8)
        @test deployment != Deployment(multirate_build; h_max = 1//500, Δt_base = 1//500, localization_abstol = 1e-6)
        @test deployment != Deployment(multirate_build; h_max = 1//500, Δt_base = 1//500, localization_budget = 4)
        # The build is not compared: a what-if replay re-drives a recording against
        # a modified model of the same structure, so comparing it would refuse what
        # §12.7 admits. Two builds of one model therefore deploy equal.
        deployment2 = Deployment(build(MultiRate()); h_max = 1//500, Δt_base = 1//500)
        @test deployment2.build !== deployment.build && deployment2 == deployment &&
              hash(deployment2) == hash(deployment)
    end

    @testset "materializing fixes the scalar; one deployment backs many (§9.2, D-254)" begin
        multirate_build = build(MultiRate())
        deployment = Deployment(multirate_build; h_max = 1//500, Δt_base = 1//500)
        sim = Simulation(deployment)
        @test sim.model.deployment === deployment
        # the sugar, *defined as* the composition
        reference = Simulation(multirate_build; h_max = 1//500, Δt_base = 1//500)
        @test sim.model.deployment == reference.model.deployment
        init!(sim); run!(sim; t_end = 12 * 0.002)
        init!(reference); run!(reference; t_end = 12 * 0.002)
        @test signal(sim, "fcs/outer", :out) == signal(reference, "fcs/outer", :out)
        @test signal(sim, "gnss", :out) == signal(reference, "gnss", :out)

        # The same deployment at a second scalar: scalar-free means one backs many.
        dual = Model(deployment, D8)
        @test dual.deployment === deployment && eltype(dual.executor.xbuf) === D8
        # The materialization is the `Model`, and a simulation runs only a
        # `Float64` one: any other scalar is refused by type (D-317).
        @test sim.model isa Model{Float64}
        @test_throws MethodError Simulation(Model(deployment, D8))
        @test_throws MethodError Simulation(deployment, Float32)
        # A `Model` admits only `Float64` and a `Dual` over it, into which `Float64`
        # embeds exactly, and refuses any other scalar at the door (D-320).
        for T in (Float32, Int, ForwardDiff.Dual, ForwardDiff.Dual{Nothing},
                  ForwardDiff.Dual{Nothing,Float32,1},
                  ForwardDiff.Dual{Nothing,ForwardDiff.Dual{Nothing,Float32,1},1})
            d = carried(@test_throws DiagnosticError{ArgumentInvalid} Model(deployment, T))
            @test d.call === :Model && d.reason === :scalar && d.argument === :T &&
                  d.value === T
        end
        # A `Float64` embeds exactly through every layer of a nested `Dual`.
        nested = ForwardDiff.Dual{Nothing,ForwardDiff.Dual{Nothing,Float64,1},1}
        @test Model(deployment, nested) isa Model{nested}
        # Its keyword `chunk_size` is an integer ≥ 1, refused otherwise and
        # collected (Appendix C). A negative width would leave the executor's
        # walk with no chunks, since `1:-1:n` is empty.
        for bad in (0, -1, 2.5, "16", true, big(2)^70)
            err = failure(() -> Model(deployment; chunk_size = bad))
            d = only(diagnostics(err))
            @test err isa DiagnosticError && d isa ArgumentInvalid && d.call === :Model &&
                  d.reason === :range && d.argument === :chunk_size && d.value === bad
        end
        @test only(diagnostics(failure(() -> Simulation(deployment; chunk_size = 0)))).argument ===
              :chunk_size
        @test Model(deployment; chunk_size = 1).executor.chunk_size === 1

        # `warnings(sim)` is the concatenation of its artifacts' lists (D-250);
        # neither has a producer here.
        @test warnings(sim) == Diagnostic[]
        @test warnings(sim.model.deployment.build) == Diagnostic[] &&
              warnings(deployment) == Diagnostic[]
    end
end

function discrete_base_tick()
    @testset "one Build backs many Simulations; Δt_base comes from the keyword or the anchors, never `h_max` (§9.1, §9.2, D-484, D-578)" begin
        multirate_build = build(MultiRate())

        # The keyword, an integer or a `Rational`: the anchored divisor is the
        # deployment's, not the build's — the same Build lands gnss at D₀ = 10 or
        # D₀ = 5.
        fine_sim = Simulation(multirate_build; h_max = 1//500, Δt_base = 1//500)
        Δt_base_sim = Simulation(multirate_build; h_max = 1//500, Δt_base = 1//250)
        @test [e.D for e in fine_sim.model.deployment.schedule.rows] == [1, 5, 10]
        @test [e.D for e in Δt_base_sim.model.deployment.schedule.rows] == [1, 5, 5]

        # Nothing writable is shared: each `Model` materializes its own buffers.
        init!(fine_sim); run!(fine_sim; t_end = 0.02)
        init!(Δt_base_sim)
        @test signal(fine_sim, "fcs/inner", :out) ≈ 1.02
        @test signal(Δt_base_sim, "fcs/inner", :out) == 1.0

        # Under an unanchored discrete component the keyword is required: silence
        # is refused with the components' paths and the grid attribution, at any
        # `h_max`, never bound to it (D-484).
        d = only(diagnostics(failure(() -> Deployment(multirate_build; h_max = 1//500))))
        @test d isa DeploymentInvalid && d.parameter === :Δt_base && d.reason === :unanchored
        @test d.paths == ["fcs/inner", "fcs/outer"] && d.grid.admissible == 1//50
        # With every discrete component anchored, silence derives `gcd(pool)` at
        # any `h_max`, one that does not divide it included, and prints and
        # raises nothing (D-484, D-485). Anchors at 50 Hz and 30 Hz derive 1//150,
        # three times finer than the faster.
        anchored = build(Group((; a = TickCounter(), b = TickCounter());
                               sample_times = (; a = Absolute(1//50), b = Absolute(1//30))))
        for h_max in (1//500, 1//10)
            deployment = @test_logs Deployment(anchored; h_max)
            @test deployment.Δt_base === 1//150 &&
                  [row.D for row in deployment.schedule.rows] == [3, 5]
            @test warnings(deployment) == Diagnostic[]
        end
        # With no anchor and no discrete component, silence binds no base tick,
        # and two such deployments compare and hash alike (D-484).
        continuous = build(feedback_model())
        unbound = Deployment(continuous; h_max = 1//500)
        @test unbound.Δt_base === nothing && isempty(unbound.schedule.rows)
        @test unbound == Deployment(continuous; h_max = 1//500) &&
              hash(unbound) == hash(Deployment(continuous; h_max = 1//500))
        # A given value is checked against the pool and recorded as given in all
        # three cases: refused where an anchor's period is no multiple of it, and
        # held unread where nothing is discrete, so it parts two deployments
        # (D-484).
        @test Deployment(anchored; h_max = 1//500, Δt_base = 1//300).Δt_base === 1//300
        d = only(diagnostics(failure(() -> Deployment(anchored; h_max = 1//500,
                                                      Δt_base = 1//100))))
        @test d.parameter === :Δt_base && d.reason === :anchor_period && d.key === :b
        given = Deployment(continuous; h_max = 1//500, Δt_base = 1//7)
        @test given.Δt_base === 1//7 && given != unbound
        grid_of(deployment) = _grid(deployment.h_max, deployment.Δt_base, deployment.schedule.rows, false)
        @test grid_of(given) == grid_of(unbound)
        # A base tick and a bound that share no factor deploy, given or derived,
        # since no unit counts both.
        fine_anchored = build(Group((; a = TickCounter());
                                    sample_times = (; a = Absolute(1//2^40))))
        @test Deployment(fine_anchored; h_max = 1//3^25).Δt_base === 1//2^40
        @test Deployment(fine_anchored; h_max = 1//3^25, Δt_base = 1//2^40).Δt_base === 1//2^40
        # A base tick too fine to count a period is `Δt_base`'s refusal, derived or
        # given, and a bound too fine to count the steps between two due instants
        # is `h_max`'s, the base tick related (§9.2, §10.5, D-465, D-578).
        for Δt_base in (nothing, 1)
            d = only(diagnostics(failure(() -> Deployment(half_int(); h_max = 1, Δt_base))))
            @test d isa DeploymentInvalid && d.parameter === :Δt_base && d.reason === :range &&
                  d.value === 1//1 && d.related === nothing
        end
        d = only(diagnostics(failure(() -> Deployment(single(TickCounter()); h_max = 1//2^62,
                                                      Δt_base = 4))))
        @test d isa DeploymentInvalid && d.parameter === :h_max && d.reason === :range &&
              d.value === 1//2^62 && d.related === 4//1
        # So is one whose steps an `Int` counts and whose clock's integers do not.
        far = build(Group((; a = TickCounter()); sample_times = (; a = Relative(2^60))))
        d = only(diagnostics(failure(() -> Deployment(far; h_max = 2^10, Δt_base = 2^10))))
        @test d isa DeploymentInvalid && d.parameter === :h_max && d.reason === :range &&
              d.value === 2^10//1 && d.related === 2^10//1
        @test Deployment(far; h_max = 2^60, Δt_base = 2^10) isa Deployment

        # Cross-validation: one `DeploymentInvalid` per refused deployment, the
        # parameter and the failed relation on the payload.
        for (f, param, reason) in
            ((() -> Simulation(multirate_build; Δt_base = 1//500),                   :h_max, :missing),
             (() -> Simulation(multirate_build; h_max = 1e-3, Δt_base = 1//500),     :h_max, :inexact),
             (() -> Simulation(multirate_build; h_max = 0, Δt_base = 1//500),        :h_max, :range),
             (() -> Simulation(multirate_build; h_max = 1//0, Δt_base = 1//500),     :h_max, :range),
             (() -> Simulation(multirate_build; h_max = "1//500", Δt_base = 1//500), :h_max, :not_a_quantity),
             (() -> Simulation(multirate_build; h_max = 1//500, Δt_base = 1//500, localization_reltol = 1e-6,
                               localization_abstol = 1e-6), :localization_abstol, :both_given))
            d = only(diagnostics(failure(f)))
            @test d isa DeploymentInvalid && d.parameter === param && d.reason === reason
        end
        # A bound that no base tick divides deploys: the two stand in no required
        # ratio (D-445, D-449).
        off_grid = Deployment(multirate_build; h_max = 1//300, Δt_base = 1//500)
        @test off_grid.h_max === 1//300 &&
              [e.D for e in off_grid.schedule.rows] == [1, 5, 10]

        # The call is the barrier (§9.1, D-229): `h_max` and the event
        # parameters are independent premises, so both refusals arrive in one throw.
        err = failure(() -> Simulation(multirate_build; h_max = 1e-3, Δt_base = 1//500,
                                       firing_budget = 0))
        @test Set((d.parameter, d.reason) for d in diagnostics(err)) ==
              Set([(:h_max, :inexact), (:firing_budget, :range)])

        # Deploying, materializing and initializing are separate calls (§9.2,
        # D-254, D-256, D-261), each with its own barrier: `log_every` is the
        # door's keyword, refused under `ArgumentInvalid` before any write.
        sim = Simulation(multirate_build; h_max = 1//500, Δt_base = 1//500)
        d = only(diagnostics(failure(() -> init!(sim; log_every = 0))))
        @test d isa ArgumentInvalid && d.call === :init! && d.argument === :log_every
        @test lifecycle(sim) === :built

        # `Δt_base` is an independent premise: the explicit keyword reads only
        # itself and its absence reads the tiers and the anchors, so neither is
        # suppressed by an unsound bound or floor (D-484).
        err = failure(() -> Simulation(multirate_build; h_max = 1e-3, Δt_base = 1e-3))
        @test Set((d.parameter, d.reason) for d in diagnostics(err)) ==
              Set([(:h_max, :inexact), (:Δt_base, :inexact)])
        err = failure(() -> Simulation(multirate_build; h_max = 1e-3, h_min = 0))
        @test Set((d.parameter, d.reason) for d in diagnostics(err)) ==
              Set([(:h_max, :inexact), (:h_min, :range), (:Δt_base, :unanchored)])
        # `Δt_base = :derive` is no longer a source: a `Symbol` is no quantity
        # (D-484).
        d = only(diagnostics(failure(() -> Deployment(multirate_build; h_max = 1//500,
                                                      Δt_base = :derive))))
        @test (d.parameter, d.reason, d.value) == (:Δt_base, :not_a_quantity, Symbol)

        # A non-dividing anchor is refused with its declaring scope and key, and the
        # attribution is named off the pool (§9.2, D-187). `MultiRate`'s pool is the
        # one anchor period, and a pool of one refines nothing.
        err = failure(() -> Simulation(multirate_build; h_max = 1//500, Δt_base = 3//250))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa DeploymentInvalid && d.reason === :anchor_period
        @test d.scope == "" && d.key === :gnss && d.grid.admissible == 1//50
        @test [(e.kind, e.value, e.factor) for e in d.grid.pool] == [(:period, 1//50, 1)]

        # A driving offset's refusal carries the repair: the nearest offsets on the
        # grid the rest of the pool already supports (§9.2, D-187).
        offset = Group((; a = TickCounter(), b = TickCounter());
                       sample_times = (; a = Absolute(1//500), b = Absolute(1//10, 1//150)))
        d = only(diagnostics(failure(() -> Simulation(offset; h_max = 1//500, Δt_base = 1//500))))
        @test d isa DeploymentInvalid && d.reason === :anchor_offset
        @test d.grid.admissible == 1//1500
        @test only(e.alternatives for e in d.grid.pool if e.kind === :offset) ==
              [3//500, 1//125]

        # One anchor per `Absolute` entry: a bare container key's elements share
        # it, so the pool holds no twin to mask the offset's leave-one-out factor,
        # and the offset is named as a driver with its repair (§8.7, §9.1, §9.2).
        anchored_build = build(AnchoredBank((TickCounter(), TickCounter()), TickCounter()))
        @test length(anchored_build.structure.anchors) == 2
        @test [Tuple(e.timing) for e in anchored_build.structure.components] ==
              [(1, 1, 0), (1, 1, 0), (2, 1, 0)]
        d = only(diagnostics(failure(() -> Deployment(anchored_build; h_max = 1//500,
                                                      Δt_base = 1//500))))
        @test d isa DeploymentInvalid && d.reason === :anchor_offset
        @test [(e.kind, e.factor) for e in d.grid.pool] ==
              [(:period, 1), (:period, 10), (:offset, 3)]
        @test only(e.alternatives for e in d.grid.pool if e.kind === :offset) ==
              [3//500, 1//125]

        # A period and an offset whose counts of base ticks leave `Int` at a base
        # tick finer than the gcd are refused as their anchor, never as a raw
        # overflow: `2^62` seconds over a quarter-second base tick, which the build
        # admits at its gcd of 1 s (D-465).
        huge = Group((; a = TickCounter());
                     sample_times = (; a = Absolute(2^62, 2^62 - 1)))
        err = failure(() -> Deployment(build(huge); h_max = 1//4, Δt_base = 1//4))
        @test Set((d.parameter, d.reason, d.value) for d in diagnostics(err)) ==
              Set([(:Δt_base, :anchor_period, (2^62)//1),
                   (:Δt_base, :anchor_offset, (2^62 - 1)//1)])
    end

    @testset "a time quantity of any integer type is taken at its value, and one `Rational{Int}` cannot hold is refused as its parameter's range (§9.2, D-229, D-454, D-459)" begin
        multirate_build = build(MultiRate())
        reference = Deployment(multirate_build; h_max = 1//500, Δt_base = 1//250, h_min = 1//1000)
        @test Deployment(multirate_build; h_max = big(1)//500, Δt_base = Int32(1)//Int32(250),
                         h_min = Int16(1)//Int16(1000)) == reference
        feedback_build = build(feedback_model())
        @test Deployment(feedback_build; h_max = Int8(1), Δt_base = big(1)).h_max === 1//1
        # `Bool` is an integer to Julia, so `true` is one second.
        @test Deployment(feedback_build; h_max = true).h_max === 1//1
        # Past `Int`, each keyword is refused on its own premise, every one in
        # the one throw (D-229).
        err = failure(() -> Deployment(multirate_build; h_max = big(2)^70,
                                       Δt_base = big(1)//big(2)^70, h_min = Int128(2)^64 // 3))
        @test Set((d.parameter, d.reason, d.value) for d in diagnostics(err)) ==
              Set([(:h_max, :range, big(2)^70), (:Δt_base, :range, big(1)//big(2)^70),
                   (:h_min, :range, Int128(2)^64 // 3)])
    end

    @testset "a divisor composed with its anchor past `Int` is the base tick's refusal, never wrapped (§9.2, §10.5, D-445, D-459)" begin
        # `Relative(2^30)` under a `2^40` s anchor over a `2^-20` s base tick:
        # the anchor counts `2^60` base ticks, its member `2^90`, a period past `Int`.
        rig = Group((; g = Group((; a = TickCounter()); sample_times = (; a = Relative(2^30))));
                    sample_times = (; g = Absolute(2^40)))
        d = only(diagnostics(failure(() -> Deployment(build(rig); h_max = 1//2^20,
                                                      Δt_base = 1//2^20))))
        @test d isa DeploymentInvalid && d.parameter === :Δt_base && d.reason === :range &&
              d.value == 1//2^20 && d.related === nothing
        # A coarser grid holds it, and the divisor composes exactly.
        deployment = Deployment(build(rig); h_max = 2^60, Δt_base = 2^10)
        @test [(row.D, row.Φ) for row in deployment.schedule.rows] == [(2^60, 0)]
        @test [(scope.D, scope.Φ) for scope in deployment.schedule.scopes] == [(2^30, 0)]
        # Collected with the event parameters' faults in the one throw, as every
        # refusal of the grid is (D-229).
        err = failure(() -> Deployment(build(rig); h_max = 1//2^20, Δt_base = 1//2^20,
                                       firing_budget = 0))
        @test Set((d.parameter, d.reason) for d in diagnostics(err)) ==
              Set([(:Δt_base, :range), (:firing_budget, :range)])
    end

    @testset "an absent Δt_base derives only under an all-anchored model (§9.1, §9.2, D-484)" begin
        # Deriving with an unanchored component present would be action at a
        # distance: refused constructively, naming the components whose periods
        # would rescale.
        d = only(diagnostics(failure(() -> Simulation(build(MultiRate()); h_max = 1//500))))
        @test d isa DeploymentInvalid
        @test d.parameter === :Δt_base && d.reason === :unanchored
        @test "fcs/inner" in d.paths

        # All anchored: the pool is every period and every nonzero offset, and the
        # derived value is its GCD — the offset drives the grid 2× finer here.
        anchored = Group((; c = TickCounter());
                         sample_times = (; c = Absolute(1//50, 1//100)))
        sim = @test_logs Simulation(anchored; h_max = 1//500)
        @test sim.model.deployment.Δt_base === 1//100
        @test [(e.D, e.Φ) for e in sim.model.deployment.schedule.rows] == [(2, 1)]

        # The offset alone refines, so the grid is twice the fastest declared work.
        # The report names it with the repair, no offset keeping the 50 Hz grid
        # (§9.2, D-187), and the deployment warns nothing (D-485).
        @test warnings(sim.model.deployment) == Diagnostic[]
        driver = only(e for e in _grid_report(sim.model.deployment.build.structure.anchors).pool
                      if e.factor > 1)
        @test driver.kind === :offset && driver.factor == 2
        @test driver.alternatives == [0//1]
    end
end

function discrete_grid_attribution()
    @testset "the grid attribution is exact, and derivation prints nothing (§9.2, D-187, D-484)" begin
        # The companion's worked case: a 500 Hz anchor and a 10 Hz one offset by
        # 1//150 s. The offset's denominator brings the prime 3 the rest of the pool
        # has not, so the derived grid is three times finer than the 500 Hz period.
        comp = Group((; a = TickCounter(), b = TickCounter());
                     sample_times = (; a = Absolute(1//500), b = Absolute(1//10, 1//150)))
        deployment = @test_logs Deployment(build(comp); h_max = 1//1500)
        # No artifact holds the report: it is derived from the structure's
        # anchors where it is read (D-466).
        grid = _grid_report(deployment.build.structure.anchors)
        @test deployment.Δt_base === 1//1500
        @test grid.admissible == 1//1500 &&
              [row.D for row in deployment.schedule.rows] == [3, 150]

        # The pool is one entry per anchor period and one per nonzero offset, in
        # anchor order, periods first, each carrying its anchor's declaring scope and key.
        @test [(e.kind, e.value) for e in grid.pool] ==
              [(:period, 1//500), (:period, 1//10), (:offset, 1//150)]
        @test [(e.scope, e.key) for e in grid.pool] == [("", :a), ("", :b), ("", :b)]

        # Leave-one-out: how much coarser the grid would be without each entry.
        # Both the 500 Hz period and the offset drive, which is the honest answer —
        # without the period the offset alone would suffice, and the 10 Hz period
        # refines nothing.
        @test [e.factor for e in grid.pool] == [10, 1, 3]

        # Prime attribution, the sharper cut: 1500 = 2²·3·5³, with 2² and 5³ from
        # the 500 Hz period alone and the single prime 3 from the offset alone.
        @test grid.primes == [(prime = 2, power = 2, suppliers = [1]),
                              (prime = 3, power = 1, suppliers = [3]),
                              (prime = 5, power = 3, suppliers = [1])]

        # The driving offset's repair: its neighbours on the 1//500 grid the rest of
        # the pool supports. Only a driving offset gets them.
        @test grid.pool[3].alternatives == [3//500, 1//125]
        @test isempty(grid.pool[1].alternatives) && isempty(grid.pool[2].alternatives)

        # The fastest declared work ticks every third base tick, so two
        # boundaries in three are empty, and the deployment warns nothing (D-485).
        @test warnings(deployment) == Diagnostic[]
        @test [e.value for e in grid.pool if e.factor > 1] == [1//500, 1//150]

        # Drop the offset and the prime 3 goes with it: the grid is the 500 Hz
        # period itself, and the fastest work fills every base tick.
        plain = Group((; a = TickCounter(), b = TickCounter());
                      sample_times = (; a = Absolute(1//500), b = Absolute(1//10)))
        deployment2 = @test_logs Deployment(build(plain); h_max = 1//500)
        grid2 = _grid_report(deployment2.build.structure.anchors)
        @test grid2.admissible == 1//500 && [e.factor for e in grid2.pool] == [50, 1]
        @test [row.D for row in deployment2.schedule.rows] == [1, 50] &&
              warnings(deployment2) == Diagnostic[]

        # Where every entry divides what the others already give, no entry refines
        # another.
        harmonic = Group((; a = TickCounter(), b = TickCounter(), c = TickCounter());
                         sample_times = (; a = Absolute(1//4), b = Absolute(1//6),
                                    c = Absolute(1//12)))
        deployment3 = @test_logs Deployment(build(harmonic); h_max = 1//12)
        grid3 = _grid_report(deployment3.build.structure.anchors)
        @test grid3.admissible == 1//12 && [e.factor for e in grid3.pool] == [1, 1, 1]
        @test [row.D for row in deployment3.schedule.rows] == [3, 2, 1] &&
              warnings(deployment3) == Diagnostic[]
    end

    @testset "the prime attribution's trial division stops at its cap and never wraps (§9.2, D-187, D-459)" begin
        anchored(rates) = build(Group(NamedTuple{keys(rates)}(Tuple(TickCounter() for _ in rates));
                                      sample_times = rates))
        primes_of(deployment) = _grid_report(deployment.build.structure.anchors).primes
        # The trial division stops at its cap, the cofactor above it whole, and
        # never wraps: a prime denominator near `2^61` derives at once, one
        # near `2^63` is refused rather than hung.
        prime = 2^61 - 1
        deployment = Deployment(anchored((; a = Absolute(1//prime))); h_max = 1)
        @test primes_of(deployment) == [(prime = prime, power = 1, suppliers = [1])]
        d = only(diagnostics(failure(() -> Deployment(
            anchored((; a = Absolute(1//(typemax(Int) - 24)))); h_max = 1, Δt_base = 1))))
        @test d.reason === :anchor_period
        # Two primes past the cap stay one cofactor; the primes below it split.
        (p, q) = (1_048_583, 1_048_589)
        @test _prime_powers(p * q) == [(p * q, 1)]
        @test _prime_powers(2^2 * 3 * p) == [(2, 2), (3, 1), (p, 1)]
        @test _prime_powers(typemax(Int) - 24) == [(typemax(Int) - 24, 1)]
        # Two anchors that supply one prime of that cofactor each: it divides
        # neither denominator, and both are its suppliers. So is an entry that
        # supplies one prime beside an entry that supplies the whole cofactor.
        one_each = Deployment(anchored((; a = Absolute(1//p), b = Absolute(1//q))); h_max = 1)
        @test primes_of(one_each) == [(prime = p * q, power = 1, suppliers = [1, 2])]
        part_and_whole = Deployment(anchored((; a = Absolute(1//p), b = Absolute(1//(p * q))));
                                    h_max = 1)
        @test primes_of(part_and_whole) == [(prime = p * q, power = 1, suppliers = [1, 2])]
        # A prime power keeps the divisibility rule: `2^2` is the first entry's alone.
        powers = Deployment(anchored((; a = Absolute(1//4), b = Absolute(1//2))); h_max = 1)
        @test primes_of(powers) == [(prime = 2, power = 2, suppliers = [1])]
    end
end

function discrete_overflow_refusals()
    # --- the build's trial binding (§9.1, §9.2, D-465) -----------------------------
    # The build binds once at `Δt_base = gcd(pool)`, where every count is
    # least, and refuses a count past `Int` there on the entry that composed it.
    # Each case is pinned from both sides: the refused tree, and its neighbour
    # across the frontier, which builds and deploys at the gcd, typed here as a
    # literal so the oracle shares no code with the trial. It deploys beside a
    # component due at every base tick, since a run also counts up to its first
    # due instant.
    deploys(root, g) =
        Deployment(build(Group((; root, each = TickCounter()); sample_times = (; each = Relative(1))));
                   h_max = g, Δt_base = g)

    @testset "a pool whose gcd, or an anchor's count at it, leaves `Int` is refused at the build on the anchor's entry, and its neighbour deploys at the gcd (§9.1, §9.2, D-465)" begin
        anchored(rates) = Group(NamedTuple{keys(rates)}(Tuple(TickCounter() for _ in rates));
                                sample_times = rates)
        refusals(root) = [(d isa RatesViolation && d.reason === :range, d.path, d.key, d.value)
                          for d in diagnostics(failure(() -> build(root)))]

        # Two coprime denominators near `2^40`: no `Rational{Int}` holds the gcd,
        # so the refusal lands on every anchor's entry. Near `2^31` the gcd fits.
        far = (; a = Absolute(1//(2^40 + 1)), b = Absolute(1//(2^40 + 3)))
        @test refusals(anchored(far)) == [(true, "", :a, far.a), (true, "", :b, far.b)]
        @test deploys(anchored((; a = Absolute(1//(2^31 + 1)),
                                  b = Absolute(1//(2^31 + 3)))),
                      1//((2^31 + 1) * (2^31 + 3))) isa Deployment
        # An offset that refines a `2^40` s period past `Int` base ticks: the gcd
        # fits, the anchor's count at it does not. Below the frontier,
        # `2^40·(2^23 - 1)` fits. The two components under it share one refusal.
        refined(d) = Group((; s = Group((; x = TickCounter(), y = TickCounter())));
                           sample_times = (; s = Absolute(2^40, 1//d)))
        @test refusals(refined(2^23 + 1)) ==
              [(true, "", :s, Absolute(2^40, 1//(2^23 + 1)))]
        @test deploys(refined(2^23 - 1), 1//(2^23 - 1)) isa Deployment
        # Three anchors with a whole grid report, no single entry refining much:
        # the two offsets together push the first anchor's count to `2^40·16850989`,
        # about `1.85e19`. The report's overflow is no test, so the build's is the
        # trial's. At `2^38` s the count fits.
        three(Δt) = anchored((; a = Absolute(Δt), b = Absolute(1, 1//4099),
                               c = Absolute(1, 1//4111)))
        root = three(2^40)
        report = _grid_report(flatten_tree(root, Diagnostic[]).anchors)
        @test report.admissible == 1//16850989 &&
              [e.factor for e in report.pool] == [1, 1, 1, 4099, 4111]
        @test refusals(three(2^40)) == [(true, "", :a, Absolute(2^40))]
        @test deploys(three(2^38), 1//16850989) isa Deployment
    end

    @testset "a divisor composed past `Int` with its anchor's count at the gcd is refused at the build on the first `Relative` entry its running count passes, once (§9.1, §9.2, D-465)" begin
        # `nest(leaf, r₁, r₂, …)` keys each level's one child `n`, so the link of
        # `rᵢ` sits at the scope path of `i - 1` segments.
        nest(leaf, rates...) =
            foldr((rate, inner) -> Group((; n = inner); sample_times = (; n = rate)), rates;
                  init = leaf)
        refusals(root) = [(d isa RatesViolation && d.reason === :range, d.path, d.key, d.value)
                          for d in diagnostics(failure(() -> build(root)))]
        # Two `Relative(2^30)` compose `Dₐ = 2^60`, which the fold holds, beneath an
        # anchor that counts 1000 base ticks at its gcd: no base tick counts the
        # product. The inner entry is the one the running count passes.
        @test only(build(nest(TickCounter(), Relative(2^30), Relative(2^30))).structure.components).timing ==
              (anchor = 0, D = 2^60, Φ = 0)
        anchor = Absolute(1, 1//1000)
        @test refusals(nest(TickCounter(), anchor, Relative(2^30), Relative(2^30))) ==
              [(true, "n/n", :n, Relative(2^30))]
        # The frontier itself: `D·1000·2^30` at the last `D` that fits, and one past.
        D = typemax(Int) ÷ (1000 * 2^30)
        @test refusals(nest(TickCounter(), anchor, Relative(2^30), Relative(D + 1))) ==
              [(true, "n/n", :n, Relative(D + 1))]
        @test first(deploys(nest(TickCounter(), anchor, Relative(2^30), Relative(D)),
                            1//1000).schedule.rows).D == D * 1000 * 2^30
        # A count that reaches `typemax(Int)` exactly still fits: the entry refused
        # is the next one, which passes it.
        @test refusals(nest(TickCounter(), Absolute(1, 1//7), Relative(typemax(Int) ÷ 7),
                            Relative(2))) ==
              [(true, "n/n", :n, Relative(2))]
        # The first entry passed is refused, not the last link, and the scope and
        # the component it covers share the one refusal.
        @test refusals(nest(TickCounter(), anchor, Relative(2^60), Relative(1))) ==
              [(true, "n", :n, Relative(2^60))]
        # Several members under one failing entry, a rate scope among them, give
        # one refusal.
        @test refusals(nest(Group((; x = TickCounter(), y = TickCounter())), anchor,
                            Relative(2^60))) ==
              [(true, "n", :n, Relative(2^60))]
        # A rate scope with no discrete member is counted too.
        D = typemax(Int) ÷ 1000
        scope_only(D) = nest(Group((; s = Sawtooth(1.0))), anchor, Relative(D))
        @test refusals(scope_only(D + 1)) == [(true, "n", :n, Relative(D + 1))]
        @test [scope.D for scope in deploys(scope_only(D), 1//1000).schedule.scopes] ==
              [1000, D * 1000]
    end

    @testset "a largest divisor that leaves no due instant in an `Int` builds, and every deployment refuses it (§9.1, §9.2, §10.5, D-465, D-578)" begin
        nest(leaf, rate) = Group((; n = leaf); sample_times = (; n = rate))
        deployed(root) = Deployment(build(root); h_max = 1, Δt_base = 1)
        # The loop looks the largest period past a position, so the last position is
        # `typemax(Int) - D`, and the first due instant past the origin has to lie
        # within it. At phase 0 that instant is `D`, and at phase 1 it is 1.
        for (rate, largest) in ((Relative, typemax(Int) ÷ 2), (Absolute, typemax(Int) ÷ 2),
                                (D -> Relative(D, 1), typemax(Int) - 1),
                                (D -> Absolute(D, 1), typemax(Int) - 1))
            model = Model(deployed(nest(TickCounter(), rate(largest))))
            init!(model)
            @test model.executor.clock.last_position == typemax(Int) - largest
            d = only(diagnostics(failure(() -> deployed(nest(TickCounter(), rate(largest + 1))))))
            @test d isa DeploymentInvalid && d.parameter === :Δt_base && d.reason === :range
        end
        # A rate scope's divisor takes no part in the margin.
        scope_only = nest(Group((; s = Sawtooth(1.0))), Relative(typemax(Int)))
        @test deployed(scope_only) isa Deployment
    end

    @testset "the trial's premise is a fold that recorded no violation, and its refusals join the walk's in one throw (§9.1, §13.1, D-229, D-465)" begin
        # An unbindable pool beside a fold violation reports the fold's alone.
        mixed = Group((; a = TickCounter(), b = TickCounter(), c = TickCounter());
                      sample_times = (; a = Absolute(1//(2^40 + 1)),
                                      b = Absolute(1//(2^40 + 3)), c = Relative(0)))
        @test [(typeof(d), d.reason, d.key) for d in diagnostics(failure(() -> build(mixed)))] ==
              [(RatesViolation, :multiplier, :c)]
        # A refused `Absolute` still pushes its anchor; the premise keeps its zero
        # period out of the gcd.
        zero_period = Group((; a = TickCounter()); sample_times = (; a = Absolute(0)))
        @test [(typeof(d), d.reason) for d in diagnostics(failure(() -> build(zero_period)))] ==
              [(RatesViolation, :period)]
        # The trial runs ahead of the walk's barrier, so an unfed input and an
        # unbindable count are one throw.
        unfed = Group((; g = Gain(1.0),
                         c = Group((; n = TickCounter()); sample_times = (; n = Relative(2))));
                      sample_times = (; c = Absolute(1, 1//typemax(Int))))
        @test Set((typeof(d), d.reason) for d in diagnostics(failure(() -> build(unfed)))
                  if d isa RatesViolation) == Set([(RatesViolation, :range)])
        @test any(d -> d isa UnconnectedInput, diagnostics(failure(() -> build(unfed))))
    end

    @testset "an offset's neighbour `Rational{Int}` cannot hold is not offered, and its pool deploys (§9.2, D-187, D-459)" begin
        anchored(rates) = build(Group(NamedTuple{keys(rates)}(Tuple(TickCounter() for _ in rates));
                                      sample_times = rates))
        pool(τ, E) = anchored((; a = Absolute(2^20, τ), c = Absolute(2^20 // E)))
        # The rest of the pool supports the grid `2^20//E`. With `E = 2^45 + 3` the
        # offset `2^21//3` sits between steps near `2^44`, so both neighbours have
        # a numerator past `Int`, while every anchor counts its base ticks in one at
        # the gcd `g`. The pool deploys on every path, and its offset still drives.
        E = 2^45 + 3
        g = 2^20 // (3E)
        reviewed = pool(2^21 // 3, E)
        deployments = (Deployment(reviewed; h_max = g, Δt_base = g),
                       Deployment(reviewed; h_max = g))
        for deployment in deployments
            @test deployment.Δt_base === g
        end
        grid = _grid_report(reviewed.structure.anchors)
        @test grid.admissible == g
        @test [(e.kind, e.value, e.factor, e.alternatives) for e in grid.pool] ==
              [(:period, 2^20 // 1, 1, Rational{Int}[]), (:period, 2^20 // E, E, Rational{Int}[]),
               (:offset, 2^21 // 3, 3, Rational{Int}[])]
        # Each neighbour is dropped alone. At `E = 2^47 + 57` the lower neighbour
        # shares the factor 5 with `E` and fits, the upper does not; at
        # `E = 2^47 + 47` the converse, and a sum `lower + partial` would leave
        # `Int` on the way to the upper one.
        for (E, side, neighbour) in ((2^47 + 57, <, 4216398645420883968 // 28147497671077),
                                     (2^47 + 47, >, 4216398645420883968 // 28147497671075))
            deployment = Deployment(pool(2^20 // 7, E); h_max = 2^20 // (7E))
            offset = only(e for e in _grid_report(deployment.build.structure.anchors).pool
                          if e.kind === :offset)
            @test offset.factor == 7 && offset.alternatives == [neighbour] &&
                  side(neighbour, 2^20 // 7)
        end
        # Where both neighbours fit, both are offered.
        deployment = Deployment(pool(2^21 // 3, 2^33 + 5); h_max = 2^20 // (3 * (2^33 + 5)))
        @test only(e.alternatives for e in _grid_report(deployment.build.structure.anchors).pool
                   if e.kind === :offset) ==
              [6004799505956864 // 8589934597, 6004799507005440 // 8589934597]
    end
end

function discrete_sampled_loop()
    # --- multi-rate: the gate at run time (§6.3) ------------------------------------

    @testset "boundary zero admits Φ₀ = 0 for updates, and publishes every output stage" begin
        # `z` at Relative(2, 1) is not due at boundary zero: its first tick is at
        # Φ₀·Δt_base. Its output stage runs there all the same (D-205), publishing
        # from the t₀ table — the ramp *at t₀*, not the build probe's value; the
        # dueness the gate reads at index 0 governs the `s_update` updates alone (§6.3).
        late = Group((; src = Ramp(5.0), z = ZOH());
                     local_wires = ("src/out" => "z/in",),
                     output_wires = ("z/out" => "y",),
                     sample_times = (; z = Relative(2, 1)))
        sim = Simulation(late; h_max = 1//100, Δt_base = 1//100)
        init!(sim)
        @test signal(sim, "", :y) == 5.0                   # the ramp at t₀, evaluated
        step!(sim)                                       # base tick 1: the first tick
        @test signal(sim, "", :y) ≈ 5.01
        step!(sim)                                       # base tick 2: not due, holds
        @test signal(sim, "", :y) ≈ 5.01
    end

    @testset "a multi-rate sampled loop matches its exact discretization" begin
        # The increment-3 reference, one level harder: the controller ticks every
        # second base tick and every base tick is two continuous steps, so the exact
        # recursion runs at Δt_ctl = D·Δt_base = 4h — and only matches if the gate
        # admits `ctl` at exactly its own ticks, the hold spans the sub-ticks and
        # off-tick boundaries, and the bundle's Δt is the compiled schedule's
        # (§8.7's single source of truth), not h or Δt_base.
        kI, ω, ζ, r, n_samples = 3.0, 2.0, 0.1, 0.7, 50
        Δt_ctl = 0.02
        A = SMatrix{2,2}(0.0, -ω^2, 1.0, -2ζ * ω)
        B = SVector(0.0, 1.0)
        Ad = exp(A * Δt_ctl)
        Bd = A \ ((Ad - I) * B)
        q, s = SVector(0.0, 0.0), 0.0
        for _ in 1:n_samples
            q, s = Ad * q + Bd * s, s + kI * Δt_ctl * (r - q[1])
        end

        # §8.7's exposed-multiplier idiom: the deployment preference arrives as a
        # constructor parameter, and the declaration stays the assembly's.
        sim = Simulation(SampledLoop(; kI, ω, ζ, ctl_rate = Relative(2)); h_max = 1//200, Δt_base = 1//100)
        @test [(e.path, e.D, e.Φ) for e in sim.model.deployment.schedule.rows] == [("ctl", 2, 0)]
        @test sim.model.deployment.schedule.rows[1].Δt ≈ Δt_ctl
        init!(sim, set(u = (ref = r,)))
        run!(sim; t_end = n_samples * Δt_ctl)
        @test state(sim, "plant").q ≈ q rtol = 1e-6
        @test signal(sim, "ctl", :u) ≈ s rtol = 1e-6
    end

    @testset "a restore continues the controller on the original grid (§6.3, §12.6, D-274)" begin
        # The loop above: the controller ticks every fourth step from `t₀`. The
        # checkpoint is taken at step 6, a base tick where the controller is not
        # due, so its store holds the state its next tick decodes beside the cell
        # it published at step 4 (D-273).
        sim = Simulation(SampledLoop(; ctl_rate = Relative(2)); h_max = 1//200, Δt_base = 1//100)
        init!(sim, set(u = (ref = 0.7,)))
        step!(sim; steps = 6)
        cp = checkpoint(sim)
        twin = Simulation(SampledLoop(; ctl_rate = Relative(2)); h_max = 1//200, Δt_base = 1//100)
        restore!(twin, cp)
        @test step!(sim; steps = 34) == step!(twin; steps = 34) == 34

        @test state(twin, "plant").q === state(sim, "plant").q
        @test state(twin, "ctl") === state(sim, "ctl")
        cells = logged_cells(sim)
        from_checkpoint = retained_part(cells, cells.boundary .≥ cp.boundary - 1)
        @test same_trajectory(logged_cells(twin), from_checkpoint)
        @test series(twin, reads()).boundary == from_checkpoint.boundary
        # the held output moves at the controller's own ticks alone: the grid
        # came with the checkpoint, never re-anchored at the restore
        held = series(twin, reads(u = get_output("ctl", :u)))
        moves = [held.boundary[i] for i in 2:length(held.u) if held.u[i] != held.u[i-1]]
        @test moves == collect(8:4:40)
    end

    @testset "the gated boundary walk does not allocate (§9.8)" begin
        sim = Simulation(MultiRate(); h_max = 1//500, Δt_base = 1//500)
        init!(sim)
        bodies = phase_bodies(sim)
        for name in (:sweep_1, :sweep_2, :rhs, :ticks)
            body = bodies[name]
            body(); body(1); body(2)
            @test allocated_bytes(body) == 0
            @test allocated_bytes(body, 2) == 0             # a boundary where gates split
        end
        sim2 = Simulation(SampledLoop(; ctl_rate = Relative(2)); h_max = 1//200, Δt_base = 1//100)
        init!(sim2, set(u = (ref = 0.0,)))
        integrate!(sim2.model, 0.005); offtick_boundary!(sim2.model); boundary!(sim2.model, 3)
        @test allocated_bytes(integrate!, sim2.model, 0.005) == 0
        @test allocated_bytes(offtick_boundary!, sim2.model) == 0
        @test allocated_bytes(boundary!, sim2.model, 3) == 0
    end

    @testset "an overlaid store is the next tick's state, its held cell kept until then (§12.6, §14.5, D-273, D-429)" begin
        sim = Simulation(single(TickCounter()); h_max = 1//10, Δt_base = 1//10)
        init!(sim)
        step!(sim; steps = 3)
        @test signal(sim, "c", :n) == 3 && state(sim, "c").n == 4     # the rest reading
        overlay!(sim, at("c", set(s = (n = 10,))))
        @test latest(sim).t === 0.3 && latest(sim).boundary == 3
        @test signal(sim, "c", :n) == 3                        # the held cell stays
        @test state(sim, "c").n == 10                        # the store is the next tick's state
        step!(sim)
        @test signal(sim, "c", :n) == 10 && state(sim, "c").n == 11
        # `init!` from the same copy decodes it at boundary zero, one tick ahead
        fresh = Simulation(single(TickCounter()); h_max = 1//10, Δt_base = 1//10)
        init!(fresh, at("c", set(s = (n = 10,))); t0 = 3//10)
        @test signal(fresh, "c", :n) == 10 && state(fresh, "c").n == 11
    end

    @testset "an overlay keeps the grid: the controller moves at its own ticks (§6.3, §12.6, D-429)" begin
        # The loop of the restore test above, overlaid at step 6, a base tick
        # where the controller is not due: its held command stays until step 8.
        sim = Simulation(SampledLoop(; ctl_rate = Relative(2)); h_max = 1//200, Δt_base = 1//100)
        init!(sim, set(u = (ref = 0.7,)))
        step!(sim; steps = 6)
        held = signal(sim, "ctl", :u)
        overlay!(sim, at("ctl", set(s = (acc = 0.0,))))
        @test signal(sim, "ctl", :u) === held && state(sim, "ctl").acc == 0.0
        @test step!(sim; steps = 34) == 34
        held = series(sim, reads(u = get_output("ctl", :u)))
        moves = [held.boundary[i] for i in 2:length(held.u) if held.u[i] != held.u[i-1]]
        @test moves == collect(8:4:40)
    end
end

function test_discrete()
    discrete_one_rate()
    discrete_frozen_activation()
    discrete_frozen_init()
    discrete_rate_fold()
    discrete_artifact()
    discrete_base_tick()
    discrete_grid_attribution()
    discrete_overflow_refusals()
    discrete_sampled_loop()
end
