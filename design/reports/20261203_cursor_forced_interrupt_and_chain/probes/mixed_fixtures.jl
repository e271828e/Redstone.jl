# Stages for the mixed chunk: what the compiler sees between two cursor stores.
const mixed_fixtures = quote
    # A stage with a long inlined loop: no call, no allocation, no safepoint.
    struct SlowGain <: AbstractComponent
        n::Int
    end
    x_init(::SlowGain) = nothing
    u_types(::SlowGain) = (e = Float64,)
    y_types(::SlowGain) = (out = Float64,)
    @inline function y_feedthrough(c::SlowGain, (; u))
        acc = u.e
        for _ in 1:c.n
            acc = acc * 0.9999999 + 1.0e-7
        end
        (out = acc,)
    end

    # A stage that polls the safepoint and does nothing else the compiler calls.
    struct PollGain <: AbstractComponent
        n::Int
    end
    x_init(::PollGain) = nothing
    u_types(::PollGain) = (e = Float64,)
    y_types(::PollGain) = (out = Float64,)
    @inline function y_feedthrough(c::PollGain, (; u))
        acc = u.e
        for _ in 1:c.n
            GC.safepoint()
            acc = acc * 0.9999999 + 1.0e-7
        end
        (out = acc,)
    end

    # A stage that allocates in its loop.
    struct AllocGain <: AbstractComponent
        n::Int
    end
    x_init(::AllocGain) = nothing
    u_types(::AllocGain) = (e = Float64,)
    y_types(::AllocGain) = (out = Float64,)
    const SINK = Ref{Any}(nothing)
    @inline function y_feedthrough(c::AllocGain, (; u))
        acc = u.e
        for _ in 1:c.n
            SINK[] = Ref(acc)
            acc = acc * 0.9999999 + 1.0e-7
        end
        (out = acc,)
    end

    # A long stage in a straight line: 4000 multiply-adds, no loop, no call.
    struct LongGain <: AbstractComponent
        k::Float64
    end
    x_init(::LongGain) = nothing
    u_types(::LongGain) = (e = Float64,)
    y_types(::LongGain) = (out = Float64,)
    @generated function long_body(k::Float64, e::Float64)
        Expr(:block, Expr(:meta, :inline), :(acc = e),
             (:(acc = acc * k + 1.0e-7) for _ in 1:4000)..., :acc)
    end
    @inline y_feedthrough(c::LongGain, (; u)) = (out = long_body(c.k, u.e),)

    function mixed_model(pattern, n = 1)
        N = length(pattern)
        names = Tuple(Symbol(:g, i) for i in 1:N)
        comp(p) = p == 'c' ? CallGain(1.0) : p == 's' ? SlowGain(n) : p == 'p' ? PollGain(n) :
                  p == 'a' ? AllocGain(n) : p == 'l' ? LongGain(0.9999999) : Gain(1.0)
        chain = Group(NamedTuple{(:plant, names...)}((Plant(), (comp(p) for p in pattern)...));
                      local_wires = (("plant/y" => "g1/e"),
                                     (("g$i/out" => "g$(i+1)/e") for i in 1:N-1)...),
                      input_wires = ("in" => "plant/u",))
        model = Model(chain; Δt_frame = 1//100)
        init!(model, set(u = (in = 1.0,)))
        model
    end
end
