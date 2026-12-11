# The table rebase's refusals and their messages, over p01's world.
using Test
include(joinpath(ROOT, "test/utils.jl"))
include(joinpath(@__DIR__, "p01_world.jl"))
model = Model(nested(); Δt_frame = 1//10, Δt_base = 1//10)
init!(model, set(u = (drive = 1.0, kin = 2.0)))
bld = model.deployment.build
function report(title, rs)
    err = failure(() -> _compile_reads(rs, bld))
    println("=== ", title)
    for d in diagnostics(err)
        println("  ", nameof(typeof(d)), " reason=", d.reason, " path=", repr(getfield(d, :path)),
                hasfield(typeof(d), :declares) ? " declares=$(d.declares)" : "",
                hasfield(typeof(d), :candidates) ? " cands=$(d.candidates)" : "",
                hasfield(typeof(d), :field) ? " field=$(d.field)" : "")
        println("  MSG: ", message(d))
    end
end
report("wrong side, by path, assembly / primitive / root", reads(
    a = get_output("b", :eb), b = get_input("a", :ya), c = get_input("", :out), d = get_output("", :drive),
    e = get_output("a/plant", :u), f = get_input("a/plant", :power), g = get_output("b", "eb"),
    h = get_input("a/plant", "y.x[1]")))
report("wrong side under a mount, steps and Symbol/string leaves", at("a", reads(
    a = get_output("", "ua[1]"), b = get_input("plant", :power), c = get_output("plant", "u"))))
report("misses at every level", reads(a = get_input("", :zz), b = get_output("", :zz),
    c = get_input("b", :zz), d = get_output("b", :zz), e = get_input("b/g", :zz), f = get_output("b/g", :zz)))
report("headless at assembly, named primitive, root", reads(a = get_input("b"), b = get_output("b"),
    c = get_input("b/g"), d = get_output("b/g"), e = get_input(""), f = get_output("")))
report("store selectors at an assembly", reads(a = get_state("a", :q), b = get_mode("", :m)))
# An assembly with no faces at all, and a root with no root inputs.
quiet() = Group((; sub = Group((; s = Sawtooth(1.0)))))
qb = build(quiet())
for rs in (reads(a = get_input("", :x), b = get_output("", :x), c = get_input(""), d = get_output(""),
                 e = get_output("sub", :q), f = get_output("sub"), g = get_input("sub", :q), h = get_input("sub")),)
    err = failure(() -> _compile_reads(rs, qb))
    println("=== faceless levels")
    for d in diagnostics(err)
        println("  reason=", d.reason, " path=", repr(d.path), " declares=", d.declares, " cands=", d.candidates)
        println("  MSG: ", message(d))
    end
end
