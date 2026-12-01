# B6: a `NamedTuple` face on the cycle, a `Bool` selector inside it. Side check: can the
# classifier synthesize an in-cluster `NamedTuple` face at all (§9.3's `probe_value`)?
#   cd ../classifier_selector && julia --startup-file=no --project=test ../classifier_selector_probes/b6_tuple_on_loop.jl
include(joinpath(pwd(), "test/repl.jl"))
const Cmd = @NamedTuple{on::Bool, gain::Float64}
struct TupleLoopPick <: AbstractComponent end
x_init(::TupleLoopPick) = nothing
u_types(::TupleLoopPick) = (b = Float64, cmd = Cmd)
y_types(::TupleLoopPick) = (y = Float64,)
y_direct(::TupleLoopPick, (; u)) = (y = u.cmd.on ? u.cmd.gain : u.b,)
struct TuplePacker <: AbstractComponent end
x_init(::TuplePacker) = nothing
u_types(::TuplePacker) = (u = Float64,)
y_types(::TuplePacker) = (y = Cmd,)
y_direct(::TuplePacker, (; u)) = (y = (on = false, gain = u.u),)
d = try build(Group((; p = TupleLoopPick(), q = TuplePacker());
        local_wires = ("p/y" => "q/u", "q/y" => "p/cmd"), input_wires = ("b" => "p/b",))); nothing
    catch err; only(diagnostics(err)) end
println("NamedTuple face on the loop: $(d.classification), dead $(d.dead), traced $(d.traced)")
try
    println("probe_value: ", Redstone.probe_value(Redstone.retype(Redstone.Tracer{true}, Cmd)))
catch err
    println("probe_value throws: ", typeof(err))
end
