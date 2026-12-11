# Path reads through `series`, a snapshot and a binding's compiled reader; the
# y list with a `get_input`; the passthrough wire of ruling 5.
using Test
include(joinpath(ROOT, "test/utils.jl"))
include(joinpath(@__DIR__, "p01_world.jl"))
sim = Simulation(nested(); Δt_frame = 1//10, Δt_base = 1//10)
init!(sim, set(u = (drive = 1.0, kin = 2.0)))
run!(sim; t_end = 0.3)
s = series(sim, reads(eb = get_input("b", :eb), ua = get_input("a", :ua), ob = get_output("b", :ob),
                      pa_mounted = get_output("a", :pa)))
println("series: ", s); println("  eb=", s.eb, " ob=", s.ob, " ua=", s.ua)
sm = series(sim, at("b", reads(eb = get_input("", :eb))))
println("series mounted: ", sm)
snap = latest(sim)
println("snapshot: ", gather(snap, reads(eb = get_input("b", :eb), ob = get_output("b", :ob), e = get_input("b/g", :e))))
lm = Model(nested(); Δt_frame = 1//10); init!(lm, set(u = (drive = 1.0, kin = 2.0)))
d = only(diagnostics(failure(() -> linearize(lm, taps(y = (a = get_input("", :drive),))))))
println("y list get_input: ", nameof(typeof(d)), " ", d.reason, " | ", message(d))
# Ruling 5: an output wire from the level's own input face.
for (label, f) in (("root a=>pass", () -> build(Group((; g = Gain(2.0)); input_wires = ("a" => "g/e",),
                                                      output_wires = ("g/out" => "y", "a" => "pass")))),)
    try f(); println(label, ": BUILT") catch err; println(label, ": REFUSED ", first(sprint(showerror, err), 200)) end
end
