# Reviewer's bit-identity probe, public calls plus `exec.xbuf`/`exec.clock`, which
# both trees have. Two localized events crossing in one step, an x-resetting
# handler, ticks off the frame grid, a staged root input, an overlay, a
# checkpoint restored into a twin, a bare Model and a Model at a Dual.
#
#   julia --startup-file=no --project=<tree>/test rv_bitid.jl <tree> <out>
tree, out = ARGS[1], ARGS[2]
include(joinpath(tree, "test", "repl.jl"))
using Test
include(joinpath(tree, "test", "utils.jl"))
startswith(realpath(pathof(Redstone)), realpath(tree)) || error("wrong tree")

struct Osc <: AbstractComponent end
Redstone.x_init(::Osc) = (p = 0.0, v = 1.5)
Redstone.m_init(::Osc) = (n1 = 0, n2 = 0)
Redstone.u_types(::Osc) = (f = Float64,)
Redstone.y_types(::Osc) = (p = Float64, v = Float64)
Redstone.y_state(::Osc, (; x)) = (p = x.p, v = x.v)
Redstone.x_deriv(::Osc, (; x, u)) = (p = x.v, v = -4 * sin(x.p) - 0.1 * x.v + u.f)
g1(::Osc, (; x)) = x.p - 0.5
h1(::Osc, (; m)) = (m = (n1 = m.n1 + 1, n2 = m.n2),)
g2(::Osc, (; x)) = x.p - 0.52
h2(::Osc, (; x, m)) = (x = (p = x.p, v = -0.8 * x.v), m = (n1 = m.n1, n2 = m.n2 + 1))
Redstone.state_events(::Osc) = (one = StateEvent(g1, h1), two = StateEvent(g2, h2))

rig() = Group((osc = Osc(), a = TickCounter()); input_wires = ("f" => "osc/f",),
              sample_times = (; a = Absolute(3//32)))

const lines = String[]
bits(v::Float64) = string(reinterpret(UInt64, v); base = 16)
bits(v::ForwardDiff.Dual) = join([bits(ForwardDiff.value(v)); bits.(collect(ForwardDiff.partials(v)))], ",")
bits(v) = string(v)
dumpx!(tag, model) = push!(lines, string(tag, " t=", bits(model.exec.clock.t), " x=",
                                        join(bits.(model.exec.xbuf), ",")))

algorithms = (("RK4", RK4()), ("Heun", Heun()), ("BS3", BS3(reltol = 1e-4, abstol = 1e-6)))
for (name, algorithm) in algorithms
    sim = Simulation(rig(); Δt_frame = 1//8, Δt_base = 1//32, h_min = 1//2^20, algorithm)
    init!(sim, set(u = (f = 0.0,)))
    cp = nothing
    for k in 1:60
        k == 10 && stage!(sim, "f" => 0.3)
        k == 25 && overlay!(sim, at("osc", set(x = (v = 2.0,))))
        step!(sim)
        dumpx!("$name sim $k", sim.model)
        k == 30 && (cp = checkpoint(sim))
    end
    push!(lines, "$name modes $(modes(sim, "osc"))")
    twin = Simulation(rig(); Δt_frame = 1//8, Δt_base = 1//32, h_min = 1//2^20, algorithm)
    restore!(twin, cp)
    for k in 31:60
        step!(twin)
        dumpx!("$name twin $k", twin.model)
    end
    push!(lines, "$name twin modes $(modes(twin, "osc"))")
    bare = Model(rig(); Δt_frame = 1//8, Δt_base = 1//32, h_min = 1//2^20, algorithm)
    init!(bare, set(u = (f = 0.1,)))
    for k in 1:40
        frame!(bare, k)
        dumpx!("$name bare $k", bare)
    end
    dual = Model(rig(), D8; Δt_frame = 1//8, Δt_base = 1//32, h_min = 1//2^20, algorithm)
    init!(dual, set(u = (f = D8(0.1, ForwardDiff.Partials(ntuple(i -> Float64(i == 1), 8))),)))
    for k in 1:40
        frame!(dual, k)
        dumpx!("$name dual $k", dual)
    end
end
write(out, join(lines, "\n") * "\n")
println(length(lines), " lines from ", pathof(Redstone))
