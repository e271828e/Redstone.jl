# Under mutant X4 (the y list admits get_input): what a get_input in the y list does.
using Test
include(joinpath(ROOT, "test/utils.jl"))
include(joinpath(@__DIR__, "p01_world.jl"))
lm = Model(nested(); Δt_frame = 1//10); init!(lm, set(u = (drive = 1.0, kin = 2.0)))
for (n, t) in (("fed", taps(u = (d = get_input("", :drive),), y = (a = get_input("b", :eb),))),
               ("root input", taps(u = (d = get_input("", :drive),), y = (a = get_input("", :drive),))))
    try
        r = linearize(lm, t); println(n, ": ACCEPTED, D = ", r.D)
    catch err
        println(n, ": ", typeof(err), " ", first(sprint(showerror, err), 200))
    end
end
