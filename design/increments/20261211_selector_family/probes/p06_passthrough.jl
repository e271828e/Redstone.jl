# Does the build admit an assembly wire from its own input face to its own output face?
module P06
using Test
include(joinpath(pwd(), "test", "repl.jl"))
try_build(label, f) = try
    b = f(); println(label, ": BUILT ", typeof(b)); b
catch err
    println(label, ": REFUSED ", sprint(showerror, err)[1:min(end, 400)]); nothing
end
inner(ow) = Group((; g = Gain(2.0)); input_wires = ("a" => "g/e",), output_wires = ow)
# 1) an output wire whose source is the level's own input face, root
try_build("root a=>y", () -> build(inner(("g/out" => "y", "a" => "pass"))))
# 2) the same one level down
try_build("nested a=>pass", () -> build(Group((; s = inner(("g/out" => "y", "a" => "pass")));
                                              input_wires = ("in" => "s/a",), output_wires = ("s/pass" => "out",))))
end
