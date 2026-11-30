# Probe of get_mode against get_state's store path, in the read_surface_tip worktree.
# Run: julia --project=test --startup-file=no read_surface_fixer2_probe_mode.jl
module Probe
using Test, BenchmarkTools
include(joinpath(@__DIR__, "read_surface_tip", "test", "repl.jl"))
include(joinpath(@__DIR__, "read_surface_tip", "test", "utils.jl"))
include(joinpath(@__DIR__, "read_surface_tip", "test", "test_readers.jl"))

show_diag(label, f) = try
    v = f(); println(label, " => value ", repr(v))
catch err
    if err isa DiagnosticError
        for d in (err isa DiagnosticError{<:Vector} ? diagnostics(err) : [diagnostic(err)])
            println(label, " => ", nameof(typeof(d)), " reason=", d.reason,
                    hasproperty(d, :declares) ? " declares=$(d.declares)" : "",
                    hasproperty(d, :field) ? " field=$(repr(d.field))" : "", hasproperty(d, :candidates) ? " candidates=$(d.candidates)" : "",
                    hasproperty(d, :tap) ? " tap=$(repr(d.tap)) list=$(repr(d.list))" : "")
            println("    message: ", message(d))
        end
    else
        println(label, " => THREW ", typeof(err), ": ", sprint(showerror, err))
    end
end

# get_state on a stateless component (ModedSource has x_init = nothing), named and headless.
model = Model(readable(); Δt_frame = 1//10, Δt_base = 1//10)
init!(model, readable_condition())
show_diag("get_state stateless headless", () -> gather(model, get_state("src")))
show_diag("get_state stateless named", () -> gather(model, get_state("src", :phase)))
isdefined(Redstone, :get_mode) || exit(0)
gm = Redstone.get_mode
show_diag("get_mode src phase", () -> gather(model, gm("src", :phase)))
show_diag("get_mode src headless", () -> gather(model, gm("src")))
show_diag("get_mode src unknown", () -> gather(model, gm("src", :phse)))
show_diag("get_mode plant (no modes) headless", () -> gather(model, gm("plant")))
show_diag("get_mode plant (no modes) named", () -> gather(model, gm("plant", :phase)))
show_diag("get_mode ctl (discrete) headless", () -> gather(model, gm("ctl")))
show_diag("get_mode ctl (discrete) named", () -> gather(model, gm("ctl", :phase)))
show_diag("get_mode assembly root", () -> gather(model, gm("", :phase)))
show_diag("get_mode bad path", () -> gather(model, gm("srcc", :phase)))
sim = Simulation(readable(); Δt_frame = 1//10, Δt_base = 1//10)
init!(sim, readable_condition())
show_diag("get_mode on snapshot", () -> gather(latest(sim), gm("src", :phase)))
show_diag("get_mode on sim", () -> gather(sim, gm("src", :phase)))
show_diag("get_mode in series", () -> series(sim, reads(p = gm("src", :phase))))
show_diag("get_mode in binding", () -> attach!(sim, Pad("t"), Readout(p = gm("src", :phase))))
show_diag("get_mode in x tap list", () -> linearize(sim, taps(x = (p = gm("src", :phase),))))
show_diag("get_mode in y tap list", () -> linearize(sim, taps(y = (p = gm("src", :phase),))))
show_diag("gather tap set holding get_mode, model", () -> gather(model, taps(x = (p = gm("src", :phase),))))
bare = Model(bare_world(); Δt_frame = 1//10, Δt_base = 1//10)
init!(bare, combine(set(u = (u = 0.5, p = 0.0)), at("tick", set(s = 4))))
show_diag("bare latch headless", () -> gather(bare, gm("latch")))
show_diag("bare latch m", () -> gather(bare, gm("latch", :m)))
show_diag("bare latch named", () -> gather(bare, gm("latch", :phase)))
show_diag("bare latch step", () -> gather(bare, gm("latch", "[1]")))
end
