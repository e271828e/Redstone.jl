# How many times one frame runs each stage of the chain's plant and of a gain.
using StaticArrays
include(joinpath(@__DIR__, "ab_fixtures.jl"))
wrapper = load_variant(ARGS[1])
Core.eval(wrapper, quote
    const COUNTS = zeros(Int, 4)
    struct CPlant <: AbstractComponent end
    x_init(::CPlant) = (q = SVector(0.0, 0.0),)
    u_types(::CPlant) = (u = Float64,)
    y_types(::CPlant) = (y = Float64, power = Float64)
    y_state(::CPlant, (; x)) = (COUNTS[1] += 1; (y = x.q[1],))
    y_feedthrough(::CPlant, (; x, u)) = (COUNTS[2] += 1; (power = u.u * x.q[2],))
    x_deriv(::CPlant, (; x, u)) = (COUNTS[3] += 1; (q = SVector(x.q[2], -x.q[1] + u.u),))
    struct CGain <: AbstractComponent end
    x_init(::CGain) = nothing
    u_types(::CGain) = (e = Float64,)
    y_types(::CGain) = (out = Float64,)
    y_feedthrough(::CGain, (; u)) = (COUNTS[4] += 1; (out = u.e,))
    function count_model()
        g = Group((; plant = CPlant(), g1 = CGain()); local_wires = ("plant/y" => "g1/e",),
                  input_wires = ("in" => "plant/u",))
        model = Model(g; Δt_frame = 1//100)
        init!(model, set(u = (in = 1.0,)))
        frame!(model, 1); frame!(model, 2)
        COUNTS .= 0
        frame!(model, 3)
        println("per frame: plant y_state ", COUNTS[1], ", plant y_feedthrough ", COUNTS[2],
                ", plant x_deriv ", COUNTS[3], ", gain y_feedthrough ", COUNTS[4])
    end
end)
Base.invokelatest(wrapper.count_model)
