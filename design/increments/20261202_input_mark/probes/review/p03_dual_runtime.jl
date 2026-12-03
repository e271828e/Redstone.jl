# Charter item 2: a read of a marked face at run time under the Dual
# activation, past the activation's probe, so `_species` matches by names.
include(joinpath(pwd(), "test", "RedstoneTests.jl"))
module P03
using ..RedstoneTests
const R = RedstoneTests
import Redstone
import Redstone: AbstractComponent, NoFeedthrough, x_init, u_types, y_types,
    y_feedthrough, x_deriv
using Redstone: Model, init!, set, combine, linearize, taps, get_state, get_output, StepError,
    BundleFieldError
import ForwardDiff

struct DualLateRT <: AbstractComponent end
x_init(::DualLateRT) = (q = 0.0,)
u_types(::DualLateRT) = (a = Float64, b = NoFeedthrough{Float64})
y_types(::DualLateRT) = (y = Float64,)
y_feedthrough(::DualLateRT, (; x, u)) =
    (y = (x.q isa ForwardDiff.Dual && ForwardDiff.value(x.q) > 5) ? x.q + u.a + u.b : x.q + u.a,)
x_deriv(::DualLateRT, (; x, u)) = (q = -x.q + u.b,)

function main()
    model = Model(DualLateRT(); Δt_frame = 1//10)
    tp = taps(x = (q = get_state("", :q),), u = (;), y = (y = get_output("", :y),))
    err = R.failure(() -> linearize(model, tp; about = combine(set(u = (a = 1.0, b = 2.0)), set(x = (q = 6.0,)))))
    println("(e3) Dual runtime branch: ", typeof(err))
    if err isa StepError
        println("   cursor = ", err.cursor, " host = ", err.host)
        err.cause isa BundleFieldError &&
            println("   reason = ", err.cause.reason, " field = ", err.cause.field, " legal = ", err.cause.legal)
    end
end
end
P03.main()
