# Edge cases of the declaration reading: misplaced and malformed marks, a mark
# on a component without y_feedthrough, every face marked on a named contract,
# a marked root input staged and read back, the descriptor of both.
include(joinpath(pwd(), "test", "RedstoneTests.jl"))
module P04
using ..RedstoneTests
const R = RedstoneTests
import Redstone
import Redstone: AbstractComponent, NoFeedthrough, Pinned, x_init, s_init, u_types, y_types,
    y_feedthrough, y_state, x_deriv, s_update
using Redstone: build, Simulation, init!, run!, set, signal, StepError, BundleFieldError, diagnostics,
    message, descriptor
using StaticArrays

for (name, ut) in ((:NumParam, :((v = NoFeedthrough{3},))),
                    (:BareUnion, :((v = NoFeedthrough,))),
                    (:DoubleMark, :((v = NoFeedthrough{NoFeedthrough{Float64}},))),
                    (:InSVec, :((v = SVector{2, NoFeedthrough{Float64}},))),
                    (:MarkPinned, :((v = NoFeedthrough{Pinned{Float64}},))),
                    (:PinnedMark, :((v = Pinned{NoFeedthrough{Float64}},))))
    @eval begin
        struct $name <: AbstractComponent end
        Redstone.x_init(::$name) = (q = 0.0,)
        Redstone.u_types(::$name) = $ut
        Redstone.y_types(::$name) = Float64
        Redstone.y_state(::$name, b) = b.x.q
        Redstone.x_deriv(::$name, b) = (q = 0.0,)
    end
end

struct DMarkPinned <: AbstractComponent end
s_init(::DMarkPinned) = (k = 0,)
u_types(::DMarkPinned) = (v = NoFeedthrough{Pinned{Float64}},)
y_types(::DMarkPinned) = Float64
y_state(::DMarkPinned, (; s)) = 0.0
s_update(::DMarkPinned, (; s, u)) = (k = s.k + 1,)

# every face of a named contract marked, y_feedthrough reads `u`
struct AllMarked <: AbstractComponent end
x_init(::AllMarked) = (q = 0.0,)
u_types(::AllMarked) = (a = NoFeedthrough{Float64}, b = NoFeedthrough{Float64})
y_types(::AllMarked) = Float64
y_feedthrough(::AllMarked, (; x, u)) = x.q + u.a
x_deriv(::AllMarked, (; u)) = (q = u.b,)

# every face marked, y_feedthrough legal (no u read)
struct AllMarkedOK <: AbstractComponent end
x_init(::AllMarkedOK) = (q = 0.0,)
u_types(::AllMarkedOK) = (a = NoFeedthrough{Float64}, b = NoFeedthrough{Float64})
y_types(::AllMarkedOK) = Float64
y_feedthrough(::AllMarkedOK, (; x)) = x.q
x_deriv(::AllMarkedOK, (; u)) = (q = u.a + u.b,)

# mark on a component with no y_feedthrough (stateless? no: y_state only)
struct NoStage2 <: AbstractComponent end
x_init(::NoStage2) = (q = 0.0,)
u_types(::NoStage2) = (a = NoFeedthrough{Float64},)
y_types(::NoStage2) = Float64
y_state(::NoStage2, (; x)) = x.q
x_deriv(::NoStage2, (; u)) = (q = u.a,)

function tryb(tag, c)
    err = R.failure(() -> build(c))
    if err === nothing
        println(tag, ": builds")
    else
        ds = try diagnostics(err) catch; [err] end
        for d in ds
            println(tag, ": ", nameof(typeof(d)), " ", hasproperty(d, :reason) ? d.reason : "",
                    "\n     ", d isa Redstone.Diagnostic ? message(d) : sprint(showerror, d)[1:min(end,200)])
        end
    end
end

function main()
    tryb("NoFeedthrough{3}", NumParam())
    tryb("NoFeedthrough (UnionAll)", BareUnion())
    tryb("NoFeedthrough{NoFeedthrough}", DoubleMark())
    tryb("SVector{2,NoFeedthrough}", InSVec())
    tryb("NoFeedthrough{Pinned} continuous", MarkPinned())
    tryb("Pinned{NoFeedthrough}", PinnedMark())
    tryb("NoFeedthrough{Pinned} discrete", DMarkPinned())
    tryb("all named faces marked, reads u", AllMarked())
    tryb("all named faces marked, legal", AllMarkedOK())
    tryb("mark on component without y_feedthrough", NoStage2())

    # A marked root input staged and read back, and the model's descriptor.
    sim = Simulation(AllMarkedOK(); Δt_frame = 1//10)
    init!(sim, set(u = (a = 1.0, b = 2.0)))
    run!(sim; t_end = 1)
    println("AllMarkedOK root run: y(1) = ", signal(sim, ""), " (expect 3.0)")
    println("get_input_face a = ", Redstone.get_input_face === nothing ? "" : "")
    d = descriptor(Redstone.build(AllMarkedOK()))
    println("descriptor root_inputs = ", d.build.structure.root_inputs)
    println("descriptor node faces  = ", d.build.structure.nodes[1].inputs)
    d = descriptor(Redstone.build(R.BareMarkedReader() isa Any ? R.MarkedSum() : nothing))
    println("MarkedSum faces = ", d.build.structure.nodes[1].inputs)
end
end
P04.main()
