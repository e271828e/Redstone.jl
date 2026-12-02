# Does the backtrace at the catch tell a throw inside a dispatch from one outside?
#     julia --startup-file=no -t 1 --project=. [flags] bench/backtrace_probe.jl v0
using StaticArrays
include(joinpath(@__DIR__, "ab_fixtures.jl"))
wrapper = load_variant(get(ARGS, 1, "v0"))
Core.eval(wrapper, quote
    import .Redstone: FrameHooks, frame_top!, settled!, StepError

    struct Boom <: AbstractComponent          # throws in an inlinable body
        after::Float64
    end
    x_init(::Boom) = nothing
    u_types(::Boom) = (e = Float64,)
    y_types(::Boom) = (out = Float64,)
    y_feedthrough(c::Boom, (; u, t)) = (t > c.after && error("boom"); (out = u.e,))

    struct BoomCall <: AbstractComponent      # throws behind a real call
        after::Float64
    end
    x_init(::BoomCall) = nothing
    u_types(::BoomCall) = (e = Float64,)
    y_types(::BoomCall) = (out = Float64,)
    @noinline y_feedthrough(c::BoomCall, (; u, t)) = (t > c.after && error("boom"); (out = u.e,))

    struct Recur <: AbstractComponent         # overflows the stack
        after::Float64
    end
    x_init(::Recur) = nothing
    u_types(::Recur) = (e = Float64,)
    y_types(::Recur) = (out = Float64,)
    @noinline spin(n) = spin(n + 1) + 1
    y_feedthrough(c::Recur, (; u, t)) = (out = t > c.after ? u.e + spin(0) : u.e,)

    struct Drift <: AbstractComponent         # returns a non-conformant type later
        after::Float64
    end
    x_init(::Drift) = nothing
    u_types(::Drift) = (e = Float64,)
    y_types(::Drift) = (out = Float64,)
    y_feedthrough(c::Drift, (; u, t)) = t > c.after ? (out = 1,) : (out = u.e,)

    struct ThrowingSettle <: FrameHooks end
    frame_top!(::ThrowingSettle) = false
    settled!(::ThrowingSettle) = error("the settle hook failed")

    function probe_model(middle)
        comps = (Plant(), (Gain(1.0) for _ in 1:7)..., middle..., (Gain(1.0) for _ in 1:7)...)
        n = length(comps) - 1
        names = (:plant, (Symbol(:g, i) for i in 1:n)...)
        chain = Group(NamedTuple{names}(comps);
                      local_wires = (("plant/y" => "g1/e"),
                                     (("g$i/out" => "g$(i+1)/e") for i in 1:n-1)...),
                      input_wires = ("in" => "plant/u",))
        model = Model(chain; Δt_frame = 1//100)
        init!(model, set(u = (in = 1.0,)))
        model
    end

    const DISPATCHES = (:run_entry!, :_guard_entry!, :_fire_entry!, :run_project!)

    function report(label, model, hooks...)
        try
            for k in 1:100
                frame!(model, k, hooks...)
            end
            println(label, ": no throw")
        catch err
            trace = stacktrace(catch_backtrace())
            stop = something(findfirst(f -> f.func === :_hosted, trace), length(trace))
            inner = trace[1:stop]
            println("== ", label, ": ", typeof(err).name.name, " cause ", typeof(err.cause).name.name,
                    "  cursor ", err.cursor.path, " ", err.cursor.fn, " ", err.cursor.phase,
                    "  frames ", length(trace))
            println("   through a dispatch: ", any(f -> f.func in DISPATCHES, inner),
                    "   reached _hosted: ", any(f -> f.func === :_hosted, trace))
            for f in inner[max(1, end - 11):end]
                println("     ", f.inlined ? "[inl] " : "      ", f.func, "  ",
                        basename(string(f.file)), ":", f.line, "  linfo ",
                        f.linfo === nothing ? "nothing" : typeof(f.linfo))
            end
        end
    end
end)
Base.invokelatest() do
    w = wrapper
    w.report("inlinable stage body", w.probe_model((w.Boom(0.05),)))
    w.report("16 inlinable throwers in one chunk",
             w.probe_model(Tuple(w.Boom(0.05 + 0.01 * abs(i - 9)) for i in 1:16)))
    w.report("stage behind a call", w.probe_model((w.BoomCall(0.05),)))
    w.report("conformance failure at the scatter", w.probe_model((w.Drift(0.05),)))
    w.report("settle hook, outside every pass", w.probe_model(()), w.ThrowingSettle())
    w.report("stack overflow in a stage", w.probe_model((w.Recur(0.05),)))
end
