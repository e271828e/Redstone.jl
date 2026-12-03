# The A/B harness on the examples' longitudinal aircraft: `flight_modes` under
# the cascade, alone or as a fleet of AB_FLEET aircraft under one root.
#     JULIA_LOAD_PATH=<Redstone>:<Redstone>/examples:@stdlib julia --startup-file=no -t 1 ab_aircraft.jl v0h Ah head ...
# Env: AB_FLEET (1), AB_ROUNDS (8), AB_SAMPLES (100), AB_FRAMES (1000), EXAMPLES (the examples' src).
using StaticArrays, Printf, Statistics, LinearAlgebra, ControlSystemsBase

const FLEET = parse(Int, get(ENV, "AB_FLEET", "1"))
const ROUNDS = parse(Int, get(ENV, "AB_ROUNDS", "8"))
const SAMPLES = parse(Int, get(ENV, "AB_SAMPLES", "100"))
const FRAMES = parse(Int, get(ENV, "AB_FRAMES", "1000"))
const EXAMPLES = ENV["EXAMPLES"]

const aircraft = quote
    module RedstoneExamples
    using ..Redstone
    import ..Redstone: AbstractComponent, StateEvent, x_init, m_init, s_init, u_types, y_types, y_state, y_feedthrough, x_deriv,
        state_events, set, at, combine, TrimProblem, reads, get_state, get_deriv,
        get_input_face, get_output, taps, Absolute, Relative, Group, input_passthrough
    import ..Redstone.Library: Constant, StopRequest, GaussianWhiteNoise, Fn, Pack, Unpack, Switch, Select, UnitDelay,
        RateLimiter, FirstOrderLag, PID, DiscretePID, DiscreteLQRTracker
    using StaticArrays: SMatrix, SVector
    using LinearAlgebra: Diagonal
    using ControlSystemsBase: lqr, Continuous
    include(joinpath($EXAMPLES, "longitudinal.jl"))
    end
    using .Redstone
    import .Redstone: Model, Simulation, frame!, init!, trim!, linearize, set, at, combine, override, Group, input_passthrough
    import .RedstoneExamples: Longitudinal, level_flight, longitudinal_taps, flight_modes, manual, CASCADE

    function aircraft_model(fleet)
        sim = Simulation(Longitudinal(); Δt_frame = 1//100)
        solution = trim!(sim, level_flight(); baseline = set(u = (δe = 0.0, δt = 0.5))).solution
        linearization = linearize(sim, longitudinal_taps())
        one() = flight_modes(solution, linearization)
        initial = override(manual(solution), set(u = (mode = CASCADE,)))
        if fleet == 1
            model = Model(one(); Δt_frame = 1//400, Δt_base = 1//200)
            init!(model, initial)
        else
            names = Tuple(Symbol(:a, i) for i in 1:fleet)
            root = Group(NamedTuple{names}(Tuple(one() for _ in 1:fleet));
                         input_wires = g -> Tuple(Iterators.flatten(
                             input_passthrough(g, string(n); prefix = string(n, "_")) for n in names)))
            model = Model(root; Δt_frame = 1//400, Δt_base = 1//200)
            init!(model, combine((at(string(n), initial) for n in names)...))
        end
        model
    end

    function frames!(model, k0, n)
        for k in k0+1:k0+n
            frame!(model, k)
        end
        k0 + n
    end

    function sample!(model, k, n, samples)
        best = typemax(UInt64)
        for _ in 1:samples
            t0 = time_ns()
            k[] = frames!(model, k[], n)
            best = min(best, time_ns() - t0)
        end
        best / n
    end

    function describe(model)
        bodies = model.exec.bodies
        for name in (:sweep_1, :sweep_2, :rhs, :ticks)
            hasproperty(bodies, name) || continue
            body = getfield(bodies, name)
            body isa Dict && continue
            println("BODY ", name, " interior ", [length(c.entries) for c in body.interior],
                    " boundary ", [length(c.entries) for c in body.boundary])
        end
        println("COMPONENTS ", length(model.deployment.build.structure.components))
    end
end

function load_variant(name)
    wrapper = Module(Symbol(:W_, name))
    Base.include(wrapper, joinpath(@__DIR__, "variants", name, "src", "Redstone.jl"))
    for ex in aircraft.args
        ex isa LineNumberNode || Core.eval(wrapper, ex)
    end
    wrapper
end

function main(names, wrappers)
    cases = [(name, wrapper, wrapper.aircraft_model(FLEET), Ref(0)) for (name, wrapper) in zip(names, wrappers)]
    "describe" in keys(ENV) && cases[1][2].describe(cases[1][3])
    for (_, wrapper, model, k) in cases
        wrapper.sample!(model, k, FRAMES, 10)
    end
    times = zeros(ROUNDS, length(cases))
    for r in 1:ROUNDS
        order = circshift(collect(eachindex(cases)), r)
        isodd(r) || reverse!(order)
        for i in order
            _, wrapper, model, k = cases[i]
            times[r, i] = wrapper.sample!(model, k, FRAMES, SAMPLES)
        end
    end
    for (i, (name, _, _, _)) in enumerate(cases)
        @printf("CASE %-6s least %7.1f  median %7.1f  spread %5.1f\n", name,
                minimum(times[:, i]), median(times[:, i]), maximum(times[:, i]) - minimum(times[:, i]))
    end
end

if !isdefined(Main, :SCAN)
    Base.invokelatest(main, ARGS, [load_variant(name) for name in ARGS])
end
