# The machine code of one all-gain interior chunk's walk.
#     julia --startup-file=no -t 1 --project=. bench/native.jl v0
using StaticArrays, InteractiveUtils
include(joinpath(@__DIR__, "ab_fixtures.jl"))
wrapper = load_variant(ARGS[1])
Base.invokelatest() do
    model = wrapper.chain_model(64, get(ARGS, 2, "gain"))
    chunk = model.exec.bodies.sweep_2.interior[2]
    code_native(stdout, chunk, Tuple{}; debuginfo = :none, syntax = :intel)
end
