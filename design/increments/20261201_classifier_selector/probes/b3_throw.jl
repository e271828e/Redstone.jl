# B3: a member whose `y_direct` throws under a selector value the probe point does not take.
# `GearPick` looks its ratio up by the gear, and the table covers two of three gears: the
# model never selects `G3`, the probe point selects `G1`.
#   cd ../classifier_selector && julia --startup-file=no --project=test ../classifier_selector_probes/b3_throw.jl
include(joinpath(pwd(), "test/repl.jl"))
import Redstone.Library: Constant

@enum Gear G1 G2 G3

struct GearPick <: AbstractComponent end
x_init(::GearPick) = nothing
u_types(::GearPick) = (a = Float64, b = Float64, gear = Gear)
y_types(::GearPick) = (y = Float64,)
const RATIOS = (1.0, 2.0)
y_direct(::GearPick, (; u)) = (y = u.gear === G1 ? u.b : RATIOS[Int(u.gear) + 1] * u.a,)

# The same branch written on a `Bool`, throwing on the arm the probe point does not take.
struct ArmThrows <: AbstractComponent end
x_init(::ArmThrows) = nothing
u_types(::ArmThrows) = (a = Float64, b = Float64, flag = Bool)
y_types(::ArmThrows) = (y = Float64,)
y_direct(::ArmThrows, (; u)) = (y = u.flag ? throw(ArgumentError("flag unsupported")) : u.b + u.a,)

function refusal(model)
    try
        build(model); nothing
    catch err
        err isa DiagnosticError || rethrow()
        only(diagnostics(err))
    end
end
show_verdict(label, d) = println(rpad(label, 34), d === nothing ? "BUILDS" :
    "$(d.classification), dead $(d.dead), traced $(d.traced)")

gear_loop(through) = Group((; p = GearPick(), g = Gain(1.0), k = Constant(G1));
    local_wires = ("p/y" => "g/e", "g/out" => "p/$through", "k/y" => "p/gear"),
    input_wires = (through === :a ? "b" : "a") => "p/$(through === :a ? :b : :a)")
arm_loop = Group((; p = ArmThrows(), g = Gain(1.0), k = Constant(false));
    local_wires = ("p/y" => "g/e", "g/out" => "p/a", "k/y" => "p/flag"), input_wires = ("b" => "p/b",))

for through in (:a, :b)
    show_verdict("GearPick, loop through $through", refusal(gear_loop(through)))
end
show_verdict("ArmThrows, loop through a", refusal(arm_loop))
println()
println(message(refusal(gear_loop(:a))))
# The model itself, the cycle broken by a delay, builds and runs: the throw is the probe's alone.
import Redstone.Library: UnitDelay
model = Group((; p = GearPick(), g = Gain(1.0), k = Constant(G1), d = UnitDelay(0.0));
    local_wires = ("p/y" => "g/e", "g/out" => "d/u", "d/y" => "p/a", "k/y" => "p/gear"),
    input_wires = ("b" => "p/b",))
println("\nwith a UnitDelay: ", build(model) isa Build ? "builds" : "refused")
