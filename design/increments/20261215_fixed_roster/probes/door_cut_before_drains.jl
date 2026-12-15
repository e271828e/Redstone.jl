# The same window without a signal race: `_compile_drains!` raises where an interrupt would.
# Run with `--project=<tree>/test` and the tree's absolute path as the argument.
include(joinpath(ARGS[1], "test", "repl.jl"))
using Redstone: set
two_root_inputs() = Group((s = Sum(),); input_wires = ("a" => "s/a", "b" => "s/b"), output_wires = ("s/e" => "e",))
u0 = set(u = (a = 0.0, b = 0.0))
name = isdefined(Redstone, :_compile_drains!) ? :_compile_drains! : :_install_writers!
s = Simulation(two_root_inputs(); Δt_frame = 1//10)
init!(s, u0); step!(s); stop!(s); step!(s)
d = Pad("d"); s = Simulation(two_root_inputs(); Δt_frame = 1//10); attach!(s, d, Enumerated("a")); init!(s, u0); step!(s); stop!(s); step!(s); detach!(s, d)
name === :_compile_drains! ? (@eval Redstone _compile_drains!(plane, table, trc, inherited_count::Int) = throw(InterruptException())) :
    (@eval Redstone _install_writers!(plane, table, trc) = throw(InterruptException()))
try; init!(s, u0); catch e; println("door: ", typeof(e)); end
println(lifecycle(s))
stage!(s, "b" => 7.0, "a" => 5.0)
try; Base.invokelatest(step!, s); println("ran a=", signal(s,"",:a), " b=", signal(s,"",:b)); catch e; println(sprint(showerror,e)[1:200]); end
println(lifecycle(s))
