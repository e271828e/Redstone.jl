# The fixtures and the loader the A/B harness and the inspection script share.
const fixtures = quote
    using StaticArrays
    using .Redstone
    import .Redstone: AbstractComponent, x_init, u_types, y_types, y_state, y_feedthrough,
        x_deriv, Group, Model, frame!, init!, set

    struct Plant <: AbstractComponent
        ω::Float64
        ζ::Float64
        q₀::SVector{2,Float64}
    end
    Plant(; ω = 2.0, ζ = 0.1, q₀ = SVector(0.0, 0.0)) = Plant(ω, ζ, q₀)
    x_init(c::Plant) = (q = c.q₀,)
    u_types(::Plant) = (u = Float64,)
    y_types(::Plant) = (y = Float64, power = Float64)
    y_state(::Plant, (; x)) = (y = x.q[1],)
    y_feedthrough(::Plant, (; x, u)) = (power = u.u * x.q[2],)
    function x_deriv(c::Plant, (; x, u))
        q, ω, ζ = x.q, c.ω, c.ζ
        (q = SVector(q[2], -ω^2 * q[1] - 2ζ * ω * q[2] + u.u),)
    end

    struct Gain <: AbstractComponent
        k::Float64
    end
    x_init(::Gain) = nothing
    u_types(::Gain) = (e = Float64,)
    y_types(::Gain) = (out = Float64,)
    y_feedthrough(c::Gain, (; u)) = (out = c.k * u.e,)

    # A gain whose stage is a real call: the dispatch store is live across it.
    struct CallGain <: AbstractComponent
        k::Float64
    end
    x_init(::CallGain) = nothing
    u_types(::CallGain) = (e = Float64,)
    y_types(::CallGain) = (out = Float64,)
    @noinline y_feedthrough(c::CallGain, (; u)) = (out = c.k * u.e,)

    # A gain whose stage is a few operations deep: a chain link with work in it.
    struct PolyGain <: AbstractComponent
        k::Float64
    end
    x_init(::PolyGain) = nothing
    u_types(::PolyGain) = (e = Float64,)
    y_types(::PolyGain) = (out = Float64,)
    y_feedthrough(c::PolyGain, (; u)) =
        (out = c.k * u.e / (1.0 + 0.25 * u.e * u.e) + 0.125 * u.e,)

    function chain_model(N, fixture)
        gain() = fixture == "call" ? CallGain(1.0) : fixture == "poly" ? PolyGain(1.0) : Gain(1.0)
        names = Tuple(Symbol(:g, i) for i in 1:N)
        chain = Group(NamedTuple{(:plant, names...)}((Plant(), (gain() for _ in 1:N)...));
                      # "fan" feeds every gain from the plant, so no gain waits on
                      # another's store: the walk is bound by throughput, not by a
                      # chain of store-to-load forwards.
                      # "ring" closes the chain on the plant's input: the derivative
                      # reads the last gain, so each walk waits on the one before it.
                      local_wires = fixture == "fan" ?
                          Tuple("plant/y" => "g$i/e" for i in 1:N) :
                          (("plant/y" => "g1/e"),
                           (("g$i/out" => "g$(i+1)/e") for i in 1:N-1)...,
                           (fixture == "ring" ? ("g$N/out" => "plant/u",) : ())...),
                      input_wires = fixture == "ring" ? () : ("in" => "plant/u",))
        model = Model(chain; Δt_frame = 1//100)
        fixture == "ring" ? init!(model) : init!(model, set(u = (in = 1.0,)))
        model
    end

    function frames!(model, k0, n)
        for k in k0+1:k0+n
            frame!(model, k)
        end
        k0 + n
    end

    # The least time per frame over `samples` runs of `n` frames.
    function sample!(model, k, n, samples)
        best = typemax(UInt64)
        for _ in 1:samples
            t0 = time_ns()
            k[] = frames!(model, k[], n)
            best = min(best, time_ns() - t0)
        end
        best / n
    end
end

function load_variant(name)
    wrapper = Module(Symbol(:W_, name))
    Base.include(wrapper, joinpath(@__DIR__, "variants", name, "src", "Redstone.jl"))
    Core.eval(wrapper, fixtures)
    wrapper
end

