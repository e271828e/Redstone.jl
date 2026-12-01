# R7 (at e1d60c3b): one-valued enums beside Bool leaves nested in a struct face and in modes,
# the Symbol clause, and a one-instance enum mode alone.
#   cd ../classifier_selector_review && JULIA_LOAD_PATH="@" julia --startup-file=no --project=test ../classifier_selector_review_probes/r7_delta.jl
include(joinpath(pwd(), "test/repl.jl"))
function refusal(model)
    try build(model); "BUILT" catch err; err isa DiagnosticError || rethrow(); only(diagnostics(err)) end
end
show_d(label, d) = println(rpad(label, 52), d isa AlgebraicCycle ? "$(d.classification), dead $(d.dead), traced $(d.traced)" : d)
@enum Mono only_one
struct Packet
    m1::Mono
    on::Bool
    m2::Mono
    gear::Gear
end
struct PacketSource <: AbstractComponent end
x_init(::PacketSource) = nothing
y_types(::PacketSource) = (y = Packet,)
y_state(::PacketSource, _) = (y = Packet(only_one, false, only_one, up),)
struct PacketPick <: AbstractComponent end
x_init(::PacketPick) = nothing
m_init(::PacketPick) = (k = only_one, armed = false, j = only_one)
u_types(::PacketPick) = (a = Float64, b = Float64, pkt = Packet)
y_types(::PacketPick) = (y = Float64,)
y_direct(::PacketPick, (; m, u)) =
    (y = u.pkt.on && u.pkt.gear === down && m.armed && m.k === only_one && u.pkt.m2 === only_one ? 2u.a : u.b,)
d = refusal(Group((; p = PacketPick(), g = Gain(1.0), src = PacketSource());
    local_wires = ("p/y" => "g/e", "g/out" => "p/a", "src/y" => "p/pkt"), input_wires = ("b" => "p/b",)))
show_d("nested one-valued enums beside Bool/enum, a", d)
struct MonoMode <: AbstractComponent end
x_init(::MonoMode) = nothing
m_init(::MonoMode) = only_one
u_types(::MonoMode) = (a = Float64, b = Float64)
y_types(::MonoMode) = (y = Float64,)
y_direct(::MonoMode, (; m, u)) = (y = m === only_one ? 2u.a : u.b,)
show_d("bare one-instance enum mode, a", refusal(Group((; p = MonoMode(), g = Gain(1.0));
    local_wires = ("p/y" => "g/e", "g/out" => "p/a"), input_wires = ("b" => "p/b",))))
d = refusal(Group((p = PhasePick(), g = Gain(1.0), phase = PhaseSelector());
    local_wires = ("p/y" => "g/e", "g/out" => "p/a", "phase/phase" => "p/phase"), input_wires = ("b" => "p/b",)))
println(message(d))
