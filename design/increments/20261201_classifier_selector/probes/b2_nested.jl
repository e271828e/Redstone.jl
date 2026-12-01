# B2: a selector leaf inside a struct-valued or a `NamedTuple`-valued face, and inside a
# nested mode store. Each picker routes `a` only under the selector value the probe point
# does not take.
#   cd ../classifier_selector && julia --startup-file=no --project=test ../classifier_selector_probes/b2_nested.jl
include(joinpath(pwd(), "test/repl.jl"))
import Redstone.Library: Constant

@enum Leg CLIMB CRUISE

# A command struct: a `Bool` and a walking gain.
struct Command{T}
    on::Bool
    gain::T
end
# The classifier synthesizes an in-cluster face through `probe_value`, whose default calls `P()`
# (§9.3); without this the struct on the loop ships the cluster unclassified, cure or not.
Command{T}() where {T} = Command{T}(false, zero(T))

# `cmd` from outside the loop, a `NamedTuple` of a `Bool` and a gain.
struct TuplePick <: AbstractComponent end
x_init(::TuplePick) = nothing
u_types(::TuplePick) = (a = Float64, b = Float64, cmd = @NamedTuple{on::Bool, gain::Float64})
y_types(::TuplePick) = (y = Float64,)
y_direct(::TuplePick, (; u)) = (y = u.cmd.on ? u.cmd.gain * u.a : u.b,)

# `cmd` a struct from outside the loop.
struct StructPick <: AbstractComponent end
x_init(::StructPick) = nothing
u_types(::StructPick) = (a = Float64, b = Float64, cmd = Command{Float64})
y_types(::StructPick) = (y = Float64,)
y_direct(::StructPick, (; u)) = (y = u.cmd.on ? u.cmd.gain * u.a : u.b,)

# `cmd` a struct on the loop itself: its gain is tagged and its `Bool` is the selector.
struct LoopStructPick <: AbstractComponent end
x_init(::LoopStructPick) = nothing
u_types(::LoopStructPick) = (b = Float64, cmd = Command{Float64})
y_types(::LoopStructPick) = (y = Float64,)
y_direct(::LoopStructPick, (; u)) = (y = u.cmd.on ? u.cmd.gain : u.b,)

# Packs its input into a `Command` that is off.
struct Packer <: AbstractComponent end
x_init(::Packer) = nothing
u_types(::Packer) = (u = Float64,)
y_types(::Packer) = (y = Command{Float64},)
y_direct(::Packer, (; u)) = (y = Command(false, u.u),)

# A nested mode store holding an enum.
struct NestedModePick <: AbstractComponent end
x_init(::NestedModePick) = nothing
m_init(::NestedModePick) = (phase = (leg = CLIMB, count = 0),)
u_types(::NestedModePick) = (a = Float64, b = Float64)
y_types(::NestedModePick) = (y = Float64,)
y_direct(::NestedModePick, (; m, u)) = (y = m.phase.leg === CRUISE ? u.a : u.b,)

# A bare `Bool` mode store.
struct BareModePick <: AbstractComponent end
x_init(::BareModePick) = nothing
m_init(::BareModePick) = false
u_types(::BareModePick) = (a = Float64, b = Float64)
y_types(::BareModePick) = (y = Float64,)
y_direct(::BareModePick, (; m, u)) = (y = m ? u.a : u.b,)

function refusal(model)
    try
        build(model); nothing
    catch err
        err isa DiagnosticError || rethrow()
        only(diagnostics(err))
    end
end
show_verdict(label, d) = println(rpad(label, 44), d === nothing ? "BUILDS" :
    "$(d.classification), dead $(d.dead), traced $(d.traced)")

show_verdict("NamedTuple face from outside", refusal(Group((; p = TuplePick(), g = Gain(1.0),
    k = Constant((on = false, gain = 2.0)));
    local_wires = ("p/y" => "g/e", "g/out" => "p/a", "k/y" => "p/cmd"), input_wires = ("b" => "p/b",))))
show_verdict("struct face from outside", refusal(Group((; p = StructPick(), g = Gain(1.0),
    k = Constant(Command(false, 2.0)));
    local_wires = ("p/y" => "g/e", "g/out" => "p/a", "k/y" => "p/cmd"), input_wires = ("b" => "p/b",))))
show_verdict("struct face on the loop", refusal(Group((; p = LoopStructPick(), q = Packer());
    local_wires = ("p/y" => "q/u", "q/y" => "p/cmd"), input_wires = ("b" => "p/b",))))
show_verdict("nested mode store with an enum", refusal(Group((; p = NestedModePick(), g = Gain(1.0));
    local_wires = ("p/y" => "g/e", "g/out" => "p/a"), input_wires = ("b" => "p/b",))))
show_verdict("bare Bool mode store", refusal(Group((; p = BareModePick(), g = Gain(1.0));
    local_wires = ("p/y" => "g/e", "g/out" => "p/a"), input_wires = ("b" => "p/b",))))
