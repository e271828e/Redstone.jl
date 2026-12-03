# Charter item 2 at the Dual activation: a read of a marked face taken only
# when the scalar is a Dual (the linearize pass), and the linearization of a
# loop through a marked face against its closed form.
include(joinpath(pwd(), "test", "RedstoneTests.jl"))
module P02
using ..RedstoneTests
const R = RedstoneTests
import Redstone
import Redstone: AbstractComponent, NoFeedthrough, x_init, u_types, y_types,
    y_feedthrough, x_deriv
using Redstone: Model, init!, set, combine, linearize, taps, get_state, get_output, StepError,
    BundleFieldError

struct DualLate <: AbstractComponent end
x_init(::DualLate) = (q = 0.0,)
u_types(::DualLate) = (a = Float64, b = NoFeedthrough{Float64})
y_types(::DualLate) = (y = Float64,)
y_feedthrough(::DualLate, (; x, u)) = (y = x.q isa Float64 ? x.q + u.a : x.q + u.a + u.b,)
x_deriv(::DualLate, (; x, u)) = (q = -x.q + u.b,)

function main()
    model = Model(DualLate(); Δt_frame = 1//10)
    tp = taps(x = (q = get_state("", :q),), u = (;), y = (y = get_output("", :y),))
    err = R.failure(() -> linearize(model, tp; about = set(u = (a = 1.0, b = 2.0))))
    println("(e2) Dual-only branch: ", typeof(err))
    err isa Redstone.DiagnosticError && (d = Redstone.diagnostic(err); println("   ", d.reason, " ", d.field, " ", d.legal, " family=", d.family))
    if err isa StepError
        println("   cursor = ", err.cursor, " host = ", err.host)
        err.cause isa BundleFieldError &&
            println("   reason = ", err.cause.reason, " field = ", err.cause.field, " legal = ", err.cause.legal)
        err.cause isa BundleFieldError || println("   cause = ", sprint(showerror, err.cause)[1:min(end, 300)])
    end
    # The marked loop of test_build: ẋ = b = 0.5 (x + a) + 1 with a = 2, so A = 0.5.
    model = Model(R.marked_loop(); Δt_frame = 1//10)
    tp = taps(x = (x = get_state("sum", :x),), u = (;), y = (y = get_output("sum", :y),))
    init!(model)
    lin = linearize(model, tp)
    println("(f) marked loop linearized: A = ", lin.A, " C = ", lin.C, " (expect A = [0.5], C = [1.0])")
end
end
P02.main()
