# Charter item 2: a wrong mark on a branch the probe does not run, on both
# tiers, inside an event round, and under the services (D-502 cursor).
# Run from the worktree root: julia --project=test --startup-file=no <this>
include(joinpath(pwd(), "test", "RedstoneTests.jl"))
module P01
using Test
using ..RedstoneTests
const R = RedstoneTests
import Redstone
import Redstone: AbstractComponent, NoFeedthrough, x_init, s_init, u_types, y_types,
    y_feedthrough, y_state, x_deriv, s_update, state_events, StateEvent
using Redstone: Simulation, Model, init!, run!, set, combine, at, signal, linearize, taps,
    get_state, get_output, StepError, BundleFieldError

# (a) discrete tier, late branch on a named contract.
struct DLate <: AbstractComponent end
s_init(::DLate) = (k = 0,)
u_types(::DLate) = (a = Float64, b = NoFeedthrough{Float64})
y_types(::DLate) = Float64
y_feedthrough(::DLate, (; s, u)) = s.k > 3 ? u.a + u.b : u.a
s_update(::DLate, (; s, u)) = (k = s.k + 1,)

# (b) discrete tier, bare marked, read whole late.
struct DBareLate <: AbstractComponent end
s_init(::DBareLate) = (k = 0,)
u_types(::DBareLate) = NoFeedthrough{Float64}
y_types(::DBareLate) = Float64
y_feedthrough(::DBareLate, b) = b.s.k > 3 ? b.u : 0.0
s_update(::DBareLate, (; s, u)) = (k = s.k + 1,)

# (c) continuous, the branch first taken in the sweep after an event's handler.
struct ELate <: AbstractComponent end
x_init(::ELate) = (q = 0.0,)
u_types(::ELate) = (a = Float64, b = NoFeedthrough{Float64})
y_types(::ELate) = Float64
y_feedthrough(::ELate, (; x, u)) = x.q > 5 ? u.a + u.b : u.a
x_deriv(::ELate, (; x)) = (q = 1.0,)
elate_guard(::ELate, (; x)) = x.q - 0.25
elate_handler(::ELate, (; x)) = (x = (q = 10.0,),)
state_events(::ELate) = (jump = StateEvent(elate_guard, elate_handler),)

# (d) the guard and the handler read the marked face, legally.
struct EReads <: AbstractComponent end
x_init(::EReads) = (q = 0.0,)
u_types(::EReads) = (a = Float64, b = NoFeedthrough{Float64})
y_types(::EReads) = Float64
y_feedthrough(::EReads, (; x, u)) = x.q + u.a
x_deriv(::EReads, (; u)) = (q = u.b,)
ereads_guard(::EReads, (; x, u)) = x.q - u.b * 0.25     # fires at t = 0.25
ereads_handler(::EReads, (; x, u)) = (x = (q = -u.b,),)
state_events(::EReads) = (jump = StateEvent(ereads_guard, ereads_handler),)

# (e) the services: a state the branch reads past a threshold.
struct SLate <: AbstractComponent end
x_init(::SLate) = (q = 0.0,)
u_types(::SLate) = (a = Float64, b = NoFeedthrough{Float64})
y_types(::SLate) = (y = Float64,)
y_feedthrough(::SLate, (; x, u)) = (y = x.q > 5 ? u.a + u.b : x.q + u.a,)
x_deriv(::SLate, (; x, u)) = (q = -x.q + u.b,)

show_err(tag, err) = begin
    println(tag, ": ", typeof(err))
    if err isa StepError
        println("   cursor = ", err.cursor, "  host = ", err.host, "  t = ", err.t)
        c = err.cause
        c isa BundleFieldError && println("   reason = ", c.reason, " field = ", c.field, " legal = ", c.legal)
    end
end

function main()
    sim = Simulation(DLate(); Δt_frame = 1//100, Δt_base = 1//100)
    init!(sim, set(u = (a = 1.0, b = 2.0)))
    show_err("(a) discrete named late", R.failure(() -> run!(sim; t_end = 1)))

    sim = Simulation(DBareLate(); Δt_frame = 1//100, Δt_base = 1//100)
    init!(sim, set(u = 2.0))
    show_err("(b) discrete bare late", R.failure(() -> run!(sim; t_end = 1)))

    sim = Simulation(ELate(); Δt_frame = 1//100)
    init!(sim, set(u = (a = 1.0, b = 2.0)))
    show_err("(c) event round late", R.failure(() -> run!(sim; t_end = 1)))

    sim = Simulation(EReads(); Δt_frame = 1//100)
    init!(sim, set(u = (a = 1.0, b = 2.0)))
    r = R.failure(() -> run!(sim; t_end = 0.3))
    println("(d) guard/handler read marked face: err = ", r === nothing ? "none" : typeof(r),
            "  q at 0.3 = ", signal(sim, "")) # y = q + a; expect q = -2 + 2*0.05 = -1.9 -> y = -0.9

    # (e) services: linearize about a state past the threshold, at both activations' path.
    model = Model(SLate(); Δt_frame = 1//10)
    tp = taps(x = (q = get_state("", :q),), u = (;), y = (y = get_output("", :y),))
    err = R.failure(() -> linearize(model, tp; about = combine(set(u = (a = 1.0, b = 2.0)),
                                                                 set(x = (q = 6.0,)))))
    show_err("(e) linearize past threshold", err)
    err = R.failure(() -> Redstone.trim!(model, tp; about = combine(set(u = (a = 1.0, b = 2.0)),
                                                                     set(x = (q = 6.0,)))))
    show_err("(e') trim! past threshold", err)
end
end
P01.main()
