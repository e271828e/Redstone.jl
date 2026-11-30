# Cold review 3 probe: `signal` with a string name, on the three sources.
module Probe
using Test, BenchmarkTools
include("/Users/miguel/.julia/dev/Redstone.jl-worktrees/read_surface_land/test/repl.jl")
include("/Users/miguel/.julia/dev/Redstone.jl-worktrees/read_surface_land/test/utils.jl")
include("/Users/miguel/.julia/dev/Redstone.jl-worktrees/read_surface_land/test/test_readers.jl")

function show_try(label, f)
    try
        v = f()
        println(label, " => ", repr(v))
    catch err
        if err isa DiagnosticError
            d = diagnostic(err)
            println(label, " !! ", typeof(d), " reason=", getfield(d, :reason) , " field=",
                    repr(hasfield(typeof(d), :field) ? d.field : nothing),
                    " selector=", hasfield(typeof(d), :selector) ? repr(d.selector) : "-")
            println("    msg: ", message(d))
        else
            println(label, " !! ", typeof(err), ": ", sprint(showerror, err))
        end
    end
end

sim = Simulation(readable(); Δt_frame = 1//10, Δt_base = 1//10)
init!(sim, readable_condition())
srcs = (sim = sim, model = sim.model, snap = latest(sim))
println("== readable: primitive output, root input, root face, unknown, steps, empty")
for (k, s) in pairs(srcs)
    show_try("$k plant y str", () -> signal(s, "plant", "y"))
    show_try("$k plant y sym", () -> signal(s, "plant", :y))
    show_try("$k root u str", () -> signal(s, "", "u"))
    show_try("$k root y str", () -> signal(s, "", "y"))
    show_try("$k plant zz str", () -> signal(s, "plant", "zz"))
    show_try("$k plant y[1] str", () -> signal(s, "plant", "y[1]"))
    show_try("$k plant empty str", () -> signal(s, "plant", ""))
    show_try("$k plant empty sym", () -> signal(s, "plant", Symbol("")))
    show_try("$k plant u str (input fed by root)", () -> signal(s, "plant", "u"))
    show_try("$k plant u sym (input fed by root)", () -> signal(s, "plant", :u))
    show_try("$k plant SubString", () -> signal(s, "plant", SubString("xy", 2)))
    show_try("$k plant GenericString", () -> signal(s, "plant", Test.GenericString("y")))
    show_try("$k plant LazyString", () -> signal(s, "plant", lazy"y"))
    show_try("$k plant GenericString miss", () -> signal(s, "plant", Test.GenericString("zz")))
    show_try("$k plant LazyString miss", () -> signal(s, "plant", lazy"z$(1)"))
    show_try("$k plant NUL", () -> signal(s, "plant", "a\0b"))
    show_try("$k plant nothing explicit", () -> signal(s, "plant", nothing))
    show_try("$k plant name out", () -> signal(s, "plant"))
    show_try("$k zzz path str name", () -> signal(s, "zzz", "y"))
end

println("== dotted")
dsim = Simulation(dotted_model(); Δt_frame = 1//10, Δt_base = 1//10)
init!(dsim, dotted_condition())
for (k, s) in pairs((sim = dsim, model = dsim.model, snap = latest(dsim)))
    show_try("$k root pose.v str", () -> signal(s, "", "pose.v"))
    show_try("$k root left.brake str", () -> signal(s, "", "left.brake"))
    show_try("$k root pose.v[2] str", () -> signal(s, "", "pose.v[2]"))
    show_try("$k root pose.v[2] sym", () -> signal(s, "", Symbol("pose.v[2]")))
    show_try("$k c u str (input fed by dotted root input)", () -> signal(s, "c", "u"))
end

println("== sibling fed")
fsim = Simulation(sibling_fed(); Δt_frame = 1//10, Δt_base = 1//10)
init!(fsim, set(u = (u = 1.0,)))
for (k, s) in pairs((sim = fsim, model = fsim.model, snap = latest(fsim)))
    show_try("$k trig sig str", () -> signal(s, "trig", "sig"))
    show_try("$k trig sig sym", () -> signal(s, "trig", :sig))
end

println("== bare ports world: assembly faces")
bmodel = Model(build(bare_ports_world()); Δt_frame = 1//100, Δt_base = 1//100)
init!(bmodel, set(u = (u = 0.5,)))
show_try("plant total str", () -> signal(bmodel, "plant", "total"))
show_try("plant spin str", () -> signal(bmodel, "plant", "spin"))
show_try("plant u str (assembly input face fed by root)", () -> signal(bmodel, "plant", "u"))
show_try("plant u sym", () -> signal(bmodel, "plant", :u))
show_try("plant/loop name out", () -> signal(bmodel, "plant/loop"))
show_try("plant/loop x str", () -> signal(bmodel, "plant/loop", "x"))
show_try("plant/spin u str (fed by sibling face)", () -> signal(bmodel, "plant/spin", "u"))

println("== mounted: wrapped readable")
wrapped = Model(wrapped_readable(); Δt_frame = 1//10, Δt_base = 1//10)
init!(wrapped, at("inner", readable_condition()))
show_try("root lift str", () -> signal(wrapped, "", "lift"))
show_try("root drive str", () -> signal(wrapped, "", "drive"))
show_try("inner y str", () -> signal(wrapped, "inner", "y"))
show_try("inner u str (face fed by root drive)", () -> signal(wrapped, "inner", "u"))
show_try("inner/plant y str", () -> signal(wrapped, "inner/plant", "y"))
show_try("inner/plant u str", () -> signal(wrapped, "inner/plant", "u"))

println("== assemblies exporting nothing")
quiet = Model(Group((; sub = single(Sawtooth(1.0)))); Δt_frame = 1//10)
init!(quiet)
show_try("quiet root name out", () -> signal(quiet, ""))
show_try("quiet sub name out", () -> signal(quiet, "sub"))
show_try("quiet sub name out sym none", () -> signal(quiet, "sub", "q"))
qsim = Simulation(Group((; sub = single(Sawtooth(1.0)))); Δt_frame = 1//10)
init!(qsim)
show_try("quiet snapshot sub name out", () -> signal(latest(qsim), "sub"))
show_try("quiet sim sub name out", () -> signal(qsim, "sub"))
named = Model(bare_world(); Δt_frame = 1//100, Δt_base = 1//100)
show_try("named acc name out", () -> signal(named, "acc"))
show_try("bare_ports plant name out", () -> signal(bmodel, "plant"))

println("== error display of a string-name refusal")
err = try signal(sim, "plant", "y[1]") catch e; e end
println(sprint(showerror, err))
err = try signal(fsim, "trig", "sig") catch e; e end
println(sprint(showerror, err))
end
