# The tap set under the new family: `u` taps by any path, duplicates across
# spellings, the internally wired refusal, and `y` taps at an assembly's face.
using Test
include(joinpath(ROOT, "test/utils.jl"))
include(joinpath(@__DIR__, "p01_world.jl"))
model = Model(nested(); Δt_frame = 1//10, Δt_base = 1//10)
init!(model, set(u = (drive = 1.0, kin = 2.0)))
flat = linearize(model, taps(x = (q1 = get_state("a/plant", "q[1]"), q2 = get_state("a/plant", "q[2]")),
                             u = (d = get_input("", :drive), k = get_input("", :kin)),
                             y = (out = get_output("", :out), kout = get_output("k", :out))))
deep = linearize(model, taps(x = (q1 = get_state("a/plant", "q[1]"), q2 = get_state("a/plant", "q[2]")),
                             u = (d = get_input("a", :ua), k = get_input("k", :e)),
                             y = (out = get_output("b", :ob), kout = get_output("k", :out))))
mounted = linearize(model, at("a", taps(x = (q1 = get_state("plant", "q[1]"), q2 = get_state("plant", "q[2]")),
                                        u = (d = get_input("", :ua),),
                                        y = (y = get_output("", :ya),))))
println("flat B = ", flat.B, "  deep B = ", deep.B)
println("flat D = ", flat.D, "  deep D = ", deep.D)
println("flat C = ", flat.C, "  deep C = ", deep.C)
println("equal: ", flat.A == deep.A && flat.B == deep.B && flat.C == deep.C && flat.D == deep.D)
println("mounted B = ", mounted.B, " C = ", mounted.C)
function report(title, f)
    println("=== ", title)
    for d in diagnostics(failure(f))
        println("  ", nameof(typeof(d)), " reason=", d.reason, " path=", repr(d.path), " field=", d.field,
                hasfield(typeof(d), :producer) ? " producer=$(d.producer)" : "",
                hasfield(typeof(d), :duplicate_of) ? " dup=$(d.duplicate_of)" : "")
        println("  MSG: ", message(d))
    end
end
report("duplicate site across spellings", () -> linearize(model, taps(u = (a = get_input("", :drive), b = get_input("a", :ua),
                                                                         c = get_input("a/plant", :u)))))
report("internally wired by path and under a mount", () -> linearize(model, taps(u = (a = get_input("b", :eb),
                       c = get_input("b/g", :e)))))
report("internally wired under a mount", () -> linearize(model, at("b", taps(u = (a = get_input("", :eb),)))))
report("wrong list", () -> linearize(model, taps(u = (a = get_output("", :drive),), y = (b = get_input("", :drive),))))
report("wrong side in u list", () -> linearize(model, taps(u = (a = get_input("", :out),))))
