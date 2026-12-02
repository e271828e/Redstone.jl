# Print the LLVM IR of one interior chunk's walk of a variant, and count its stores.
#     julia --startup-file=no -t 1 --project=. bench/inspect.jl v3 [sweep_2] [gain|call] [full]
using StaticArrays, InteractiveUtils
include(joinpath(@__DIR__, "ab_fixtures.jl"))
name = ARGS[1]; body = Symbol(get(ARGS, 2, "sweep_2")); fixture = get(ARGS, 3, "gain")
wrapper = load_variant(name)
Base.invokelatest() do
    model = wrapper.chain_model(64, fixture)
    chunk = getfield(model.exec.bodies, body).interior[1]
    io = IOBuffer()
    code_llvm(io, chunk, Tuple{}; debuginfo = :none, optimize = true)
    ir = String(take!(io))
    "full" in ARGS && println(ir)
    lines = split(ir, '\n')
    println(name, " ", body, " ", fixture, ": entries ", length(chunk.entries),
            "  IR lines ", length(lines),
            "  stores ", count(l -> occursin(r"^\s*store ", l), lines),
            "  loads ", count(l -> occursin(" = load ", l), lines),
            "  calls ", count(l -> occursin(r"\bcall ", l), lines))
end
