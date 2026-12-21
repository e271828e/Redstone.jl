# p9_badslot.jl: `pending` at a slot past the claim, on an empty cell and on a
# pending one. Run from review_base's root and review_wt's:
#   JULIA_LOAD_PATH="@" julia --project=test --startup-file=no ../review/p9_badslot.jl
module P9
include(joinpath(pwd(), "test", "repl.jl"))
two_root_inputs() = Group((; s = Sum(sa = 1.0, sb = 1.0)); input_wires = ("a" => "s/a", "b" => "s/b"))
sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
handle = attach!(sim, Pad("d"), Enumerated("a"))
init!(sim, set(u = (a = 0.0, b = 0.0)))
r(f) = try; f(); catch err; typeof(err); end
println("empty cell, slot 2: ", r(() -> pending(handle, 2)), "; slot 0: ", r(() -> pending(handle, 0)))
stage!(handle, "a" => 1.0)
println("pending cell, slot 2: ", r(() -> pending(handle, 2)))
end
