# The aircraft's interior chunks under one variant: which entries keep their
# dispatch store, and which run under an earlier entry's name. Per chunk, the
# cursor stores in the IR's order: `W<path>` a dispatch store, `CLR` a clear.
#     JULIA_LOAD_PATH=<Redstone>:<Redstone>/examples:@stdlib EXAMPLES=... julia --startup-file=no -t 1 stale_scan.jl head
using StaticArrays, InteractiveUtils
const SCAN = true
include(joinpath(@__DIR__, "ab_aircraft.jl"))
function scan(wrapper)
    model = wrapper.aircraft_model(1)
    paths = [c.path for c in model.deployment.build.structure.components]
    total = kept = stale = 0
    for name in (:sweep_1, :sweep_2, :rhs)
        for (n, chunk) in enumerate(getfield(model.exec.bodies, name).interior)
            io = IOBuffer()
            code_llvm(io, chunk, Tuple{}; debuginfo = :none, optimize = true)
            lines = split(String(take!(io)), '\n')
            offsets = Dict{String,Int}(); ci_of = Dict{String,Int}()
            for l in lines
                m = match(r"(%\S+) = getelementptr inbounds nuw i8, ptr %\"chunk::Chunk(?:\.entries)?\", i64 (\d+)", l)
                m === nothing || (offsets[m[1]] = parse(Int, m[2]))
                m = match(r"(%\S+) = load i64, ptr (%\S+), align 8", l)
                m !== nothing && haskey(offsets, m[2]) && (ci_of[m[1]] = offsets[m[2]])
            end
            T = typeof(chunk.entries)
            ci_offset = Dict(Int(fieldoffset(T, i) + fieldoffset(fieldtype(T, i), findfirst(==(:ci), fieldnames(fieldtype(T, i))))) =>
                             chunk.entries[i].ci for i in 1:fieldcount(T))
            seq = String[]; named = Int[]
            for l in lines
                m = match(r"store i64 (\S+), ptr %\"chunk::Chunk.cursor\", align 8", l)
                if m !== nothing
                    if m[1] == "0"
                        push!(seq, "CLR")
                    else
                        ci = get(ci_offset, get(ci_of, m[1], -1), 0)
                        push!(seq, "W:" * (ci == 0 ? "?" : paths[ci])); push!(named, ci)
                    end
                elseif occursin("llvm.memset", l) && occursin("chunk::Chunk.cursor\"", l)
                    push!(seq, "CLR")
                elseif occursin(r"call .*@j_", l) || occursin(r"call .*@ijl_", l) || occursin(r"call .*@jl_", l)
                    isempty(seq) || seq[end] == "call" || push!(seq, "call")
                end
            end
            cis = [e.ci for e in chunk.entries]
            dropped = [paths[ci] for ci in cis if !(ci in named)]
            total += length(cis); kept += count(in(named), cis)
            println(name, " chunk ", n, ": ", length(cis), " entries, ", length(dropped), " without a dispatch store: ", dropped)
            println("    order  ", join((paths[ci] for ci in cis), ", "))
            println("    stores ", join(seq, " "))
        end
    end
    println("TOTAL entries ", total, ", with a dispatch store ", kept)
end
Base.invokelatest(scan, load_variant(ARGS[1]))
