# The table rebase, cell by cell, over a nested world of the reviewer's own.
using Test
include(joinpath(ROOT, "test/utils.jl"))

nested() = Group((; a = Group((; plant = Plant(q₀ = SVector(0.4, -0.2)));
                              input_wires = ("ua" => "plant/u",),
                              output_wires = ("plant/y" => "ya", "plant/power" => "pa")),
                    b = Group((; g = Gain(3.0)); input_wires = ("eb" => "g/e",), output_wires = ("g/out" => "ob",)),
                    k = Gain(5.0));
                 input_wires = ("drive" => "a/ua", "kin" => "k/e"),
                 local_wires = ("a/pa" => "b/eb",),
                 output_wires = ("b/ob" => "out", "a/ya" => "alt"))

model = Model(nested(); Δt_frame = 1//10, Δt_base = 1//10)
init!(model, set(u = (drive = 1.0, kin = 2.0)))
bld = model.deployment.build
g(sel) = gather(model, sel)
show_read(name, sel) = println(rpad(name, 34), " => ", repr(g(sel)))
println("--- hits")
for (n, s) in (("in a:ua", get_input("a", :ua)), ("in a/plant:u", get_input("a/plant", :u)),
               ("in b:eb (fed)", get_input("b", :eb)), ("in b/g:e (fed)", get_input("b/g", :e)),
               ("in '':drive", get_input("", :drive)), ("in k:e", get_input("k", :e)),
               ("out b:ob", get_output("b", :ob)), ("out '':out", get_output("", :out)),
               ("out a:pa", get_output("a", :pa)), ("out a/plant:power", get_output("a/plant", :power)),
               ("out '':alt", get_output("", :alt)))
    show_read(n, s)
end
println("signal b/g out: ", signal(model, "b/g", :out), "  a/plant power: ", signal(model, "a/plant", :power))
for (n, rs) in (("at b, in '':eb", at("b", reads(v = get_input("", :eb)))),
                ("at a, out '':pa", at("a", reads(v = get_output("", :pa)))),
                ("at a, in plant:u", at("a", reads(v = get_input("plant", :u)))),
                ("at a/plant, in '':u", at("a/plant", reads(v = get_input("", :u)))),
                ("at a/plant, out '' power", at("a/plant", reads(v = get_output("", :power)))))
    println(rpad(n, 34), " => ", gather(model, rs))
end
println("--- the rebased selectors")
diags = Redstone.Diagnostic[]
mp = Redstone._mount((), bld, diags)
for s in (get_input("a", :ua), get_input("b", :eb), get_output("b", :ob), get_output("a/plant", :y),
          get_input("k", :e), get_output("", :out), get_input("", :drive))
    mr = Redstone._rebase(s, :l, mp..., bld, diags)
    println(rpad(Redstone._spell(s), 34), " -> ", mr.selector, "  face=", mr.face, " head=", mr.head)
end
@assert isempty(diags)
