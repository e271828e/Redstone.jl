# An `SArray` of elements that are not isbits is one opaque leaf to the walk
# (R1, D-507). Does an index step enter it, and what does the descriptor's
# marker say? Before the commit `SVector{2,Symbol}` was walked as two Symbol
# leaves and `SVector{2,Matrix}` was refused `:mutable`.
module R02
const WT = joinpath(get(ENV, "RS_TREE", "/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_review"), "test")
include(joinpath(WT, "repl.jl"))
using Test
include(joinpath(WT, "utils.jl"))
import Redstone: _opaque, _compile_reads, gather_reads, descriptor, nleaves

struct HSource{P} <: AbstractComponent end
x_init(::HSource) = nothing
y_types(::HSource{P}) where {P} = (h = P,)
y_state(::HSource{SVector{2,Symbol}}, (; t)) = (h = SVector(:a, :b),)
y_state(::HSource{SVector{2,Matrix{Float64}}}, (; t)) = (h = SVector([1.0 2.0], [3.0 4.0]),)
y_state(::HSource{Tuple{Symbol,Symbol}}, (; t)) = (h = (:a, :b),)

for P in (SVector{2,Symbol}, SVector{2,Matrix{Float64}}, Tuple{Symbol,Symbol})
    println("\n--- port ", P, ": opaque ", _opaque(P), ", leaf_types ", leaf_types(P),
            ", leaf_names ", leaf_names(P))
    try
        model = Model(single(HSource{P}()); Δt_frame = 1//10)
        init!(model)
        b = model.deployment.build
        for leaf in ("h", "h[1]", "h[2]", "h.data", "h.1", "h[1][1]")
            try
                r = gather_reads(_compile_reads(reads(v = get_output("c", leaf)), b), model.exec)
                println("  ", leaf, " -> ", repr(r.v))
            catch err
                d = err isa DiagnosticError ? only(diagnostics(err)) : err
                println("  ", leaf, " -> ", d isa ReadResolution ? (d.reason, d.step) : (typeof(err), first(sprint(showerror, err), 120)))
            end
        end
        desc = descriptor(b)
        nodes = desc.build.structure.nodes
        for n in nodes
            n.path == "c" || continue
            for f in n.outputs
                println("  marker ", f.name, ": ", f.kind)
            end
        end
    catch err
        println("  build: ", typeof(err), ": ", first(sprint(showerror, err), 300))
    end
end
end
