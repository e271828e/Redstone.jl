# Probe: how a string name prints in signal's refusals, and the assembly that exports nothing.
include(joinpath(pwd(), "test", "RedstoneTests.jl"))
using .RedstoneTests: RedstoneTests as RT
include(joinpath(pwd(), "test", "repl.jl"))
show_refusal(f) = try println("READ: ", f()) catch err; println(sprint(showerror, err)) end
let sim = Simulation(RT.sibling_fed(); Δt_frame = 1//10, Δt_base = 1//10)
    Redstone.init!(sim, RT.set(u = (u = 1.0,)))
    println("y as string: ", signal(sim, "plant", "y") === signal(sim, "plant", :y))
    show_refusal(() -> signal(sim, "trig", "sig"))
    show_refusal(() -> signal(sim, "trig", :sig))
    show_refusal(() -> signal(sim, "plant", "u"))
    show_refusal(() -> signal(sim, "plant", "pose.q[2]"))
    show_refusal(() -> signal(latest(sim), "plant", "pose.q[2]"))
    show_refusal(() -> signal(sim, "plant", SubString("xy", 2)))
    show_refusal(() -> signal(sim, "plant", "a\$b\"c"))
end
let wrapped = Simulation(Group((; w = RT.sibling_fed()); input_wires = ("u" => "w/u",)); Δt_frame = 1//10, Δt_base = 1//10)
    Redstone.init!(wrapped, RT.set(u = (u = 1.0,)))
    show_refusal(() -> signal(wrapped, "w"))
    show_refusal(() -> signal(wrapped, ""))
end
