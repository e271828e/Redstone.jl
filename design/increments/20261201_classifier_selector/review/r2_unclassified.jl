# R2: why a Symbol face or an opaque face on a cycle member ships the cluster unclassified.
#   cd ../classifier_selector_review && JULIA_LOAD_PATH="@" julia --startup-file=no --project=test ../classifier_selector_review_probes/r2_unclassified.jl
include(joinpath(pwd(), "test/repl.jl"))
W = pwd()
src = join(readlines(joinpath(W, "src/tracer.jl"))[379:459], "\n")
src = replace(src, "(err isa InternalInvariant || err isa InterruptException) && rethrow()\n        cycle" =>
              "(err isa InternalInvariant || err isa InterruptException) && rethrow()\n        Base.display_error(stderr, err, catch_backtrace()); cycle")
src = replace(src, "(err isa InternalInvariant || err isa InterruptException) && rethrow()\n                :structural" =>
              "(err isa InternalInvariant || err isa InterruptException) && rethrow()\n                println(stderr, \"MEMBER CATCH: \", typeof(err)); :structural")
Core.eval(Redstone, Meta.parseall(src))
struct SymbolPick <: AbstractComponent end
x_init(::SymbolPick) = nothing
u_types(::SymbolPick) = (a = Float64, b = Float64, k = Symbol)
y_types(::SymbolPick) = (y = Float64,)
y_direct(::SymbolPick, (; u)) = (y = u.k === :auto ? u.a : u.b,)
try
    build(Group((; p = SymbolPick(), g = Gain(1.0)); local_wires = ("p/y" => "g/e", "g/out" => "p/a"),
                input_wires = ("b" => "p/b", "k" => "p/k")))
catch err
    println(only(Redstone.diagnostics(err)).classification)
end
