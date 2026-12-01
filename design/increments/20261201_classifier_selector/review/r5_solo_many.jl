# R5: why SoloMany{N} (an SVector of a one-instance enum at a root input) ships unclassified.
#   cd ../classifier_selector_review && JULIA_LOAD_PATH="@" julia --startup-file=no --project=test ../classifier_selector_review_probes/r5_solo_many.jl
include(joinpath(pwd(), "test/repl.jl"))
src = join(readlines(joinpath(pwd(), "src/tracer.jl"))[379:459], "\n")
src = replace(src, "(err isa InternalInvariant || err isa InterruptException) && rethrow()\n        cycle" =>
              "(err isa InternalInvariant || err isa InterruptException) && rethrow()\n        println(stderr, \"GUARD: \", sprint(showerror, err)[1:min(end, 400)]); cycle")
Core.eval(Redstone, Meta.parseall(src))
@enum Solo ONLY
struct SoloMany{N} <: AbstractComponent end
x_init(::SoloMany) = nothing
u_types(::SoloMany{N}) where {N} = (a = Float64, b = Float64, ks = SVector{N, Solo})
y_types(::SoloMany) = (y = Float64,)
y_direct(::SoloMany, (; u)) = (y = u.ks[1] == ONLY ? u.a : u.b,)
try build(Group((; p = SoloMany{8}(), g = Gain(1.0)); local_wires = ("p/y" => "g/e", "g/out" => "p/a"),
                input_wires = ("b" => "p/b", "ks" => "p/ks")))
catch err; println(only(Redstone.diagnostics(err)).classification); end
