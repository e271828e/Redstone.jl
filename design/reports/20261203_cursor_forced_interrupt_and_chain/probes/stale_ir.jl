# The IR of one chunk that mixes stages behind a call with inlined ones:
# which cursor stores survive between two calls?
#     julia --startup-file=no -t 1 --project=<Redstone> stale_ir.jl v5 cgcgg [full]
using StaticArrays, InteractiveUtils
include(joinpath(@__DIR__, "ab_fixtures.jl"))
include(joinpath(@__DIR__, "mixed_fixtures.jl"))
wrapper = load_variant(ARGS[1])
Core.eval(wrapper, mixed_fixtures)
Base.invokelatest() do
    model = wrapper.mixed_model(get(ARGS, 2, "cgcgg"))
    chunk = model.exec.bodies.sweep_2.interior[1]
    println("ENTRIES ", [(nameof(typeof(e).parameters[2]), e.ci) for e in chunk.entries])
    io = IOBuffer()
    code_llvm(io, chunk, Tuple{}; debuginfo = :none, optimize = true)
    for l in split(String(take!(io)), '\n')
        if "full" in ARGS
            println(l)
        elseif occursin("cursor", l) || occursin(r"\bcall ", l) || occursin("fmul", l) ||
               occursin("safepoint", l) || occursin(r"^\S", l) || occursin(r"^\s*br ", l)
            occursin("llvm.memcpy", l) || occursin(r"^; Function Sig", l) || println(l)
        end
    end
end
