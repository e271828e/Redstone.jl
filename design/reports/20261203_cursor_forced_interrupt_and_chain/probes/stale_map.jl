# For each pattern, the order of cursor stores, stage calls and loops in the
# compiled chunk: `W<ci>` a dispatch store (`W` alone where the value is computed), `CLR` a clear, `CALL` a stage behind
# a call, `LOOP` a loop header, `mul` an inlined gain's multiply.
#     julia --startup-file=no -t 1 --project=<Redstone> stale_map.jl v5 cgc csc ...
using StaticArrays, InteractiveUtils
include(joinpath(@__DIR__, "ab_fixtures.jl"))
include(joinpath(@__DIR__, "mixed_fixtures.jl"))
wrapper = load_variant(ARGS[1])
Core.eval(wrapper, mixed_fixtures)
function trace(wrapper, pattern)
    model = wrapper.mixed_model(pattern)
    chunk = model.exec.bodies.sweep_2.interior[1]
    io = IOBuffer()
    code_llvm(io, chunk, Tuple{}; debuginfo = :none, optimize = true)
    lines = split(String(take!(io)), '\n')
    # the ci of each entry is loaded from the chunk at a known offset: map the SSA name to the entry
    ci_of = Dict{String,Int}()
    offsets = Dict{String,Int}()
    for l in lines
        m = match(r"(%\S+) = getelementptr inbounds nuw i8, ptr %\"chunk::Chunk\", i64 (\d+)", l)
        m === nothing || (offsets[m[1]] = parse(Int, m[2]))
        m = match(r"(%\S+) = load i64, ptr (%\S+), align 8", l)
        m !== nothing && haskey(offsets, m[2]) && (ci_of[m[1]] = offsets[m[2]])
    end
    # an entry's `ci` field offset, from the layout
    T = typeof(chunk.entries)
    ci_offset = Dict(fieldoffset(T, i) + fieldoffset(fieldtype(T, i), findfirst(==(:ci), fieldnames(fieldtype(T, i)))) =>
                     chunk.entries[i].ci for i in 1:fieldcount(T))
    out = String[]
    for l in lines
        m = match(r"store (?:atomic )?i64 (\S+), ptr %\"chunk::Chunk.cursor\"", l)
        if m !== nothing
            push!(out, m[1] == "0" ? "CLR" : "W" * string(get(ci_offset, get(ci_of, m[1], -1), "")))
        elseif occursin("llvm.memset", l) && occursin("chunk::Chunk.cursor", l)
            push!(out, "CLR")
        elseif occursin(r"call .*@j_y_feedthrough", l)
            push!(out, "CALL")
        elseif occursin(r"^L\d+:.*preds = .*%L", l) && occursin(r"^(L\d+):.*%\1", l)
            push!(out, "LOOP")
        elseif occursin("ijl_gc_small_alloc", l)
            push!(out, "alloc")
        elseif occursin("load volatile", l)
            push!(out, "poll")
        elseif occursin(r"= fmul double %\S+, %", l)
            push!(out, "mul")
        end
    end
    println(rpad(pattern, 8), " ci ", [e.ci for e in chunk.entries][2:end], "  ", join(out, " "))
end
Base.invokelatest() do
    for pattern in ARGS[2:end]
        trace(wrapper, pattern)
    end
end
